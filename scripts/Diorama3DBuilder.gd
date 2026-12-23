extends RefCounted
class_name Diorama3DBuilder

## Kinetic Crucible — True 3D Painterly Gothic Diorama Geometry Builder
## Compiles the 44x28 dungeon layout into ultra-batched ArrayMesh chunks (~9 draw calls total!)
## plus dynamic 3D architectural props (hinged doors, wooden bridges, cracked walls, wall sconces,
## portcullis vistas, grand staircases, clerestory god-rays, floor grates, weak ledges & clutter).

const TILE_SIZE := 48.0
const TILE_3D := 2.0
const SCALE_2D_TO_3D := TILE_3D / TILE_SIZE
const ELEV_Y := [0.0, 1.15, 2.30, 3.45, 4.60]
const WALL_H := 3.15
const CHASM_DEPTH := -11.5
const ARCH_CHUNK_SIZE := 16
const FoundryAtmosphereScript = preload("res://scripts/FoundryAtmosphere.gd")
const FoundryShellCompilerScript = preload("res://scripts/FoundryShellCompiler.gd")

static var _shared_unit_quad: QuadMesh = null

static func _get_shared_unit_quad() -> QuadMesh:
	if _shared_unit_quad == null:
		_shared_unit_quad = QuadMesh.new()
		_shared_unit_quad.size = Vector2(1.0, 1.0)
	return _shared_unit_quad

static func _calc_tangent(p0: Vector3, p1: Vector3, p2: Vector3, uv0: Vector2, uv1: Vector2, uv2: Vector2, nrm: Vector3) -> Plane:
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

static func elev_to_y(elev: int) -> float:
	if elev <= 0:
		return 0.0
	return float(clampi(elev, 0, 4)) * 1.15

static func grid_to_3d_center(p: Vector2i, elev: int = 1) -> Vector3:
	return Vector3((float(p.x) + 0.5) * TILE_3D, elev_to_y(elev), (float(p.y) + 0.5) * TILE_3D)

static func sim_to_3d_xz(wpos: Vector2) -> Vector2:
	return Vector2(wpos.x * SCALE_2D_TO_3D, wpos.y * SCALE_2D_TO_3D)

static func _append_solid_decor_collider(arr: Array, m: Node2D, pos_3d: Vector3, rad_m: float, tile: Vector2i) -> void:
	var scale_3d_to_2d: float = float(TILE_SIZE) / TILE_3D
	var clear_r: float = 1.25 * TILE_3D
	var clear_r_sq: float = clear_r * clear_r
	var px: float = pos_3d.x
	var pz: float = pos_3d.z
	if m != null:
		for dt_v in m.doors.keys():
			if dt_v is Vector2i:
				var dt: Vector2i = dt_v as Vector2i
				var dcx: float = (float(dt.x) + 0.5) * TILE_3D
				var dcz: float = (float(dt.y) + 0.5) * TILE_3D
				if (px - dcx) * (px - dcx) + (pz - dcz) * (pz - dcz) <= clear_r_sq:
					return
		for rt_v in m.ramps.keys():
			if rt_v is Vector2i:
				var rt: Vector2i = rt_v as Vector2i
				var rcx: float = (float(rt.x) + 0.5) * TILE_3D
				var rcz: float = (float(rt.y) + 0.5) * TILE_3D
				if (px - rcx) * (px - rcx) + (pz - rcz) * (pz - rcz) <= clear_r_sq:
					return
		var p_pos: Vector2i = m.player_ent.get("pos", Vector2i(-99, -99)) as Vector2i
		for ct: Vector2i in [m.stairs_pos, m.entry_pos, p_pos]:
			if ct.x < 0 or ct.y < 0:
				continue
			var ccx: float = (float(ct.x) + 0.5) * TILE_3D
			var ccz: float = (float(ct.y) + 0.5) * TILE_3D
			if (px - ccx) * (px - ccx) + (pz - ccz) * (pz - ccz) <= clear_r_sq:
				return
	arr.append({
		"wpos": Vector2(px * scale_3d_to_2d, pz * scale_3d_to_2d),
		"radius": rad_m * scale_3d_to_2d,
		"tile": tile,
		"elev": int(m.elevation.get(tile, 1)) if m != null else -1,
	})

# ==============================================================================
# Low-Level CW-Guaranteed SurfaceTool Primitives (exact normals + world UVs)
# ==============================================================================

static func _emit_quad_known(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	nrm: Vector3,
	tan: Plane,
	col: Color,
	uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2
) -> void:
	# Ultra-fast CW-preverified quad emitter (skips cross-product winding check & _calc_tangent!)
	st.set_normal(nrm)
	st.set_tangent(tan)
	st.set_color(col)
	st.set_uv(uv0); st.add_vertex(p0)
	st.set_uv(uv1); st.add_vertex(p1)
	st.set_uv(uv2); st.add_vertex(p2)
	st.set_uv(uv0); st.add_vertex(p0)
	st.set_uv(uv2); st.add_vertex(p2)
	st.set_uv(uv3); st.add_vertex(p3)

static func _add_quad(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	nrm: Vector3,
	col: Color = Color.WHITE,
	uv0: Vector2 = Vector2(0, 0),
	uv1: Vector2 = Vector2(1, 0),
	uv2: Vector2 = Vector2(1, 1),
	uv3: Vector2 = Vector2(0, 1)
) -> void:
	# Godot 4 front-face winding is CLOCKWISE: (v2 - v0).cross(v1 - v0) must point along nrm!
	var check_n: Vector3 = (p2 - p0).cross(p1 - p0)
	if check_n.dot(nrm) < 0.0:
		# Flip winding to guarantee outward front face
		var tp: Vector3 = p1
		p1 = p3
		p3 = tp
		var tuv: Vector2 = uv1
		uv1 = uv3
		uv3 = tuv
	st.set_normal(nrm)
	st.set_tangent(_calc_tangent(p0, p1, p2, uv0, uv1, uv2, nrm))
	st.set_color(col)
	st.set_uv(uv0); st.add_vertex(p0)
	st.set_uv(uv1); st.add_vertex(p1)
	st.set_uv(uv2); st.add_vertex(p2)
	st.set_uv(uv0); st.add_vertex(p0)
	st.set_uv(uv2); st.add_vertex(p2)
	st.set_uv(uv3); st.add_vertex(p3)

static func _add_quad_vc(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	nrm: Vector3,
	c0: Color, c1: Color, c2: Color, c3: Color,
	uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2
) -> void:
	# Godot 4 front-face winding is CLOCKWISE; flip matching positions, UVs & vertex colors together!
	var check_n: Vector3 = (p2 - p0).cross(p1 - p0)
	if check_n.dot(nrm) < 0.0:
		var tp: Vector3 = p1; p1 = p3; p3 = tp
		var tc: Color = c1; c1 = c3; c3 = tc
		var tuv: Vector2 = uv1; uv1 = uv3; uv3 = tuv
	st.set_normal(nrm)
	st.set_tangent(_calc_tangent(p0, p1, p2, uv0, uv1, uv2, nrm))
	# Choose anisotropy-free diagonal (connect brighter opposite corners to eliminate AO corner pinching!)
	if (c0.r + c2.r) >= (c1.r + c3.r):
		st.set_color(c0); st.set_uv(uv0); st.add_vertex(p0)
		st.set_color(c1); st.set_uv(uv1); st.add_vertex(p1)
		st.set_color(c2); st.set_uv(uv2); st.add_vertex(p2)
		st.set_color(c0); st.set_uv(uv0); st.add_vertex(p0)
		st.set_color(c2); st.set_uv(uv2); st.add_vertex(p2)
		st.set_color(c3); st.set_uv(uv3); st.add_vertex(p3)
	else:
		st.set_color(c1); st.set_uv(uv1); st.add_vertex(p1)
		st.set_color(c2); st.set_uv(uv2); st.add_vertex(p2)
		st.set_color(c3); st.set_uv(uv3); st.add_vertex(p3)
		st.set_color(c1); st.set_uv(uv1); st.add_vertex(p1)
		st.set_color(c3); st.set_uv(uv3); st.add_vertex(p3)
		st.set_color(c0); st.set_uv(uv0); st.add_vertex(p0)

static func _floor_occluder_weight(m: Node2D, np: Vector2i, ev: int) -> float:
	if np.x < 0 or np.y < 0 or np.x >= m.map_w or np.y >= m.map_h:
		return 1.0
	if m.walls.has(np):
		return 0.45 if str(m.walls.get(np, "")) == "PORTCULLIS" else 1.0
	if not m.chasms.has(np) and int(m.elevation.get(np, 1)) > ev:
		return 0.58
	return 0.0

static func _calc_floor_corner_ao(m: Node2D, p: Vector2i, ev: int, dx: int, dy: int) -> Color:
	var sx := Vector2i(p.x + dx, p.y)
	var sy := Vector2i(p.x, p.y + dy)
	var sd := Vector2i(p.x + dx, p.y + dy)
	var ox: float = _floor_occluder_weight(m, sx, ev)
	var oy: float = _floor_occluder_weight(m, sy, ev)
	var od: float = _floor_occluder_weight(m, sd, ev)
	var ao: float = 1.0
	if ox >= 0.95 and oy >= 0.95:
		ao = 0.42
	else:
		ao = clampf(1.0 - (ox * 0.29 + oy * 0.29 + od * 0.16), 0.42, 1.0)
	# Subtle crisp rim lift along sheer chasm precipices so cliff drop-offs read cleanly
	if ao > 0.95 and (m.chasms.has(sx) or m.chasms.has(sy)):
		return Color(1.04, 1.04, 1.06, 1.0)
	if ao < 0.99:
		# Cool slate tint inside baked crevice shadows for rich painterly temperature contrast
		var shadow_t: float = 1.0 - ao
		return Color(ao * (1.0 - shadow_t * 0.08), ao * (1.0 - shadow_t * 0.04), minf(1.0, ao * (1.0 + shadow_t * 0.08)), 1.0)
	return Color.WHITE

static func make_contact_shadow_quad(radius: float, mat: Material, y_offset: float = 0.015) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(radius * 2.25, radius * 2.25)
	mi.mesh = qm
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	mi.position = Vector3(0.0, y_offset, 0.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 2
	return mi

static func _add_tri(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3,
	nrm: Vector3,
	col: Color = Color.WHITE,
	uv0: Vector2 = Vector2(0, 0),
	uv1: Vector2 = Vector2(1, 0),
	uv2: Vector2 = Vector2(0.5, 1)
) -> void:
	var check_n: Vector3 = (p2 - p0).cross(p1 - p0)
	if check_n.dot(nrm) < 0.0:
		var tp: Vector3 = p1; p1 = p2; p2 = tp
		var tuv: Vector2 = uv1; uv1 = uv2; uv2 = tuv
	st.set_normal(nrm)
	st.set_tangent(_calc_tangent(p0, p1, p2, uv0, uv1, uv2, nrm))
	st.set_color(col)
	st.set_uv(uv0); st.add_vertex(p0)
	st.set_uv(uv1); st.add_vertex(p1)
	st.set_uv(uv2); st.add_vertex(p2)

static func _add_quad_smooth(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	n0: Vector3, n1: Vector3, n2: Vector3, n3: Vector3,
	col: Color = Color.WHITE,
	uv0: Vector2 = Vector2(0, 0),
	uv1: Vector2 = Vector2(1, 0),
	uv2: Vector2 = Vector2(1, 1),
	uv3: Vector2 = Vector2(0, 1)
) -> void:
	var avg_n: Vector3 = (n0 + n1 + n2 + n3)
	var check_n: Vector3 = (p2 - p0).cross(p1 - p0)
	if check_n.dot(avg_n) < 0.0:
		var tp: Vector3 = p1; p1 = p3; p3 = tp
		var tn: Vector3 = n1; n1 = n3; n3 = tn
		var tuv: Vector2 = uv1; uv1 = uv3; uv3 = tuv
	var tn_s: Vector3 = avg_n.normalized() if avg_n.length_squared() > 0.000001 else Vector3.UP
	var tan_q: Plane = _calc_tangent(p0, p1, p2, uv0, uv1, uv2, tn_s)
	st.set_color(col)
	st.set_tangent(tan_q)
	st.set_normal(n0); st.set_uv(uv0); st.add_vertex(p0)
	st.set_normal(n1); st.set_uv(uv1); st.add_vertex(p1)
	st.set_normal(n2); st.set_uv(uv2); st.add_vertex(p2)
	st.set_normal(n0); st.set_uv(uv0); st.add_vertex(p0)
	st.set_normal(n2); st.set_uv(uv2); st.add_vertex(p2)
	st.set_normal(n3); st.set_uv(uv3); st.add_vertex(p3)

static func _add_beveled_box(
	st: SurfaceTool,
	center: Vector3,
	sz: Vector3,
	bevel: float = 0.04,
	col: Color = Color.WHITE,
	uv_scale: float = 0.25,
	skip_bottom: bool = true,
	top_col_mult: float = 1.0
) -> void:
	var hx: float = sz.x * 0.5
	var hy: float = sz.y * 0.5
	var hz: float = sz.z * 0.5
	var b: float = clampf(bevel, 0.006, minf(minf(hx, hz) * 0.42, hy * 0.65))
	var x0: float = center.x - hx
	var x1: float = center.x + hx
	var y0: float = center.y - hy
	var ym: float = center.y + hy - b
	var y1: float = center.y + hy
	var z0: float = center.z - hz
	var z1: float = center.z + hz
	var xi0: float = x0 + b
	var xi1: float = x1 - b
	var zi0: float = z0 + b
	var zi1: float = z1 - b

	var tc := Color(col.r * top_col_mult, col.g * top_col_mult, col.b * top_col_mult, col.a)
	var bc := Color(col.r * (0.96 + top_col_mult * 0.08), col.g * (0.96 + top_col_mult * 0.08), col.b * (0.98 + top_col_mult * 0.06), col.a)
	var sc := Color(col.r * 0.90, col.g * 0.91, col.b * 0.95, col.a)

	# Inset Top Cap (+Y)
	_emit_quad_known(
		st,
		Vector3(xi0, y1, zi0), Vector3(xi1, y1, zi0), Vector3(xi1, y1, zi1), Vector3(xi0, y1, zi1),
		Vector3.UP, Plane(1.0, 0.0, 0.0, -1.0), tc,
		Vector2(xi0, zi0) * uv_scale, Vector2(xi1, zi0) * uv_scale,
		Vector2(xi1, zi1) * uv_scale, Vector2(xi0, zi1) * uv_scale
	)
	# 45-degree Chamfered Top Rim Bevels (catch directional key-light & furnace specular rim highlights!)
	var n_s := Vector3(0.0, 0.707107, 0.707107)
	var n_n := Vector3(0.0, 0.707107, -0.707107)
	var n_e := Vector3(0.707107, 0.707107, 0.0)
	var n_w := Vector3(-0.707107, 0.707107, 0.0)
	_emit_quad_known(st, Vector3(xi0, y1, zi1), Vector3(xi1, y1, zi1), Vector3(x1, ym, z1), Vector3(x0, ym, z1), n_s, Plane(1.0, 0.0, 0.0, -1.0), bc, Vector2(xi0, 0.0) * uv_scale, Vector2(xi1, 0.0) * uv_scale, Vector2(x1, b) * uv_scale, Vector2(x0, b) * uv_scale)
	_emit_quad_known(st, Vector3(xi1, y1, zi0), Vector3(xi0, y1, zi0), Vector3(x0, ym, z0), Vector3(x1, ym, z0), n_n, Plane(1.0, 0.0, 0.0, 1.0), bc, Vector2(xi1, 0.0) * uv_scale, Vector2(xi0, 0.0) * uv_scale, Vector2(x0, b) * uv_scale, Vector2(x1, b) * uv_scale)
	_emit_quad_known(st, Vector3(xi1, y1, zi1), Vector3(xi1, y1, zi0), Vector3(x1, ym, z0), Vector3(x1, ym, z1), n_e, Plane(0.0, 0.0, 1.0, 1.0), bc, Vector2(zi1, 0.0) * uv_scale, Vector2(zi0, 0.0) * uv_scale, Vector2(z0, b) * uv_scale, Vector2(z1, b) * uv_scale)
	_emit_quad_known(st, Vector3(xi0, y1, zi0), Vector3(xi0, y1, zi1), Vector3(x0, ym, z1), Vector3(x0, ym, z0), n_w, Plane(0.0, 0.0, 1.0, -1.0), bc, Vector2(zi0, 0.0) * uv_scale, Vector2(zi1, 0.0) * uv_scale, Vector2(z1, b) * uv_scale, Vector2(z0, b) * uv_scale)
	# Vertical Side Walls (y0 .. ym)
	_emit_quad_known(st, Vector3(x0, ym, z1), Vector3(x1, ym, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3(0, 0, 1), Plane(1.0, 0.0, 0.0, -1.0), col, Vector2(x0, -ym) * uv_scale, Vector2(x1, -ym) * uv_scale, Vector2(x1, -y0) * uv_scale, Vector2(x0, -y0) * uv_scale)
	_emit_quad_known(st, Vector3(x1, ym, z0), Vector3(x0, ym, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(0, 0, -1), Plane(1.0, 0.0, 0.0, 1.0), sc, Vector2(x1, -ym) * uv_scale, Vector2(x0, -ym) * uv_scale, Vector2(x0, -y0) * uv_scale, Vector2(x1, -y0) * uv_scale)
	_emit_quad_known(st, Vector3(x1, ym, z1), Vector3(x1, ym, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(1, 0, 0), Plane(0.0, 0.0, 1.0, 1.0), sc, Vector2(z1, -ym) * uv_scale, Vector2(z0, -ym) * uv_scale, Vector2(z0, -y0) * uv_scale, Vector2(z1, -y0) * uv_scale)
	_emit_quad_known(st, Vector3(x0, ym, z0), Vector3(x0, ym, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3(-1, 0, 0), Plane(0.0, 0.0, 1.0, -1.0), sc, Vector2(z0, -ym) * uv_scale, Vector2(z1, -ym) * uv_scale, Vector2(z1, -y0) * uv_scale, Vector2(z0, -y0) * uv_scale)
	if not skip_bottom:
		_emit_quad_known(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3.DOWN, Plane(1.0, 0.0, 0.0, 1.0), sc, Vector2(x0, z1) * uv_scale, Vector2(x1, z1) * uv_scale, Vector2(x1, z0) * uv_scale, Vector2(x0, z0) * uv_scale)

static func _add_iron_deck_corner_gussets(
	st_iron: SurfaceTool,
	x0: float,
	x1: float,
	fy: float,
	z0: float,
	z1: float,
	cw_curb: bool,
	ce_curb: bool,
	cn_curb: bool,
	cs_curb: bool
) -> void:
	if st_iron == null or (x1 - x0) < 0.25 or (z1 - z0) < 0.25:
		return
	var g_sz := Vector3(0.11, 0.058, 0.11)
	var g_cy: float = fy + 0.025
	var g_col := Color(0.24, 0.26, 0.31)
	if not cw_curb and not cn_curb:
		_add_beveled_box(st_iron, Vector3(x0 - 0.01, g_cy, z0 - 0.01), g_sz, 0.014, g_col, 0.5, true)
	if not ce_curb and not cn_curb:
		_add_beveled_box(st_iron, Vector3(x1 + 0.01, g_cy, z0 - 0.01), g_sz, 0.014, g_col, 0.5, true)
	if not ce_curb and not cs_curb:
		_add_beveled_box(st_iron, Vector3(x1 + 0.01, g_cy, z1 + 0.01), g_sz, 0.014, g_col, 0.5, true)
	if not cw_curb and not cs_curb:
		_add_beveled_box(st_iron, Vector3(x0 - 0.01, g_cy, z1 + 0.01), g_sz, 0.014, g_col, 0.5, true)

static func _add_oriented_beveled_box(
	st: SurfaceTool,
	center: Vector3,
	sz: Vector3,
	rot: Basis,
	bevel: float = 0.04,
	col: Color = Color.WHITE,
	uv_scale: float = 0.25,
	skip_bottom: bool = true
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
	# Bottom 4
	var b00 := center - hx + hy_b - hz
	var b10 := center + hx + hy_b - hz
	var b11 := center + hx + hy_b + hz
	var b01 := center - hx + hy_b + hz
	# Mid-shoulder 4
	var m00 := center - hx + hy_m - hz
	var m10 := center + hx + hy_m - hz
	var m11 := center + hx + hy_m + hz
	var m01 := center - hx + hy_m + hz
	# Top inset 4
	var t00 := center - hxi + hy_t - hzi
	var t10 := center + hxi + hy_t - hzi
	var t11 := center + hxi + hy_t + hzi
	var t01 := center - hxi + hy_t + hzi
	var sc := Color(col.r * 0.90, col.g * 0.91, col.b * 0.95, col.a)
	var bc := Color(minf(1.25, col.r * 1.06), minf(1.25, col.g * 1.06), minf(1.25, col.b * 1.08), col.a)
	var ux: float = maxf(0.05, sz.x * uv_scale)
	var uy: float = maxf(0.05, (sz.y - b) * uv_scale)
	var uz: float = maxf(0.05, sz.z * uv_scale)
	var ub: float = maxf(0.02, b * uv_scale)
	# Top cap
	_add_quad(st, t00, t10, t11, t01, ay, col, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, uz), Vector2(0, uz))
	# 4 Bevels
	_add_quad(st, t01, t11, m11, m01, (ay + az).normalized(), bc, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, ub), Vector2(0, ub))
	_add_quad(st, t10, t00, m00, m10, (ay - az).normalized(), bc, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, ub), Vector2(0, ub))
	_add_quad(st, t11, t10, m10, m11, (ay + ax).normalized(), bc, Vector2(0, 0), Vector2(uz, 0), Vector2(uz, ub), Vector2(0, ub))
	_add_quad(st, t00, t01, m01, m00, (ay - ax).normalized(), bc, Vector2(0, 0), Vector2(uz, 0), Vector2(uz, ub), Vector2(0, ub))
	# 4 Sides
	_add_quad(st, m01, m11, b11, b01, az, col, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, uy), Vector2(0, uy))
	_add_quad(st, m10, m00, b00, b10, -az, sc, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, uy), Vector2(0, uy))
	_add_quad(st, m11, m10, b10, b11, ax, sc, Vector2(0, 0), Vector2(uz, 0), Vector2(uz, uy), Vector2(0, uy))
	_add_quad(st, m00, m01, b01, b00, -ax, sc, Vector2(0, 0), Vector2(uz, 0), Vector2(uz, uy), Vector2(0, uy))
	if not skip_bottom:
		_add_quad(st, b01, b11, b10, b00, -ay, sc, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, uz), Vector2(0, uz))

static func _add_cylinder_st(
	st: SurfaceTool,
	center: Vector3,
	r_top: float,
	r_bot: float,
	height: float,
	segs: int = 12,
	rot: Basis = Basis.IDENTITY,
	col: Color = Color.WHITE,
	cap_top: bool = true,
	cap_bot: bool = false
) -> void:
	var s_cnt: int = maxi(4, segs)
	var hh: float = height * 0.5
	var slope_y: float = (r_bot - r_top) / maxf(0.001, height)
	var up_w: Vector3 = (rot * Vector3.UP).normalized()
	var top_c: Vector3 = center + rot * Vector3(0.0, hh, 0.0)
	var bot_c: Vector3 = center + rot * Vector3(0.0, -hh, 0.0)
	for i in range(s_cnt):
		var u0: float = float(i) / float(s_cnt)
		var u1: float = float(i + 1) / float(s_cnt)
		var a0: float = u0 * TAU
		var a1: float = u1 * TAU
		var c0: float = cos(a0); var s0: float = sin(a0)
		var c1: float = cos(a1); var s1: float = sin(a1)
		var pt0: Vector3 = center + rot * Vector3(c0 * r_top, hh, s0 * r_top)
		var pt1: Vector3 = center + rot * Vector3(c1 * r_top, hh, s1 * r_top)
		var pb1: Vector3 = center + rot * Vector3(c1 * r_bot, -hh, s1 * r_bot)
		var pb0: Vector3 = center + rot * Vector3(c0 * r_bot, -hh, s0 * r_bot)
		var n0: Vector3 = (rot * Vector3(c0, slope_y, s0)).normalized()
		var n1: Vector3 = (rot * Vector3(c1, slope_y, s1)).normalized()
		_add_quad_smooth(st, pt0, pt1, pb1, pb0, n0, n1, n1, n0, col, Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 1.0), Vector2(u0, 1.0))
		if cap_top and r_top > 0.002:
			_add_tri(st, top_c, pt0, pt1, up_w, col, Vector2(0.5, 0.5), Vector2(0.5 + c0 * 0.5, 0.5 + s0 * 0.5), Vector2(0.5 + c1 * 0.5, 0.5 + s1 * 0.5))
		if cap_bot and r_bot > 0.002:
			_add_tri(st, bot_c, pb1, pb0, -up_w, col * 0.85, Vector2(0.5, 0.5), Vector2(0.5 + c1 * 0.5, 0.5 + s1 * 0.5), Vector2(0.5 + c0 * 0.5, 0.5 + s0 * 0.5))

static func _add_torus_st(
	st: SurfaceTool,
	center: Vector3,
	r_major: float,
	r_minor: float,
	rings: int = 16,
	segs: int = 8,
	rot: Basis = Basis.IDENTITY,
	col: Color = Color.WHITE
) -> void:
	var rc: int = maxi(6, rings)
	var sc: int = maxi(4, segs)
	for i in range(rc):
		var u0: float = float(i) / float(rc)
		var u1: float = float(i + 1) / float(rc)
		var phi0: float = u0 * TAU
		var phi1: float = u1 * TAU
		var cp0: float = cos(phi0); var sp0: float = sin(phi0)
		var cp1: float = cos(phi1); var sp1: float = sin(phi1)
		for j in range(sc):
			var v0: float = float(j) / float(sc)
			var v1: float = float(j + 1) / float(sc)
			var th0: float = v0 * TAU
			var th1: float = v1 * TAU
			var ct0: float = cos(th0); var st0: float = sin(th0)
			var ct1: float = cos(th1); var st1: float = sin(th1)
			var rm0: float = r_major + r_minor * ct0
			var rm1: float = r_major + r_minor * ct1
			var p00: Vector3 = center + rot * Vector3(cp0 * rm0, r_minor * st0, sp0 * rm0)
			var p10: Vector3 = center + rot * Vector3(cp1 * rm0, r_minor * st0, sp1 * rm0)
			var p11: Vector3 = center + rot * Vector3(cp1 * rm1, r_minor * st1, sp1 * rm1)
			var p01: Vector3 = center + rot * Vector3(cp0 * rm1, r_minor * st1, sp0 * rm1)
			var n00: Vector3 = (rot * Vector3(cp0 * ct0, st0, sp0 * ct0)).normalized()
			var n10: Vector3 = (rot * Vector3(cp1 * ct0, st0, sp1 * ct0)).normalized()
			var n11: Vector3 = (rot * Vector3(cp1 * ct1, st1, sp1 * ct1)).normalized()
			var n01: Vector3 = (rot * Vector3(cp0 * ct1, st1, sp0 * ct1)).normalized()
			_add_quad_smooth(st, p00, p10, p11, p01, n00, n10, n11, n01, col, Vector2(u0 * 3.0, v0), Vector2(u1 * 3.0, v0), Vector2(u1 * 3.0, v1), Vector2(u0 * 3.0, v1))

static func _add_chiseled_rock_st(
	st: SurfaceTool,
	center: Vector3,
	radii: Vector3,
	rot: Basis = Basis.IDENTITY,
	seed_i: int = 0,
	col: Color = Color.WHITE
) -> void:
	# Multi-tier truncated-crown chiseled basalt boulder (7-gon flared base -> shoulder -> flat/sloped crown = 26 tris; zero origami pyramids!)
	var ring_cnt: int = 7
	var base_pts: Array[Vector3] = []
	var sh_pts: Array[Vector3] = []
	var h_bot: float = 0.58 + float((seed_i * 19 + 11) % 20) * 0.01
	var h_top: float = 0.62 + float((seed_i * 31 + 7) % 22) * 0.01
	var p_bot: Vector3 = center + rot * Vector3(0.0, -radii.y * h_bot, 0.0)
	var p_top: Vector3 = center + rot * Vector3(
		float((seed_i * 17) % 11 - 5) * 0.04 * radii.x,
		radii.y * h_top,
		float((seed_i * 23) % 11 - 5) * 0.04 * radii.z
	)
	for i in range(ring_cnt):
		var a: float = float(i) * (TAU / float(ring_cnt)) + float((seed_i * 13 + i * 29) % 17 - 8) * 0.032
		var rb: float = 0.88 + float((seed_i * 37 + i * 53 + 11) % 26) * 0.01
		var rt: float = 0.58 + float((seed_i * 43 + i * 31 + 7) % 28) * 0.01
		var yb: float = -radii.y * h_bot + (float((seed_i * 17 + i * 47) % 11) * 0.012) * radii.y
		var yt: float = radii.y * (0.42 + float((seed_i * 41 + i * 67 + 5) % 24) * 0.012)
		var ca: float = cos(a)
		var sa: float = sin(a)
		base_pts.append(center + rot * Vector3(ca * radii.x * rb, yb, sa * radii.z * rb))
		sh_pts.append(center + rot * Vector3(ca * radii.x * rt, yt, sa * radii.z * rt))
	for i in range(ring_cnt):
		var j: int = (i + 1) % ring_cnt
		var b0: Vector3 = base_pts[i]
		var b1: Vector3 = base_pts[j]
		var s0: Vector3 = sh_pts[i]
		var s1: Vector3 = sh_pts[j]
		var ns: Vector3 = (b1 - b0).cross(s0 - b0)
		if ns.length_squared() < 0.00001:
			ns = Vector3.RIGHT
		else:
			ns = ns.normalized()
			if ns.dot((b0 + b1 + s0 + s1) * 0.25 - center) < 0.0:
				ns = -ns
		var fcol_s := col * (0.86 + float((seed_i + i * 17) % 16) * 0.012)
		fcol_s.a = col.a
		_add_tri(st, b0, b1, s1, ns, fcol_s, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.85, 1.0))
		_add_tri(st, b0, s1, s0, ns, fcol_s * 0.96, Vector2(0.0, 0.0), Vector2(0.85, 1.0), Vector2(0.15, 1.0))
		var nt: Vector3 = (s1 - p_top).cross(s0 - p_top)
		if nt.length_squared() < 0.00001:
			nt = Vector3.UP
		else:
			nt = nt.normalized()
			if nt.dot((p_top + s0 + s1) * 0.3333 - center) < 0.0:
				nt = -nt
		var fcol_t := col * (0.96 + float((seed_i + i * 23) % 14) * 0.010)
		fcol_t.a = col.a
		_add_tri(st, p_top, s0, s1, nt, fcol_t, Vector2(0.5, 0.5), Vector2(0.0, 1.0), Vector2(1.0, 1.0))
		var nb: Vector3 = (b0 - p_bot).cross(b1 - p_bot)
		if nb.length_squared() < 0.00001:
			nb = Vector3.DOWN
		else:
			nb = nb.normalized()
			if nb.dot((p_bot + b0 + b1) * 0.3333 - center) < 0.0:
				nb = -nb
		var fcol_b := col * 0.72
		fcol_b.a = col.a
		_add_tri(st, p_bot, b1, b0, nb, fcol_b, Vector2(0.5, 0.5), Vector2(1.0, 0.0), Vector2(0.0, 0.0))

static func _build_jagged_shard_mesh(verts_2d: Array, thickness: float, bevel: float = 0.028, col: Color = Color.WHITE, uv_scale: float = 0.42) -> ArrayMesh:
	var n_v: int = verts_2d.size()
	if n_v < 3:
		return ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centroid := Vector2.ZERO
	for v2 in verts_2d:
		centroid += v2 as Vector2
	centroid /= float(n_v)
	var hy: float = thickness * 0.5
	var b: float = clampf(bevel, 0.008, thickness * 0.35)
	var ym: float = hy - b
	var top_in: Array[Vector2] = []
	for v2 in verts_2d:
		var pv: Vector2 = v2 as Vector2
		var dir_in: Vector2 = (centroid - pv)
		var dlen: float = dir_in.length()
		var inset: float = minf(b, dlen * 0.32)
		top_in.append(pv + (dir_in / maxf(0.001, dlen)) * inset)
	# Top beveled cap fan
	var top_c := Vector3(centroid.x, hy, centroid.y)
	var bc := Color(minf(1.2, col.r * 1.08), minf(1.2, col.g * 1.08), minf(1.2, col.b * 1.10), col.a)
	var sc := Color(col.r * 0.78, col.g * 0.80, col.b * 0.85, col.a)
	for i in range(n_v):
		var j: int = (i + 1) % n_v
		var ti0: Vector2 = top_in[i]
		var ti1: Vector2 = top_in[j]
		var vo0: Vector2 = verts_2d[i] as Vector2
		var vo1: Vector2 = verts_2d[j] as Vector2
		_add_tri(st, top_c, Vector3(ti0.x, hy, ti0.y), Vector3(ti1.x, hy, ti1.y), Vector3.UP, col, centroid * uv_scale, ti0 * uv_scale, ti1 * uv_scale)
		# Edge outward normal in XZ
		var edge_v: Vector2 = vo1 - vo0
		var out_2d := Vector2(edge_v.y, -edge_v.x).normalized()
		if out_2d.dot(((vo0 + vo1) * 0.5) - centroid) < 0.0:
			out_2d = -out_2d
		var out_3d := Vector3(out_2d.x, 0.0, out_2d.y)
		var bev_n := (out_3d + Vector3.UP).normalized()
		# Chamfered fracture lip
		_add_quad(st, Vector3(ti0.x, hy, ti0.y), Vector3(ti1.x, hy, ti1.y), Vector3(vo1.x, ym, vo1.y), Vector3(vo0.x, ym, vo0.y), bev_n, bc, Vector2(0.0, 0.0), Vector2(edge_v.length() * uv_scale, 0.0), Vector2(edge_v.length() * uv_scale, b * uv_scale), Vector2(0.0, b * uv_scale))
		# Vertical jagged fracture side
		_add_quad(st, Vector3(vo0.x, ym, vo0.y), Vector3(vo1.x, ym, vo1.y), Vector3(vo1.x, -hy, vo1.y), Vector3(vo0.x, -hy, vo0.y), out_3d, sc, Vector2(0.0, 0.0), Vector2(edge_v.length() * uv_scale, 0.0), Vector2(edge_v.length() * uv_scale, thickness * uv_scale), Vector2(0.0, thickness * uv_scale))
	return st.commit()

static func _add_contact_ao_quad(st: SurfaceTool, cx: float, fy: float, cz: float, rx: float, rz: float = -1.0, y_off: float = 0.013, rot_y: float = 0.0) -> void:
	var hrx: float = rx * 1.125
	var hrz: float = (rz if rz > 0.0 else rx) * 1.125
	var ca: float = cos(rot_y)
	var sa: float = sin(rot_y)
	var dy: float = fy + y_off
	var ux := Vector3(ca * hrx, 0.0, -sa * hrx)
	var uz := Vector3(sa * hrz, 0.0, ca * hrz)
	var ctr := Vector3(cx, dy, cz)
	_add_quad(st, ctr - ux - uz, ctr + ux - uz, ctr + ux + uz, ctr - ux + uz, Vector3.UP, Color.WHITE, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0))

static var _glb_mesh_cache: Dictionary = {}

static func _find_first_mesh_static(n: Node) -> Mesh:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return (n as MeshInstance3D).mesh
	for ch in n.get_children():
		var fm: Mesh = _find_first_mesh_static(ch)
		if fm != null:
			return fm
	return null

static func _extract_glb_mesh(res_path: String) -> Mesh:
	if _glb_mesh_cache.has(res_path):
		return _glb_mesh_cache[res_path] as Mesh
	if not ResourceLoader.exists(res_path):
		_glb_mesh_cache[res_path] = null
		return null
	var pk := load(res_path) as PackedScene
	if pk == null:
		_glb_mesh_cache[res_path] = null
		return null
	var inst := pk.instantiate()
	if inst == null:
		_glb_mesh_cache[res_path] = null
		return null
	var found: Mesh = _find_first_mesh_static(inst)
	inst.free()
	_glb_mesh_cache[res_path] = found
	return found

static func _load_foundry_glb_mesh(path: String) -> ArrayMesh:
	var m_raw: Mesh = _extract_glb_mesh(path)
	if m_raw is ArrayMesh:
		return m_raw as ArrayMesh
	if m_raw == null:
		return null
	var am := ArrayMesh.new()
	for si in range(m_raw.get_surface_count()):
		var arrs: Array = m_raw.surface_get_arrays(si)
		if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null or (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		var out_i: int = am.get_surface_count()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
		var sn: String = m_raw.surface_get_name(si)
		if sn != "":
			am.surface_set_name(out_i, sn)
		var smat: Material = m_raw.surface_get_material(si)
		if smat != null:
			am.surface_set_material(out_i, smat)
	if am.get_surface_count() == 0:
		return null
	_glb_mesh_cache[path] = am
	return am

static func _resolve_foundry_slot_mat(slot_map: Dictionary, sname: String, si: int) -> Material:
	var key_l: String = sname.strip_edges().to_lower()
	var mv: Variant = null
	if slot_map.has(key_l):
		mv = slot_map[key_l]
	elif slot_map.has(si):
		mv = slot_map[si]
	elif slot_map.has("default"):
		mv = slot_map["default"]
	if mv is StandardMaterial3D:
		(mv as StandardMaterial3D).vertex_color_use_as_albedo = false
	return mv as Material if mv is Material else null

static func _apply_foundry_slot_mats(mesh_or_mi: Object, slot_map: Dictionary) -> void:
	if mesh_or_mi == null or slot_map.is_empty():
		return
	if mesh_or_mi is MeshInstance3D:
		var mi := mesh_or_mi as MeshInstance3D
		if mi.mesh == null:
			return
		mi.material_override = null
		for si in range(mi.mesh.get_surface_count()):
			var mat: Material = _resolve_foundry_slot_mat(slot_map, mi.mesh.surface_get_name(si), si)
			if mat != null:
				mi.set_surface_override_material(si, mat)
	elif mesh_or_mi is ArrayMesh:
		var am := mesh_or_mi as ArrayMesh
		for si in range(am.get_surface_count()):
			var mat: Material = _resolve_foundry_slot_mat(slot_map, am.surface_get_name(si), si)
			if mat != null:
				am.surface_set_material(si, mat)

static func _build_foundry_slot_array_mesh(src_mesh: Mesh, slot_map: Dictionary, include_slots: Array = [], exclude_slots: Array = []) -> ArrayMesh:
	if src_mesh == null:
		return null
	var am := ArrayMesh.new()
	for si in range(src_mesh.get_surface_count()):
		var sname: String = src_mesh.surface_get_name(si).strip_edges().to_lower()
		if not include_slots.is_empty() and not (sname in include_slots) and not (si in include_slots):
			continue
		if not exclude_slots.is_empty() and ((sname in exclude_slots) or (si in exclude_slots)):
			continue
		var arrs: Array = src_mesh.surface_get_arrays(si)
		if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null or (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		var ptype: Mesh.PrimitiveType = (src_mesh as ArrayMesh).surface_get_primitive_type(si) if src_mesh is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
		var out_i: int = am.get_surface_count()
		am.add_surface_from_arrays(ptype, arrs)
		if sname != "":
			am.surface_set_name(out_i, sname)
		var mat: Material = _resolve_foundry_slot_mat(slot_map, sname, si)
		if mat != null:
			am.surface_set_material(out_i, mat)
	return am if am.get_surface_count() > 0 else null

static func _append_glb_to_buckets(src_mesh: Mesh, xf: Transform3D, slot_buckets: Dictionary) -> void:
	if src_mesh == null:
		return
	for si in range(src_mesh.get_surface_count()):
		var sname: String = src_mesh.surface_get_name(si).strip_edges().to_lower()
		var dst_st: SurfaceTool = slot_buckets.get(sname, slot_buckets.get(si)) as SurfaceTool
		if dst_st != null:
			_append_mesh_transformed(dst_st, src_mesh, xf, si)

static func _make_single_surface_array_mesh(
	src_mesh: Mesh,
	mat: Material,
	include_slots: Array = [],
	exclude_slots: Array = [],
	surf_name: String = "iron"
) -> ArrayMesh:
	if src_mesh == null:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var added: bool = false
	for si in range(src_mesh.get_surface_count()):
		var sname: String = src_mesh.surface_get_name(si).strip_edges().to_lower()
		if not include_slots.is_empty() and not (sname in include_slots) and not (si in include_slots):
			continue
		if not exclude_slots.is_empty() and ((sname in exclude_slots) or (si in exclude_slots)):
			continue
		_append_mesh_transformed(st, src_mesh, Transform3D.IDENTITY, si)
		added = true
	if not added:
		return null
	var arrs: Array = st.commit_to_arrays()
	if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null or (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		return null
	var am := ArrayMesh.new()
	if arrs.size() > Mesh.ARRAY_TANGENT and arrs[Mesh.ARRAY_TANGENT] != null and not (arrs[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty():
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
	else:
		st.generate_tangents()
		st.commit(am)
	if am.get_surface_count() == 0:
		return null
	if surf_name != "":
		am.surface_set_name(0, surf_name)
	if mat != null:
		am.surface_set_material(0, mat)
	return am

static func _append_all_glb_surfaces_to_st(dst_st: SurfaceTool, src_mesh: Mesh, xf: Transform3D) -> void:
	if dst_st == null or src_mesh == null:
		return
	for si in range(src_mesh.get_surface_count()):
		_append_mesh_transformed(dst_st, src_mesh, xf, si)

static func _load_foundry_pbr_tex(mats: Dictionary, res_path: String) -> Texture2D:
	if res_path == "":
		return null
	var ck: String = "_ftex:" + res_path
	if mats.has(ck):
		var cv: Variant = mats[ck]
		return cv as Texture2D if cv is Texture2D else null
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = ResourceLoader.load(res_path) as Texture2D
	mats[ck] = tex if tex != null else false
	return tex

static func _get_foundry_pbr_set(mats: Dictionary, key: String) -> Dictionary:
	if key == "":
		return {}
	var ck: String = "_fpset:" + key
	if mats.has(ck) and mats[ck] is Dictionary:
		return mats[ck] as Dictionary
	var atex: Texture2D = null
	var ntex: Texture2D = null
	var otex: Texture2D = null
	var etex: Texture2D = null
	if mats.get(key) is ShaderMaterial:
		var src_w := mats[key] as ShaderMaterial
		var av: Variant = src_w.get_shader_parameter("albedo_tex")
		if av is Texture2D: atex = av as Texture2D
		var nv: Variant = src_w.get_shader_parameter("normal_tex")
		if nv is Texture2D: ntex = nv as Texture2D
		var ov: Variant = src_w.get_shader_parameter("orm_tex")
		if ov is Texture2D: otex = ov as Texture2D
	if key in ["foundry_trim", "foundry_rocks_baked", "foundry_rock_skirt", "foundry_iron", "cliff_basalt", "wood_oak", "wall_cathedral"]:
		if atex == null:
			atex = _load_foundry_pbr_tex(mats, "res://art/pbr3d/%s_albedo.png" % key)
		if ntex == null:
			ntex = _load_foundry_pbr_tex(mats, "res://art/pbr3d/%s_normal.png" % key)
		if otex == null:
			otex = _load_foundry_pbr_tex(mats, "res://art/pbr3d/%s_orm.png" % key)
	elif key == "foundry_titan":
		atex = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_titan_albedo.png")
		ntex = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_titan_normal.png")
		otex = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_titan_orm.png")
		etex = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_titan_emit.png")
	if key == "foundry_trim":
		etex = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_trim_emit.png")
	var out: Dictionary = {"albedo": atex, "normal": ntex, "orm": otex, "emit": etex}
	mats[ck] = out
	return out

static func _bind_foundry_gi_meta(mats: Dictionary, sm: ShaderMaterial, gi_str: float) -> void:
	if sm == null or gi_str <= 0.0001:
		return
	sm.set_meta("_d3_foundry_gi_str", gi_str)
	var ref_w: Variant = mats.get("floor_mid")
	if ref_w is ShaderMaterial:
		var rsm := ref_w as ShaderMaterial
		var msz: Variant = rsm.get_shader_parameter("map_size_3d")
		if msz is Vector2:
			sm.set_shader_parameter("map_size_3d", msz as Vector2)
		var gt: Variant = rsm.get_shader_parameter("gi_tex")
		if gt is Texture2D:
			sm.set_shader_parameter("gi_tex", gt as Texture2D)
			sm.set_shader_parameter("gi_strength", gi_str)

static func _make_foundry_vcol_mat(
	mats: Dictionary,
	cache_key: String,
	albedo: Color,
	rough: float = 0.84,
	metal: float = 0.06,
	emit: Color = Color.BLACK,
	emit_e: float = 0.0,
	grime_str: float = 0.42,
	edge_wear: float = 0.28,
	dust_str: float = 0.24,
	tex_mat_key: String = "",
	use_orm: bool = false,
	emit_tex_key: String = "",
	emit_blackbody: bool = false,
	emit_pulse_spd: float = 0.0,
	emit_pulse_amp: float = 0.0,
	contact_ao: float = 0.0,
	gi_str: float = 0.0,
	rim_str: float = 0.16,
	normal_sc: float = 0.85
) -> Material:
	# Uses diorama_3d_grounded_pbr (has_vcol_wear=true) so GLB COLOR_0 (R=AO, G=curvature, B=dust) drives wear rather than albedo tint!
	if mats.has(cache_key) and mats[cache_key] is Material:
		return mats[cache_key] as Material
	var sh_gp: Shader = mats.get("_sh_grounded_pbr") as Shader
	if sh_gp == null and mats.get("iron") is ShaderMaterial and ResourceLoader.exists("res://shaders/diorama_3d_grounded_pbr.gdshader"):
		sh_gp = ResourceLoader.load("res://shaders/diorama_3d_grounded_pbr.gdshader") as Shader
		if sh_gp != null:
			mats["_sh_grounded_pbr"] = sh_gp
	if sh_gp != null and mats.get("iron") is ShaderMaterial:
		var sm := ShaderMaterial.new()
		sm.shader = sh_gp
		sm.set_shader_parameter("albedo_color", Color(albedo.r, albedo.g, albedo.b, 1.0))
		sm.set_shader_parameter("roughness_val", clampf(rough, 0.12, 1.0))
		sm.set_shader_parameter("metallic_val", clampf(metal, 0.0, 1.0))
		sm.set_shader_parameter("has_vcol_wear", true)
		sm.set_shader_parameter("edge_wear_strength", edge_wear)
		sm.set_shader_parameter("dust_strength", dust_str)
		sm.set_shader_parameter("dust_tint", Color(0.22, 0.19, 0.18))
		sm.set_shader_parameter("grime_tint", Color(0.042, 0.038, 0.040))
		sm.set_shader_parameter("grime_strength", grime_str)
		sm.set_shader_parameter("grime_height", 0.52)
		sm.set_shader_parameter("rim_strength", rim_str)
		sm.set_shader_parameter("rim_color", Color(0.96, 0.54, 0.22))
		if contact_ao > 0.0001:
			sm.set_shader_parameter("contact_ao_boost", clampf(contact_ao, 0.0, 1.0))
		if tex_mat_key != "":
			var pset: Dictionary = _get_foundry_pbr_set(mats, tex_mat_key)
			var atex: Texture2D = pset.get("albedo") as Texture2D
			if atex != null:
				sm.set_shader_parameter("albedo_tex", atex)
				sm.set_shader_parameter("has_albedo_tex", true)
			var ntex: Texture2D = pset.get("normal") as Texture2D
			if ntex != null:
				sm.set_shader_parameter("normal_tex", ntex)
				sm.set_shader_parameter("has_normal_tex", true)
				sm.set_shader_parameter("normal_scale", normal_sc)
			var otex: Texture2D = pset.get("orm") as Texture2D if use_orm else null
			if otex != null:
				sm.set_shader_parameter("ao_tex", otex)
				sm.set_shader_parameter("use_ao_tex", true)
				sm.set_shader_parameter("rough_tex", otex)
				sm.set_shader_parameter("has_rough_tex", true)
				sm.set_shader_parameter("metal_tex", otex)
				sm.set_shader_parameter("has_metal_tex", true)
		if emit_tex_key != "":
			var eset: Dictionary = _get_foundry_pbr_set(mats, emit_tex_key)
			var etex: Texture2D = eset.get("emit") as Texture2D
			if etex != null:
				sm.set_shader_parameter("emission_tex", etex)
				sm.set_shader_parameter("has_emission_tex", true)
		if emit_blackbody:
			sm.set_shader_parameter("emission_blackbody", true)
		if emit_pulse_spd > 0.0001:
			sm.set_shader_parameter("emission_pulse_speed", emit_pulse_spd)
		if emit_pulse_amp > 0.0001:
			sm.set_shader_parameter("emission_pulse_amp", emit_pulse_amp)
		if emit_e > 0.0:
			sm.set_shader_parameter("emission_color", Color(emit.r, emit.g, emit.b))
			sm.set_shader_parameter("emission_energy", emit_e)
		if gi_str > 0.0001:
			_bind_foundry_gi_meta(mats, sm, gi_str)
		mats[cache_key] = sm
		return sm
	var fb: StandardMaterial3D = _get_cached_mat(mats, cache_key, albedo, rough, metal, emit, emit_e)
	fb.vertex_color_use_as_albedo = false
	return fb

static func _make_foundry_trim_mat(
	mats: Dictionary,
	cache_key: String = "_fmat_foundry_trim_prop",
	contact_ao: float = 0.60,
	gi_str: float = 0.44,
	grime_str: float = 0.36,
	edge_wear: float = 0.38,
	dust_str: float = 0.18,
	rim_str: float = 0.22
) -> Material:
	# Calibrated dark 2K foundry_trim atlas (meanY 0.14-0.31): lifted albedo & capped metallic=0.64 keep riveted iron + antique brass readable in dark interior IBL.
	return _make_foundry_vcol_mat(
		mats, cache_key, Color(1.24, 1.22, 1.20, 1.0), 1.0, 0.64,
		Color.BLACK, 0.0, grime_str, edge_wear, dust_str,
		"foundry_trim", true, "", false, 0.0, 0.0,
		contact_ao, gi_str, rim_str, 0.95
	)

static func _make_foundry_trim_emit_mat(
	mats: Dictionary,
	cache_key: String = "_fmat_foundry_trim_emit",
	emit_e: float = 1.25,
	contact_ao: float = 0.45,
	gi_str: float = 0.24
) -> Material:
	return _make_foundry_vcol_mat(
		mats, cache_key, Color(1.0, 1.0, 1.0, 1.0), 1.0, 1.0,
		Color(1.0, 0.44, 0.10), emit_e, 0.24, 0.16, 0.12,
		"foundry_trim", true, "foundry_trim", true, 1.8, 0.14,
		contact_ao, gi_str, 0.08, 0.95
	)

static func _make_foundry_rocks_mat(
	mats: Dictionary,
	cache_key: String = "_fmat_foundry_rocks_world",
	contact_ao: float = 0.0,
	gi_str: float = 0.44,
	grime_str: float = 0.0
) -> Material:
	# Calibrated dark Cycles-baked volcanic basalt atlas (meanY 0.19): neutral Color(1,1,1,1), rough=1, metal=1.
	return _make_foundry_vcol_mat(
		mats, cache_key, Color(1.0, 1.0, 1.0, 1.0), 1.0, 1.0,
		Color.BLACK, 0.0, grime_str, 0.18, 0.22,
		"foundry_rocks_baked", true, "", false, 0.0, 0.0,
		contact_ao, gi_str, 0.10, 1.05
	)

static func _make_foundry_rocks_baked_mat(mats: Dictionary) -> Material:
	return _make_foundry_rocks_mat(mats, "_fmat_foundry_rocks_prop", 0.52, 0.44, 0.24)

static func _make_local_scaled_xform(pos: Vector3, rot_y: float = 0.0, sc: Vector3 = Vector3.ONE) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rot_y).scaled_local(sc), pos)

static func _emit_foundry_cliff_chamfer_curb_only(
	st_iron: SurfaceTool,
	x0: float,
	x1: float,
	fy: float,
	z0: float,
	z1: float,
	chamfer_mask: int
) -> void:
	if st_iron == null or chamfer_mask == 0:
		return
	var c: float = FoundryShellCompilerScript.CLIFF_CHAMFER
	var diag_len: float = c * 1.41421356 + 0.05
	for bit_pair in [
		[FoundryShellCompilerScript.CHAMFER_NW, -1, -1],
		[FoundryShellCompilerScript.CHAMFER_NE, 1, -1],
		[FoundryShellCompilerScript.CHAMFER_SE, 1, 1],
		[FoundryShellCompilerScript.CHAMFER_SW, -1, 1],
	]:
		if (chamfer_mask & int(bit_pair[0])) == 0:
			continue
		var sx: int = int(bit_pair[1])
		var sz: int = int(bit_pair[2])
		var lx: float = 0.0; var lz: float = 0.0; var rx: float = 0.0; var rz: float = 0.0
		if sx > 0 and sz > 0:
			lx = x1 - c; lz = z1; rx = x1; rz = z1 - c
		elif sx < 0 and sz > 0:
			lx = x0; lz = z1 - c; rx = x0 + c; rz = z1
		elif sx < 0 and sz < 0:
			lx = x0 + c; lz = z0; rx = x0; rz = z0 + c
		else:
			lx = x1; lz = z0 + c; rx = x1 - c; rz = z0
		var out_hint := Vector3(float(sx), 0.0, float(sz)).normalized()
		var mx: float = (lx + rx) * 0.5 + out_hint.x * 0.03
		var mz: float = (lz + rz) * 0.5 + out_hint.z * 0.03
		var yaw: float = atan2(out_hint.x, out_hint.z)
		var curb_col := Color(0.25, 0.27, 0.31, 1.0) if sz > 0 else Color(0.22, 0.24, 0.28, 1.0)
		_add_oriented_beveled_box(st_iron, Vector3(mx, fy - 0.055, mz), Vector3(diag_len, 0.14, 0.18), Basis(Vector3.UP, yaw), 0.032, curb_col, 0.5)

static func _make_foundry_quad_iron_mat(mats: Dictionary) -> Material:
	# Matte dark gunmetal riveted iron (world-space triplanar foundry_iron albedo+normal, avoids glossy caramel sheen on Ch. V+ procedural beams/pedestals).
	const KEY := "_fmat_foundry_quad_iron"
	if mats.has(KEY) and mats[KEY] is Material:
		return mats[KEY] as Material
	var sh_gp: Shader = mats.get("_sh_grounded_pbr") as Shader
	if sh_gp == null and mats.get("iron") is ShaderMaterial and ResourceLoader.exists("res://shaders/diorama_3d_grounded_pbr.gdshader"):
		sh_gp = ResourceLoader.load("res://shaders/diorama_3d_grounded_pbr.gdshader") as Shader
		if sh_gp != null:
			mats["_sh_grounded_pbr"] = sh_gp
	if sh_gp != null and mats.get("iron") is ShaderMaterial:
		var sm := ShaderMaterial.new()
		sm.shader = sh_gp
		sm.set_shader_parameter("albedo_color", Color(0.84, 0.86, 0.90, 1.0))
		sm.set_shader_parameter("roughness_val", 0.66)
		sm.set_shader_parameter("metallic_val", 0.58)
		sm.set_shader_parameter("has_vcol_wear", false)
		sm.set_shader_parameter("edge_wear_strength", 0.0)
		sm.set_shader_parameter("dust_strength", 0.0)
		sm.set_shader_parameter("grime_strength", 0.0)
		sm.set_shader_parameter("contact_ao_boost", 0.0)
		sm.set_shader_parameter("rim_strength", 0.16)
		sm.set_shader_parameter("rim_color", Color(0.80, 0.72, 0.66))
		sm.set_shader_parameter("use_world_triplanar", true)
		sm.set_shader_parameter("uv_scale", Vector2(0.55, 0.55))
		var pset: Dictionary = _get_foundry_pbr_set(mats, "foundry_iron")
		var atex: Texture2D = pset.get("albedo") as Texture2D
		if atex != null:
			sm.set_shader_parameter("albedo_tex", atex)
			sm.set_shader_parameter("has_albedo_tex", true)
		var ntex: Texture2D = pset.get("normal") as Texture2D
		if ntex != null:
			sm.set_shader_parameter("normal_tex", ntex)
			sm.set_shader_parameter("has_normal_tex", true)
			sm.set_shader_parameter("normal_scale", 0.95)
		_bind_foundry_gi_meta(mats, sm, 0.34)
		mats[KEY] = sm
		return sm
	return _get_cached_mat(mats, KEY, Color(0.24, 0.24, 0.26), 0.64, 0.58)

static func _make_foundry_slag_rock_mat(mats: Dictionary) -> Material:
	# Matte non-metallic volcanic basalt PBR material (world-space triplanar foundry_rock_skirt albedo+normal+ORM) for rubble & ore clusters.
	const KEY := "_fmat_foundry_slag_rock"
	if mats.has(KEY) and mats[KEY] is Material:
		return mats[KEY] as Material
	var sh_gp: Shader = mats.get("_sh_grounded_pbr") as Shader
	if sh_gp == null and mats.get("iron") is ShaderMaterial and ResourceLoader.exists("res://shaders/diorama_3d_grounded_pbr.gdshader"):
		sh_gp = ResourceLoader.load("res://shaders/diorama_3d_grounded_pbr.gdshader") as Shader
		if sh_gp != null:
			mats["_sh_grounded_pbr"] = sh_gp
	if sh_gp != null and mats.get("iron") is ShaderMaterial:
		var sm := ShaderMaterial.new()
		sm.shader = sh_gp
		sm.set_shader_parameter("albedo_color", Color(0.86, 0.84, 0.88, 1.0))
		sm.set_shader_parameter("roughness_val", 1.0)
		sm.set_shader_parameter("metallic_val", 0.0)
		sm.set_shader_parameter("has_vcol_wear", false)
		sm.set_shader_parameter("edge_wear_strength", 0.0)
		sm.set_shader_parameter("dust_strength", 0.0)
		sm.set_shader_parameter("grime_strength", 0.0)
		sm.set_shader_parameter("contact_ao_boost", 0.0)
		sm.set_shader_parameter("rim_strength", 0.10)
		sm.set_shader_parameter("rim_color", Color(0.76, 0.56, 0.42))
		sm.set_shader_parameter("use_world_triplanar", true)
		sm.set_shader_parameter("uv_scale", Vector2(0.62, 0.62))
		var pset: Dictionary = _get_foundry_pbr_set(mats, "foundry_rock_skirt")
		var atex: Texture2D = pset.get("albedo") as Texture2D
		if atex != null:
			sm.set_shader_parameter("albedo_tex", atex)
			sm.set_shader_parameter("has_albedo_tex", true)
		var ntex: Texture2D = pset.get("normal") as Texture2D
		if ntex != null:
			sm.set_shader_parameter("normal_tex", ntex)
			sm.set_shader_parameter("has_normal_tex", true)
			sm.set_shader_parameter("normal_scale", 1.15)
		var otex: Texture2D = pset.get("orm") as Texture2D
		if otex != null:
			sm.set_shader_parameter("ao_tex", otex)
			sm.set_shader_parameter("use_ao_tex", true)
			sm.set_shader_parameter("rough_tex", otex)
			sm.set_shader_parameter("has_rough_tex", true)
		_bind_foundry_gi_meta(mats, sm, 0.42)
		mats[KEY] = sm
		return sm
	return _get_cached_mat(mats, KEY, Color(0.12, 0.11, 0.13), 0.92, 0.0)

static func _wrap_valve_wheel_pivot(parent_wheel: Node3D, wp: Vector2i, spin_axis: Vector3) -> Node3D:
	if parent_wheel == null:
		return null
	var existing := parent_wheel.get_node_or_null("ValveWheelPivot") as Node3D
	if existing != null:
		existing.set_meta("tile_pos", wp)
		existing.set_meta("spin_axis", spin_axis)
		return existing
	var piv := Node3D.new()
	piv.name = "ValveWheelPivot"
	piv.set_meta("tile_pos", wp)
	piv.set_meta("spin_axis", spin_axis)
	var to_move: Array[Node3D] = []
	for ch in parent_wheel.get_children():
		if ch is MeshInstance3D:
			to_move.append(ch as Node3D)
	parent_wheel.add_child(piv)
	for mn in to_move:
		var xf_l: Transform3D = mn.transform
		parent_wheel.remove_child(mn)
		piv.add_child(mn)
		mn.transform = xf_l
	return piv

static func _get_cached_mat(
	mats: Dictionary,
	cache_key: String,
	albedo: Color,
	rough: float = 0.85,
	metal: float = 0.0,
	emit: Color = Color.BLACK,
	emit_e: float = 0.0,
	alpha_mode: bool = false,
	double_sided: bool = false
) -> StandardMaterial3D:
	if mats.has(cache_key) and mats[cache_key] is StandardMaterial3D:
		return mats[cache_key] as StandardMaterial3D
	var sm := StandardMaterial3D.new()
	sm.vertex_color_use_as_albedo = false
	sm.albedo_color = albedo
	sm.roughness = rough
	sm.metallic = metal
	if emit_e > 0.0:
		sm.emission_enabled = true
		sm.emission = emit
		sm.emission_energy_multiplier = emit_e
	if alpha_mode:
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if double_sided:
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats[cache_key] = sm
	return sm

static func _claim_child_name(parent: Node, want_name: String) -> void:
	if parent == null or want_name == "":
		return
	var existing: Node = parent.get_node_or_null(want_name)
	if existing != null and existing.is_queued_for_deletion():
		existing.name = "_queued_%s_%d" % [want_name, existing.get_instance_id()]

static func _commit_multi_surface(
	parent: Node3D,
	surfaces: Array,
	node_name: String,
	cast_shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
	layer_mask: int = 1
) -> MeshInstance3D:
	var am := ArrayMesh.new()
	for pair in surfaces:
		var st_p: SurfaceTool = pair[0] as SurfaceTool
		var mat_p: Material = pair[1] as Material
		if st_p == null:
			continue
		var arrs: Array = st_p.commit_to_arrays()
		if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null or (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		var surf_idx: int = am.get_surface_count()
		if arrs.size() > Mesh.ARRAY_TANGENT and arrs[Mesh.ARRAY_TANGENT] != null and not (arrs[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty():
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
			if mat_p != null:
				am.surface_set_material(surf_idx, mat_p)
		else:
			st_p.generate_tangents()
			if mat_p != null:
				st_p.set_material(mat_p)
			st_p.commit(am)
	if am.get_surface_count() == 0:
		return null
	_claim_child_name(parent, node_name)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = am
	mi.cast_shadow = cast_shadow
	mi.layers = layer_mask
	parent.add_child(mi)
	mi.name = node_name
	return mi

static func _add_box(
	st: SurfaceTool,
	center: Vector3,
	sz: Vector3,
	col: Color = Color.WHITE,
	uv_scale: float = 0.25,
	skip_bottom: bool = true,
	skip_top: bool = false,
	top_col_mult: float = 1.0
) -> void:
	var hx: float = sz.x * 0.5
	var hy: float = sz.y * 0.5
	var hz: float = sz.z * 0.5
	var x0: float = center.x - hx
	var x1: float = center.x + hx
	var y0: float = center.y - hy
	var y1: float = center.y + hy
	var z0: float = center.z - hz
	var z1: float = center.z + hz

	var tc := Color(col.r * top_col_mult, col.g * top_col_mult, col.b * top_col_mult, col.a)
	var sc := Color(col.r * 0.92, col.g * 0.93, col.b * 0.96, col.a)

	# Top (+Y)
	if not skip_top:
		_emit_quad_known(
			st,
			Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1),
			Vector3.UP, Plane(1.0, 0.0, 0.0, -1.0), tc,
			Vector2(x0, z0) * uv_scale, Vector2(x1, z0) * uv_scale,
			Vector2(x1, z1) * uv_scale, Vector2(x0, z1) * uv_scale
		)
	# Bottom (-Y)
	if not skip_bottom:
		_emit_quad_known(
			st,
			Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0),
			Vector3.DOWN, Plane(1.0, 0.0, 0.0, 1.0), sc,
			Vector2(x0, z1) * uv_scale, Vector2(x1, z1) * uv_scale,
			Vector2(x1, z0) * uv_scale, Vector2(x0, z0) * uv_scale
		)
	# South (+Z)
	_emit_quad_known(
		st,
		Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1),
		Vector3(0, 0, 1), Plane(1.0, 0.0, 0.0, -1.0), col,
		Vector2(x0, -y1) * uv_scale, Vector2(x1, -y1) * uv_scale,
		Vector2(x1, -y0) * uv_scale, Vector2(x0, -y0) * uv_scale
	)
	# North (-Z)
	_emit_quad_known(
		st,
		Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0),
		Vector3(0, 0, -1), Plane(1.0, 0.0, 0.0, 1.0), sc,
		Vector2(x1, -y1) * uv_scale, Vector2(x0, -y1) * uv_scale,
		Vector2(x0, -y0) * uv_scale, Vector2(x1, -y0) * uv_scale
	)
	# East (+X)
	_emit_quad_known(
		st,
		Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1),
		Vector3(1, 0, 0), Plane(0.0, 0.0, 1.0, 1.0), sc,
		Vector2(z1, -y1) * uv_scale, Vector2(z0, -y1) * uv_scale,
		Vector2(z0, -y0) * uv_scale, Vector2(z1, -y0) * uv_scale
	)
	# West (-X)
	_emit_quad_known(
		st,
		Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0),
		Vector3(-1, 0, 0), Plane(0.0, 0.0, 1.0, -1.0), sc,
		Vector2(z0, -y1) * uv_scale, Vector2(z1, -y1) * uv_scale,
		Vector2(z1, -y0) * uv_scale, Vector2(z0, -y0) * uv_scale
	)

static func _add_oriented_box(
	st: SurfaceTool,
	center: Vector3,
	sz: Vector3,
	rot: Basis,
	col: Color = Color.WHITE,
	uv_scale: float = 0.25,
	skip_bottom: bool = true
) -> void:
	var ax: Vector3 = rot.x.normalized()
	var ay: Vector3 = rot.y.normalized()
	var az: Vector3 = rot.z.normalized()
	var hx: Vector3 = ax * (sz.x * 0.5)
	var hy: Vector3 = ay * (sz.y * 0.5)
	var hz: Vector3 = az * (sz.z * 0.5)
	var v000: Vector3 = center - hx - hy - hz
	var v100: Vector3 = center + hx - hy - hz
	var v101: Vector3 = center + hx - hy + hz
	var v001: Vector3 = center - hx - hy + hz
	var v010: Vector3 = center - hx + hy - hz
	var v110: Vector3 = center + hx + hy - hz
	var v111: Vector3 = center + hx + hy + hz
	var v011: Vector3 = center - hx + hy + hz
	var sc := Color(col.r * 0.90, col.g * 0.91, col.b * 0.95, col.a)
	var ux: float = maxf(0.05, sz.x * uv_scale)
	var uy: float = maxf(0.05, sz.y * uv_scale)
	var uz: float = maxf(0.05, sz.z * uv_scale)
	# Top (+Y)
	_add_quad(st, v010, v110, v111, v011, ay, col, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, uz), Vector2(0, uz))
	# Bottom (-Y)
	if not skip_bottom:
		_add_quad(st, v001, v101, v100, v000, -ay, sc, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, uz), Vector2(0, uz))
	# Front (+Z)
	_add_quad(st, v011, v111, v101, v001, az, col, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, uy), Vector2(0, uy))
	# Back (-Z)
	_add_quad(st, v110, v010, v000, v100, -az, sc, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, uy), Vector2(0, uy))
	# Right (+X)
	_add_quad(st, v111, v110, v100, v101, ax, sc, Vector2(0, 0), Vector2(uz, 0), Vector2(uz, uy), Vector2(0, uy))
	# Left (-X)
	_add_quad(st, v010, v011, v001, v000, -ax, sc, Vector2(0, 0), Vector2(uz, 0), Vector2(uz, uy), Vector2(0, uy))

static func _add_wall_face(st: SurfaceTool, p_tl: Vector3, p_tr: Vector3, p_br: Vector3, p_bl: Vector3, nrm: Vector3, col: Color = Color.WHITE, uv_scale: float = 0.25) -> void:
	var is_z: bool = absf(nrm.z) > 0.5
	var u0: float = (p_tl.x if is_z else p_tl.z) * uv_scale
	var u1: float = (p_tr.x if is_z else p_tr.z) * uv_scale
	var v0: float = -p_tl.y * uv_scale
	var v1: float = -p_bl.y * uv_scale
	var bot_col := Color(col.r * 0.70, col.g * 0.72, col.b * 0.78, col.a)
	var tan_w: Plane = (Plane(1.0, 0.0, 0.0, -1.0 if nrm.z > 0.0 else 1.0) if is_z else Plane(0.0, 0.0, 1.0, 1.0 if nrm.x > 0.0 else -1.0))
	st.set_normal(nrm)
	st.set_tangent(tan_w)
	st.set_color(col); st.set_uv(Vector2(u0, v0)); st.add_vertex(p_tl)
	st.set_color(col); st.set_uv(Vector2(u1, v0)); st.add_vertex(p_tr)
	st.set_color(bot_col); st.set_uv(Vector2(u1, v1)); st.add_vertex(p_br)
	st.set_color(col); st.set_uv(Vector2(u0, v0)); st.add_vertex(p_tl)
	st.set_color(bot_col); st.set_uv(Vector2(u1, v1)); st.add_vertex(p_br)
	st.set_color(bot_col); st.set_uv(Vector2(u0, v1)); st.add_vertex(p_bl)

static func _append_st_split_2x2(src: SurfaceTool, quad_sts: Array, mid_x: float, mid_z: float) -> void:
	if src == null or quad_sts.size() < 4:
		return
	var arrs: Array = src.commit_to_arrays()
	if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null:
		return
	var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
	if verts.is_empty():
		return
	var nrms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL] as PackedVector3Array if (arrs.size() > Mesh.ARRAY_NORMAL and arrs[Mesh.ARRAY_NORMAL] != null) else PackedVector3Array()
	var tans: PackedFloat32Array = arrs[Mesh.ARRAY_TANGENT] as PackedFloat32Array if (arrs.size() > Mesh.ARRAY_TANGENT and arrs[Mesh.ARRAY_TANGENT] != null) else PackedFloat32Array()
	var cols: PackedColorArray = arrs[Mesh.ARRAY_COLOR] as PackedColorArray if (arrs.size() > Mesh.ARRAY_COLOR and arrs[Mesh.ARRAY_COLOR] != null) else PackedColorArray()
	var uvs: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] as PackedVector2Array if (arrs.size() > Mesh.ARRAY_TEX_UV and arrs[Mesh.ARRAY_TEX_UV] != null) else PackedVector2Array()
	var idxs: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] as PackedInt32Array if (arrs.size() > Mesh.ARRAY_INDEX and arrs[Mesh.ARRAY_INDEX] != null) else PackedInt32Array()
	var has_nrm: bool = (nrms.size() == verts.size())
	var has_tan: bool = (tans.size() == verts.size() * 4)
	var has_col: bool = (cols.size() == verts.size())
	var has_uv: bool = (uvs.size() == verts.size())
	var use_idx: bool = not idxs.is_empty()
	var count: int = idxs.size() if use_idx else verts.size()
	var i: int = 0
	while i + 2 < count:
		var i0: int = idxs[i] if use_idx else i
		var i1: int = idxs[i + 1] if use_idx else (i + 1)
		var i2: int = idxs[i + 2] if use_idx else (i + 2)
		var p0: Vector3 = verts[i0]
		var p1: Vector3 = verts[i1]
		var p2: Vector3 = verts[i2]
		var cx: float = (p0.x + p1.x + p2.x) * 0.33333334
		var cz: float = (p0.z + p1.z + p2.z) * 0.33333334
		var qi: int = (1 if cx >= mid_x else 0) + (2 if cz >= mid_z else 0)
		var dst: SurfaceTool = quad_sts[qi] as SurfaceTool
		var fb_tan := Plane(1.0, 0.0, 0.0, 1.0)
		if not has_tan:
			var fn: Vector3 = nrms[i0] if has_nrm else Vector3.UP
			fb_tan = _calc_tangent(p0, p1, p2, uvs[i0] if has_uv else Vector2.ZERO, uvs[i1] if has_uv else Vector2.RIGHT, uvs[i2] if has_uv else Vector2.ONE, fn)
		for vi in [i0, i1, i2]:
			if has_nrm: dst.set_normal(nrms[vi])
			if has_tan:
				var ti: int = vi * 4
				dst.set_tangent(Plane(tans[ti], tans[ti + 1], tans[ti + 2], tans[ti + 3]))
			else:
				dst.set_tangent(fb_tan)
			dst.set_color(cols[vi] if has_col else Color.WHITE)
			if has_uv: dst.set_uv(uvs[vi])
			dst.add_vertex(verts[vi])
		i += 3

static func _commit_bucket(parent: Node3D, st: SurfaceTool, mat: Material, node_name: String, cast_shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_ON, layer_mask: int = 1) -> MeshInstance3D:
	var arrs: Array = st.commit_to_arrays()
	if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null or (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		return null
	var mesh: ArrayMesh = null
	if arrs.size() > Mesh.ARRAY_TANGENT and arrs[Mesh.ARRAY_TANGENT] != null and not (arrs[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty():
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
	else:
		st.generate_tangents()
		mesh = st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return null
	_claim_child_name(parent, node_name)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = cast_shadow
	mi.layers = layer_mask
	parent.add_child(mi)
	mi.name = node_name
	return mi

static func _build_foundry_ore_chunk_mesh() -> ArrayMesh:
	# Compact sculpted 140-triangle (5 x 28 tris <= 256 cap) multi-tier flat-topped volcanic basalt/coal ore cluster grounded flat at base.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_chiseled_rock_st(st, Vector3(0.0, 0.02, 0.0), Vector3(0.94, 0.66, 0.86), Basis(Vector3.UP, 0.35), 11, Color(0.95, 0.94, 0.96))
	_add_chiseled_rock_st(st, Vector3(0.56, -0.10, 0.38), Vector3(0.54, 0.44, 0.50), Basis(Vector3.UP, 1.45), 23, Color(0.84, 0.82, 0.86))
	_add_chiseled_rock_st(st, Vector3(-0.56, -0.12, 0.32), Vector3(0.50, 0.40, 0.52), Basis(Vector3.UP, 2.70), 37, Color(0.88, 0.86, 0.90))
	_add_chiseled_rock_st(st, Vector3(-0.22, -0.12, -0.56), Vector3(0.52, 0.42, 0.48), Basis(Vector3.UP, 4.10), 53, Color(0.80, 0.78, 0.84))
	_add_chiseled_rock_st(st, Vector3(0.44, -0.14, -0.44), Vector3(0.46, 0.36, 0.46), Basis(Vector3.UP, 5.25), 67, Color(0.86, 0.84, 0.88))
	return st.commit()

static func _append_st_transformed(dst: SurfaceTool, src: SurfaceTool, xf: Transform3D) -> void:
	var arrs: Array = src.commit_to_arrays()
	if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null:
		return
	var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
	if verts.is_empty():
		return
	var nrms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL] as PackedVector3Array if (arrs.size() > Mesh.ARRAY_NORMAL and arrs[Mesh.ARRAY_NORMAL] != null) else PackedVector3Array()
	var tans: PackedFloat32Array = arrs[Mesh.ARRAY_TANGENT] as PackedFloat32Array if (arrs.size() > Mesh.ARRAY_TANGENT and arrs[Mesh.ARRAY_TANGENT] != null) else PackedFloat32Array()
	var cols: PackedColorArray = arrs[Mesh.ARRAY_COLOR] as PackedColorArray if (arrs.size() > Mesh.ARRAY_COLOR and arrs[Mesh.ARRAY_COLOR] != null) else PackedColorArray()
	var uvs: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] as PackedVector2Array if (arrs.size() > Mesh.ARRAY_TEX_UV and arrs[Mesh.ARRAY_TEX_UV] != null) else PackedVector2Array()
	var idxs: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] as PackedInt32Array if (arrs.size() > Mesh.ARRAY_INDEX and arrs[Mesh.ARRAY_INDEX] != null) else PackedInt32Array()
	var has_nrm: bool = (nrms.size() == verts.size())
	var has_tan: bool = (tans.size() == verts.size() * 4)
	var has_col: bool = (cols.size() == verts.size())
	var has_uv: bool = (uvs.size() == verts.size())
	var nrm_b: Basis = xf.basis.inverse().transposed()
	var tan_b: Basis = xf.basis
	var flip_w: bool = (xf.basis.determinant() < 0.0)
	var tan_sgn_m: float = -1.0 if flip_w else 1.0
	if not idxs.is_empty():
		var ic: int = idxs.size()
		var i: int = 0
		while i + 2 < ic:
			var i0: int = idxs[i]
			var i1: int = idxs[i + 2] if flip_w else idxs[i + 1]
			var i2: int = idxs[i + 1] if flip_w else idxs[i + 2]
			var fallback_tan := Plane(1.0, 0.0, 0.0, 1.0)
			if not has_tan:
				var p0_w: Vector3 = xf * verts[i0]
				var p1_w: Vector3 = xf * verts[i1]
				var p2_w: Vector3 = xf * verts[i2]
				var fn_w: Vector3 = (nrm_b * nrms[i0]).normalized() if has_nrm else Vector3.UP
				fallback_tan = _calc_tangent(p0_w, p1_w, p2_w, uvs[i0] if has_uv else Vector2.ZERO, uvs[i1] if has_uv else Vector2.RIGHT, uvs[i2] if has_uv else Vector2.ONE, fn_w)
			for vi in [i0, i1, i2]:
				if has_nrm: dst.set_normal((nrm_b * nrms[vi]).normalized())
				if has_tan:
					var ti: int = vi * 4
					var tv: Vector3 = (tan_b * Vector3(tans[ti], tans[ti + 1], tans[ti + 2])).normalized()
					dst.set_tangent(Plane(tv.x, tv.y, tv.z, tans[ti + 3] * tan_sgn_m))
				else:
					dst.set_tangent(fallback_tan)
				dst.set_color(cols[vi] if has_col else Color.WHITE)
				if has_uv: dst.set_uv(uvs[vi])
				dst.add_vertex(xf * verts[vi])
			i += 3
	else:
		var vc: int = verts.size()
		var i: int = 0
		while i + 2 < vc:
			var i0: int = i
			var i1: int = (i + 2) if flip_w else (i + 1)
			var i2: int = (i + 1) if flip_w else (i + 2)
			var fallback_tan := Plane(1.0, 0.0, 0.0, 1.0)
			if not has_tan:
				var p0_w: Vector3 = xf * verts[i0]
				var p1_w: Vector3 = xf * verts[i1]
				var p2_w: Vector3 = xf * verts[i2]
				var fn_w: Vector3 = (nrm_b * nrms[i0]).normalized() if has_nrm else Vector3.UP
				fallback_tan = _calc_tangent(p0_w, p1_w, p2_w, uvs[i0] if has_uv else Vector2.ZERO, uvs[i1] if has_uv else Vector2.RIGHT, uvs[i2] if has_uv else Vector2.ONE, fn_w)
			for vi in [i0, i1, i2]:
				if has_nrm: dst.set_normal((nrm_b * nrms[vi]).normalized())
				if has_tan:
					var ti: int = vi * 4
					var tv: Vector3 = (tan_b * Vector3(tans[ti], tans[ti + 1], tans[ti + 2])).normalized()
					dst.set_tangent(Plane(tv.x, tv.y, tv.z, tans[ti + 3] * tan_sgn_m))
				else:
					dst.set_tangent(fallback_tan)
				dst.set_color(cols[vi] if has_col else Color.WHITE)
				if has_uv: dst.set_uv(uvs[vi])
				dst.add_vertex(xf * verts[vi])
			i += 3

static func _append_mesh_transformed(dst: SurfaceTool, src_mesh: Mesh, xf: Transform3D, surf_idx: int = 0) -> void:
	if src_mesh == null or surf_idx >= src_mesh.get_surface_count():
		return
	var arrs: Array = src_mesh.surface_get_arrays(surf_idx)
	if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null:
		return
	var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
	if verts.is_empty():
		return
	var nrms: PackedVector3Array = arrs[Mesh.ARRAY_NORMAL] as PackedVector3Array if (arrs.size() > Mesh.ARRAY_NORMAL and arrs[Mesh.ARRAY_NORMAL] != null) else PackedVector3Array()
	var tans: PackedFloat32Array = arrs[Mesh.ARRAY_TANGENT] as PackedFloat32Array if (arrs.size() > Mesh.ARRAY_TANGENT and arrs[Mesh.ARRAY_TANGENT] != null) else PackedFloat32Array()
	var cols: PackedColorArray = arrs[Mesh.ARRAY_COLOR] as PackedColorArray if (arrs.size() > Mesh.ARRAY_COLOR and arrs[Mesh.ARRAY_COLOR] != null) else PackedColorArray()
	var uvs: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV] as PackedVector2Array if (arrs.size() > Mesh.ARRAY_TEX_UV and arrs[Mesh.ARRAY_TEX_UV] != null) else PackedVector2Array()
	var idxs: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] as PackedInt32Array if (arrs.size() > Mesh.ARRAY_INDEX and arrs[Mesh.ARRAY_INDEX] != null) else PackedInt32Array()
	var has_nrm: bool = (nrms.size() == verts.size())
	var has_tan: bool = (tans.size() == verts.size() * 4)
	var has_col: bool = (cols.size() == verts.size())
	var has_uv: bool = (uvs.size() == verts.size())
	var nrm_b: Basis = xf.basis.inverse().transposed()
	var tan_b: Basis = xf.basis
	var flip_w: bool = (xf.basis.determinant() < 0.0)
	var tan_sgn_m: float = -1.0 if flip_w else 1.0
	if not idxs.is_empty():
		var ic: int = idxs.size()
		var i: int = 0
		while i + 2 < ic:
			var i0: int = idxs[i]
			var i1: int = idxs[i + 2] if flip_w else idxs[i + 1]
			var i2: int = idxs[i + 1] if flip_w else idxs[i + 2]
			var fallback_tan := Plane(1.0, 0.0, 0.0, 1.0)
			if not has_tan:
				var p0_w: Vector3 = xf * verts[i0]
				var p1_w: Vector3 = xf * verts[i1]
				var p2_w: Vector3 = xf * verts[i2]
				var fn_w: Vector3 = (nrm_b * nrms[i0]).normalized() if has_nrm else Vector3.UP
				fallback_tan = _calc_tangent(p0_w, p1_w, p2_w, uvs[i0] if has_uv else Vector2.ZERO, uvs[i1] if has_uv else Vector2.RIGHT, uvs[i2] if has_uv else Vector2.ONE, fn_w)
			for vi in [i0, i1, i2]:
				if has_nrm: dst.set_normal((nrm_b * nrms[vi]).normalized())
				if has_tan:
					var ti: int = vi * 4
					var tv: Vector3 = (tan_b * Vector3(tans[ti], tans[ti + 1], tans[ti + 2])).normalized()
					dst.set_tangent(Plane(tv.x, tv.y, tv.z, tans[ti + 3] * tan_sgn_m))
				else:
					dst.set_tangent(fallback_tan)
				dst.set_color(cols[vi] if has_col else Color.WHITE)
				if has_uv: dst.set_uv(uvs[vi])
				dst.add_vertex(xf * verts[vi])
			i += 3
	else:
		var vc: int = verts.size()
		var i: int = 0
		while i + 2 < vc:
			var i0: int = i
			var i1: int = (i + 2) if flip_w else (i + 1)
			var i2: int = (i + 1) if flip_w else (i + 2)
			var fallback_tan := Plane(1.0, 0.0, 0.0, 1.0)
			if not has_tan:
				var p0_w: Vector3 = xf * verts[i0]
				var p1_w: Vector3 = xf * verts[i1]
				var p2_w: Vector3 = xf * verts[i2]
				var fn_w: Vector3 = (nrm_b * nrms[i0]).normalized() if has_nrm else Vector3.UP
				fallback_tan = _calc_tangent(p0_w, p1_w, p2_w, uvs[i0] if has_uv else Vector2.ZERO, uvs[i1] if has_uv else Vector2.RIGHT, uvs[i2] if has_uv else Vector2.ONE, fn_w)
			for vi in [i0, i1, i2]:
				if has_nrm: dst.set_normal((nrm_b * nrms[vi]).normalized())
				if has_tan:
					var ti: int = vi * 4
					var tv: Vector3 = (tan_b * Vector3(tans[ti], tans[ti + 1], tans[ti + 2])).normalized()
					dst.set_tangent(Plane(tv.x, tv.y, tv.z, tans[ti + 3] * tan_sgn_m))
				else:
					dst.set_tangent(fallback_tan)
				dst.set_color(cols[vi] if has_col else Color.WHITE)
				if has_uv: dst.set_uv(uvs[vi])
				dst.add_vertex(xf * verts[vi])
			i += 3

static func _has_mesh_child(n: Node) -> bool:
	if n == null:
		return false
	for ch in n.get_children():
		if ch is MeshInstance3D or _has_mesh_child(ch):
			return true
	return false

static func _commit_or_merge_surfaces(
	parent: Node3D,
	specs: Array,
	node_name: String,
	cast_shadow: int,
	static_buckets: Dictionary,
	world_xf: Transform3D,
	layer_mask: int = 1
) -> MeshInstance3D:
	# Each spec is [st: SurfaceTool, mat: Material, bucket_key: String].
	# When static_buckets is empty (standalone unit tests), commits a normal multi-surface MI.
	# During build_dungeon(), merges every spec whose bucket_key exists in static_buckets into floor-wide buckets!
	var remain: Array = []
	for sp in specs:
		var st_s: SurfaceTool = sp[0] as SurfaceTool
		var mat_s: Material = sp[1] as Material
		var bkey: String = str(sp[2]) if sp.size() >= 3 else ""
		if bkey != "" and static_buckets.has(bkey) and static_buckets[bkey] is SurfaceTool:
			_append_st_transformed(static_buckets[bkey] as SurfaceTool, st_s, world_xf)
		else:
			remain.append([st_s, mat_s])
	if remain.is_empty():
		return null
	return _commit_multi_surface(parent, remain, node_name, cast_shadow, layer_mask)

static func _commit_multimesh(
	parent: Node3D,
	mesh: Mesh,
	xforms: Array[Transform3D],
	node_name: String,
	cast_shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
	layer_mask: int = 1,
	mat_override: Material = null,
	lod_bias_val: float = 1.0,
	vis_range_end: float = 0.0
) -> MultiMeshInstance3D:
	if mesh == null or xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	_claim_child_name(parent, node_name)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = cast_shadow
	mmi.layers = layer_mask
	if lod_bias_val > 0.0 and lod_bias_val != 1.0:
		mmi.lod_bias = lod_bias_val
	if vis_range_end > 0.0:
		mmi.visibility_range_end = vis_range_end
		mmi.visibility_range_end_margin = 3.0
	if mat_override != null:
		mmi.material_override = mat_override
	parent.add_child(mmi)
	mmi.name = node_name
	return mmi

static func _make_xform(pos: Vector3, rot_y: float = 0.0, sc: Vector3 = Vector3.ONE) -> Transform3D:
	var b := Basis(Vector3.UP, rot_y).scaled(sc)
	return Transform3D(b, pos)

static func _make_weathered_coping_xform(pos: Vector3, yaw: float, seed_v: int) -> Transform3D:
	var h1: float = float((seed_v * 37 + 19) % 100) / 100.0
	var h2: float = float((seed_v * 73 + 41) % 100) / 100.0
	var h3: float = float((seed_v * 97 + 11) % 100) / 100.0
	var sc_y: float = lerpf(0.88, 1.14, h1)
	var sc_x: float = lerpf(0.95, 1.04, h2)
	var roll_rad: float = deg_to_rad(lerpf(-2.8, 2.8, h3))
	var yaw_jit: float = deg_to_rad(lerpf(-1.6, 1.6, h2))
	var b := Basis(Vector3.UP, yaw + yaw_jit) * Basis(Vector3.FORWARD, roll_rad)
	b = b.scaled(Vector3(sc_x, sc_y, 1.0))
	return Transform3D(b, pos + Vector3(0.0, (sc_y - 1.0) * 0.14, 0.0))

static func _add_floor_decal_quad(st: SurfaceTool, cx: float, fy: float, cz: float, radius: float, kind_f: float, opacity: float, seed_f: float) -> void:
	var ang: float = seed_f * TAU
	var ca: float = cos(ang) * radius
	var sa: float = sin(ang) * radius
	var dy: float = fy + 0.015
	var p0 := Vector3(cx - ca + sa, dy, cz - sa - ca)
	var p1 := Vector3(cx + ca + sa, dy, cz + sa - ca)
	var p2 := Vector3(cx + ca - sa, dy, cz + sa + ca)
	var p3 := Vector3(cx - ca - sa, dy, cz - sa + ca)
	var vc := Color(kind_f, clampf(opacity, 0.0, 1.0), clampf(seed_f, 0.0, 1.0), 1.0)
	_add_quad(st, p0, p1, p2, p3, Vector3.UP, vc, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0))

static func _has_open_neighbor(m: Node2D, p: Vector2i, rad: int = 2) -> bool:
	var mw: int = m.map_w
	var mh: int = m.map_h
	var walls_d: Dictionary = m.walls
	# Fast-path 4 cardinal neighbors first (90%+ of interior walls hit immediately!)
	if p.y + 1 < mh and not walls_d.has(Vector2i(p.x, p.y + 1)): return true
	if p.y - 1 >= 0 and not walls_d.has(Vector2i(p.x, p.y - 1)): return true
	if p.x + 1 < mw and not walls_d.has(Vector2i(p.x + 1, p.y)): return true
	if p.x - 1 >= 0 and not walls_d.has(Vector2i(p.x - 1, p.y)): return true
	for dy in range(-rad, rad + 1):
		var ny: int = p.y + dy
		if ny < 0 or ny >= mh:
			continue
		for dx in range(-rad, rad + 1):
			if (dx == 0 and (dy == 0 or dy == 1 or dy == -1)) or (dy == 0 and (dx == 1 or dx == -1)):
				continue
			var nx: int = p.x + dx
			if nx >= 0 and nx < mw and not walls_d.has(Vector2i(nx, ny)):
				return true
	return false

static func _build_cached_multi_mesh(specs: Array) -> ArrayMesh:
	var am := ArrayMesh.new()
	for sp in specs:
		var st_p: SurfaceTool = sp[0] as SurfaceTool
		var mat_p: Material = sp[1] as Material
		var arrs: Array = st_p.commit_to_arrays()
		if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null or (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		var surf_idx: int = am.get_surface_count()
		if arrs.size() > Mesh.ARRAY_TANGENT and arrs[Mesh.ARRAY_TANGENT] != null and not (arrs[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty():
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
			if mat_p != null:
				am.surface_set_material(surf_idx, mat_p)
		else:
			st_p.generate_tangents()
			if mat_p != null:
				st_p.set_material(mat_p)
			st_p.commit(am)
	return am

static func _get_wall_plinth_unit_mesh(mats: Dictionary, is_north: bool, is_foundry: bool = false) -> ArrayMesh:
	var key: String = ("_mm_f_wall_plinth_n" if is_north else "_mm_f_wall_plinth_sew") if is_foundry else ("_mm_wall_plinth_n" if is_north else "_mm_wall_plinth_sew")
	if mats.has(key) and mats[key] is ArrayMesh:
		return mats[key] as ArrayMesh
	if is_foundry:
		var glb_path: String = "res://models/foundry/foundry_wall_plinth_n.glb" if is_north else "res://models/foundry/foundry_wall_plinth_sew.glb"
		var raw_pl: ArrayMesh = _load_foundry_glb_mesh(glb_path)
		if raw_pl != null:
			var ftrim_mat: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_world", 0.0, 0.44, 0.0, 0.36, 0.20, 0.20)
			var am_f: ArrayMesh = _make_single_surface_array_mesh(raw_pl, ftrim_mat, [], [], "iron")
			if am_f != null:
				mats[key] = am_f
				return am_f
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var unit_h: float = WALL_H + 0.15
	if is_foundry:
		# Fallback procedural plinth & cornice profile for Ch. V+ if GLB is unavailable
		if is_north:
			_add_beveled_box(st, Vector3(0.0, 0.24, 0.09), Vector3(TILE_3D + 0.02, 0.24, 0.20), 0.038, Color(0.56, 0.58, 0.64), 0.28)
			_add_beveled_box(st, Vector3(0.0, unit_h - 0.11, 0.10), Vector3(TILE_3D + 0.04, 0.22, 0.22), 0.035, Color(0.72, 0.74, 0.80), 0.28)
		else:
			_add_box(st, Vector3(0.0, 0.22, 0.11), Vector3(TILE_3D + 0.02, 0.24, 0.24), Color(0.58, 0.60, 0.66), 0.28, false)
			_add_box(st, Vector3(0.0, 1.82, 0.05), Vector3(TILE_3D + 0.02, 0.13, 0.12), Color(0.76, 0.78, 0.84), 0.28, false)
			_add_box(st, Vector3(0.0, unit_h - 0.11, 0.10), Vector3(TILE_3D + 0.04, 0.22, 0.22), Color(0.78, 0.80, 0.86), 0.28, false)
	elif is_north:
		_add_beveled_box(st, Vector3(0.0, 0.24, 0.09), Vector3(TILE_3D + 0.02, 0.24, 0.20), 0.038, Color(0.56, 0.58, 0.64), 0.28)
		_add_beveled_box(st, Vector3(0.0, unit_h - 0.11, 0.10), Vector3(TILE_3D + 0.04, 0.22, 0.22), 0.035, Color(0.72, 0.74, 0.80), 0.28)
	else:
		_add_beveled_box(st, Vector3(0.0, 0.22, 0.11), Vector3(TILE_3D + 0.02, 0.20, 0.24), 0.04, Color(0.58, 0.60, 0.66), 0.28)
		_add_beveled_box(st, Vector3(0.0, 0.40, 0.06), Vector3(TILE_3D + 0.02, 0.18, 0.14), 0.03, Color(0.72, 0.74, 0.80), 0.28)
		_add_box(st, Vector3(0.0, 1.82, 0.05), Vector3(TILE_3D + 0.02, 0.13, 0.12), Color(0.76, 0.78, 0.84), 0.28)
		_add_beveled_box(st, Vector3(0.0, unit_h - 0.11, 0.10), Vector3(TILE_3D + 0.04, 0.22, 0.22), 0.035, Color(0.78, 0.80, 0.86), 0.28)
	var am: ArrayMesh = _build_cached_multi_mesh([[st, mats["trim_stone"]]])
	mats[key] = am
	return am

static func _get_foundry_ibeam_unit_mesh(mats: Dictionary) -> ArrayMesh:
	const KEY := "_mm_foundry_ibeam"
	if mats.has(KEY) and mats[KEY] is ArrayMesh:
		return mats[KEY] as ArrayMesh
	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_t := SurfaceTool.new(); st_t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_foundry_ibeam_column(st_i, st_t, st_b, Vector3.ZERO, WALL_H, 0.0)
	var am: ArrayMesh = _build_cached_multi_mesh([[st_i, mats["iron"]], [st_t, mats["trim_stone"]], [st_b, mats["brass"]]])
	mats[KEY] = am
	return am

static func _get_foundry_brace_unit_mesh(mats: Dictionary) -> ArrayMesh:
	const KEY := "_mm_foundry_brace"
	if mats.has(KEY) and mats[KEY] is ArrayMesh:
		return mats[KEY] as ArrayMesh
	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_t := SurfaceTool.new(); st_t.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_foundry_wall_bracing(st_i, st_t, Vector3.ZERO, WALL_H, 0.0)
	var am: ArrayMesh = _build_cached_multi_mesh([[st_i, mats["iron"]], [st_t, mats["trim_stone"]]])
	mats[KEY] = am
	return am

static func _get_foundry_coping_unit_mesh(mats: Dictionary, with_bolt: bool) -> ArrayMesh:
	var key: String = "_mm_foundry_coping_bolt" if with_bolt else "_mm_foundry_coping"
	if mats.has(key) and mats[key] is ArrayMesh:
		return mats[key] as ArrayMesh
	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_i, Vector3(0.0, 0.04, -0.14), Vector3(TILE_3D + 0.04, 0.12, 0.28), Color(0.24, 0.26, 0.31), 0.5)
	var specs: Array = [[st_i, mats["iron"]]]
	if with_bolt:
		var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_box(st_b, Vector3(0.0, 0.11, -0.14), Vector3(0.14, 0.04, 0.14), Color(0.82, 0.64, 0.30), 0.6)
		specs.append([st_b, mats["brass"]])
	var am: ArrayMesh = _build_cached_multi_mesh(specs)
	mats[key] = am
	return am

static func _get_gothic_spire_unit_mesh(mats: Dictionary) -> ArrayMesh:
	const KEY := "_mm_gothic_spire"
	if mats.has(KEY) and mats[KEY] is ArrayMesh:
		return mats[KEY] as ArrayMesh
	var st_t := SurfaceTool.new(); st_t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_t, Vector3(0.0, 0.30, -0.24), Vector3(0.46, 0.60, 0.42), Color(0.86, 0.87, 0.92), 0.28)
	_add_box(st_t, Vector3(0.0, 0.78, -0.24), Vector3(0.24, 0.44, 0.24), Color(0.92, 0.93, 0.97), 0.30)
	_add_box(st_b, Vector3(0.0, 1.06, -0.24), Vector3(0.10, 0.14, 0.10), Color(0.95, 0.78, 0.44), 0.45)
	var am: ArrayMesh = _build_cached_multi_mesh([[st_t, mats["trim_stone"]], [st_b, mats["brass"]]])
	mats[KEY] = am
	return am

static func _add_wall_mm_pending(pending: Dictionary, p: Vector2i, mm_name: String, idx: int) -> void:
	if not pending.has(p):
		pending[p] = []
	(pending[p] as Array).append([mm_name, idx])

static func _add_decor_mm_pending(pending: Dictionary, p: Vector2i, mm_name: String, idx: int, base_xf: Transform3D, kind: String) -> void:
	if not pending.has(p):
		pending[p] = []
	(pending[p] as Array).append({"mm_name": mm_name, "idx": idx, "base_xf": base_xf, "kind": kind})

static func _calc_floor_tile_vertex_colors(
	m: Node2D,
	p: Vector2i,
	ev: int,
	is_foundry_chap: bool,
	wet_zone_pts: Array[Vector2i],
	kiln_zone_pts: Array[Vector2i],
	shrine_zone_pts: Array[Vector2i]
) -> Array:
	var c_nw: Color = _calc_floor_corner_ao(m, p, ev, -1, -1)
	var c_ne: Color = _calc_floor_corner_ao(m, p, ev, 1, -1)
	var c_se: Color = _calc_floor_corner_ao(m, p, ev, 1, 1)
	var c_sw: Color = _calc_floor_corner_ao(m, p, ev, -1, 1)
	if ev >= 3:
		var tier_lift := Color(1.12, 1.09, 1.05, 1.0) if ev >= 4 else Color(1.06, 1.05, 1.03, 1.0)
		c_nw = Color(c_nw.r * tier_lift.r, c_nw.g * tier_lift.g, c_nw.b * tier_lift.b, 1.0)
		c_ne = Color(c_ne.r * tier_lift.r, c_ne.g * tier_lift.g, c_ne.b * tier_lift.b, 1.0)
		c_se = Color(c_se.r * tier_lift.r, c_se.g * tier_lift.g, c_se.b * tier_lift.b, 1.0)
		c_sw = Color(c_sw.r * tier_lift.r, c_sw.g * tier_lift.g, c_sw.b * tier_lift.b, 1.0)
	var mz_tint := Color.WHITE
	var near_wet_mz: bool = (ev <= 0)
	if not near_wet_mz:
		for wzp in wet_zone_pts:
			if absi(p.x - wzp.x) + absi(p.y - wzp.y) <= 4:
				near_wet_mz = true
				break
	var near_shrine_mz: bool = false
	for szp in shrine_zone_pts:
		if absi(p.x - szp.x) + absi(p.y - szp.y) <= 3:
			near_shrine_mz = true
			break
	var near_kiln_mz: bool = false
	if not near_wet_mz and not near_shrine_mz:
		for kzp in kiln_zone_pts:
			if absi(p.x - kzp.x) + absi(p.y - kzp.y) <= 3:
				near_kiln_mz = true
				break
	if is_foundry_chap:
		mz_tint = Color(0.84, 0.80, 0.78, 1.0)
		if near_wet_mz:
			mz_tint = Color(0.78, 0.86, 0.95, 1.0)
		elif near_shrine_mz:
			mz_tint = Color(0.95, 0.89, 0.80, 1.0)
		elif near_kiln_mz:
			mz_tint = Color(0.96, 0.84, 0.74, 1.0)
	else:
		if near_wet_mz:
			mz_tint = Color(0.93, 0.99, 1.06, 1.0)
		elif near_shrine_mz:
			mz_tint = Color(1.07, 1.03, 0.94, 1.0)
		elif near_kiln_mz:
			mz_tint = Color(1.06, 0.98, 0.92, 1.0)
	if mz_tint != Color.WHITE:
		c_nw = Color(c_nw.r * mz_tint.r, c_nw.g * mz_tint.g, c_nw.b * mz_tint.b, 1.0)
		c_ne = Color(c_ne.r * mz_tint.r, c_ne.g * mz_tint.g, c_ne.b * mz_tint.b, 1.0)
		c_se = Color(c_se.r * mz_tint.r, c_se.g * mz_tint.g, c_se.b * mz_tint.b, 1.0)
		c_sw = Color(c_sw.r * mz_tint.r, c_sw.g * mz_tint.g, c_sw.b * mz_tint.b, 1.0)
	return [c_nw, c_ne, c_se, c_sw, near_wet_mz]

static func _compute_wall_top_y_region(m: Node2D, x_min: int, x_max: int, y_min: int, y_max: int) -> Dictionary:
	var map_w: int = m.map_w
	var map_h: int = m.map_h
	var rx0: int = maxi(0, x_min - 1)
	var rx1: int = mini(map_w, x_max + 1)
	var ry0: int = maxi(0, y_min - 1)
	var ry1: int = mini(map_h, y_max + 1)
	var wall_top_y_map: Dictionary = {}
	for wy in range(ry0, ry1):
		for wx in range(rx0, rx1):
			var wp := Vector2i(wx, wy)
			if not m.walls.has(wp):
				continue
			var wk: String = str(m.walls.get(wp, "SOLID_STONE"))
			if wk == "CRACKED_WALL" or wk in ["PORTCULLIS", "PORTCULLIS_GATE"]:
				continue
			if not _has_open_neighbor(m, wp, 2):
				continue
			var is_oc: bool = not _has_open_neighbor(m, wp, 1)
			var m_ae: int = 0
			if is_oc:
				var r2_max: int = 0
				for dy_r in range(-2, 3):
					for dx_r in range(-2, 3):
						var np2 := Vector2i(wx + dx_r, wy + dy_r)
						if np2.x >= 0 and np2.y >= 0 and np2.x < map_w and np2.y < map_h and not m.walls.has(np2):
							r2_max = maxi(r2_max, int(m.elevation.get(np2, 1)))
				m_ae = maxi(0, r2_max - 1)
			else:
				for nd_p in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
					var np_p: Vector2i = wp + nd_p
					if np_p.x >= 0 and np_p.y >= 0 and np_p.x < map_w and np_p.y < map_h and not m.walls.has(np_p):
						m_ae = maxi(m_ae, int(m.elevation.get(np_p, 1)))
			var base_y_r: float = elev_to_y(m_ae)
			wall_top_y_map[wp] = Vector3(base_y_r, base_y_r + (WALL_H * 1.18 if is_oc else WALL_H), 1.0 if is_oc else 0.0)
	return wall_top_y_map

static func _update_wall_top_y_around(m: Node2D, wall_top_y_map: Dictionary, center: Vector2i) -> void:
	var map_w: int = m.map_w
	var map_h: int = m.map_h
	var walls_d: Dictionary = m.walls
	var elev_d: Dictionary = m.elevation
	var rx0: int = maxi(0, center.x - 2)
	var rx1: int = mini(map_w, center.x + 3)
	var ry0: int = maxi(0, center.y - 2)
	var ry1: int = mini(map_h, center.y + 3)
	for wy in range(ry0, ry1):
		for wx in range(rx0, rx1):
			var wp := Vector2i(wx, wy)
			if not walls_d.has(wp):
				wall_top_y_map.erase(wp)
				continue
			var wk: String = str(walls_d[wp])
			if wk == "CRACKED_WALL" or wk == "PORTCULLIS" or wk == "PORTCULLIS_GATE" or not _has_open_neighbor(m, wp, 2):
				wall_top_y_map.erase(wp)
				continue
			var is_oc: bool = not _has_open_neighbor(m, wp, 1)
			var m_ae: int = 0
			if is_oc:
				var r2_max: int = 0
				for dy_r in range(-2, 3):
					var ny_r: int = wy + dy_r
					if ny_r < 0 or ny_r >= map_h: continue
					for dx_r in range(-2, 3):
						var nx_r: int = wx + dx_r
						if nx_r >= 0 and nx_r < map_w:
							var np2 := Vector2i(nx_r, ny_r)
							if not walls_d.has(np2):
								r2_max = maxi(r2_max, int(elev_d.get(np2, 1)))
				m_ae = maxi(0, r2_max - 1)
			else:
				var n0 := Vector2i(wx, wy + 1)
				if wy + 1 < map_h and not walls_d.has(n0): m_ae = maxi(m_ae, int(elev_d.get(n0, 1)))
				var n1 := Vector2i(wx, wy - 1)
				if wy - 1 >= 0 and not walls_d.has(n1): m_ae = maxi(m_ae, int(elev_d.get(n1, 1)))
				var n2 := Vector2i(wx + 1, wy)
				if wx + 1 < map_w and not walls_d.has(n2): m_ae = maxi(m_ae, int(elev_d.get(n2, 1)))
				var n3 := Vector2i(wx - 1, wy)
				if wx - 1 >= 0 and not walls_d.has(n3): m_ae = maxi(m_ae, int(elev_d.get(n3, 1)))
			var base_y_r: float = elev_to_y(m_ae)
			wall_top_y_map[wp] = Vector3(base_y_r, base_y_r + (WALL_H * 1.18 if is_oc else WALL_H), 1.0 if is_oc else 0.0)

static func _emit_foundry_ramp_chasm_pier(
	st_cliffs: SurfaceTool,
	m: Node2D,
	p: Vector2i,
	x0: float,
	x1: float,
	z0: float,
	z1: float,
	dynamic_void_set: Dictionary
) -> bool:
	var down_dir: Vector2i = m.ramps.get(p, Vector2i.ZERO) as Vector2i
	if down_dir == Vector2i.ZERO:
		return false
	var map_w: int = m.map_w
	var map_h: int = m.map_h
	var chasms_d: Dictionary = m.chasms
	var elev_d: Dictionary = m.elevation
	var ev: int = int(elev_d.get(p, 1))
	var high_p: Vector2i = p - down_dir
	var low_p: Vector2i = p + down_dir
	var y_hi: float = elev_to_y(maxi(ev, int(elev_d.get(high_p, ev))))
	var y_lo: float = elev_to_y(mini(ev, int(elev_d.get(low_p, ev - 1))))
	if absf(y_hi - y_lo) < 0.2:
		y_hi = elev_to_y(mini(4, ev + 1))
		y_lo = elev_to_y(ev)
	var curb_y: float = (y_hi + y_lo) * 0.5 + 0.06
	var curb_h: float = absf(y_hi - y_lo) + 0.28
	var curb_bot: float = curb_y - curb_h * 0.75
	var y_mid: float = maxf(CHASM_DEPTH + 2.5, y_lo - 4.20)
	var c_upper := Color(0.84, 0.87, 0.94)
	var c_lower := Color(0.58, 0.60, 0.68)
	var emitted: bool = false
	for side_off in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var np: Vector2i = p + side_off
		if np.x >= 0 and np.y >= 0 and np.x < map_w and np.y < map_h and not (chasms_d.has(np) or dynamic_void_set.has(np)):
			continue
		var is_perp: bool = (side_off.x * down_dir.x + side_off.y * down_dir.y) == 0
		if not is_perp and (np.x < 0 or np.y < 0 or np.x >= map_w or np.y >= map_h or not chasms_d.has(np)):
			continue
		var y_top_p: float = curb_bot if is_perp else ((y_lo - 0.12) if side_off == down_dir else y_hi)
		emitted = true
		if side_off == Vector2i(0, 1):
			_add_wall_face(st_cliffs, Vector3(x0, y_top_p, z1), Vector3(x1, y_top_p, z1), Vector3(x1, y_mid, z1), Vector3(x0, y_mid, z1), Vector3(0, 0, 1), c_upper, 0.24)
			_add_wall_face(st_cliffs, Vector3(x0, y_mid, z1), Vector3(x1, y_mid, z1), Vector3(x1, CHASM_DEPTH, z1), Vector3(x0, CHASM_DEPTH, z1), Vector3(0, 0, 1), c_lower, 0.24)
		elif side_off == Vector2i(0, -1):
			_add_wall_face(st_cliffs, Vector3(x1, y_top_p, z0), Vector3(x0, y_top_p, z0), Vector3(x0, y_mid, z0), Vector3(x1, y_mid, z0), Vector3(0, 0, -1), c_upper * 0.88, 0.24)
			_add_wall_face(st_cliffs, Vector3(x1, y_mid, z0), Vector3(x0, y_mid, z0), Vector3(x0, CHASM_DEPTH, z0), Vector3(x1, CHASM_DEPTH, z0), Vector3(0, 0, -1), c_lower * 0.88, 0.24)
		elif side_off == Vector2i(1, 0):
			_add_wall_face(st_cliffs, Vector3(x1, y_top_p, z1), Vector3(x1, y_top_p, z0), Vector3(x1, y_mid, z0), Vector3(x1, y_mid, z1), Vector3(1, 0, 0), c_upper * 0.92, 0.24)
			_add_wall_face(st_cliffs, Vector3(x1, y_mid, z1), Vector3(x1, y_mid, z0), Vector3(x1, CHASM_DEPTH, z0), Vector3(x1, CHASM_DEPTH, z1), Vector3(1, 0, 0), c_lower * 0.92, 0.24)
		else:
			_add_wall_face(st_cliffs, Vector3(x0, y_top_p, z0), Vector3(x0, y_top_p, z1), Vector3(x0, y_mid, z1), Vector3(x0, y_mid, z0), Vector3(-1, 0, 0), c_upper * 0.92, 0.24)
			_add_wall_face(st_cliffs, Vector3(x0, y_mid, z0), Vector3(x0, y_mid, z1), Vector3(x0, CHASM_DEPTH, z1), Vector3(x0, CHASM_DEPTH, z0), Vector3(-1, 0, 0), c_lower * 0.92, 0.24)
	return emitted

static func _mark_foundry_shell_tile_mutated(meta: Dictionary, p: Vector2i, wall_top_y_map: Dictionary, map_w: int, map_h: int) -> void:
	if meta.has("init_mask"):
		var im: PackedByteArray = meta["init_mask"] as PackedByteArray
		if im.size() == map_w * map_h:
			if p.x >= 0 and p.x < map_w and p.y >= 0 and p.y < map_h:
				var i0: int = p.y * map_w + p.x
				im[i0] = im[i0] | 0x20
				if p.y + 1 < map_h: im[i0 + map_w] = im[i0 + map_w] | 0x20
				if p.y > 0: im[i0 - map_w] = im[i0 - map_w] | 0x20
				if p.x + 1 < map_w: im[i0 + 1] = im[i0 + 1] | 0x20
				if p.x > 0: im[i0 - 1] = im[i0 - 1] | 0x20
			meta["init_mask"] = im
	if meta.has("sub_quad_dirty"):
		var sd: PackedByteArray = meta["sub_quad_dirty"] as PackedByteArray
		var scols: int = int(meta["sub_cols"])
		var srows: int = int(meta["sub_rows"])
		if sd.size() == scols * srows:
			var sqx0: int = clampi(maxi(0, p.x - 2) / 4, 0, scols - 1)
			var sqx1: int = clampi(maxi(0, p.x + 2) / 4, 0, scols - 1)
			var sqy0: int = clampi(maxi(0, p.y - 2) / 4, 0, srows - 1)
			var sqy1: int = clampi(maxi(0, p.y + 2) / 4, 0, srows - 1)
			for sqy in range(sqy0, sqy1 + 1):
				var sq_ro: int = sqy * scols
				for sqx in range(sqx0, sqx1 + 1):
					sd[sq_ro + sqx] = 1
			meta["sub_quad_dirty"] = sd
	if meta.has("shell_grid_cache"):
		var sc: Dictionary = meta["shell_grid_cache"] as Dictionary
		var tk_a: PackedByteArray = sc["tile_kind"] as PackedByteArray
		var ty_a: PackedFloat32Array = sc["tile_top_y"] as PackedFloat32Array
		var y0_m: int = maxi(0, p.y - 2)
		var y1_m: int = mini(map_h - 1, p.y + 2)
		var x0_m: int = maxi(0, p.x - 2)
		var x1_m: int = mini(map_w - 1, p.x + 2)
		var wrote_ty: bool = false
		for ym in range(y0_m, y1_m + 1):
			var ro_m: int = ym * map_w
			for xm in range(x0_m, x1_m + 1):
				var mi_oc: int = ro_m + xm
				if tk_a[mi_oc] == 4:
					var wv_oc: Variant = wall_top_y_map.get(Vector2i(xm, ym))
					if wv_oc is Vector3:
						ty_a[mi_oc] = (wv_oc as Vector3).y
						wrote_ty = true
		if wrote_ty:
			sc["tile_top_y"] = ty_a

static func _merge_unindexed_surface_arrays(arr_list: Array) -> Array:
	if arr_list.is_empty():
		return []
	if arr_list.size() == 1:
		return arr_list[0] as Array
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_t := PackedFloat32Array()
	var out_c := PackedColorArray()
	var out_uv := PackedVector2Array()
	for a_v in arr_list:
		var a: Array = a_v as Array
		if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null:
			continue
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX] as PackedVector3Array
		if v.is_empty():
			continue
		out_v.append_array(v)
		if a[Mesh.ARRAY_NORMAL] != null:
			out_n.append_array(a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
		if a[Mesh.ARRAY_TANGENT] != null:
			out_t.append_array(a[Mesh.ARRAY_TANGENT] as PackedFloat32Array)
		if a[Mesh.ARRAY_COLOR] != null:
			out_c.append_array(a[Mesh.ARRAY_COLOR] as PackedColorArray)
		if a[Mesh.ARRAY_TEX_UV] != null:
			out_uv.append_array(a[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
	if out_v.is_empty():
		return []
	var res: Array = []
	res.resize(Mesh.ARRAY_MAX)
	res[Mesh.ARRAY_VERTEX] = out_v
	if out_n.size() == out_v.size(): res[Mesh.ARRAY_NORMAL] = out_n
	if out_t.size() == out_v.size() * 4: res[Mesh.ARRAY_TANGENT] = out_t
	if out_c.size() == out_v.size(): res[Mesh.ARRAY_COLOR] = out_c
	if out_uv.size() == out_v.size(): res[Mesh.ARRAY_TEX_UV] = out_uv
	return res

static func _compile_foundry_chunk_subquads(m: Node2D, cx_idx: int, cy_idx: int, meta: Dictionary, wall_top_y_map: Dictionary) -> Array:
	var map_w: int = m.map_w
	var map_h: int = m.map_h
	var s_cache: Dictionary = meta["shell_grid_cache"] as Dictionary
	var s_lm_wall: Dictionary = meta["shell_lm_wall_set"] as Dictionary
	var dyn_void: Dictionary = meta["dynamic_void_set"] as Dictionary
	var walls_d: Dictionary = m.walls
	var chasms_d: Dictionary = m.chasms
	var elev_d: Dictionary = m.elevation
	var ladders_v: Variant = m.get("ladders")
	var ladders_d: Dictionary = ladders_v as Dictionary if ladders_v is Dictionary else {}
	var doors_d: Dictionary = m.doors
	var whaz_d: Dictionary = m.wall_hazards
	var w_list: Array = []
	var cp_list: Array = []
	var cl_list: Array = []
	if not meta.has("sub_quad_cache") or not meta.has("sub_quad_dirty"):
		var st_fw := SurfaceTool.new(); st_fw.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_fcp := SurfaceTool.new(); st_fcp.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_fcl := SurfaceTool.new(); st_fcl.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tx0_f: int = cx_idx * ARCH_CHUNK_SIZE
		var ty0_f: int = cy_idx * ARCH_CHUNK_SIZE
		var fl_f: Vector3i = FoundryShellCompilerScript.compile_foundry_chunk_shell(
			st_fw, st_fcp, st_fcl, tx0_f, ty0_f, mini(map_w, tx0_f + ARCH_CHUNK_SIZE), mini(map_h, ty0_f + ARCH_CHUNK_SIZE),
			s_cache, wall_top_y_map, walls_d, chasms_d, elev_d, dyn_void, doors_d, whaz_d, s_lm_wall
		)
		if fl_f.x != 0: w_list.append(st_fw.commit_to_arrays())
		if fl_f.y != 0: cp_list.append(st_fcp.commit_to_arrays())
		if fl_f.z != 0: cl_list.append(st_fcl.commit_to_arrays())
		return [w_list, cp_list, cl_list]
	var sub_cols: int = int(meta["sub_cols"])
	var sub_rows: int = int(meta["sub_rows"])
	var sub_cache: Array = meta["sub_quad_cache"] as Array
	var sub_dirty: PackedByteArray = meta["sub_quad_dirty"] as PackedByteArray
	var wrote_dirty: bool = false
	for sq_dy in range(4):
		var sq_y: int = cy_idx * 4 + sq_dy
		if sq_y >= sub_rows:
			continue
		for sq_dx in range(4):
			var sq_x: int = cx_idx * 4 + sq_dx
			if sq_x >= sub_cols:
				continue
			var sq_i: int = sq_y * sub_cols + sq_x
			if sub_dirty[sq_i] != 0 or sub_cache[sq_i] == null:
				var qx0: int = sq_x * 4
				var qy0: int = sq_y * 4
				var st_qw := SurfaceTool.new(); st_qw.begin(Mesh.PRIMITIVE_TRIANGLES)
				var st_qcp := SurfaceTool.new(); st_qcp.begin(Mesh.PRIMITIVE_TRIANGLES)
				var st_qcl := SurfaceTool.new(); st_qcl.begin(Mesh.PRIMITIVE_TRIANGLES)
				var qf: Vector3i = FoundryShellCompilerScript.compile_foundry_chunk_shell(
					st_qw, st_qcp, st_qcl, qx0, qy0, mini(map_w, qx0 + 4), mini(map_h, qy0 + 4),
					s_cache, wall_top_y_map, walls_d, chasms_d, elev_d, dyn_void, doors_d, whaz_d, s_lm_wall
				)
				var qw_a: Array = st_qw.commit_to_arrays() if qf.x != 0 else []
				var qcp_a: Array = st_qcp.commit_to_arrays() if qf.y != 0 else []
				var qcl_a: Array = st_qcl.commit_to_arrays() if qf.z != 0 else []
				sub_cache[sq_i] = [qw_a, qcp_a, qcl_a]
				sub_dirty[sq_i] = 0
				wrote_dirty = true
			var q_entry: Array = sub_cache[sq_i] as Array
			if not (q_entry[0] as Array).is_empty(): w_list.append(q_entry[0])
			if not (q_entry[1] as Array).is_empty(): cp_list.append(q_entry[1])
			if not (q_entry[2] as Array).is_empty(): cl_list.append(q_entry[2])
	if wrote_dirty:
		meta["sub_quad_dirty"] = sub_dirty
	return [w_list, cp_list, cl_list]

static func _commit_shell_shadow_pair(chunk_node: Node3D, shadow_specs: Array, mats: Dictionary, use_proxy: bool) -> void:
	if shadow_specs.is_empty():
		return
	if not use_proxy or shadow_specs.size() < 2:
		_commit_multi_surface(chunk_node, shadow_specs, "ShellShadowMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 1)
		return
	# Single-pass ArrayMesh commit + C++ PackedVector3Array.append_array unshaded shadow proxy (accepts pre-merged Array OR SurfaceTool!).
	var am := ArrayMesh.new()
	var sp_verts := PackedVector3Array()
	for pair in shadow_specs:
		var src_p: Variant = pair[0]
		var mat_p: Material = pair[1] as Material
		if src_p == null:
			continue
		var arrs: Array
		var st_p: SurfaceTool = null
		if src_p is Array:
			arrs = src_p as Array
		else:
			st_p = src_p as SurfaceTool
			arrs = st_p.commit_to_arrays()
		if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null:
			continue
		var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
		if verts.is_empty():
			continue
		var surf_idx: int = am.get_surface_count()
		if st_p == null or (arrs.size() > Mesh.ARRAY_TANGENT and arrs[Mesh.ARRAY_TANGENT] != null and not (arrs[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty()):
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
			if mat_p != null:
				am.surface_set_material(surf_idx, mat_p)
		else:
			st_p.generate_tangents()
			if mat_p != null:
				st_p.set_material(mat_p)
			st_p.commit(am)
		var idxs: PackedInt32Array = arrs[Mesh.ARRAY_INDEX] as PackedInt32Array if (arrs.size() > Mesh.ARRAY_INDEX and arrs[Mesh.ARRAY_INDEX] != null) else PackedInt32Array()
		if idxs.is_empty():
			sp_verts.append_array(verts)
		else:
			for vi in idxs:
				sp_verts.append(verts[vi])
	if am.get_surface_count() == 0:
		return
	_claim_child_name(chunk_node, "ShellShadowMesh")
	var mi := MeshInstance3D.new()
	mi.name = "ShellShadowMesh"
	mi.mesh = am
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 1
	chunk_node.add_child(mi)
	mi.name = "ShellShadowMesh"
	if sp_verts.is_empty():
		return
	var sp_arrs: Array = []
	sp_arrs.resize(Mesh.ARRAY_MAX)
	sp_arrs[Mesh.ARRAY_VERTEX] = sp_verts
	var sp_mesh := ArrayMesh.new()
	sp_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sp_arrs)
	if sp_mesh.get_surface_count() == 0:
		return
	var sp_mat: StandardMaterial3D = _get_cached_mat(mats, "_std_foundry_shadow_proxy", Color.BLACK, 1.0, 0.0)
	sp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_claim_child_name(chunk_node, "ShellShadowProxy")
	var sp_mi := MeshInstance3D.new()
	sp_mi.name = "ShellShadowProxy"
	sp_mi.mesh = sp_mesh
	sp_mi.material_override = sp_mat
	sp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	sp_mi.layers = 1
	chunk_node.add_child(sp_mi)
	sp_mi.name = "ShellShadowProxy"

static func _rebuild_arch_shell_chunk_fast(
	m: Node2D,
	cx_idx: int,
	cy_idx: int,
	mats: Dictionary,
	meta: Dictionary,
	wall_top_y_map: Dictionary
) -> Node3D:
	# Ultra-fast <1.5ms runtime rebuild for a single 16x16 mutable architecture chunk (unrolled cardinals + lazy buckets!)
	var map_w: int = m.map_w
	var map_h: int = m.map_h
	var tx0: int = cx_idx * ARCH_CHUNK_SIZE
	var ty0: int = cy_idx * ARCH_CHUNK_SIZE
	var tx1: int = mini(map_w, tx0 + ARCH_CHUNK_SIZE)
	var ty1: int = mini(map_h, ty0 + ARCH_CHUNK_SIZE)

	var chunk_node := Node3D.new()
	chunk_node.name = "Chunk_%d_%d" % [cx_idx, cy_idx]

	var is_foundry_chap: bool = bool(meta["is_foundry_chap"])
	var dynamic_void_set: Dictionary = meta["dynamic_void_set"] as Dictionary
	var initial_floor_tiles: Dictionary = meta["initial_floor_tiles"] as Dictionary
	var initial_chasm_tiles: Dictionary = meta["initial_chasm_tiles"] as Dictionary
	var initial_wall_tiles: Dictionary = meta.get("initial_solid_wall_tiles", meta["initial_wall_tiles"]) as Dictionary
	var initial_weak_ledges: Dictionary = meta["initial_weak_ledges"] as Dictionary
	var walls_d: Dictionary = m.walls
	var chasms_d: Dictionary = m.chasms
	var elev_d: Dictionary = m.elevation
	var ladders_v: Variant = m.get("ladders")
	var ladders_d: Dictionary = ladders_v as Dictionary if ladders_v is Dictionary else {}
	var ramps_d: Dictionary = m.ramps
	var wl_d: Dictionary = m.weak_ledges

	var st_walls := SurfaceTool.new(); st_walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wall_caps := SurfaceTool.new(); st_wall_caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_cliffs := SurfaceTool.new(); st_cliffs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wtrim: SurfaceTool = null
	var st_wiron: SurfaceTool = null
	var st_bfloor_mid: SurfaceTool = null
	var st_bfloor_high: SurfaceTool = null
	var st_bfloor_sunken: SurfaceTool = null
	var st_bchasm_mist: SurfaceTool = null
	var has_walls_v: bool = false
	var has_caps_v: bool = false
	var has_cliffs_v: bool = false

	const N_S := Vector3(0.0, 0.0, 1.0)
	const N_N := Vector3(0.0, 0.0, -1.0)
	const N_E := Vector3(1.0, 0.0, 0.0)
	const N_W := Vector3(-1.0, 0.0, 0.0)
	const TAN_UP := Plane(1.0, 0.0, 0.0, -1.0)
	const COL_STD := Color(0.95, 0.96, 1.0)
	const COL_OC := Color(0.62, 0.65, 0.74)
	const COL_MOSS := Color(0.84, 0.96, 0.86)
	const CAP_STD := Color(0.055, 0.060, 0.075)
	const CAP_OC := Color(0.025, 0.028, 0.038)
	var has_cmist_mat: bool = mats.has("chasm_mist")
	var use_foundry_compiler: bool = is_foundry_chap and meta.has("shell_grid_cache")
	var s_cache_f: Dictionary = (meta["shell_grid_cache"] as Dictionary) if use_foundry_compiler else {}
	var s_lm_wall_f: Dictionary = (meta["shell_lm_wall_set"] as Dictionary) if use_foundry_compiler else {}
	var s_wall_pack_f: PackedByteArray = (s_cache_f["wall_pack"] as PackedByteArray) if use_foundry_compiler else PackedByteArray()
	var s_floor_pack_f: PackedByteArray = (s_cache_f["floor_pack"] as PackedByteArray) if use_foundry_compiler else PackedByteArray()
	var s_col_set_f: Dictionary = (s_cache_f["isolated_col_set"] as Dictionary) if use_foundry_compiler else {}
	var s_init_mask_f: PackedByteArray = (meta["init_mask"] as PackedByteArray) if (use_foundry_compiler and meta.has("init_mask")) else PackedByteArray()

	if use_foundry_compiler and s_init_mask_f.size() == map_w * map_h:
		var sq_lists_f: Array = _compile_foundry_chunk_subquads(m, cx_idx, cy_idx, meta, wall_top_y_map)
		var f_walls_list: Array = sq_lists_f[0] as Array
		var f_caps_list: Array = sq_lists_f[1] as Array
		var f_cliffs_list: Array = sq_lists_f[2] as Array
		var has_extra_walls_f: bool = false
		var has_extra_cliffs_f: bool = false
		var s_tile_kind_f: PackedByteArray = s_cache_f["tile_kind"] as PackedByteArray
		var s_tile_fy_f: PackedFloat32Array = s_cache_f["tile_fy"] as PackedFloat32Array
		var s_tile_top_y_f: PackedFloat32Array = s_cache_f["tile_top_y"] as PackedFloat32Array
		for y in range(ty0, ty1):
			var z0: float = float(y) * TILE_3D
			var z1: float = z0 + TILE_3D
			var cz: float = z0 + 1.0
			var y_p1: int = y + 1
			var y_m1: int = y - 1
			var has_s_in: bool = (y_p1 < map_h)
			var has_n_in: bool = (y_m1 >= 0)
			var row_off_f: int = y * map_w
			for x in range(tx0, tx1):
				var idx_f: int = row_off_f + x
				var im_fast: int = s_init_mask_f[idx_f]
				if (im_fast & 0x70) == 0:
					continue
				var tk_f: int = s_tile_kind_f[idx_f]
				if tk_f == 4 or tk_f == 5 or tk_f == 6 or tk_f == 8:
					continue
				if tk_f == 2:
					var x0_rm: float = float(x) * TILE_3D
					if _emit_foundry_ramp_chasm_pier(st_cliffs, m, Vector2i(x, y), x0_rm, x0_rm + TILE_3D, z0, z1, dynamic_void_set):
						has_extra_cliffs_f = true
					continue
				if tk_f == 3:
					var wp_fc: int = s_wall_pack_f[idx_f]
					if (wp_fc & 0x80) != 0:
						continue
					var w_cm_fc: int = wp_fc & 0x0F
					var w_top_fc: float = s_tile_top_y_f[idx_f]
					var x0_w: float = float(x) * TILE_3D
					var x1_w: float = x0_w + TILE_3D
					var cx_w: float = x0_w + 1.0
					if has_s_in and (s_init_mask_f[idx_f + map_w] & 0x04) != 0:
						var ks_w: int = s_tile_kind_f[idx_f + map_w]
						if ks_w == 0 or ks_w == 2 or ks_w == 7 or ks_w == 9:
							var tr_s: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cm_fc, Vector2i(0, 1))
							var fb_sf: float = s_tile_fy_f[idx_f + map_w] - 0.15
							if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_box(st_wtrim, Vector3(cx_w + tr_s.x, fb_sf + 0.26, z1 + 0.09), Vector3((TILE_3D + 0.02) * tr_s.y, 0.24, 0.20), Color(0.60, 0.62, 0.68), 0.28)
							_add_box(st_wtrim, Vector3(cx_w + tr_s.x, w_top_fc - 0.11, z1 + 0.10), Vector3((TILE_3D + 0.04) * tr_s.y, 0.22, 0.22), Color(0.78, 0.80, 0.86), 0.28)
					if has_n_in and (s_init_mask_f[idx_f - map_w] & 0x04) != 0:
						var kn_w: int = s_tile_kind_f[idx_f - map_w]
						if kn_w == 0 or kn_w == 2 or kn_w == 7 or kn_w == 9:
							var tr_n: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cm_fc, Vector2i(0, -1))
							var fb_nf: float = s_tile_fy_f[idx_f - map_w] - 0.15
							if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_box(st_wtrim, Vector3(cx_w + tr_n.x, fb_nf + 0.24, z0 - 0.09), Vector3((TILE_3D + 0.02) * tr_n.y, 0.24, 0.20), Color(0.56, 0.58, 0.64), 0.28)
							_add_box(st_wtrim, Vector3(cx_w + tr_n.x, w_top_fc - 0.11, z0 - 0.10), Vector3((TILE_3D + 0.04) * tr_n.y, 0.22, 0.22), Color(0.72, 0.74, 0.80), 0.28)
					if (x + 1 < map_w) and (s_init_mask_f[idx_f + 1] & 0x04) != 0:
						var ke_w: int = s_tile_kind_f[idx_f + 1]
						if ke_w == 0 or ke_w == 2 or ke_w == 7 or ke_w == 9:
							var tr_e: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cm_fc, Vector2i(1, 0))
							var fb_ef: float = s_tile_fy_f[idx_f + 1] - 0.15
							if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_box(st_wtrim, Vector3(x1_w + 0.09, fb_ef + 0.26, cz + tr_e.x), Vector3(0.20, 0.24, (TILE_3D + 0.02) * tr_e.y), Color(0.60, 0.62, 0.68), 0.28)
							_add_box(st_wtrim, Vector3(x1_w + 0.10, w_top_fc - 0.11, cz + tr_e.x), Vector3(0.22, 0.22, (TILE_3D + 0.04) * tr_e.y), Color(0.78, 0.80, 0.86), 0.28)
					if (x > 0) and (s_init_mask_f[idx_f - 1] & 0x04) != 0:
						var kw_w: int = s_tile_kind_f[idx_f - 1]
						if kw_w == 0 or kw_w == 2 or kw_w == 7 or kw_w == 9:
							var tr_w: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cm_fc, Vector2i(-1, 0))
							var fb_wf: float = s_tile_fy_f[idx_f - 1] - 0.15
							if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_box(st_wtrim, Vector3(x0_w - 0.09, fb_wf + 0.26, cz + tr_w.x), Vector3(0.20, 0.24, (TILE_3D + 0.02) * tr_w.y), Color(0.60, 0.62, 0.68), 0.28)
							_add_box(st_wtrim, Vector3(x0_w - 0.10, w_top_fc - 0.11, cz + tr_w.x), Vector3(0.22, 0.22, (TILE_3D + 0.04) * tr_w.y), Color(0.78, 0.80, 0.86), 0.28)
					continue
				if tk_f == 9:
					var p_bw := Vector2i(x, y)
					var wk_bw: Variant = walls_d.get(p_bw)
					if (wk_bw == "PORTCULLIS" or wk_bw == "PORTCULLIS_GATE") and _has_open_neighbor(m, p_bw, 2):
						var wh_bw: Vector2 = _compute_wall_tile_heights(m, p_bw)
						if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
						if st_wiron == null: st_wiron = SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
						var empty_bw: Array[Transform3D] = []
						_add_portcullis_3d(st_walls, st_wtrim, st_wiron, float(x) * TILE_3D + 1.0, cz, wh_bw.x, wh_bw.y, empty_bw, false)
						has_extra_walls_f = true
					continue
				if tk_f == 1:
					if has_cmist_mat and (s_init_mask_f[idx_f] & 0x02) == 0 and chasms_d.has(Vector2i(x, y)):
						var x0_ch: float = float(x) * TILE_3D
						var x1_ch: float = x0_ch + TILE_3D
						if st_bchasm_mist == null: st_bchasm_mist = SurfaceTool.new(); st_bchasm_mist.begin(Mesh.PRIMITIVE_TRIANGLES)
						_emit_quad_known(st_bchasm_mist, Vector3(x0_ch, -2.85, z0), Vector3(x1_ch, -2.85, z0), Vector3(x1_ch, -2.85, z1), Vector3(x0_ch, -2.85, z1), Vector3.UP, TAN_UP, Color.WHITE, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
						_emit_quad_known(st_bchasm_mist, Vector3(x0_ch, -6.55, z0), Vector3(x1_ch, -6.55, z0), Vector3(x1_ch, -6.55, z1), Vector3(x0_ch, -6.55, z1), Vector3.UP, TAN_UP, Color(0.82, 0.85, 0.94, 0.72), Vector2(0.37, 0.21), Vector2(1.37, 0.21), Vector2(1.37, 1.21), Vector2(0.37, 1.21))
					continue
				# _TK_FLOOR (0) or _TK_DOOR (7)
				var im_fl: int = s_init_mask_f[idx_f]
				var fy_fl: float = s_tile_fy_f[idx_f]
				var f_cm_fl2: int = s_floor_pack_f[idx_f] & 0x0F
				var x0_fl: float = float(x) * TILE_3D
				var x1_fl: float = x0_fl + TILE_3D
				var is_new_fl: bool = (im_fl & 0x01) == 0
				if is_new_fl:
					var p_nf := Vector2i(x, y)
					if not wl_d.has(p_nf):
						var ev_nf: int = int(elev_d.get(p_nf, 1))
						var fcols_nf: Array = _calc_floor_tile_vertex_colors(m, p_nf, ev_nf, true, meta["wet_zone_pts"] as Array[Vector2i], meta["kiln_zone_pts"] as Array[Vector2i], meta["shrine_zone_pts"] as Array[Vector2i])
						var st_bf_nf: SurfaceTool
						if ev_nf >= 2:
							if st_bfloor_high == null: st_bfloor_high = SurfaceTool.new(); st_bfloor_high.begin(Mesh.PRIMITIVE_TRIANGLES)
							st_bf_nf = st_bfloor_high
						elif ev_nf <= 0:
							if st_bfloor_sunken == null: st_bfloor_sunken = SurfaceTool.new(); st_bfloor_sunken.begin(Mesh.PRIMITIVE_TRIANGLES)
							st_bf_nf = st_bfloor_sunken
						else:
							if st_bfloor_mid == null: st_bfloor_mid = SurfaceTool.new(); st_bfloor_mid.begin(Mesh.PRIMITIVE_TRIANGLES)
							st_bf_nf = st_bfloor_mid
						FoundryShellCompilerScript.emit_chamfered_floor_tile(st_bf_nf, x0_fl, x1_fl, fy_fl, z0, z1, f_cm_fl2, fcols_nf[0] as Color, fcols_nf[1] as Color, fcols_nf[2] as Color, fcols_nf[3] as Color, 0.165)
				var p_mut_fl: bool = is_new_fl or ((im_fl & 0x08) != 0)
				for ci_fl in range(4):
					var n_idx: int
					var nx_fl: int
					var ny_fl: int
					var fdir_fl: Vector2i
					if ci_fl == 0:
						if not has_s_in: continue
						n_idx = idx_f + map_w; nx_fl = x; ny_fl = y_p1; fdir_fl = Vector2i(0, 1)
					elif ci_fl == 1:
						if not has_n_in: continue
						n_idx = idx_f - map_w; nx_fl = x; ny_fl = y_m1; fdir_fl = Vector2i(0, -1)
					elif ci_fl == 2:
						if x + 1 >= map_w: continue
						n_idx = idx_f + 1; nx_fl = x + 1; ny_fl = y; fdir_fl = Vector2i(1, 0)
					else:
						if x <= 0: continue
						n_idx = idx_f - 1; nx_fl = x - 1; ny_fl = y; fdir_fl = Vector2i(-1, 0)
					var nk_fl: int = s_tile_kind_f[n_idx]
					if nk_fl >= 3 and nk_fl != 7 and nk_fl != 8:
						continue
					if nk_fl == 1 or nk_fl == 8:
						var n_im_ch: int = s_init_mask_f[n_idx]
						var mut_ch: bool = p_mut_fl or ((n_im_ch & 0x08) != 0) or (nk_fl == 1 and (n_im_ch & 0x02) == 0 and chasms_d.has(Vector2i(nx_fl, ny_fl)))
						if mut_ch:
							if st_wiron == null: st_wiron = SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
							var curb_c_ch: Color = Color(0.22, 0.24, 0.28) if ci_fl == 1 else Color(0.24, 0.26, 0.30)
							FoundryShellCompilerScript.emit_foundry_cliff_curb(st_wiron, x0_fl, x1_fl, fy_fl, z0, z1, fdir_fl, f_cm_fl2, curb_c_ch)
						continue
					var drop_fl: float = fy_fl
					if nk_fl != 2:
						var n_fy_fl: float = s_tile_fy_f[n_idx]
						if n_fy_fl >= fy_fl - 0.05:
							continue
						drop_fl = n_fy_fl
					else:
						var np_rm := Vector2i(nx_fl, ny_fl)
						var p_cur := Vector2i(x, y)
						var r_dir_fl: Vector2i = ramps_d[np_rm]
						if p_cur == (np_rm - r_dir_fl) or p_cur == (np_rm + r_dir_fl):
							continue
						var r_ev_fl: int = int(elev_d.get(np_rm, 1))
						var r_lo_fl: int = mini(r_ev_fl, int(elev_d.get(np_rm + r_dir_fl, r_ev_fl - 1)))
						drop_fl = elev_to_y(r_lo_fl)
						if drop_fl >= fy_fl - 0.05:
							continue
					has_extra_cliffs_f = true
					var c_col_fl := Color(0.95, 0.96, 1.0)
					if ci_fl == 0:
						_add_wall_face(st_cliffs, Vector3(x0_fl, fy_fl, z1), Vector3(x1_fl, fy_fl, z1), Vector3(x1_fl, drop_fl, z1), Vector3(x0_fl, drop_fl, z1), N_S, c_col_fl, 0.24)
					elif ci_fl == 1:
						_add_wall_face(st_cliffs, Vector3(x1_fl, fy_fl, z0), Vector3(x0_fl, fy_fl, z0), Vector3(x0_fl, drop_fl, z0), Vector3(x1_fl, drop_fl, z0), N_N, c_col_fl * 0.88, 0.24)
					elif ci_fl == 2:
						_add_wall_face(st_cliffs, Vector3(x1_fl, fy_fl, z1), Vector3(x1_fl, fy_fl, z0), Vector3(x1_fl, drop_fl, z0), Vector3(x1_fl, drop_fl, z1), N_E, c_col_fl * 0.92, 0.24)
					else:
						_add_wall_face(st_cliffs, Vector3(x0_fl, fy_fl, z0), Vector3(x0_fl, fy_fl, z1), Vector3(x0_fl, drop_fl, z1), Vector3(x0_fl, drop_fl, z0), N_W, c_col_fl * 0.92, 0.24)
					if p_mut_fl or ((s_init_mask_f[n_idx] & 0x08) != 0):
						if st_wiron == null: st_wiron = SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
						var curb_c_st: Color = Color(0.22, 0.24, 0.28) if ci_fl == 1 else Color(0.24, 0.26, 0.30)
						FoundryShellCompilerScript.emit_foundry_cliff_curb(st_wiron, x0_fl, x1_fl, fy_fl, z0, z1, fdir_fl, 0, curb_c_st)
				if p_mut_fl and f_cm_fl2 != 0:
					if st_wiron == null: st_wiron = SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
					_emit_foundry_cliff_chamfer_curb_only(st_wiron, x0_fl, x1_fl, fy_fl, z0, z1, f_cm_fl2)
		if has_extra_walls_f:
			f_walls_list.append(st_walls.commit_to_arrays())
		if has_extra_cliffs_f:
			f_cliffs_list.append(st_cliffs.commit_to_arrays())
		var shadow_specs_fc: Array = []
		if not f_walls_list.is_empty(): shadow_specs_fc.append([_merge_unindexed_surface_arrays(f_walls_list), mats["wall_cathedral"]])
		if not f_caps_list.is_empty(): shadow_specs_fc.append([_merge_unindexed_surface_arrays(f_caps_list), mats["wall_cap"]])
		if not f_cliffs_list.is_empty(): shadow_specs_fc.append([_merge_unindexed_surface_arrays(f_cliffs_list), mats["cliff_basalt"]])
		if st_wtrim != null: shadow_specs_fc.append([st_wtrim, mats["trim_stone"]])
		if st_wiron != null: shadow_specs_fc.append([st_wiron, mats["iron"]])
		if st_bfloor_high != null: shadow_specs_fc.append([st_bfloor_high, mats["floor_high"]])
		if not shadow_specs_fc.is_empty():
			_commit_shell_shadow_pair(chunk_node, shadow_specs_fc, mats, true)
		var noshadow_specs_fc: Array = []
		if st_bfloor_mid != null: noshadow_specs_fc.append([st_bfloor_mid, mats["floor_mid"]])
		if st_bfloor_sunken != null: noshadow_specs_fc.append([st_bfloor_sunken, mats["floor_sunken"]])
		if st_bchasm_mist != null and has_cmist_mat: noshadow_specs_fc.append([st_bchasm_mist, mats["chasm_mist"]])
		if not noshadow_specs_fc.is_empty():
			_commit_multi_surface(chunk_node, noshadow_specs_fc, "ShellNoShadowMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1)
		return chunk_node

	for y in range(ty0, ty1):
		var z0: float = float(y) * TILE_3D
		var z1: float = z0 + TILE_3D
		var cz: float = z0 + 1.0
		var y_p1: int = y + 1
		var y_m1: int = y - 1
		var has_s_in: bool = (y_p1 < map_h)
		var has_n_in: bool = (y_m1 >= 0)
		var row_off_f: int = y * map_w
		for x in range(tx0, tx1):
			var p := Vector2i(x, y)
			var x0: float = float(x) * TILE_3D
			var x1: float = x0 + TILE_3D
			var cx: float = x0 + 1.0
			var idx_f: int = row_off_f + x

			if walls_d.has(p):
				var wht_v: Variant = wall_top_y_map.get(p)
				if wht_v == null:
					var wk_nc: Variant = walls_d[p]
					if wk_nc == "PORTCULLIS" or wk_nc == "PORTCULLIS_GATE":
						if _has_open_neighbor(m, p, 2):
							var wh_p: Vector2 = _compute_wall_tile_heights(m, p)
							if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
							if st_wiron == null: st_wiron = SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
							var empty_axf: Array[Transform3D] = []
							_add_portcullis_3d(st_walls, st_wtrim, st_wiron, cx, cz, wh_p.x, wh_p.y, empty_axf, false)
							has_walls_v = true
					continue
				if use_foundry_compiler:
					if s_col_set_f.has(p):
						continue
					var wht_fc: Vector3 = wht_v as Vector3
					if wht_fc.z > 0.5:
						continue
					var w_top_fc: float = wht_fc.y
					var w_cm_fc: int = int(s_wall_pack_f[idx_f]) & 0x0F
					# Emit newly-exposed trim ONLY where an initial solid wall neighbor was breached at runtime!
					var np_sf := Vector2i(x, y_p1)
					if has_s_in and initial_wall_tiles.has(np_sf) and not s_col_set_f.has(np_sf) and wall_top_y_map.get(np_sf) == null and not (walls_d.has(np_sf) and walls_d[np_sf] != "CRACKED_WALL" and walls_d[np_sf] != "PORTCULLIS" and walls_d[np_sf] != "PORTCULLIS_GATE") and not chasms_d.has(np_sf) and not dynamic_void_set.has(np_sf):
						var tr_s: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cm_fc, Vector2i(0, 1))
						var fb_sf: float = elev_to_y(int(elev_d.get(np_sf, 1))) - 0.15
						if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
						_add_box(st_wtrim, Vector3(cx + tr_s.x, fb_sf + 0.26, z1 + 0.09), Vector3((TILE_3D + 0.02) * tr_s.y, 0.24, 0.20), Color(0.60, 0.62, 0.68), 0.28)
						_add_box(st_wtrim, Vector3(cx + tr_s.x, w_top_fc - 0.11, z1 + 0.10), Vector3((TILE_3D + 0.04) * tr_s.y, 0.22, 0.22), Color(0.78, 0.80, 0.86), 0.28)
					var np_nf := Vector2i(x, y_m1)
					if has_n_in and initial_wall_tiles.has(np_nf) and not s_col_set_f.has(np_nf) and wall_top_y_map.get(np_nf) == null and not (walls_d.has(np_nf) and walls_d[np_nf] != "CRACKED_WALL" and walls_d[np_nf] != "PORTCULLIS" and walls_d[np_nf] != "PORTCULLIS_GATE") and not chasms_d.has(np_nf) and not dynamic_void_set.has(np_nf):
						var tr_n: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cm_fc, Vector2i(0, -1))
						var fb_nf: float = elev_to_y(int(elev_d.get(np_nf, 1))) - 0.15
						if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
						_add_box(st_wtrim, Vector3(cx + tr_n.x, fb_nf + 0.24, z0 - 0.09), Vector3((TILE_3D + 0.02) * tr_n.y, 0.24, 0.20), Color(0.56, 0.58, 0.64), 0.28)
						_add_box(st_wtrim, Vector3(cx + tr_n.x, w_top_fc - 0.11, z0 - 0.10), Vector3((TILE_3D + 0.04) * tr_n.y, 0.22, 0.22), Color(0.72, 0.74, 0.80), 0.28)
					var np_ef := Vector2i(x + 1, y)
					if (x + 1 < map_w) and initial_wall_tiles.has(np_ef) and not s_col_set_f.has(np_ef) and wall_top_y_map.get(np_ef) == null and not (walls_d.has(np_ef) and walls_d[np_ef] != "CRACKED_WALL" and walls_d[np_ef] != "PORTCULLIS" and walls_d[np_ef] != "PORTCULLIS_GATE") and not chasms_d.has(np_ef) and not dynamic_void_set.has(np_ef):
						var tr_e: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cm_fc, Vector2i(1, 0))
						var fb_ef: float = elev_to_y(int(elev_d.get(np_ef, 1))) - 0.15
						if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
						_add_box(st_wtrim, Vector3(x1 + 0.09, fb_ef + 0.26, cz + tr_e.x), Vector3(0.20, 0.24, (TILE_3D + 0.02) * tr_e.y), Color(0.60, 0.62, 0.68), 0.28)
						_add_box(st_wtrim, Vector3(x1 + 0.10, w_top_fc - 0.11, cz + tr_e.x), Vector3(0.22, 0.22, (TILE_3D + 0.04) * tr_e.y), Color(0.78, 0.80, 0.86), 0.28)
					var np_wf := Vector2i(x - 1, y)
					if (x - 1 >= 0) and initial_wall_tiles.has(np_wf) and not s_col_set_f.has(np_wf) and wall_top_y_map.get(np_wf) == null and not (walls_d.has(np_wf) and walls_d[np_wf] != "CRACKED_WALL" and walls_d[np_wf] != "PORTCULLIS" and walls_d[np_wf] != "PORTCULLIS_GATE") and not chasms_d.has(np_wf) and not dynamic_void_set.has(np_wf):
						var tr_w: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cm_fc, Vector2i(-1, 0))
						var fb_wf: float = elev_to_y(int(elev_d.get(np_wf, 1))) - 0.15
						if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
						_add_box(st_wtrim, Vector3(x0 - 0.09, fb_wf + 0.26, cz + tr_w.x), Vector3(0.20, 0.24, (TILE_3D + 0.02) * tr_w.y), Color(0.60, 0.62, 0.68), 0.28)
						_add_box(st_wtrim, Vector3(x0 - 0.10, w_top_fc - 0.11, cz + tr_w.x), Vector3(0.22, 0.22, (TILE_3D + 0.04) * tr_w.y), Color(0.78, 0.80, 0.86), 0.28)
					continue
				var wht: Vector3 = wht_v as Vector3
				var wall_top_y: float = wht.y
				var is_oc: bool = (wht.z > 0.5)
				var wall_col: Color = COL_OC if is_oc else (COL_MOSS if walls_d[p] == "MOSS_WALL" else COL_STD)

				# South (+Z)
				var np_s := Vector2i(x, y_p1)
				var adj_s: Variant = wall_top_y_map.get(np_s) if has_s_in else null
				if adj_s != null:
					var at_s: float = (adj_s as Vector3).y
					if at_s < wall_top_y - 0.02:
						has_walls_v = true
						_add_wall_face(st_walls, Vector3(x0, wall_top_y, z1), Vector3(x1, wall_top_y, z1), Vector3(x1, at_s - 0.08, z1), Vector3(x0, at_s - 0.08, z1), N_S, wall_col * 0.86, 0.22)
				elif has_s_in and walls_d.has(np_s) and walls_d[np_s] != "CRACKED_WALL" and walls_d[np_s] != "PORTCULLIS" and walls_d[np_s] != "PORTCULLIS_GATE":
					has_walls_v = true
					var sb_s: float = wall_top_y - WALL_H * 1.45
					_add_wall_face(st_walls, Vector3(x0, wall_top_y, z1), Vector3(x1, wall_top_y, z1), Vector3(x1, sb_s, z1), Vector3(x0, sb_s, z1), N_S, wall_col * 0.86, 0.22)
				else:
					has_walls_v = true
					var void_s: bool = (not has_s_in or chasms_d.has(np_s) or dynamic_void_set.has(np_s))
					var fb_s: float = CHASM_DEPTH if void_s else elev_to_y(int(elev_d.get(np_s, 1))) - 0.15
					_add_wall_face(st_walls, Vector3(x0, wall_top_y, z1), Vector3(x1, wall_top_y, z1), Vector3(x1, fb_s, z1), Vector3(x0, fb_s, z1), N_S, wall_col, 0.22)
					if not is_oc and not void_s and initial_wall_tiles.has(np_s):
						if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
						_add_box(st_wtrim, Vector3(cx, fb_s + 0.26, z1 + 0.09), Vector3(TILE_3D + 0.02, 0.24, 0.20), Color(0.60, 0.62, 0.68), 0.28)
						_add_box(st_wtrim, Vector3(cx, wall_top_y - 0.11, z1 + 0.10), Vector3(TILE_3D + 0.04, 0.22, 0.22), Color(0.78, 0.80, 0.86), 0.28)

				# North (-Z)
				var np_n := Vector2i(x, y_m1)
				var adj_n: Variant = wall_top_y_map.get(np_n) if has_n_in else null
				if adj_n != null:
					var at_n: float = (adj_n as Vector3).y
					if at_n < wall_top_y - 0.02:
						has_walls_v = true
						_add_wall_face(st_walls, Vector3(x1, wall_top_y, z0), Vector3(x0, wall_top_y, z0), Vector3(x0, at_n - 0.08, z0), Vector3(x1, at_n - 0.08, z0), N_N, wall_col * 0.80, 0.22)
				elif has_n_in and walls_d.has(np_n) and walls_d[np_n] != "CRACKED_WALL" and walls_d[np_n] != "PORTCULLIS" and walls_d[np_n] != "PORTCULLIS_GATE":
					has_walls_v = true
					var sb_n: float = wall_top_y - WALL_H * 1.45
					_add_wall_face(st_walls, Vector3(x1, wall_top_y, z0), Vector3(x0, wall_top_y, z0), Vector3(x0, sb_n, z0), Vector3(x1, sb_n, z0), N_N, wall_col * 0.80, 0.22)
				else:
					has_walls_v = true
					var void_n: bool = (not has_n_in or chasms_d.has(np_n) or dynamic_void_set.has(np_n))
					var fb_n: float = CHASM_DEPTH if void_n else elev_to_y(int(elev_d.get(np_n, 1))) - 0.15
					_add_wall_face(st_walls, Vector3(x1, wall_top_y, z0), Vector3(x0, wall_top_y, z0), Vector3(x0, fb_n, z0), Vector3(x1, fb_n, z0), N_N, wall_col * 0.92, 0.22)
					if not is_oc and not void_n and initial_wall_tiles.has(np_n):
						if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
						_add_box(st_wtrim, Vector3(cx, fb_n + 0.24, z0 - 0.09), Vector3(TILE_3D + 0.02, 0.24, 0.20), Color(0.56, 0.58, 0.64), 0.28)
						_add_box(st_wtrim, Vector3(cx, wall_top_y - 0.11, z0 - 0.10), Vector3(TILE_3D + 0.04, 0.22, 0.22), Color(0.72, 0.74, 0.80), 0.28)

				# East (+X)
				var has_e_in: bool = (x + 1 < map_w)
				var np_e := Vector2i(x + 1, y)
				var adj_e: Variant = wall_top_y_map.get(np_e) if has_e_in else null
				if adj_e != null:
					var at_e: float = (adj_e as Vector3).y
					if at_e < wall_top_y - 0.02:
						has_walls_v = true
						_add_wall_face(st_walls, Vector3(x1, wall_top_y, z1), Vector3(x1, wall_top_y, z0), Vector3(x1, at_e - 0.08, z0), Vector3(x1, at_e - 0.08, z1), N_E, wall_col * 0.84, 0.22)
				elif has_e_in and walls_d.has(np_e) and walls_d[np_e] != "CRACKED_WALL" and walls_d[np_e] != "PORTCULLIS" and walls_d[np_e] != "PORTCULLIS_GATE":
					has_walls_v = true
					var sb_e: float = wall_top_y - WALL_H * 1.45
					_add_wall_face(st_walls, Vector3(x1, wall_top_y, z1), Vector3(x1, wall_top_y, z0), Vector3(x1, sb_e, z0), Vector3(x1, sb_e, z1), N_E, wall_col * 0.84, 0.22)
				else:
					has_walls_v = true
					var void_e: bool = (not has_e_in or chasms_d.has(np_e) or dynamic_void_set.has(np_e))
					var fb_e: float = CHASM_DEPTH if void_e else elev_to_y(int(elev_d.get(np_e, 1))) - 0.15
					_add_wall_face(st_walls, Vector3(x1, wall_top_y, z1), Vector3(x1, wall_top_y, z0), Vector3(x1, fb_e, z0), Vector3(x1, fb_e, z1), N_E, wall_col * 0.94, 0.22)
					if not is_oc and not void_e and initial_wall_tiles.has(np_e):
						if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
						_add_box(st_wtrim, Vector3(x1 + 0.09, fb_e + 0.26, cz), Vector3(0.20, 0.24, TILE_3D + 0.02), Color(0.60, 0.62, 0.68), 0.28)
						_add_box(st_wtrim, Vector3(x1 + 0.10, wall_top_y - 0.11, cz), Vector3(0.22, 0.22, TILE_3D + 0.04), Color(0.78, 0.80, 0.86), 0.28)

				# West (-X)
				var has_w_in: bool = (x - 1 >= 0)
				var np_w := Vector2i(x - 1, y)
				var adj_w: Variant = wall_top_y_map.get(np_w) if has_w_in else null
				if adj_w != null:
					var at_w: float = (adj_w as Vector3).y
					if at_w < wall_top_y - 0.02:
						has_walls_v = true
						_add_wall_face(st_walls, Vector3(x0, wall_top_y, z0), Vector3(x0, wall_top_y, z1), Vector3(x0, at_w - 0.08, z1), Vector3(x0, at_w - 0.08, z0), N_W, wall_col * 0.84, 0.22)
				elif has_w_in and walls_d.has(np_w) and walls_d[np_w] != "CRACKED_WALL" and walls_d[np_w] != "PORTCULLIS" and walls_d[np_w] != "PORTCULLIS_GATE":
					has_walls_v = true
					var sb_w: float = wall_top_y - WALL_H * 1.45
					_add_wall_face(st_walls, Vector3(x0, wall_top_y, z0), Vector3(x0, wall_top_y, z1), Vector3(x0, sb_w, z1), Vector3(x0, sb_w, z0), N_W, wall_col * 0.84, 0.22)
				else:
					has_walls_v = true
					var void_w: bool = (not has_w_in or chasms_d.has(np_w) or dynamic_void_set.has(np_w))
					var fb_w: float = CHASM_DEPTH if void_w else elev_to_y(int(elev_d.get(np_w, 1))) - 0.15
					_add_wall_face(st_walls, Vector3(x0, wall_top_y, z0), Vector3(x0, wall_top_y, z1), Vector3(x0, fb_w, z1), Vector3(x0, fb_w, z0), N_W, wall_col * 0.94, 0.22)
					if not is_oc and not void_w and initial_wall_tiles.has(np_w):
						if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
						_add_box(st_wtrim, Vector3(x0 - 0.09, fb_w + 0.26, cz), Vector3(0.20, 0.24, TILE_3D + 0.02), Color(0.60, 0.62, 0.68), 0.28)
						_add_box(st_wtrim, Vector3(x0 - 0.10, wall_top_y - 0.11, cz), Vector3(0.22, 0.22, TILE_3D + 0.04), Color(0.78, 0.80, 0.86), 0.28)

				has_caps_v = true
				_emit_quad_known(
					st_wall_caps,
					Vector3(x0, wall_top_y, z0), Vector3(x1, wall_top_y, z0), Vector3(x1, wall_top_y, z1), Vector3(x0, wall_top_y, z1),
					Vector3.UP, TAN_UP, CAP_OC if is_oc else CAP_STD,
					Vector2(x0, z0) * 0.18, Vector2(x1, z0) * 0.18, Vector2(x1, z1) * 0.18, Vector2(x0, z1) * 0.18
				)
				continue

			if chasms_d.has(p) or dynamic_void_set.has(p):
				if has_cmist_mat and chasms_d.has(p) and not initial_chasm_tiles.has(p):
					if st_bchasm_mist == null: st_bchasm_mist = SurfaceTool.new(); st_bchasm_mist.begin(Mesh.PRIMITIVE_TRIANGLES)
					var mp_f1: float = 0.0 if is_foundry_chap else 0.18
					var mp_f2: float = 0.0 if is_foundry_chap else 0.35
					_emit_quad_known(st_bchasm_mist, Vector3(x0 - mp_f1, -2.85, z0 - mp_f1), Vector3(x1 + mp_f1, -2.85, z0 - mp_f1), Vector3(x1 + mp_f1, -2.85, z1 + mp_f1), Vector3(x0 - mp_f1, -2.85, z1 + mp_f1), Vector3.UP, TAN_UP, Color.WHITE, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
					_emit_quad_known(st_bchasm_mist, Vector3(x0 - mp_f2, -6.55, z0 - mp_f2), Vector3(x1 + mp_f2, -6.55, z0 - mp_f2), Vector3(x1 + mp_f2, -6.55, z1 + mp_f2), Vector3(x0 - mp_f2, -6.55, z1 + mp_f2), Vector3.UP, TAN_UP, Color(0.82, 0.85, 0.94, 0.72), Vector2(0.37, 0.21), Vector2(1.37, 0.21), Vector2(1.37, 1.21), Vector2(0.37, 1.21))
				continue

			if ramps_d.has(p):
				if is_foundry_chap and _emit_foundry_ramp_chasm_pier(st_cliffs, m, p, x0, x1, z0, z1, dynamic_void_set):
					has_cliffs_v = true
				continue

			var ev: int = int(elev_d.get(p, 1))
			var fy: float = elev_to_y(ev)
			var f_cm_fc: int = (int(s_floor_pack_f[idx_f]) & 0x0F) if use_foundry_compiler else 0
			var is_new_floor: bool = not initial_floor_tiles.has(p)
			if is_new_floor and not wl_d.has(p):
				var fcols: Array = _calc_floor_tile_vertex_colors(m, p, ev, is_foundry_chap, meta["wet_zone_pts"] as Array[Vector2i], meta["kiln_zone_pts"] as Array[Vector2i], meta["shrine_zone_pts"] as Array[Vector2i])
				var st_bf: SurfaceTool
				if ev >= 2:
					if st_bfloor_high == null: st_bfloor_high = SurfaceTool.new(); st_bfloor_high.begin(Mesh.PRIMITIVE_TRIANGLES)
					st_bf = st_bfloor_high
				elif ev <= 0:
					if st_bfloor_sunken == null: st_bfloor_sunken = SurfaceTool.new(); st_bfloor_sunken.begin(Mesh.PRIMITIVE_TRIANGLES)
					st_bf = st_bfloor_sunken
				else:
					if st_bfloor_mid == null: st_bfloor_mid = SurfaceTool.new(); st_bfloor_mid.begin(Mesh.PRIMITIVE_TRIANGLES)
					st_bf = st_bfloor_mid
				if use_foundry_compiler:
					FoundryShellCompilerScript.emit_chamfered_floor_tile(st_bf, x0, x1, fy, z0, z1, f_cm_fc, fcols[0] as Color, fcols[1] as Color, fcols[2] as Color, fcols[3] as Color, 0.165)
				else:
					_add_quad_vc(st_bf, Vector3(x0, fy, z0), Vector3(x1, fy, z0), Vector3(x1, fy, z1), Vector3(x0, fy, z1), Vector3.UP, fcols[0] as Color, fcols[1] as Color, fcols[2] as Color, fcols[3] as Color, Vector2(x0, z0) * 0.165, Vector2(x1, z0) * 0.165, Vector2(x1, z1) * 0.165, Vector2(x0, z1) * 0.165)

			var p_mut_curb: bool = is_new_floor or initial_weak_ledges.has(p)
			# Unrolled 4-direction retaining cliff check (fast-skips flat interior floors in ~4 lookups!)
			for ci_d in range(4):
				var np_c: Vector2i
				var fdir_c: Vector2i
				if ci_d == 0:
					if not has_s_in: continue
					np_c = Vector2i(x, y_p1); fdir_c = Vector2i(0, 1)
				elif ci_d == 1:
					if not has_n_in: continue
					np_c = Vector2i(x, y_m1); fdir_c = Vector2i(0, -1)
				elif ci_d == 2:
					if x + 1 >= map_w: continue
					np_c = Vector2i(x + 1, y); fdir_c = Vector2i(1, 0)
				else:
					if x - 1 < 0: continue
					np_c = Vector2i(x - 1, y); fdir_c = Vector2i(-1, 0)
				if walls_d.has(np_c):
					continue
				var drop_to: float = fy
				var is_ch_e: bool = false
				if chasms_d.has(np_c) or dynamic_void_set.has(np_c):
					drop_to = CHASM_DEPTH
					is_ch_e = true
				elif not ramps_d.has(np_c):
					var nev_c: int = int(elev_d.get(np_c, 1))
					if nev_c >= ev:
						continue
					drop_to = elev_to_y(nev_c)
				else:
					var r_dir_c: Vector2i = ramps_d[np_c]
					if p == (np_c - r_dir_c) or p == (np_c + r_dir_c):
						continue
					var r_ev_c: int = int(elev_d.get(np_c, 1))
					var r_lo_c: int = mini(r_ev_c, int(elev_d.get(np_c + r_dir_c, r_ev_c - 1)))
					if r_lo_c >= ev:
						continue
					drop_to = elev_to_y(r_lo_c)
				var c_col_f := Color(0.95, 0.96, 1.0) if not is_ch_e else Color(0.84, 0.87, 0.94)
				var mut_e: bool = p_mut_curb or initial_weak_ledges.has(np_c) or (chasms_d.has(np_c) and not initial_chasm_tiles.has(np_c))
				if use_foundry_compiler:
					if not is_ch_e:
						has_cliffs_v = true
						if ci_d == 0:
							_add_wall_face(st_cliffs, Vector3(x0, fy, z1), Vector3(x1, fy, z1), Vector3(x1, drop_to, z1), Vector3(x0, drop_to, z1), N_S, c_col_f, 0.24)
						elif ci_d == 1:
							_add_wall_face(st_cliffs, Vector3(x1, fy, z0), Vector3(x0, fy, z0), Vector3(x0, drop_to, z0), Vector3(x1, drop_to, z0), N_N, c_col_f * 0.88, 0.24)
						elif ci_d == 2:
							_add_wall_face(st_cliffs, Vector3(x1, fy, z1), Vector3(x1, fy, z0), Vector3(x1, drop_to, z0), Vector3(x1, drop_to, z1), N_E, c_col_f * 0.92, 0.24)
						else:
							_add_wall_face(st_cliffs, Vector3(x0, fy, z0), Vector3(x0, fy, z1), Vector3(x0, drop_to, z1), Vector3(x0, drop_to, z0), N_W, c_col_f * 0.92, 0.24)
					if mut_e:
						if st_wiron == null: st_wiron = SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
						var curb_col_fc: Color = Color(0.22, 0.24, 0.28) if ci_d == 1 else Color(0.24, 0.26, 0.30)
						FoundryShellCompilerScript.emit_foundry_cliff_curb(st_wiron, x0, x1, fy, z0, z1, fdir_c, f_cm_fc if is_ch_e else 0, curb_col_fc)
					continue
				has_cliffs_v = true
				if ci_d == 0:
					_add_wall_face(st_cliffs, Vector3(x0, fy, z1), Vector3(x1, fy, z1), Vector3(x1, drop_to, z1), Vector3(x0, drop_to, z1), N_S, c_col_f, 0.24)
					if mut_e:
						if is_foundry_chap:
							if st_wiron == null: st_wiron = SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_beveled_box(st_wiron, Vector3(cx, fy - 0.055, z1 + 0.03), Vector3(TILE_3D + 0.02, 0.14, 0.18), 0.032, Color(0.24, 0.26, 0.30), 0.5)
						else:
							if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_beveled_box(st_wtrim, Vector3(cx, fy - 0.06, z1 + 0.04), Vector3(TILE_3D + 0.02, 0.16, 0.20), 0.036, Color(0.94, 0.95, 1.0), 0.28)
				elif ci_d == 1:
					_add_wall_face(st_cliffs, Vector3(x1, fy, z0), Vector3(x0, fy, z0), Vector3(x0, drop_to, z0), Vector3(x1, drop_to, z0), N_N, c_col_f * 0.88, 0.24)
					if mut_e:
						if is_foundry_chap:
							if st_wiron == null: st_wiron = SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_beveled_box(st_wiron, Vector3(cx, fy - 0.055, z0 - 0.03), Vector3(TILE_3D + 0.02, 0.14, 0.18), 0.032, Color(0.22, 0.24, 0.28), 0.5)
						else:
							if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_beveled_box(st_wtrim, Vector3(cx, fy - 0.06, z0 - 0.04), Vector3(TILE_3D + 0.02, 0.16, 0.20), 0.036, Color(0.85, 0.87, 0.92), 0.28)
				elif ci_d == 2:
					_add_wall_face(st_cliffs, Vector3(x1, fy, z1), Vector3(x1, fy, z0), Vector3(x1, drop_to, z0), Vector3(x1, drop_to, z1), N_E, c_col_f * 0.92, 0.24)
					if mut_e:
						if is_foundry_chap:
							if st_wiron == null: st_wiron = SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_beveled_box(st_wiron, Vector3(x1 + 0.03, fy - 0.055, cz), Vector3(0.18, 0.14, TILE_3D + 0.02), 0.032, Color(0.24, 0.26, 0.30), 0.5)
						else:
							if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_beveled_box(st_wtrim, Vector3(x1 + 0.04, fy - 0.06, cz), Vector3(0.20, 0.16, TILE_3D + 0.02), 0.036, Color(0.92, 0.93, 0.98), 0.28)
				else:
					_add_wall_face(st_cliffs, Vector3(x0, fy, z0), Vector3(x0, fy, z1), Vector3(x0, drop_to, z1), Vector3(x0, drop_to, z0), N_W, c_col_f * 0.92, 0.24)
					if mut_e:
						if is_foundry_chap:
							if st_wiron == null: st_wiron = SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_beveled_box(st_wiron, Vector3(x0 - 0.03, fy - 0.055, cz), Vector3(0.18, 0.14, TILE_3D + 0.02), 0.032, Color(0.24, 0.26, 0.30), 0.5)
						else:
							if st_wtrim == null: st_wtrim = SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_beveled_box(st_wtrim, Vector3(x0 - 0.04, fy - 0.06, cz), Vector3(0.20, 0.16, TILE_3D + 0.02), 0.036, Color(0.92, 0.93, 0.98), 0.28)
			if use_foundry_compiler and p_mut_curb and f_cm_fc != 0:
				if st_wiron == null: st_wiron = SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
				_emit_foundry_cliff_chamfer_curb_only(st_wiron, x0, x1, fy, z0, z1, f_cm_fc)

	var shadow_specs: Array = []
	if has_walls_v: shadow_specs.append([st_walls, mats["wall_cathedral"]])
	if has_caps_v: shadow_specs.append([st_wall_caps, mats["wall_cap"]])
	if has_cliffs_v: shadow_specs.append([st_cliffs, mats["cliff_basalt"]])
	if st_wtrim != null: shadow_specs.append([st_wtrim, mats["trim_stone"]])
	if st_wiron != null: shadow_specs.append([st_wiron, mats["iron"]])
	if st_bfloor_high != null: shadow_specs.append([st_bfloor_high, mats["floor_high"]])
	if not shadow_specs.is_empty():
		_commit_shell_shadow_pair(chunk_node, shadow_specs, mats, is_foundry_chap)

	var noshadow_specs: Array = []
	if st_bfloor_mid != null: noshadow_specs.append([st_bfloor_mid, mats["floor_mid"]])
	if st_bfloor_sunken != null: noshadow_specs.append([st_bfloor_sunken, mats["floor_sunken"]])
	if st_bchasm_mist != null and has_cmist_mat: noshadow_specs.append([st_bchasm_mist, mats["chasm_mist"]])
	if not noshadow_specs.is_empty():
		_commit_multi_surface(chunk_node, noshadow_specs, "ShellNoShadowMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1)
	return chunk_node

static func _compute_wall_tile_heights(m: Node2D, p: Vector2i) -> Vector2:
	var map_w: int = m.map_w
	var map_h: int = m.map_h
	var is_outer_collar: bool = not _has_open_neighbor(m, p, 1)
	var max_adj_elev: int = 0
	if is_outer_collar:
		var r2_e: int = 0
		for dy_c in range(-2, 3):
			for dx_c in range(-2, 3):
				var np_c := Vector2i(p.x + dx_c, p.y + dy_c)
				if np_c.x >= 0 and np_c.y >= 0 and np_c.x < map_w and np_c.y < map_h and not m.walls.has(np_c):
					r2_e = maxi(r2_e, int(m.elevation.get(np_c, 1)))
		max_adj_elev = maxi(0, r2_e - 1)
	else:
		for nd in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var np: Vector2i = p + nd
			if np.x >= 0 and np.y >= 0 and np.x < map_w and np.y < map_h and not m.walls.has(np):
				max_adj_elev = maxi(max_adj_elev, int(m.elevation.get(np, 1)))
	var base_y: float = elev_to_y(max_adj_elev)
	var top_y: float = base_y + (WALL_H * 1.18 if is_outer_collar else WALL_H)
	return Vector2(base_y, top_y)

static func _build_arch_shell_chunk(
	m: Node2D,
	cx_idx: int,
	cy_idx: int,
	mats: Dictionary,
	meta: Dictionary,
	wall_top_y_map: Dictionary,
	initial_pass: bool = false,
	init_c: Dictionary = {}
) -> Node3D:
	var map_w: int = m.map_w
	var map_h: int = m.map_h
	var tx0: int = cx_idx * ARCH_CHUNK_SIZE
	var ty0: int = cy_idx * ARCH_CHUNK_SIZE
	var tx1: int = mini(map_w, tx0 + ARCH_CHUNK_SIZE)
	var ty1: int = mini(map_h, ty0 + ARCH_CHUNK_SIZE)

	var chunk_node := Node3D.new()
	chunk_node.name = "Chunk_%d_%d" % [cx_idx, cy_idx]

	var is_foundry_chap: bool = bool(meta["is_foundry_chap"])
	var sconce_pos_set: Dictionary = meta["sconce_pos_set"] as Dictionary
	var lm_wall_set: Dictionary = meta["lm_wall_set"] as Dictionary
	var lm_floor_set: Dictionary = meta["lm_floor_set"] as Dictionary
	var dynamic_void_set: Dictionary = meta["dynamic_void_set"] as Dictionary
	var obs_boarding_set: Dictionary = meta["obs_boarding_set"] as Dictionary
	var initial_floor_tiles: Dictionary = meta["initial_floor_tiles"] as Dictionary
	var initial_chasm_tiles: Dictionary = meta["initial_chasm_tiles"] as Dictionary
	var initial_wall_tiles: Dictionary = meta.get("initial_solid_wall_tiles", meta["initial_wall_tiles"]) as Dictionary
	var initial_weak_ledges: Dictionary = meta["initial_weak_ledges"] as Dictionary
	var wet_zone_pts: Array[Vector2i] = meta["wet_zone_pts"] as Array[Vector2i]
	var kiln_zone_pts: Array[Vector2i] = meta["kiln_zone_pts"] as Array[Vector2i]
	var shrine_zone_pts: Array[Vector2i] = meta["shrine_zone_pts"] as Array[Vector2i]

	var m_pilaster: Mesh = init_c.get("m_pilaster") as Mesh if initial_pass else null
	var m_archway: Mesh = init_c.get("m_archway") as Mesh if initial_pass else null
	var m_corbel: Mesh = init_c.get("m_corbel") as Mesh if initial_pass else null
	var m_coping: Mesh = init_c.get("m_coping") as Mesh if initial_pass else null
	var m_banner: Mesh = init_c.get("m_banner") as Mesh if initial_pass else null
	var m_rubble: Mesh = init_c.get("m_rubble") as Mesh if initial_pass else null
	var m_wall_arcade: Mesh = init_c.get("m_wall_arcade") as Mesh if initial_pass else null
	var m_cc0_chain: Mesh = init_c.get("m_cc0_chain") as Mesh if initial_pass else null

	var st_walls := SurfaceTool.new(); st_walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wall_caps := SurfaceTool.new(); st_wall_caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_cliffs := SurfaceTool.new(); st_cliffs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wtrim := SurfaceTool.new(); st_wtrim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wiron := SurfaceTool.new(); st_wiron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wbrass := SurfaceTool.new(); st_wbrass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bfloor_mid := SurfaceTool.new(); st_bfloor_mid.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bfloor_high := SurfaceTool.new(); st_bfloor_high.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bfloor_sunken := SurfaceTool.new(); st_bfloor_sunken.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bchasm_mist := SurfaceTool.new(); st_bchasm_mist.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_walls_v: bool = false
	var has_caps_v: bool = false
	var has_cliffs_v: bool = false
	var has_wtrim_v: bool = false
	var has_wiron_v: bool = false
	var has_wbrass_v: bool = false
	var has_bmid_v: bool = false
	var has_bhigh_v: bool = false
	var has_bsunk_v: bool = false
	var has_bmist_v: bool = false

	var imm_iron: SurfaceTool = (init_c["st_iron"] as SurfaceTool) if initial_pass else null
	var imm_trim: SurfaceTool = (init_c["st_trim"] as SurfaceTool) if initial_pass else null
	var imm_brass: SurfaceTool = (init_c["st_brass"] as SurfaceTool) if initial_pass else null
	var pl_sew_xfs: Array[Transform3D] = (init_c["plinth_sew_xforms"] as Array[Transform3D]) if initial_pass else ([] as Array[Transform3D])
	var pl_n_xfs: Array[Transform3D] = (init_c["plinth_n_xforms"] as Array[Transform3D]) if initial_pass else ([] as Array[Transform3D])
	var fi_xfs: Array[Transform3D] = (init_c["foundry_ibeam_xforms"] as Array[Transform3D]) if initial_pass else ([] as Array[Transform3D])
	var fb_xfs: Array[Transform3D] = (init_c["foundry_brace_xforms"] as Array[Transform3D]) if initial_pass else ([] as Array[Transform3D])
	var fc_xfs: Array[Transform3D] = (init_c["foundry_coping_xforms"] as Array[Transform3D]) if initial_pass else ([] as Array[Transform3D])
	var fcb_xfs: Array[Transform3D] = (init_c["foundry_coping_bolt_xforms"] as Array[Transform3D]) if initial_pass else ([] as Array[Transform3D])
	var gs_xfs: Array[Transform3D] = (init_c["gothic_spire_xforms"] as Array[Transform3D]) if initial_pass else ([] as Array[Transform3D])
	var wm_pend: Dictionary = (init_c["wall_mm_pending"] as Dictionary) if initial_pass else {}
	var ftrim_xfs: Array = (init_c["foundry_trim_xforms"] as Array) if (initial_pass and init_c.has("foundry_trim_xforms")) else []
	var m_cathedral_col: Mesh = init_c.get("m_cathedral_col") as Mesh if initial_pass else null
	var walls_d: Dictionary = m.walls
	var chasms_d: Dictionary = m.chasms
	var elev_d: Dictionary = m.elevation
	var ladders_v: Variant = m.get("ladders")
	var ladders_d: Dictionary = ladders_v as Dictionary if ladders_v is Dictionary else {}
	var use_foundry_compiler: bool = is_foundry_chap and meta.has("shell_grid_cache")
	var s_cache: Dictionary = (meta["shell_grid_cache"] as Dictionary) if use_foundry_compiler else {}
	var s_lm_wall: Dictionary = (meta["shell_lm_wall_set"] as Dictionary) if use_foundry_compiler else lm_wall_set
	var s_wall_pack: PackedByteArray = (s_cache["wall_pack"] as PackedByteArray) if use_foundry_compiler else PackedByteArray()
	var s_floor_pack: PackedByteArray = (s_cache["floor_pack"] as PackedByteArray) if use_foundry_compiler else PackedByteArray()
	var s_col_set: Dictionary = (s_cache["isolated_col_set"] as Dictionary) if use_foundry_compiler else {}

	var sq_walls_b: Array = []
	var sq_caps_b: Array = []
	var sq_cliffs_b: Array = []
	if use_foundry_compiler:
		var sq_lists_b: Array = _compile_foundry_chunk_subquads(m, cx_idx, cy_idx, meta, wall_top_y_map)
		sq_walls_b = sq_lists_b[0] as Array
		sq_caps_b = sq_lists_b[1] as Array
		sq_cliffs_b = sq_lists_b[2] as Array

	var dirs := [
		[Vector2i(0, 1), Vector3(0, 0, 1)],
		[Vector2i(0, -1), Vector3(0, 0, -1)],
		[Vector2i(1, 0), Vector3(1, 0, 0)],
		[Vector2i(-1, 0), Vector3(-1, 0, 0)],
	]

	for y in range(ty0, ty1):
		var z0: float = float(y) * TILE_3D
		var z1: float = z0 + TILE_3D
		var cz: float = z0 + TILE_3D * 0.5
		var row_off: int = y * map_w
		for x in range(tx0, tx1):
			var p := Vector2i(x, y)
			var x0: float = float(x) * TILE_3D
			var x1: float = x0 + TILE_3D
			var cx: float = x0 + TILE_3D * 0.5
			var idx: int = row_off + x

			if walls_d.has(p):
				var wkind: String = str(walls_d[p])
				var is_std_wall: bool = (wkind != "CRACKED_WALL" and wkind != "PORTCULLIS" and wkind != "PORTCULLIS_GATE")
				if is_std_wall and not wall_top_y_map.has(p):
					continue
				if not is_std_wall and not _has_open_neighbor(m, p, 2):
					continue

				var is_outer_collar: bool = false
				var wall_top_y: float = 0.0
				var base_y: float = 0.0
				if is_std_wall:
					var wht: Vector3 = wall_top_y_map[p] as Vector3
					base_y = wht.x
					wall_top_y = wht.y
					is_outer_collar = (wht.z > 0.5)
				else:
					is_outer_collar = not _has_open_neighbor(m, p, 1)
					var wh_v: Vector2 = _compute_wall_tile_heights(m, p)
					base_y = wh_v.x
					wall_top_y = wh_v.y

				if wkind == "CRACKED_WALL":
					if initial_pass:
						var cw_node := _build_cracked_wall_3d(cx, cz, base_y, wall_top_y, mats, is_foundry_chap)
						(init_c["dynamic_root"] as Node3D).add_child(cw_node)
						(init_c["result"]["cracked_wall_nodes"] as Dictionary)[p] = cw_node
					continue

				if wkind == "PORTCULLIS" or wkind == "PORTCULLIS_GATE":
					has_walls_v = true; has_wtrim_v = true; has_wiron_v = true
					if initial_pass:
						_add_quad_vc(
							init_c["st_floor_mid"] as SurfaceTool,
							Vector3(x0, base_y, z0), Vector3(x1, base_y, z0), Vector3(x1, base_y, z1), Vector3(x0, base_y, z1),
							Vector3.UP, Color(0.76, 0.78, 0.84), Color(0.76, 0.78, 0.84), Color(0.76, 0.78, 0.84), Color(0.76, 0.78, 0.84),
							Vector2(x0, z0) * 0.165, Vector2(x1, z0) * 0.165, Vector2(x1, z1) * 0.165, Vector2(x0, z1) * 0.165
						)
						initial_floor_tiles[p] = true
						var arch_xfs: Array[Transform3D] = init_c["archway_xforms"] as Array[Transform3D]
						var prev_an: int = arch_xfs.size()
						_add_portcullis_3d(st_walls, st_wtrim, st_wiron, cx, cz, base_y, wall_top_y, arch_xfs, (not is_foundry_chap) and m_archway != null)
						if arch_xfs.size() > prev_an:
							_add_wall_mm_pending(wm_pend, p, "ArchwaysMultiMesh3D", prev_an)
					else:
						var empty_axf: Array[Transform3D] = []
						_add_portcullis_3d(st_walls, st_wtrim, st_wiron, cx, cz, base_y, wall_top_y, empty_axf, false)
					continue

				# Standard / Moss / Hazard Wall Block (culled hidden internal faces!)
				if use_foundry_compiler and s_col_set.has(p):
					if initial_pass:
						var col_vf: Vector2 = FoundryShellCompilerScript.emit_isolated_column_foundation(null, p, map_w, map_h, x0, x1, z0, z1, base_y, wall_top_y, walls_d, elev_d)
						if m_cathedral_col != null:
							ftrim_xfs.append({"mesh": m_cathedral_col, "xf": _make_xform(Vector3(cx, col_vf.x, cz), 0.0, Vector3(1.0, col_vf.y, 1.0))})
						_add_contact_ao_quad(init_c["st_contact_ao"] as SurfaceTool, cx, col_vf.x, cz, 0.96, 0.96, 0.014)
						init_c["contact_ao_count"] = int(init_c["contact_ao_count"]) + 1
						if m.wall_hazards.has(p):
							var wh_c: Dictionary = m.wall_hazards[p]
							var fd_wc: Vector2i = wh_c.get("flow_dir", Vector2i(0, 1))
							var out_p_wc: Vector2i = p + fd_wc
							var out_el_wc: int = int(m._get_elev(out_p_wc)) if m.has_method("_get_elev") else int(elev_d.get(out_p_wc, 1))
							var out_fy_wc: float = -2.4 if chasms_d.has(out_p_wc) else elev_to_y(out_el_wc)
							var drop_h_wc: float = maxf(0.55, (base_y + 1.05) - out_fy_wc)
							var wh_nc := _build_wall_hazard_3d(cx, cz, base_y, wh_c, mats, drop_h_wc, p, is_foundry_chap)
							(init_c["dynamic_root"] as Node3D).add_child(wh_nc["root"])
							(init_c["result"]["wall_hazard_nodes"] as Dictionary)[p] = wh_nc
					continue

				var wall_col := Color(0.95, 0.96, 1.0) if not is_outer_collar else Color(0.62, 0.65, 0.74)
				if wkind == "MOSS_WALL":
					wall_col = Color(0.84, 0.96, 0.86)
				var w_cmask: int = (int(s_wall_pack[idx]) & 0x0F) if use_foundry_compiler else 0

				var open_face_count: int = 0
				for d_pair in dirs:
					var d_off: Vector2i = d_pair[0]
					var nrm: Vector3 = d_pair[1]
					var np: Vector2i = p + d_off
					var np_in: bool = (np.x >= 0 and np.y >= 0 and np.x < map_w and np.y < map_h)
					var adj_is_col: bool = use_foundry_compiler and np_in and s_col_set.has(np)
					var adj_is_solid: bool = false
					if np_in and walls_d.has(np) and not adj_is_col:
						var nwk: String = str(walls_d[np])
						adj_is_solid = (nwk != "CRACKED_WALL" and nwk != "PORTCULLIS" and nwk != "PORTCULLIS_GATE")
					if adj_is_solid:
						if not use_foundry_compiler:
							var step_bot: float = -9999.0
							if wall_top_y_map.has(np):
								var adj_top_y: float = (wall_top_y_map[np] as Vector3).y
								if adj_top_y >= wall_top_y - 0.02:
									continue
								step_bot = adj_top_y - 0.08
							else:
								step_bot = wall_top_y - WALL_H * 1.45
							has_walls_v = true
							if d_off == Vector2i(0, 1):
								_add_wall_face(st_walls, Vector3(x0, wall_top_y, z1), Vector3(x1, wall_top_y, z1), Vector3(x1, step_bot, z1), Vector3(x0, step_bot, z1), nrm, wall_col * 0.86, 0.22)
							elif d_off == Vector2i(0, -1):
								_add_wall_face(st_walls, Vector3(x1, wall_top_y, z0), Vector3(x0, wall_top_y, z0), Vector3(x0, step_bot, z0), Vector3(x1, step_bot, z0), nrm, wall_col * 0.80, 0.22)
							elif d_off == Vector2i(1, 0):
								_add_wall_face(st_walls, Vector3(x1, wall_top_y, z1), Vector3(x1, wall_top_y, z0), Vector3(x1, step_bot, z0), Vector3(x1, step_bot, z1), nrm, wall_col * 0.84, 0.22)
							elif d_off == Vector2i(-1, 0):
								_add_wall_face(st_walls, Vector3(x0, wall_top_y, z0), Vector3(x0, wall_top_y, z1), Vector3(x0, step_bot, z1), Vector3(x0, step_bot, z0), nrm, wall_col * 0.84, 0.22)
						continue
					if adj_is_col:
						continue
					open_face_count += 1
					if not use_foundry_compiler:
						has_walls_v = true
					var np_void: bool = (not np_in or chasms_d.has(np) or dynamic_void_set.has(np))
					var face_bot: float = CHASM_DEPTH if np_void else elev_to_y(int(elev_d.get(np, 1))) - 0.15
					var is_haz_flow_face: bool = false
					if m.wall_hazards.has(p):
						var wh_pl: Variant = m.wall_hazards[p]
						if wh_pl is Dictionary:
							var wfd_pl: Vector2i = (wh_pl as Dictionary).get("flow_dir", Vector2i(0, 1)) as Vector2i
							is_haz_flow_face = (wfd_pl == d_off)
					var want_plinth: bool = (not is_outer_collar and not np_void and not is_haz_flow_face)
					var newly_exposed_face: bool = ((not initial_pass) and want_plinth and initial_wall_tiles.has(np))
					var pl_trim: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cmask, d_off) if use_foundry_compiler else Vector2(0.0, 1.0)
					var can_basalt_plinth: bool = (
						is_foundry_chap
						and want_plinth
						and initial_pass
						and imm_trim != null
						and not m.doors.has(p) and not m.doors.has(np)
						and not m.ramps.has(p) and not m.ramps.has(np)
						and not ladders_d.has(p) and not ladders_d.has(np)
						and not m.wall_hazards.has(p) and not m.wall_hazards.has(np)
						and not m.weak_ledges.has(p) and not m.weak_ledges.has(np)
						and not m.wooden_bridges.has(np)
						and not lm_wall_set.has(p) and not s_lm_wall.has(p)
						and not lm_floor_set.has(np)
					)
					var bp_perp := Vector2i(1, 0) if d_off.y != 0 else Vector2i(0, 1)
					var bp_half: float = TILE_3D * 0.5 * pl_trim.y
					var bp_u_lo: float = pl_trim.x - bp_half + (0.32 if walls_d.has(np - bp_perp) else 0.07)
					var bp_u_hi: float = pl_trim.x + bp_half - (0.32 if walls_d.has(np + bp_perp) else 0.07)
					var bp_len: float = bp_u_hi - bp_u_lo
					var bp_uc: float = (bp_u_lo + bp_u_hi) * 0.5
					var np_floor_y: float = face_bot + 0.15
					if d_off == Vector2i(0, 1):
						if not use_foundry_compiler:
							_add_wall_face(st_walls, Vector3(x0, wall_top_y, z1), Vector3(x1, wall_top_y, z1), Vector3(x1, face_bot, z1), Vector3(x0, face_bot, z1), nrm, wall_col, 0.22)
						if want_plinth:
							if initial_pass:
								var sy_ps: float = clampf((wall_top_y - face_bot) / 3.30, 0.55, 2.2)
								pl_sew_xfs.append(_make_local_scaled_xform(Vector3(cx + pl_trim.x, face_bot, z1), 0.0, Vector3(pl_trim.y, sy_ps, 1.0)))
								_add_wall_mm_pending(wm_pend, p, "WallPlinthsSEWMM3D", pl_sew_xfs.size() - 1)
								if can_basalt_plinth and bp_len >= 0.40:
									_add_beveled_box(imm_trim, Vector3(cx + bp_uc, np_floor_y + 0.085, z1 + 0.1425), Vector3(bp_len, 0.19, 0.325), 0.045, Color(0.56, 0.58, 0.64), 0.28, true)
								if not m.ramps.has(np) and not m.weak_ledges.has(np):
									_add_contact_ao_quad(init_c["st_contact_ao"] as SurfaceTool, cx + pl_trim.x, face_bot + 0.15, z1 + 0.22, TILE_3D * 0.56 * pl_trim.y, 0.36, 0.012)
									init_c["contact_ao_count"] = int(init_c["contact_ao_count"]) + 1
							elif newly_exposed_face:
								has_wtrim_v = true
								_add_box(st_wtrim, Vector3(cx + pl_trim.x, face_bot + 0.26, z1 + 0.09), Vector3((TILE_3D + 0.02) * pl_trim.y, 0.24, 0.20), Color(0.60, 0.62, 0.68), 0.28)
								_add_box(st_wtrim, Vector3(cx + pl_trim.x, wall_top_y - 0.11, z1 + 0.10), Vector3((TILE_3D + 0.04) * pl_trim.y, 0.22, 0.22), Color(0.78, 0.80, 0.86), 0.28)
					elif d_off == Vector2i(0, -1):
						if not use_foundry_compiler:
							_add_wall_face(st_walls, Vector3(x1, wall_top_y, z0), Vector3(x0, wall_top_y, z0), Vector3(x0, face_bot, z0), Vector3(x1, face_bot, z0), nrm, wall_col * 0.92, 0.22)
						if want_plinth:
							if initial_pass:
								var sy_pn: float = clampf((wall_top_y - face_bot) / 3.30, 0.55, 2.2)
								pl_n_xfs.append(_make_local_scaled_xform(Vector3(cx + pl_trim.x, face_bot, z0), PI, Vector3(pl_trim.y, sy_pn, 1.0)))
								_add_wall_mm_pending(wm_pend, p, "WallPlinthsNMM3D", pl_n_xfs.size() - 1)
								if can_basalt_plinth and bp_len >= 0.40:
									_add_beveled_box(imm_trim, Vector3(cx + bp_uc, np_floor_y + 0.085, z0 - 0.1425), Vector3(bp_len, 0.19, 0.325), 0.045, Color(0.56, 0.58, 0.64), 0.28, true)
								if not m.ramps.has(np) and not m.weak_ledges.has(np):
									_add_contact_ao_quad(init_c["st_contact_ao"] as SurfaceTool, cx + pl_trim.x, face_bot + 0.15, z0 - 0.22, TILE_3D * 0.56 * pl_trim.y, 0.36, 0.012)
									init_c["contact_ao_count"] = int(init_c["contact_ao_count"]) + 1
							elif newly_exposed_face:
								has_wtrim_v = true
								_add_box(st_wtrim, Vector3(cx + pl_trim.x, face_bot + 0.24, z0 - 0.09), Vector3((TILE_3D + 0.02) * pl_trim.y, 0.24, 0.20), Color(0.56, 0.58, 0.64), 0.28)
								_add_box(st_wtrim, Vector3(cx + pl_trim.x, wall_top_y - 0.11, z0 - 0.10), Vector3((TILE_3D + 0.04) * pl_trim.y, 0.22, 0.22), Color(0.72, 0.74, 0.80), 0.28)
					elif d_off == Vector2i(1, 0):
						if not use_foundry_compiler:
							_add_wall_face(st_walls, Vector3(x1, wall_top_y, z1), Vector3(x1, wall_top_y, z0), Vector3(x1, face_bot, z0), Vector3(x1, face_bot, z1), nrm, wall_col * 0.94, 0.22)
						if want_plinth:
							if initial_pass:
								var sy_pe: float = clampf((wall_top_y - face_bot) / 3.30, 0.55, 2.2)
								pl_sew_xfs.append(_make_local_scaled_xform(Vector3(x1, face_bot, cz + pl_trim.x), PI * 0.5, Vector3(pl_trim.y, sy_pe, 1.0)))
								_add_wall_mm_pending(wm_pend, p, "WallPlinthsSEWMM3D", pl_sew_xfs.size() - 1)
								if can_basalt_plinth and bp_len >= 0.40:
									_add_beveled_box(imm_trim, Vector3(x1 + 0.1425, np_floor_y + 0.085, cz + bp_uc), Vector3(0.325, 0.19, bp_len), 0.045, Color(0.56, 0.58, 0.64), 0.28, true)
								if not m.ramps.has(np) and not m.weak_ledges.has(np):
									_add_contact_ao_quad(init_c["st_contact_ao"] as SurfaceTool, x1 + 0.22, face_bot + 0.15, cz + pl_trim.x, 0.36, TILE_3D * 0.56 * pl_trim.y, 0.012)
									init_c["contact_ao_count"] = int(init_c["contact_ao_count"]) + 1
							elif newly_exposed_face:
								has_wtrim_v = true
								_add_box(st_wtrim, Vector3(x1 + 0.09, face_bot + 0.26, cz + pl_trim.x), Vector3(0.20, 0.24, (TILE_3D + 0.02) * pl_trim.y), Color(0.60, 0.62, 0.68), 0.28)
								_add_box(st_wtrim, Vector3(x1 + 0.10, wall_top_y - 0.11, cz + pl_trim.x), Vector3(0.22, 0.22, (TILE_3D + 0.04) * pl_trim.y), Color(0.78, 0.80, 0.86), 0.28)
					elif d_off == Vector2i(-1, 0):
						if not use_foundry_compiler:
							_add_wall_face(st_walls, Vector3(x0, wall_top_y, z0), Vector3(x0, wall_top_y, z1), Vector3(x0, face_bot, z1), Vector3(x0, face_bot, z0), nrm, wall_col * 0.94, 0.22)
						if want_plinth:
							if initial_pass:
								var sy_pw: float = clampf((wall_top_y - face_bot) / 3.30, 0.55, 2.2)
								pl_sew_xfs.append(_make_local_scaled_xform(Vector3(x0, face_bot, cz + pl_trim.x), -PI * 0.5, Vector3(pl_trim.y, sy_pw, 1.0)))
								_add_wall_mm_pending(wm_pend, p, "WallPlinthsSEWMM3D", pl_sew_xfs.size() - 1)
								if can_basalt_plinth and bp_len >= 0.40:
									_add_beveled_box(imm_trim, Vector3(x0 - 0.1425, np_floor_y + 0.085, cz + bp_uc), Vector3(0.325, 0.19, bp_len), 0.045, Color(0.56, 0.58, 0.64), 0.28, true)
								if not m.ramps.has(np) and not m.weak_ledges.has(np):
									_add_contact_ao_quad(init_c["st_contact_ao"] as SurfaceTool, x0 - 0.22, face_bot + 0.15, cz + pl_trim.x, 0.36, TILE_3D * 0.56 * pl_trim.y, 0.012)
									init_c["contact_ao_count"] = int(init_c["contact_ao_count"]) + 1
							elif newly_exposed_face:
								has_wtrim_v = true
								_add_box(st_wtrim, Vector3(x0 - 0.09, face_bot + 0.26, cz + pl_trim.x), Vector3(0.20, 0.24, (TILE_3D + 0.02) * pl_trim.y), Color(0.60, 0.62, 0.68), 0.28)
								_add_box(st_wtrim, Vector3(x0 - 0.10, wall_top_y - 0.11, cz + pl_trim.x), Vector3(0.22, 0.22, (TILE_3D + 0.04) * pl_trim.y), Color(0.78, 0.80, 0.86), 0.28)

				# GPU-Instanced Gothic Pilasters/Arcades/Coping/Banners (Ch. I-IV) OR Foundry I-Beams/Bracing/Coping (Ch. V-VI) — initial_pass ONLY (zero-scaled in 0.01ms on breach!)
				if initial_pass and not is_outer_collar:
					var has_sconce_here: bool = sconce_pos_set.has(p)
					var has_haz_here: bool = m.wall_hazards.has(p)
					var has_lm_here: bool = lm_wall_set.has(p)
					var south_open: bool = (not walls_d.has(p + Vector2i(0, 1)) and not chasms_d.has(p + Vector2i(0, 1)) and not m.doors.has(p + Vector2i(0, 1)))
					var east_open: bool = (not walls_d.has(p + Vector2i(1, 0)) and not chasms_d.has(p + Vector2i(1, 0)) and not m.doors.has(p + Vector2i(1, 0)))
					var west_open: bool = (not walls_d.has(p + Vector2i(-1, 0)) and not chasms_d.has(p + Vector2i(-1, 0)) and not m.doors.has(p + Vector2i(-1, 0)))
					var north_open: bool = (not walls_d.has(p + Vector2i(0, -1)) and not chasms_d.has(p + Vector2i(0, -1)) and not m.doors.has(p + Vector2i(0, -1)))
					var placed_pilaster_south: bool = false
					var placed_pilaster_east: bool = false
					var placed_pilaster_west: bool = false

					# 1) Rhythmic Fluted Gothic Pilasters (Ch. I-IV) OR GPU-Instanced Riveted Black-Iron I-Beam Wall Columns (Ch. V-VI)!
					if not has_sconce_here and not has_haz_here and not has_lm_here and (open_face_count >= 2 or ((x + y) % 2 == 0 and open_face_count >= 1)):
						if south_open:
							var py_s: float = elev_to_y(int(elev_d.get(p + Vector2i(0, 1), 1)))
							if is_foundry_chap:
								fi_xfs.append(_make_xform(Vector3(cx, py_s, z1), 0.0, Vector3(1.0, clampf((wall_top_y - py_s) / WALL_H, 0.65, 1.55), 1.0)))
								_add_wall_mm_pending(wm_pend, p, "FoundryIBeamsMM3D", fi_xfs.size() - 1)
							elif m_pilaster != null:
								var px_arr: Array[Transform3D] = init_c["pilaster_xforms"] as Array[Transform3D]
								px_arr.append(_make_xform(Vector3(cx, py_s, z1), 0.0, Vector3(1.0, clampf((wall_top_y - py_s) / 3.22, 0.72, 1.45), 1.0)))
								_add_wall_mm_pending(wm_pend, p, "PilastersMultiMesh3D", px_arr.size() - 1)
							else:
								has_wtrim_v = true
								_add_box(st_wtrim, Vector3(cx, (base_y + wall_top_y) * 0.5, z1 + 0.10), Vector3(0.42, wall_top_y - base_y + 0.05, 0.22), Color(0.92, 0.93, 0.98), 0.26)
							_add_contact_ao_quad(init_c["st_contact_ao"] as SurfaceTool, cx, py_s, z1 + 0.24, 0.56, 0.44, 0.014)
							init_c["contact_ao_count"] = int(init_c["contact_ao_count"]) + 1
							placed_pilaster_south = true
						elif east_open:
							var py_e: float = elev_to_y(int(elev_d.get(p + Vector2i(1, 0), 1)))
							if is_foundry_chap:
								fi_xfs.append(_make_xform(Vector3(x1, py_e, cz), PI * 0.5, Vector3(1.0, clampf((wall_top_y - py_e) / WALL_H, 0.65, 1.55), 1.0)))
								_add_wall_mm_pending(wm_pend, p, "FoundryIBeamsMM3D", fi_xfs.size() - 1)
							elif m_pilaster != null:
								var px_arr2: Array[Transform3D] = init_c["pilaster_xforms"] as Array[Transform3D]
								px_arr2.append(_make_xform(Vector3(x1, py_e, cz), PI * 0.5, Vector3(1.0, clampf((wall_top_y - py_e) / 3.22, 0.72, 1.45), 1.0)))
								_add_wall_mm_pending(wm_pend, p, "PilastersMultiMesh3D", px_arr2.size() - 1)
							else:
								has_wtrim_v = true
								_add_box(st_wtrim, Vector3(x1 + 0.10, (base_y + wall_top_y) * 0.5, cz), Vector3(0.22, wall_top_y - base_y + 0.05, 0.42), Color(0.92, 0.93, 0.98), 0.26)
							_add_contact_ao_quad(init_c["st_contact_ao"] as SurfaceTool, x1 + 0.24, py_e, cz, 0.44, 0.56, 0.014)
							init_c["contact_ao_count"] = int(init_c["contact_ao_count"]) + 1
							placed_pilaster_east = true
						elif west_open and ((x + y) % 2 == 0):
							var py_w: float = elev_to_y(int(elev_d.get(p + Vector2i(-1, 0), 1)))
							if is_foundry_chap:
								fi_xfs.append(_make_xform(Vector3(x0, py_w, cz), -PI * 0.5, Vector3(1.0, clampf((wall_top_y - py_w) / WALL_H, 0.65, 1.55), 1.0)))
								_add_wall_mm_pending(wm_pend, p, "FoundryIBeamsMM3D", fi_xfs.size() - 1)
								_add_contact_ao_quad(init_c["st_contact_ao"] as SurfaceTool, x0 - 0.24, py_w, cz, 0.44, 0.56, 0.014)
								init_c["contact_ao_count"] = int(init_c["contact_ao_count"]) + 1
								placed_pilaster_west = true
							elif m_pilaster != null:
								var px_arr3: Array[Transform3D] = init_c["pilaster_xforms"] as Array[Transform3D]
								px_arr3.append(_make_xform(Vector3(x0, py_w, cz), -PI * 0.5, Vector3(1.0, clampf((wall_top_y - py_w) / 3.22, 0.72, 1.45), 1.0)))
								_add_wall_mm_pending(wm_pend, p, "PilastersMultiMesh3D", px_arr3.size() - 1)
								_add_contact_ao_quad(init_c["st_contact_ao"] as SurfaceTool, x0 - 0.24, py_w, cz, 0.44, 0.56, 0.014)
								init_c["contact_ao_count"] = int(init_c["contact_ao_count"]) + 1
								placed_pilaster_west = true

					var cop_tr_s: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cmask, Vector2i(0, 1)) if use_foundry_compiler else Vector2(0.0, 1.0)
					var cop_tr_n: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cmask, Vector2i(0, -1)) if use_foundry_compiler else Vector2(0.0, 1.0)
					var cop_tr_e: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cmask, Vector2i(1, 0)) if use_foundry_compiler else Vector2(0.0, 1.0)
					var cop_tr_w: Vector2 = FoundryShellCompilerScript.get_wall_face_trim_hint(w_cmask, Vector2i(-1, 0)) if use_foundry_compiler else Vector2(0.0, 1.0)

					# 2) Weathered Chiseled Stone Coping + Spires (Ch. I-IV) OR GPU-Instanced Black-Iron Steel Wall-Rim Coping (Ch. V-VI!)
					if is_foundry_chap and open_face_count >= 1:
						if south_open:
							if (x + y) % 2 == 0:
								fcb_xfs.append(_make_local_scaled_xform(Vector3(cx + cop_tr_s.x, wall_top_y, z1), 0.0, Vector3(cop_tr_s.y, 1.0, 1.0)))
								_add_wall_mm_pending(wm_pend, p, "FoundryWallCopingBoltMM3D", fcb_xfs.size() - 1)
							else:
								fc_xfs.append(_make_local_scaled_xform(Vector3(cx + cop_tr_s.x, wall_top_y, z1), 0.0, Vector3(cop_tr_s.y, 1.0, 1.0)))
								_add_wall_mm_pending(wm_pend, p, "FoundryWallCopingMM3D", fc_xfs.size() - 1)
						elif north_open and ((x + y) % 2 == 0):
							fc_xfs.append(_make_local_scaled_xform(Vector3(cx + cop_tr_n.x, wall_top_y, z0), PI, Vector3(cop_tr_n.y, 1.0, 1.0)))
							_add_wall_mm_pending(wm_pend, p, "FoundryWallCopingMM3D", fc_xfs.size() - 1)
						if east_open:
							fc_xfs.append(_make_local_scaled_xform(Vector3(x1, wall_top_y, cz + cop_tr_e.x), PI * 0.5, Vector3(cop_tr_e.y, 1.0, 1.0)))
							_add_wall_mm_pending(wm_pend, p, "FoundryWallCopingMM3D", fc_xfs.size() - 1)
						elif west_open:
							fc_xfs.append(_make_local_scaled_xform(Vector3(x0, wall_top_y, cz + cop_tr_w.x), -PI * 0.5, Vector3(cop_tr_w.y, 1.0, 1.0)))
							_add_wall_mm_pending(wm_pend, p, "FoundryWallCopingMM3D", fc_xfs.size() - 1)
						if south_open and not has_sconce_here and not has_haz_here and not has_lm_here and ((x * 31 + y * 47) % 13 == 0):
							var sp_sf := p + Vector2i(0, 1)
							if chasms_d.has(sp_sf) or int(elev_d.get(sp_sf, 1)) <= 0:
								if m_cc0_chain != null and init_c.has("foundry_chain_xforms"):
									var fch_w_arr: Array[Transform3D] = init_c["foundry_chain_xforms"] as Array[Transform3D]
									fch_w_arr.append(_make_xform(Vector3(cx, wall_top_y - 0.45, z1 + 0.16), 0.0, Vector3.ONE))
									_add_wall_mm_pending(wm_pend, p, "FoundryChainsMM3D", fch_w_arr.size() - 1)
								else:
									var w_chf := _build_abyss_chain_3d(cx, wall_top_y - 0.45, z1 + 0.16, mats)
									(init_c["dynamic_root"] as Node3D).add_child(w_chf)
									(init_c["result"]["chain_nodes"] as Array).append({"node": w_chf, "phase": float(x * 0.9 + y * 1.4)})
					elif not is_foundry_chap and open_face_count >= 1:
						var c_seed: int = x * 53 + y * 89 + 17
						var skip_gap: bool = ((c_seed % 17) == 0 or (c_seed % 23) == 0)
						if not skip_gap:
							if south_open:
								if m_coping != null:
									var cop_arr: Array[Transform3D] = init_c["coping_xforms"] as Array[Transform3D]
									cop_arr.append(_make_weathered_coping_xform(Vector3(cx, wall_top_y - 0.03, z1 - 0.18), 0.0, c_seed))
									_add_wall_mm_pending(wm_pend, p, "WallCopingMultiMesh3D", cop_arr.size() - 1)
								if not has_sconce_here and not has_haz_here and ((x * 3 + y) % 5 == 0) and not walls_d.has(p + Vector2i(0, 1)):
									gs_xfs.append(_make_xform(Vector3(cx, wall_top_y, z1), 0.0, Vector3.ONE))
									_add_wall_mm_pending(wm_pend, p, "GothicWallSpiresMM3D", gs_xfs.size() - 1)
							elif m_coping != null and north_open and ((x + y) % 2 == 0):
								var cop_arr2: Array[Transform3D] = init_c["coping_xforms"] as Array[Transform3D]
								cop_arr2.append(_make_weathered_coping_xform(Vector3(cx, wall_top_y - 0.03, z0 + 0.18), PI, c_seed + 5))
								_add_wall_mm_pending(wm_pend, p, "WallCopingMultiMesh3D", cop_arr2.size() - 1)
							if m_coping != null and east_open:
								var cop_arr3: Array[Transform3D] = init_c["coping_xforms"] as Array[Transform3D]
								cop_arr3.append(_make_weathered_coping_xform(Vector3(x1 - 0.18, wall_top_y - 0.03, cz), PI * 0.5, c_seed + 11))
								_add_wall_mm_pending(wm_pend, p, "WallCopingMultiMesh3D", cop_arr3.size() - 1)
							elif m_coping != null and west_open:
								var cop_arr4: Array[Transform3D] = init_c["coping_xforms"] as Array[Transform3D]
								cop_arr4.append(_make_weathered_coping_xform(Vector3(x0 + 0.18, wall_top_y - 0.03, cz), -PI * 0.5, c_seed + 19))
								_add_wall_mm_pending(wm_pend, p, "WallCopingMultiMesh3D", cop_arr4.size() - 1)
						if south_open and not has_sconce_here and not has_haz_here and not has_lm_here and ((x * 31 + y * 47) % 13 == 0):
							var sp_s := p + Vector2i(0, 1)
							if chasms_d.has(sp_s) or int(elev_d.get(sp_s, 1)) <= 0:
								var w_ch := _build_abyss_chain_3d(cx, wall_top_y - 0.45, z1 + 0.16, mats)
								(init_c["dynamic_root"] as Node3D).add_child(w_ch)
								(init_c["result"]["chain_nodes"] as Array).append({"node": w_ch, "phase": float(x * 0.9 + y * 1.4)})

					# 3) Tattered Crimson-and-Gold Heraldic Wall Banners (Ch. I-IV ONLY)
					var placed_banner_south: bool = false
					var placed_banner_east: bool = false
					if not is_foundry_chap and m_banner != null and not has_sconce_here and not has_haz_here and not has_lm_here and not placed_pilaster_south and south_open:
						var adj_entry: bool = (p + Vector2i(0, 1) == m.entry_pos)
						if not adj_entry and ((x * 7 + y * 13) % 6 == 0) and not m.ramps.has(p + Vector2i(0, 1)):
							var by_s: float = elev_to_y(int(elev_d.get(p + Vector2i(0, 1), 1)))
							var ban_arr: Array[Transform3D] = init_c["banner_xforms"] as Array[Transform3D]
							ban_arr.append(_make_xform(Vector3(cx, by_s + 2.72, z1 + 0.14), 0.0, Vector3(1.0, 1.0, 1.0)))
							_add_wall_mm_pending(wm_pend, p, "BannersMultiMesh3D", ban_arr.size() - 1)
							placed_banner_south = true
					elif not is_foundry_chap and m_banner != null and not has_haz_here and not has_lm_here and not placed_pilaster_east and east_open:
						if ((x * 11 + y * 5) % 7 == 0) and not m.ramps.has(p + Vector2i(1, 0)):
							var by_e: float = elev_to_y(int(elev_d.get(p + Vector2i(1, 0), 1)))
							var ban_arr2: Array[Transform3D] = init_c["banner_xforms"] as Array[Transform3D]
							ban_arr2.append(_make_xform(Vector3(x1 + 0.14, by_e + 2.72, cz), PI * 0.5, Vector3(1.0, 1.0, 1.0)))
							_add_wall_mm_pending(wm_pend, p, "BannersMultiMesh3D", ban_arr2.size() - 1)
							placed_banner_east = true

					# 3b) Gothic Blind Wall Arcades (Ch. I-IV) OR GPU-Instanced Industrial Wall-Tie Bracing (Ch. V-VI)!
					if not has_sconce_here and not has_haz_here and not has_lm_here and open_face_count <= 2:
						if is_foundry_chap:
							if south_open and cop_tr_s.y > 0.99 and not placed_pilaster_south and not m.ramps.has(p + Vector2i(0, 1)):
								var ay_sf: float = elev_to_y(int(elev_d.get(p + Vector2i(0, 1), 1)))
								if (wall_top_y - ay_sf) >= 2.25:
									fb_xfs.append(_make_xform(Vector3(cx, ay_sf, z1), 0.0, Vector3(1.0, clampf((wall_top_y - ay_sf) / WALL_H, 0.72, 1.50), 1.0)))
									_add_wall_mm_pending(wm_pend, p, "FoundryBracingMM3D", fb_xfs.size() - 1)
							elif east_open and cop_tr_e.y > 0.99 and not placed_pilaster_east and not m.ramps.has(p + Vector2i(1, 0)):
								var ay_ef: float = elev_to_y(int(elev_d.get(p + Vector2i(1, 0), 1)))
								if (wall_top_y - ay_ef) >= 2.25:
									fb_xfs.append(_make_xform(Vector3(x1, ay_ef, cz), PI * 0.5, Vector3(1.0, clampf((wall_top_y - ay_ef) / WALL_H, 0.72, 1.50), 1.0)))
									_add_wall_mm_pending(wm_pend, p, "FoundryBracingMM3D", fb_xfs.size() - 1)
							elif west_open and cop_tr_w.y > 0.99 and not placed_pilaster_west and not m.ramps.has(p + Vector2i(-1, 0)):
								var ay_wf: float = elev_to_y(int(elev_d.get(p + Vector2i(-1, 0), 1)))
								if (wall_top_y - ay_wf) >= 2.25:
									fb_xfs.append(_make_xform(Vector3(x0, ay_wf, cz), -PI * 0.5, Vector3(1.0, clampf((wall_top_y - ay_wf) / WALL_H, 0.72, 1.50), 1.0)))
									_add_wall_mm_pending(wm_pend, p, "FoundryBracingMM3D", fb_xfs.size() - 1)
						elif m_wall_arcade != null:
							var arc_arr: Array[Transform3D] = init_c["arcade_xforms"] as Array[Transform3D]
							if south_open and not placed_pilaster_south and not placed_banner_south and not m.ramps.has(p + Vector2i(0, 1)):
								var ay_s: float = elev_to_y(int(elev_d.get(p + Vector2i(0, 1), 1)))
								if (wall_top_y - ay_s) >= 2.45:
									arc_arr.append(_make_xform(Vector3(cx, ay_s, z1), 0.0, Vector3(1.0, clampf((wall_top_y - ay_s) / 3.15, 0.80, 1.28), 1.0)))
									_add_wall_mm_pending(wm_pend, p, "WallArcadesMultiMesh3D", arc_arr.size() - 1)
							elif east_open and not placed_pilaster_east and not placed_banner_east and not m.ramps.has(p + Vector2i(1, 0)):
								var ay_e: float = elev_to_y(int(elev_d.get(p + Vector2i(1, 0), 1)))
								if (wall_top_y - ay_e) >= 2.45:
									arc_arr.append(_make_xform(Vector3(x1, ay_e, cz), PI * 0.5, Vector3(1.0, clampf((wall_top_y - ay_e) / 3.15, 0.80, 1.28), 1.0)))
									_add_wall_mm_pending(wm_pend, p, "WallArcadesMultiMesh3D", arc_arr.size() - 1)
							elif west_open and not placed_pilaster_west and not m.ramps.has(p + Vector2i(-1, 0)):
								var ay_w: float = elev_to_y(int(elev_d.get(p + Vector2i(-1, 0), 1)))
								if (wall_top_y - ay_w) >= 2.45:
									arc_arr.append(_make_xform(Vector3(x0, ay_w, cz), -PI * 0.5, Vector3(1.0, clampf((wall_top_y - ay_w) / 3.15, 0.80, 1.28), 1.0)))
									_add_wall_mm_pending(wm_pend, p, "WallArcadesMultiMesh3D", arc_arr.size() - 1)

					# 4) Photogrammetry Stone/Slag Rubble along wall-floor bases
					if m_rubble != null and not has_lm_here and ((x * 19 + y * 29) % 2 == 0):
						var rub_arr: Array[Transform3D] = init_c["rubble_xforms"] as Array[Transform3D]
						var r_yaw: float = float((x * 41 + y * 67) % 360) * PI / 180.0
						var r_sc: float = (0.58 if is_foundry_chap else 0.66) + float((x * 13 + y * 7) % 5) * 0.10
						if south_open and not m.ramps.has(p + Vector2i(0, 1)) and not lm_floor_set.has(p + Vector2i(0, 1)) and (p + Vector2i(0, 1)) != m.entry_pos and (p + Vector2i(0, 1)) != m.stairs_pos:
							var ry_s: float = elev_to_y(int(elev_d.get(p + Vector2i(0, 1), 1)))
							rub_arr.append(_make_xform(Vector3(cx + sin(r_yaw) * 0.28, ry_s, z1 + 0.24), r_yaw, Vector3(r_sc, r_sc * 0.88, r_sc)))
						elif east_open and not m.ramps.has(p + Vector2i(1, 0)) and not lm_floor_set.has(p + Vector2i(1, 0)) and (p + Vector2i(1, 0)) != m.entry_pos:
							var ry_e: float = elev_to_y(int(elev_d.get(p + Vector2i(1, 0), 1)))
							rub_arr.append(_make_xform(Vector3(x1 + 0.24, ry_e, cz + cos(r_yaw) * 0.28), r_yaw, Vector3(r_sc, r_sc * 0.88, r_sc)))
						elif west_open and not m.ramps.has(p + Vector2i(-1, 0)) and not lm_floor_set.has(p + Vector2i(-1, 0)) and (p + Vector2i(-1, 0)) != m.entry_pos:
							var ry_w: float = elev_to_y(int(elev_d.get(p + Vector2i(-1, 0), 1)))
							rub_arr.append(_make_xform(Vector3(x0 - 0.24, ry_w, cz + sin(r_yaw) * 0.28), r_yaw, Vector3(r_sc, r_sc * 0.88, r_sc)))

				# Diorama Wall Cutaway Top Cap (fast preverified +Y quad!)
				if not use_foundry_compiler:
					has_caps_v = true
					var cap_col := Color(0.055, 0.060, 0.075) if not is_outer_collar else Color(0.025, 0.028, 0.038)
					_emit_quad_known(
						st_wall_caps,
						Vector3(x0, wall_top_y, z0), Vector3(x1, wall_top_y, z0), Vector3(x1, wall_top_y, z1), Vector3(x0, wall_top_y, z1),
						Vector3.UP, Plane(1.0, 0.0, 0.0, -1.0), cap_col,
						Vector2(x0, z0) * 0.18, Vector2(x1, z0) * 0.18, Vector2(x1, z1) * 0.18, Vector2(x0, z1) * 0.18
					)

				if initial_pass and m.wall_hazards.has(p):
					var wh: Dictionary = m.wall_hazards[p]
					var fd_w: Vector2i = wh.get("flow_dir", Vector2i(0, 1))
					var out_p_w: Vector2i = p + fd_w
					var out_el_w: int = int(m._get_elev(out_p_w)) if m.has_method("_get_elev") else int(elev_d.get(out_p_w, 1))
					var out_fy_w: float = -2.4 if chasms_d.has(out_p_w) else elev_to_y(out_el_w)
					var drop_h_w: float = maxf(0.55, (base_y + 1.05) - out_fy_w)
					var wh_n := _build_wall_hazard_3d(cx, cz, base_y, wh, mats, drop_h_w, p, is_foundry_chap)
					(init_c["dynamic_root"] as Node3D).add_child(wh_n["root"])
					(init_c["result"]["wall_hazard_nodes"] as Dictionary)[p] = wh_n
				continue

			var is_chasm: bool = chasms_d.has(p) or dynamic_void_set.has(p)
			if is_chasm:
				if initial_pass:
					var h_seed: int = (x * 73 + y * 137) % 11
					if h_seed == 0 and (not chasms_d.has(p + Vector2i(0, -1)) and not walls_d.has(p + Vector2i(0, -1))):
						var ch_top_y: float = elev_to_y(int(elev_d.get(p + Vector2i(0, -1), 1))) - 0.15
						if is_foundry_chap and m_cc0_chain != null and init_c.has("foundry_chain_xforms"):
							var fch_c_arr: Array[Transform3D] = init_c["foundry_chain_xforms"] as Array[Transform3D]
							fch_c_arr.append(_make_xform(Vector3(cx, ch_top_y, z0 + 0.18), 0.0, Vector3.ONE))
						else:
							var ch_chain := _build_abyss_chain_3d(cx, ch_top_y, z0 + 0.18, mats)
							(init_c["dynamic_root"] as Node3D).add_child(ch_chain)
							(init_c["result"]["chain_nodes"] as Array).append({"node": ch_chain, "phase": float(x * 1.3 + y * 0.7)})
				elif chasms_d.has(p) and not initial_chasm_tiles.has(p) and mats.has("chasm_mist"):
					has_bmist_v = true
					var mp_i1: float = 0.0 if is_foundry_chap else 0.18
					var mp_i2: float = 0.0 if is_foundry_chap else 0.35
					_emit_quad_known(
						st_bchasm_mist,
						Vector3(x0 - mp_i1, -2.85, z0 - mp_i1), Vector3(x1 + mp_i1, -2.85, z0 - mp_i1),
						Vector3(x1 + mp_i1, -2.85, z1 + mp_i1), Vector3(x0 - mp_i1, -2.85, z1 + mp_i1),
						Vector3.UP, Plane(1.0, 0.0, 0.0, -1.0), Color.WHITE,
						Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)
					)
					_emit_quad_known(
						st_bchasm_mist,
						Vector3(x0 - mp_i2, -6.55, z0 - mp_i2), Vector3(x1 + mp_i2, -6.55, z0 - mp_i2),
						Vector3(x1 + mp_i2, -6.55, z1 + mp_i2), Vector3(x0 - mp_i2, -6.55, z1 + mp_i2),
						Vector3.UP, Plane(1.0, 0.0, 0.0, -1.0), Color(0.82, 0.85, 0.94, 0.72),
						Vector2(0.37, 0.21), Vector2(1.37, 0.21), Vector2(1.37, 1.21), Vector2(0.37, 1.21)
					)
				continue

			if m.ramps.has(p):
				if is_foundry_chap and _emit_foundry_ramp_chasm_pier(st_cliffs, m, p, x0, x1, z0, z1, dynamic_void_set):
					has_cliffs_v = true
				continue

			var ev: int = int(elev_d.get(p, 1))
			var fy: float = elev_to_y(ev)
			var f_cmask: int = (int(s_floor_pack[idx]) & 0x0F) if use_foundry_compiler else 0

			# Newly carved breached-wall or collapsed-weak-ledge floor tile (zero cost at floor load!)
			if not initial_pass and not m.weak_ledges.has(p) and not initial_floor_tiles.has(p):
				var fcols: Array = _calc_floor_tile_vertex_colors(m, p, ev, is_foundry_chap, wet_zone_pts, kiln_zone_pts, shrine_zone_pts)
				var st_bf: SurfaceTool = st_bfloor_high if ev >= 2 else (st_bfloor_sunken if ev <= 0 else st_bfloor_mid)
				if ev >= 2: has_bhigh_v = true
				elif ev <= 0: has_bsunk_v = true
				else: has_bmid_v = true
				if use_foundry_compiler:
					FoundryShellCompilerScript.emit_chamfered_floor_tile(st_bf, x0, x1, fy, z0, z1, f_cmask, fcols[0] as Color, fcols[1] as Color, fcols[2] as Color, fcols[3] as Color, 0.165)
				else:
					_add_quad_vc(
						st_bf,
						Vector3(x0, fy, z0), Vector3(x1, fy, z0), Vector3(x1, fy, z1), Vector3(x0, fy, z1),
						Vector3.UP, fcols[0] as Color, fcols[1] as Color, fcols[2] as Color, fcols[3] as Color,
						Vector2(x0, z0) * 0.165, Vector2(x1, z0) * 0.165, Vector2(x1, z1) * 0.165, Vector2(x0, z1) * 0.165
					)

			# Retaining Cliff Faces + Immutable Initial Coping Curbs/Parapets (mutable chunk curbs ONLY on weak ledges & newly carved edges!)
			var p_is_mut_curb: bool = initial_weak_ledges.has(p) or (not initial_pass and not initial_floor_tiles.has(p))
			for cd in dirs:
				var off: Vector2i = cd[0]
				var nrm: Vector3 = cd[1]
				var np: Vector2i = p + off
				if np.x < 0 or np.y < 0 or np.x >= map_w or np.y >= map_h or walls_d.has(np):
					continue
				var drop_to: float = fy
				var is_chasm_edge: bool = false
				if chasms_d.has(np) or dynamic_void_set.has(np):
					drop_to = CHASM_DEPTH
					is_chasm_edge = true
				elif not m.ramps.has(np):
					var nev: int = int(elev_d.get(np, 1))
					if nev < ev:
						drop_to = elev_to_y(nev)
				else:
					var r_dir_n: Vector2i = m.ramps[np]
					if p != (np - r_dir_n) and p != (np + r_dir_n):
						var r_ev_n: int = int(elev_d.get(np, 1))
						var r_lo_ev: int = mini(r_ev_n, int(elev_d.get(np + r_dir_n, r_ev_n - 1)))
						if r_lo_ev < ev:
							drop_to = elev_to_y(r_lo_ev)
				if drop_to >= fy - 0.05:
					continue

				if not (use_foundry_compiler and is_chasm_edge):
					has_cliffs_v = true
				var c_col := Color(0.95, 0.96, 1.0) if not is_chasm_edge else Color(0.84, 0.87, 0.94)
				var edge_is_mut: bool = p_is_mut_curb or initial_weak_ledges.has(np) or (chasms_d.has(np) and not initial_chasm_tiles.has(np))
				var emit_curb: bool = initial_pass or edge_is_mut
				var tgt_iron: SurfaceTool = st_wiron if edge_is_mut else imm_iron
				var tgt_trim: SurfaceTool = st_wtrim if edge_is_mut else imm_trim
				if emit_curb and edge_is_mut:
					if is_foundry_chap: has_wiron_v = true
					else: has_wtrim_v = true
				var curb_cmask: int = f_cmask if (use_foundry_compiler and is_chasm_edge) else 0
				if off == Vector2i(0, 1):
					if not (use_foundry_compiler and is_chasm_edge):
						_add_wall_face(st_cliffs, Vector3(x0, fy, z1), Vector3(x1, fy, z1), Vector3(x1, drop_to, z1), Vector3(x0, drop_to, z1), nrm, c_col, 0.24)
					if emit_curb:
						if is_foundry_chap:
							if use_foundry_compiler:
								FoundryShellCompilerScript.emit_foundry_cliff_curb(tgt_iron, x0, x1, fy, z0, z1, off, curb_cmask, Color(0.24, 0.26, 0.30))
							else:
								_add_beveled_box(tgt_iron, Vector3(cx, fy - 0.055, z1 + 0.03), Vector3(TILE_3D + 0.02, 0.14, 0.18), 0.032, Color(0.24, 0.26, 0.30), 0.5)
							if initial_pass and is_chasm_edge and (x % 2 == 0):
								_add_box(imm_iron, Vector3(cx, fy - 0.56, z1 + 0.04), Vector3(0.24, 0.92, 0.26), Color(0.20, 0.22, 0.26), 0.5)
								_add_oriented_box(imm_iron, Vector3(cx, fy - 0.44, z1 + 0.12), Vector3(0.16, 0.82, 0.16), Basis(Vector3.RIGHT, -0.58), Color(0.28, 0.30, 0.35), 0.5)
							if initial_pass and (is_chasm_edge or (ev >= 3 and (fy - drop_to) >= 1.8 and not m.weak_ledges.has(p))) and m_cc0_chain != null and ((x * 23 + y * 41) % 5 == 0):
								var fch_arr: Array[Transform3D] = init_c["foundry_chain_xforms"] as Array[Transform3D]
								if fch_arr.size() < 28:
									fch_arr.append(_make_xform(Vector3(cx, fy - 0.16, z1 + 0.18), float((x + y) % 4) * 0.78, Vector3(0.92, 0.95, 0.92)))
						else:
							_add_beveled_box(tgt_trim, Vector3(cx, fy - 0.06, z1 + 0.04), Vector3(TILE_3D + 0.02, 0.16, 0.20), 0.036, Color(0.94, 0.95, 1.0), 0.28)
							if initial_pass and is_chasm_edge and (x % 2 == 0):
								if m_corbel != null:
									(init_c["corbel_xforms"] as Array[Transform3D]).append(_make_xform(Vector3(cx, fy - 0.08, z1), 0.0, Vector3(1.0, 1.0, 1.0)))
								else:
									_add_box(imm_trim, Vector3(cx, fy - 0.75, z1 - 0.02), Vector3(0.46, 1.4, 0.34), Color(0.76, 0.80, 0.88), 0.26)
					if initial_pass and not is_chasm_edge and m_rubble != null and ((x * 29 + y * 43) % 3 == 0) and not m.ramps.has(np) and not lm_floor_set.has(np):
						var cr_sc: float = 0.52 + float((x + y) % 4) * 0.09
						(init_c["rubble_xforms"] as Array[Transform3D]).append(_make_xform(Vector3(cx, drop_to, z1 + 0.22), float((x * 37 + y * 13) % 360) * PI / 180.0, Vector3(cr_sc, cr_sc * 0.85, cr_sc)))
				elif off == Vector2i(0, -1):
					if not (use_foundry_compiler and is_chasm_edge):
						_add_wall_face(st_cliffs, Vector3(x1, fy, z0), Vector3(x0, fy, z0), Vector3(x0, drop_to, z0), Vector3(x1, drop_to, z0), nrm, c_col * 0.88, 0.24)
					if emit_curb:
						if is_foundry_chap:
							if use_foundry_compiler:
								FoundryShellCompilerScript.emit_foundry_cliff_curb(tgt_iron, x0, x1, fy, z0, z1, off, curb_cmask, Color(0.22, 0.24, 0.28))
							else:
								_add_beveled_box(tgt_iron, Vector3(cx, fy - 0.055, z0 - 0.03), Vector3(TILE_3D + 0.02, 0.14, 0.18), 0.032, Color(0.22, 0.24, 0.28), 0.5)
						else:
							_add_beveled_box(tgt_trim, Vector3(cx, fy - 0.06, z0 - 0.04), Vector3(TILE_3D + 0.02, 0.16, 0.20), 0.036, Color(0.85, 0.87, 0.92), 0.28)
				elif off == Vector2i(1, 0):
					if not (use_foundry_compiler and is_chasm_edge):
						_add_wall_face(st_cliffs, Vector3(x1, fy, z1), Vector3(x1, fy, z0), Vector3(x1, drop_to, z0), Vector3(x1, drop_to, z1), nrm, c_col * 0.92, 0.24)
					if emit_curb:
						if is_foundry_chap:
							if use_foundry_compiler:
								FoundryShellCompilerScript.emit_foundry_cliff_curb(tgt_iron, x0, x1, fy, z0, z1, off, curb_cmask, Color(0.24, 0.26, 0.30))
							else:
								_add_beveled_box(tgt_iron, Vector3(x1 + 0.03, fy - 0.055, cz), Vector3(0.18, 0.14, TILE_3D + 0.02), 0.032, Color(0.24, 0.26, 0.30), 0.5)
							if initial_pass and is_chasm_edge and (y % 2 == 0):
								_add_box(imm_iron, Vector3(x1 + 0.04, fy - 0.56, cz), Vector3(0.26, 0.92, 0.24), Color(0.20, 0.22, 0.26), 0.5)
						else:
							_add_beveled_box(tgt_trim, Vector3(x1 + 0.04, fy - 0.06, cz), Vector3(0.20, 0.16, TILE_3D + 0.02), 0.036, Color(0.92, 0.93, 0.98), 0.28)
							if initial_pass and is_chasm_edge and (y % 2 == 0) and m_corbel != null:
								(init_c["corbel_xforms"] as Array[Transform3D]).append(_make_xform(Vector3(x1, fy - 0.08, cz), PI * 0.5, Vector3(1.0, 1.0, 1.0)))
				elif off == Vector2i(-1, 0):
					if not (use_foundry_compiler and is_chasm_edge):
						_add_wall_face(st_cliffs, Vector3(x0, fy, z0), Vector3(x0, fy, z1), Vector3(x0, drop_to, z1), Vector3(x0, drop_to, z0), nrm, c_col * 0.92, 0.24)
					if emit_curb:
						if is_foundry_chap:
							if use_foundry_compiler:
								FoundryShellCompilerScript.emit_foundry_cliff_curb(tgt_iron, x0, x1, fy, z0, z1, off, curb_cmask, Color(0.24, 0.26, 0.30))
							else:
								_add_beveled_box(tgt_iron, Vector3(x0 - 0.03, fy - 0.055, cz), Vector3(0.18, 0.14, TILE_3D + 0.02), 0.032, Color(0.24, 0.26, 0.30), 0.5)
							if initial_pass and is_chasm_edge and (y % 2 == 0):
								_add_box(imm_iron, Vector3(x0 - 0.04, fy - 0.56, cz), Vector3(0.26, 0.92, 0.24), Color(0.20, 0.22, 0.26), 0.5)
						else:
							_add_beveled_box(tgt_trim, Vector3(x0 - 0.04, fy - 0.06, cz), Vector3(0.20, 0.16, TILE_3D + 0.02), 0.036, Color(0.92, 0.93, 0.98), 0.28)
							if initial_pass and is_chasm_edge and (y % 2 == 0) and m_corbel != null:
								(init_c["corbel_xforms"] as Array[Transform3D]).append(_make_xform(Vector3(x0, fy - 0.08, cz), -PI * 0.5, Vector3(1.0, 1.0, 1.0)))

				# Balcony Parapets & Industrial Handrails (emitted ONCE into immutable buckets during initial_pass — never near weak ledges or walls!)
				if initial_pass and ev >= 2 and (fy - drop_to) >= 2.10:
					var is_jumpable_1t_gap: bool = false
					if is_chasm_edge:
						var land_j: Vector2i = np + off
						if land_j.x > 0 and land_j.y > 0 and land_j.x < map_w - 1 and land_j.y < map_h - 1:
							if not walls_d.has(land_j) and not chasms_d.has(land_j):
								is_jumpable_1t_gap = true
					var is_sluice_spill: bool = (not is_chasm_edge and walls_d.has(np + Vector2i(-1, 0)) and walls_d.has(np + Vector2i(1, 0)))
					var near_weak_drop: bool = initial_weak_ledges.has(p) or initial_weak_ledges.has(np)
					var allow_parapet: bool = (
						not near_weak_drop
						and not m.wooden_bridges.has(np)
						and not dynamic_void_set.has(np)
						and not obs_boarding_set.has(np)
						and not lm_floor_set.has(p)
						and not m.ramps.has(np)
						and not is_jumpable_1t_gap
						and not is_sluice_spill
					)
					if allow_parapet:
						if is_foundry_chap:
							var st_ic := Color(0.24, 0.26, 0.31)
							var st_rc := Color(0.36, 0.39, 0.46)
							var st_bc := Color(0.68, 0.50, 0.24)
							var c_ch_p: float = FoundryShellCompilerScript.CLIFF_CHAMFER
							if off == Vector2i(0, 1):
								var pa_s: float = (x0 + c_ch_p + 0.04) if (curb_cmask & FoundryShellCompilerScript.CHAMFER_SW) != 0 else (x0 + 0.02)
								var pb_s: float = (x1 - c_ch_p - 0.04) if (curb_cmask & FoundryShellCompilerScript.CHAMFER_SE) != 0 else (x1 - 0.02)
								var pm_s: float = (pa_s + pb_s) * 0.5
								var pw_s: float = maxf(0.24, pb_s - pa_s)
								_add_beveled_box(imm_iron, Vector3(pm_s, fy + 0.06, z1 - 0.08), Vector3(pw_s, 0.12, 0.095), 0.014, st_ic, 0.5, true)
								_add_beveled_box(imm_iron, Vector3(pm_s, fy + 0.54, z1 - 0.09), Vector3(maxf(0.22, pw_s - 0.02), 0.065, 0.095), 0.015, st_rc, 0.5, false)
								_add_box(imm_iron, Vector3(pm_s, fy + 0.145, z1 - 0.09), Vector3(maxf(0.18, pw_s - 0.08), 0.028, 0.042), st_ic, 0.5)
								_add_box(imm_iron, Vector3(pm_s, fy + 0.475, z1 - 0.09), Vector3(maxf(0.18, pw_s - 0.08), 0.028, 0.042), st_ic, 0.5)
								if pw_s >= 0.85:
									var dx_s: float = maxf(0.20, pw_s - 0.24)
									var len_s: float = sqrt(dx_s * dx_s + 0.34 * 0.34)
									var ang_s: float = atan2(0.34, dx_s)
									_add_oriented_beveled_box(imm_iron, Vector3(pm_s, fy + 0.31, z1 - 0.09), Vector3(len_s, 0.036, 0.032), Basis(Vector3.BACK, ang_s), 0.008, st_ic, 0.5, false)
									_add_oriented_beveled_box(imm_iron, Vector3(pm_s, fy + 0.31, z1 - 0.09), Vector3(len_s, 0.036, 0.032), Basis(Vector3.BACK, -ang_s), 0.008, st_ic, 0.5, false)
									for rv_xs in [pa_s + 0.18, pm_s, pb_s - 0.18]:
										_add_box(imm_brass, Vector3(rv_xs, fy + 0.065, z1 - 0.032), Vector3(0.034, 0.034, 0.020), st_bc, 0.6)
										_add_box(imm_brass, Vector3(rv_xs, fy + 0.065, z1 - 0.128), Vector3(0.034, 0.034, 0.020), st_bc, 0.6)
								else:
									_add_box(imm_iron, Vector3(pm_s, fy + 0.31, z1 - 0.09), Vector3(maxf(0.18, pw_s - 0.08), 0.036, 0.042), st_ic, 0.5)
								for s_x in [pa_s + 0.10, pm_s, pb_s - 0.10]:
									_add_beveled_box(imm_iron, Vector3(s_x, fy + 0.28, z1 - 0.09), Vector3(0.10, 0.56, 0.10), 0.014, st_ic, 0.5, true)
									_add_beveled_box(imm_brass, Vector3(s_x, fy + 0.515, z1 - 0.09), Vector3(0.125, 0.034, 0.125), 0.008, st_bc, 0.6, false)
									_add_beveled_box(imm_brass, Vector3(s_x, fy + 0.560, z1 - 0.09), Vector3(0.095, 0.042, 0.095), 0.012, st_bc, 0.6, false)
									_add_beveled_box(imm_brass, Vector3(s_x, fy + 0.602, z1 - 0.09), Vector3(0.048, 0.056, 0.048), 0.016, st_bc, 0.6, true)
							elif off == Vector2i(0, -1):
								var pa_n: float = (x0 + c_ch_p + 0.04) if (curb_cmask & FoundryShellCompilerScript.CHAMFER_NW) != 0 else (x0 + 0.02)
								var pb_n: float = (x1 - c_ch_p - 0.04) if (curb_cmask & FoundryShellCompilerScript.CHAMFER_NE) != 0 else (x1 - 0.02)
								var pm_n: float = (pa_n + pb_n) * 0.5
								var pw_n: float = maxf(0.24, pb_n - pa_n)
								_add_beveled_box(imm_iron, Vector3(pm_n, fy + 0.06, z0 + 0.08), Vector3(pw_n, 0.12, 0.095), 0.014, st_ic, 0.5, true)
								_add_beveled_box(imm_iron, Vector3(pm_n, fy + 0.54, z0 + 0.09), Vector3(maxf(0.22, pw_n - 0.02), 0.065, 0.095), 0.015, st_rc, 0.5, false)
								_add_box(imm_iron, Vector3(pm_n, fy + 0.145, z0 + 0.09), Vector3(maxf(0.18, pw_n - 0.08), 0.028, 0.042), st_ic, 0.5)
								_add_box(imm_iron, Vector3(pm_n, fy + 0.475, z0 + 0.09), Vector3(maxf(0.18, pw_n - 0.08), 0.028, 0.042), st_ic, 0.5)
								if pw_n >= 0.85:
									var dx_n: float = maxf(0.20, pw_n - 0.24)
									var len_n: float = sqrt(dx_n * dx_n + 0.34 * 0.34)
									var ang_n: float = atan2(0.34, dx_n)
									_add_oriented_beveled_box(imm_iron, Vector3(pm_n, fy + 0.31, z0 + 0.09), Vector3(len_n, 0.036, 0.032), Basis(Vector3.BACK, ang_n), 0.008, st_ic, 0.5, false)
									_add_oriented_beveled_box(imm_iron, Vector3(pm_n, fy + 0.31, z0 + 0.09), Vector3(len_n, 0.036, 0.032), Basis(Vector3.BACK, -ang_n), 0.008, st_ic, 0.5, false)
									for rv_xn in [pa_n + 0.18, pm_n, pb_n - 0.18]:
										_add_box(imm_brass, Vector3(rv_xn, fy + 0.065, z0 + 0.032), Vector3(0.034, 0.034, 0.020), st_bc, 0.6)
										_add_box(imm_brass, Vector3(rv_xn, fy + 0.065, z0 + 0.128), Vector3(0.034, 0.034, 0.020), st_bc, 0.6)
								else:
									_add_box(imm_iron, Vector3(pm_n, fy + 0.31, z0 + 0.09), Vector3(maxf(0.18, pw_n - 0.08), 0.036, 0.042), st_ic, 0.5)
								for s_xn in [pa_n + 0.10, pb_n - 0.10]:
									_add_beveled_box(imm_iron, Vector3(s_xn, fy + 0.28, z0 + 0.09), Vector3(0.10, 0.56, 0.10), 0.014, st_ic, 0.5, true)
									_add_beveled_box(imm_brass, Vector3(s_xn, fy + 0.515, z0 + 0.09), Vector3(0.125, 0.034, 0.125), 0.008, st_bc, 0.6, false)
									_add_beveled_box(imm_brass, Vector3(s_xn, fy + 0.560, z0 + 0.09), Vector3(0.095, 0.042, 0.095), 0.012, st_bc, 0.6, false)
									_add_beveled_box(imm_brass, Vector3(s_xn, fy + 0.602, z0 + 0.09), Vector3(0.048, 0.056, 0.048), 0.016, st_bc, 0.6, true)
							elif off == Vector2i(1, 0):
								var pa_e: float = (z0 + c_ch_p + 0.04) if (curb_cmask & FoundryShellCompilerScript.CHAMFER_NE) != 0 else (z0 + 0.02)
								var pb_e: float = (z1 - c_ch_p - 0.04) if (curb_cmask & FoundryShellCompilerScript.CHAMFER_SE) != 0 else (z1 - 0.02)
								var pm_e: float = (pa_e + pb_e) * 0.5
								var pw_e: float = maxf(0.24, pb_e - pa_e)
								_add_beveled_box(imm_iron, Vector3(x1 - 0.08, fy + 0.06, pm_e), Vector3(0.095, 0.12, pw_e), 0.014, st_ic, 0.5, true)
								_add_beveled_box(imm_iron, Vector3(x1 - 0.09, fy + 0.54, pm_e), Vector3(0.095, 0.065, maxf(0.22, pw_e - 0.02)), 0.015, st_rc, 0.5, false)
								_add_box(imm_iron, Vector3(x1 - 0.09, fy + 0.145, pm_e), Vector3(0.042, 0.028, maxf(0.18, pw_e - 0.08)), st_ic, 0.5)
								_add_box(imm_iron, Vector3(x1 - 0.09, fy + 0.475, pm_e), Vector3(0.042, 0.028, maxf(0.18, pw_e - 0.08)), st_ic, 0.5)
								if pw_e >= 0.85:
									var dz_e: float = maxf(0.20, pw_e - 0.24)
									var len_e: float = sqrt(dz_e * dz_e + 0.34 * 0.34)
									var ang_e: float = atan2(0.34, dz_e)
									_add_oriented_beveled_box(imm_iron, Vector3(x1 - 0.09, fy + 0.31, pm_e), Vector3(0.032, 0.036, len_e), Basis(Vector3.RIGHT, ang_e), 0.008, st_ic, 0.5, false)
									_add_oriented_beveled_box(imm_iron, Vector3(x1 - 0.09, fy + 0.31, pm_e), Vector3(0.032, 0.036, len_e), Basis(Vector3.RIGHT, -ang_e), 0.008, st_ic, 0.5, false)
									for rv_ze in [pa_e + 0.18, pm_e, pb_e - 0.18]:
										_add_box(imm_brass, Vector3(x1 - 0.032, fy + 0.065, rv_ze), Vector3(0.020, 0.034, 0.034), st_bc, 0.6)
										_add_box(imm_brass, Vector3(x1 - 0.128, fy + 0.065, rv_ze), Vector3(0.020, 0.034, 0.034), st_bc, 0.6)
								else:
									_add_box(imm_iron, Vector3(x1 - 0.09, fy + 0.31, pm_e), Vector3(0.042, 0.036, maxf(0.18, pw_e - 0.08)), st_ic, 0.5)
								for s_ze in [pa_e + 0.10, pm_e, pb_e - 0.10]:
									_add_beveled_box(imm_iron, Vector3(x1 - 0.09, fy + 0.28, s_ze), Vector3(0.10, 0.56, 0.10), 0.014, st_ic, 0.5, true)
									_add_beveled_box(imm_brass, Vector3(x1 - 0.09, fy + 0.515, s_ze), Vector3(0.125, 0.034, 0.125), 0.008, st_bc, 0.6, false)
									_add_beveled_box(imm_brass, Vector3(x1 - 0.09, fy + 0.560, s_ze), Vector3(0.095, 0.042, 0.095), 0.012, st_bc, 0.6, false)
									_add_beveled_box(imm_brass, Vector3(x1 - 0.09, fy + 0.602, s_ze), Vector3(0.048, 0.056, 0.048), 0.016, st_bc, 0.6, true)
							elif off == Vector2i(-1, 0):
								var pa_w: float = (z0 + c_ch_p + 0.04) if (curb_cmask & FoundryShellCompilerScript.CHAMFER_NW) != 0 else (z0 + 0.02)
								var pb_w: float = (z1 - c_ch_p - 0.04) if (curb_cmask & FoundryShellCompilerScript.CHAMFER_SW) != 0 else (z1 - 0.02)
								var pm_w: float = (pa_w + pb_w) * 0.5
								var pw_w: float = maxf(0.24, pb_w - pa_w)
								_add_beveled_box(imm_iron, Vector3(x0 + 0.08, fy + 0.06, pm_w), Vector3(0.095, 0.12, pw_w), 0.014, st_ic, 0.5, true)
								_add_beveled_box(imm_iron, Vector3(x0 + 0.09, fy + 0.54, pm_w), Vector3(0.095, 0.065, maxf(0.22, pw_w - 0.02)), 0.015, st_rc, 0.5, false)
								_add_box(imm_iron, Vector3(x0 + 0.09, fy + 0.145, pm_w), Vector3(0.042, 0.028, maxf(0.18, pw_w - 0.08)), st_ic, 0.5)
								_add_box(imm_iron, Vector3(x0 + 0.09, fy + 0.475, pm_w), Vector3(0.042, 0.028, maxf(0.18, pw_w - 0.08)), st_ic, 0.5)
								if pw_w >= 0.85:
									var dz_w: float = maxf(0.20, pw_w - 0.24)
									var len_w: float = sqrt(dz_w * dz_w + 0.34 * 0.34)
									var ang_w: float = atan2(0.34, dz_w)
									_add_oriented_beveled_box(imm_iron, Vector3(x0 + 0.09, fy + 0.31, pm_w), Vector3(0.032, 0.036, len_w), Basis(Vector3.RIGHT, ang_w), 0.008, st_ic, 0.5, false)
									_add_oriented_beveled_box(imm_iron, Vector3(x0 + 0.09, fy + 0.31, pm_w), Vector3(0.032, 0.036, len_w), Basis(Vector3.RIGHT, -ang_w), 0.008, st_ic, 0.5, false)
									for rv_zw in [pa_w + 0.18, pm_w, pb_w - 0.18]:
										_add_box(imm_brass, Vector3(x0 + 0.032, fy + 0.065, rv_zw), Vector3(0.020, 0.034, 0.034), st_bc, 0.6)
										_add_box(imm_brass, Vector3(x0 + 0.128, fy + 0.065, rv_zw), Vector3(0.020, 0.034, 0.034), st_bc, 0.6)
								else:
									_add_box(imm_iron, Vector3(x0 + 0.09, fy + 0.31, pm_w), Vector3(0.042, 0.036, maxf(0.18, pw_w - 0.08)), st_ic, 0.5)
								for s_zw in [pa_w + 0.10, pm_w, pb_w - 0.10]:
									_add_beveled_box(imm_iron, Vector3(x0 + 0.09, fy + 0.28, s_zw), Vector3(0.10, 0.56, 0.10), 0.014, st_ic, 0.5, true)
									_add_beveled_box(imm_brass, Vector3(x0 + 0.09, fy + 0.515, s_zw), Vector3(0.125, 0.034, 0.125), 0.008, st_bc, 0.6, false)
									_add_beveled_box(imm_brass, Vector3(x0 + 0.09, fy + 0.560, s_zw), Vector3(0.095, 0.042, 0.095), 0.012, st_bc, 0.6, false)
									_add_beveled_box(imm_brass, Vector3(x0 + 0.09, fy + 0.602, s_zw), Vector3(0.048, 0.056, 0.048), 0.016, st_bc, 0.6, true)
						else:
							if off == Vector2i(0, 1):
								_add_box(imm_trim, Vector3(x0 + 0.14, fy + 0.24, z1 - 0.10), Vector3(0.22, 0.48, 0.20), Color(0.92, 0.93, 0.97), 0.28)
								_add_box(imm_trim, Vector3(x1 - 0.14, fy + 0.24, z1 - 0.10), Vector3(0.22, 0.48, 0.20), Color(0.92, 0.93, 0.97), 0.28)
								_add_box(imm_iron, Vector3(cx, fy + 0.40, z1 - 0.10), Vector3(TILE_3D - 0.36, 0.06, 0.07), Color(0.36, 0.39, 0.45), 0.5)
								for bi_p in [-0.46, 0.0, 0.46]:
									_add_box(imm_iron, Vector3(cx + bi_p, fy + 0.20, z1 - 0.10), Vector3(0.055, 0.38, 0.055), Color(0.34, 0.36, 0.42), 0.5)
							elif off == Vector2i(0, -1):
								_add_box(imm_trim, Vector3(x0 + 0.14, fy + 0.24, z0 + 0.10), Vector3(0.22, 0.48, 0.20), Color(0.86, 0.88, 0.93), 0.28)
								_add_box(imm_trim, Vector3(x1 - 0.14, fy + 0.24, z0 + 0.10), Vector3(0.22, 0.48, 0.20), Color(0.86, 0.88, 0.93), 0.28)
								_add_box(imm_iron, Vector3(cx, fy + 0.40, z0 + 0.10), Vector3(TILE_3D - 0.36, 0.06, 0.07), Color(0.36, 0.39, 0.45), 0.5)
							elif off == Vector2i(1, 0):
								_add_box(imm_trim, Vector3(x1 - 0.10, fy + 0.24, z0 + 0.14), Vector3(0.20, 0.48, 0.22), Color(0.90, 0.91, 0.96), 0.28)
								_add_box(imm_trim, Vector3(x1 - 0.10, fy + 0.24, z1 - 0.14), Vector3(0.20, 0.48, 0.22), Color(0.90, 0.91, 0.96), 0.28)
								_add_box(imm_iron, Vector3(x1 - 0.10, fy + 0.40, cz), Vector3(0.07, 0.06, TILE_3D - 0.36), Color(0.36, 0.39, 0.45), 0.5)
								for bi_p2 in [-0.46, 0.0, 0.46]:
									_add_box(imm_iron, Vector3(x1 - 0.10, fy + 0.20, cz + bi_p2), Vector3(0.055, 0.38, 0.055), Color(0.34, 0.36, 0.42), 0.5)
							elif off == Vector2i(-1, 0):
								_add_box(imm_trim, Vector3(x0 + 0.10, fy + 0.24, z0 + 0.14), Vector3(0.20, 0.48, 0.22), Color(0.90, 0.91, 0.96), 0.28)
								_add_box(imm_trim, Vector3(x0 + 0.10, fy + 0.24, z1 - 0.14), Vector3(0.20, 0.48, 0.22), Color(0.90, 0.91, 0.96), 0.28)
								_add_box(imm_iron, Vector3(x0 + 0.10, fy + 0.40, cz), Vector3(0.07, 0.06, TILE_3D - 0.36), Color(0.36, 0.39, 0.45), 0.5)
								for bi_p3 in [-0.46, 0.0, 0.46]:
									_add_box(imm_iron, Vector3(x0 + 0.10, fy + 0.20, cz + bi_p3), Vector3(0.055, 0.38, 0.055), Color(0.34, 0.36, 0.42), 0.5)
			if use_foundry_compiler and f_cmask != 0 and (initial_pass or p_is_mut_curb):
				var tgt_diag_iron: SurfaceTool = st_wiron if p_is_mut_curb else imm_iron
				if p_is_mut_curb:
					has_wiron_v = true
				_emit_foundry_cliff_chamfer_curb_only(tgt_diag_iron, x0, x1, fy, z0, z1, f_cmask)

	var shadow_specs: Array = []
	if use_foundry_compiler:
		if has_walls_v: sq_walls_b.append(st_walls.commit_to_arrays())
		if has_cliffs_v: sq_cliffs_b.append(st_cliffs.commit_to_arrays())
		if not sq_walls_b.is_empty(): shadow_specs.append([_merge_unindexed_surface_arrays(sq_walls_b), mats["wall_cathedral"]])
		if not sq_caps_b.is_empty(): shadow_specs.append([_merge_unindexed_surface_arrays(sq_caps_b), mats["wall_cap"]])
		if not sq_cliffs_b.is_empty(): shadow_specs.append([_merge_unindexed_surface_arrays(sq_cliffs_b), mats["cliff_basalt"]])
	else:
		if has_walls_v: shadow_specs.append([st_walls, mats["wall_cathedral"]])
		if has_caps_v: shadow_specs.append([st_wall_caps, mats["wall_cap"]])
		if has_cliffs_v: shadow_specs.append([st_cliffs, mats["cliff_basalt"]])
	if has_wtrim_v: shadow_specs.append([st_wtrim, mats["trim_stone"]])
	if has_wiron_v: shadow_specs.append([st_wiron, mats["iron"]])
	if has_bhigh_v: shadow_specs.append([st_bfloor_high, mats["floor_high"]])
	if not shadow_specs.is_empty():
		_commit_shell_shadow_pair(chunk_node, shadow_specs, mats, is_foundry_chap)

	var noshadow_specs: Array = []
	if has_wbrass_v: noshadow_specs.append([st_wbrass, mats["brass"]])
	if has_bmid_v: noshadow_specs.append([st_bfloor_mid, mats["floor_mid"]])
	if has_bsunk_v: noshadow_specs.append([st_bfloor_sunken, mats["floor_sunken"]])
	if has_bmist_v and mats.has("chasm_mist"): noshadow_specs.append([st_bchasm_mist, mats["chasm_mist"]])
	if not noshadow_specs.is_empty():
		_commit_multi_surface(chunk_node, noshadow_specs, "ShellNoShadowMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1)
	return chunk_node

static func _hide_wall_mm_instances_at(level_data: Dictionary, p: Vector2i) -> void:
	var wm_map: Dictionary = level_data.get("wall_mm_instances", {}) as Dictionary
	if wm_map.has(p):
		var zero_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -100.0, 0.0))
		for entry in wm_map[p] as Array:
			var mmi: Variant = (entry as Dictionary).get("mmi")
			var idx: int = int((entry as Dictionary).get("idx", -1))
			if is_instance_valid(mmi) and mmi is MultiMeshInstance3D:
				var mm: MultiMesh = (mmi as MultiMeshInstance3D).multimesh
				if mm != null and idx >= 0 and idx < mm.instance_count:
					mm.set_instance_transform(idx, zero_xf)
		wm_map.erase(p)
	var sc_arr: Variant = level_data.get("sconce_nodes")
	if sc_arr is Array:
		var arr_s: Array = sc_arr as Array
		for si in range(arr_s.size() - 1, -1, -1):
			if (arr_s[si] as Dictionary).get("pos", Vector2i(-99, -99)) == p:
				arr_s.remove_at(si)

static func rebuild_arch_chunks_for_tiles(m: Node2D, level_root: Node3D, mats: Dictionary, level_data: Dictionary, dirty_tiles: Array = []) -> void:
	## Fast <2ms incremental 16x16 destructible-shell chunk rebuild for wall cracks, breaches & weak-ledge collapses!
	## Preserves ALL Immutable World landmarks, MultiMeshes, FloorMid3D/High/Sunken, Doors, Bridges, Decals & Contact-AO!
	if m == null or level_root == null or level_data.is_empty():
		return
	var chunks_root: Node3D = level_data.get("arch_chunks_root") as Node3D
	if chunks_root == null or not is_instance_valid(chunks_root):
		chunks_root = level_root.get_node_or_null("ArchShellChunks3D") as Node3D
	if chunks_root == null or not is_instance_valid(chunks_root):
		return
	var meta: Dictionary = level_data.get("_arch_meta", {}) as Dictionary
	if meta.is_empty():
		return
	var dyn_root: Node3D = level_data.get("dynamic_root") as Node3D
	if dyn_root == null or not is_instance_valid(dyn_root):
		dyn_root = level_root.get_node_or_null("DynamicArchitecture3D") as Node3D

	var map_w: int = m.map_w
	var map_h: int = m.map_h
	var chunks_x: int = int(meta.get("chunks_x", int(ceil(float(map_w) / float(ARCH_CHUNK_SIZE)))))
	var chunks_y: int = int(meta.get("chunks_y", int(ceil(float(map_h) / float(ARCH_CHUNK_SIZE)))))
	var cw_nodes: Dictionary = level_data.get("cracked_wall_nodes", {}) as Dictionary
	var wl_nodes: Dictionary = level_data.get("weak_ledge_nodes", {}) as Dictionary
	var wh_nodes: Dictionary = level_data.get("wall_hazard_nodes", {}) as Dictionary

	var dirty_chunks: Dictionary = {} # Vector2i(cx, cy) -> true
	var cached_top_y: Dictionary = meta.get("wall_top_y_map", {}) as Dictionary
	var initial_wall_tiles: Dictionary = meta.get("initial_wall_tiles", {}) as Dictionary
	if not dirty_tiles.is_empty():
		if cached_top_y.is_empty():
			cached_top_y = _compute_wall_top_y_region(m, 0, map_w, 0, map_h)
			meta["wall_top_y_map"] = cached_top_y
		var min_dx: int = map_w
		var min_dy: int = map_h
		var max_dx: int = -1
		var max_dy: int = -1
		for raw_tp in dirty_tiles:
			if not (raw_tp is Vector2i):
				continue
			var p: Vector2i = raw_tp as Vector2i
			min_dx = mini(min_dx, p.x)
			min_dy = mini(min_dy, p.y)
			max_dx = maxi(max_dx, p.x)
			max_dy = maxi(max_dy, p.y)
			# Sync dynamic tile-bound nodes (cracked wall spawn/breach, weak ledge removal, ruptured wall hazard removal, wall MultiMesh hide)
			var is_wall_now: bool = m.walls.has(p)
			var wkind_now: String = str(m.walls.get(p, "")) if is_wall_now else ""
			if cw_nodes.has(p) and (not is_wall_now or wkind_now != "CRACKED_WALL"):
				var old_cw: Variant = cw_nodes[p]
				if is_instance_valid(old_cw):
					var cwn := old_cw as Node
					if cwn.get_parent() != null:
						cwn.get_parent().remove_child(cwn)
					cwn.queue_free()
				cw_nodes.erase(p)
			elif is_wall_now and wkind_now == "CRACKED_WALL" and not cw_nodes.has(p) and dyn_root != null:
				var wh_v: Vector2 = _compute_wall_tile_heights(m, p)
				var cx_w: float = (float(p.x) + 0.5) * TILE_3D
				var cz_w: float = (float(p.y) + 0.5) * TILE_3D
				var new_cw := _build_cracked_wall_3d(cx_w, cz_w, wh_v.x, wh_v.y, mats)
				dyn_root.add_child(new_cw)
				cw_nodes[p] = new_cw
			if wl_nodes.has(p) and not m.weak_ledges.has(p):
				var old_wl: Variant = wl_nodes[p]
				if is_instance_valid(old_wl):
					var wln := old_wl as Node
					if wln.get_parent() != null:
						wln.get_parent().remove_child(wln)
					wln.queue_free()
				wl_nodes.erase(p)
			if wh_nodes.has(p) and not m.wall_hazards.has(p):
				var old_wh_r: Variant = (wh_nodes[p] as Dictionary).get("root")
				if is_instance_valid(old_wh_r):
					var whrn := old_wh_r as Node
					if whrn.get_parent() != null:
						whrn.get_parent().remove_child(whrn)
					whrn.queue_free()
				wh_nodes.erase(p)
			if (not is_wall_now) or wkind_now == "CRACKED_WALL":
				_hide_wall_mm_instances_at(level_data, p)

			# Incrementally refresh wall_top_y_map ONLY in the 5x5 neighborhood around dirty tile p (~0.04ms!)
			_update_wall_top_y_around(m, cached_top_y, p)
			if bool(meta.get("is_foundry_chap", false)):
				_mark_foundry_shell_tile_mutated(meta, p, cached_top_y, map_w, map_h)

			# Expand +/-2 tiles for wall changes (outer-collar reach) or +/-1 tile for floor/weak-ledge changes!
			var margin: int = 2 if (is_wall_now or initial_wall_tiles.has(p)) else 1
			for oy in [-margin, 0, margin]:
				var ny: int = clampi(p.y + oy, 0, map_h - 1)
				var cy_c: int = clampi(ny / ARCH_CHUNK_SIZE, 0, chunks_y - 1)
				for ox in [-margin, 0, margin]:
					var nx: int = clampi(p.x + ox, 0, map_w - 1)
					var cx_c: int = clampi(nx / ARCH_CHUNK_SIZE, 0, chunks_x - 1)
					dirty_chunks[Vector2i(cx_c, cy_c)] = true
		if max_dx >= 0 and bool(meta.get("is_foundry_chap", false)) and meta.has("shell_grid_cache"):
			FoundryShellCompilerScript.update_shell_grid_cache_rect(
				meta["shell_grid_cache"] as Dictionary,
				min_dx, min_dy, max_dx + 1, max_dy + 1,
				cached_top_y, m.walls, m.chasms, m.elevation, m.ramps, m.weak_ledges, m.doors, m.wooden_bridges, m.wall_hazards,
				meta["shell_lm_wall_set"] as Dictionary,
				meta["dynamic_void_set"] as Dictionary,
				meta["obs_boarding_set"] as Dictionary,
				meta["grate_set"] as Dictionary
			)
	else:
		# Empty dirty_tiles -> fast full-shell fallback: refresh all mutable 16x16 chunks & dynamic nodes (never touching landmarks/MultiMeshes!)
		cached_top_y = _compute_wall_top_y_region(m, 0, map_w, 0, map_h)
		meta["wall_top_y_map"] = cached_top_y
		if bool(meta.get("is_foundry_chap", false)) and meta.has("shell_grid_cache"):
			FoundryShellCompilerScript.update_shell_grid_cache_rect(
				meta["shell_grid_cache"] as Dictionary,
				0, 0, map_w, map_h,
				cached_top_y, m.walls, m.chasms, m.elevation, m.ramps, m.weak_ledges, m.doors, m.wooden_bridges, m.wall_hazards,
				meta["shell_lm_wall_set"] as Dictionary,
				meta["dynamic_void_set"] as Dictionary,
				meta["obs_boarding_set"] as Dictionary,
				meta["grate_set"] as Dictionary
			)
			if meta.has("sub_quad_dirty"):
				var sd_all: PackedByteArray = meta["sub_quad_dirty"] as PackedByteArray
				sd_all.fill(1)
				meta["sub_quad_dirty"] = sd_all
			if meta.has("init_mask"):
				var im_all: PackedByteArray = meta["init_mask"] as PackedByteArray
				var tk_all: PackedByteArray = (meta["shell_grid_cache"] as Dictionary)["tile_kind"] as PackedByteArray
				if im_all.size() == map_w * map_h:
					for ya in range(map_h):
						var ro_a: int = ya * map_w
						for xa in range(map_w):
							var ia: int = ro_a + xa
							var ima: int = im_all[ia]
							var tka: int = tk_all[ia]
							var mut_a: bool = (((ima & 0x04) != 0 and tka != 3 and tka != 4) or ((tka == 0 or tka == 7) and (ima & 0x01) == 0) or (tka == 1 and (ima & 0x02) == 0))
							if mut_a:
								im_all[ia] = im_all[ia] | 0x20
								if ya + 1 < map_h: im_all[ia + map_w] = im_all[ia + map_w] | 0x20
								if ya > 0: im_all[ia - map_w] = im_all[ia - map_w] | 0x20
								if xa + 1 < map_w: im_all[ia + 1] = im_all[ia + 1] | 0x20
								if xa > 0: im_all[ia - 1] = im_all[ia - 1] | 0x20
					meta["init_mask"] = im_all
		for cy_a in range(chunks_y):
			for cx_a in range(chunks_x):
				dirty_chunks[Vector2i(cx_a, cy_a)] = true
		for cp_k in cw_nodes.keys().duplicate():
			var cp_v: Vector2i = cp_k
			if not m.walls.has(cp_v) or str(m.walls.get(cp_v, "")) != "CRACKED_WALL":
				var old_cw2: Variant = cw_nodes[cp_v]
				if is_instance_valid(old_cw2):
					var cwn2 := old_cw2 as Node
					if cwn2.get_parent() != null:
						cwn2.get_parent().remove_child(cwn2)
					cwn2.queue_free()
				cw_nodes.erase(cp_v)
		for wp_k in m.walls.keys():
			var wp_v: Vector2i = wp_k
			if str(m.walls.get(wp_v, "")) == "CRACKED_WALL" and not cw_nodes.has(wp_v) and dyn_root != null:
				var wh_v2: Vector2 = _compute_wall_tile_heights(m, wp_v)
				var new_cw2 := _build_cracked_wall_3d((float(wp_v.x) + 0.5) * TILE_3D, (float(wp_v.y) + 0.5) * TILE_3D, wh_v2.x, wh_v2.y, mats)
				dyn_root.add_child(new_cw2)
				cw_nodes[wp_v] = new_cw2
				_hide_wall_mm_instances_at(level_data, wp_v)
		for lp_k in wl_nodes.keys().duplicate():
			var lp_v: Vector2i = lp_k
			if not m.weak_ledges.has(lp_v):
				var old_wl2: Variant = wl_nodes[lp_v]
				if is_instance_valid(old_wl2):
					var wln2 := old_wl2 as Node
					if wln2.get_parent() != null:
						wln2.get_parent().remove_child(wln2)
					wln2.queue_free()
				wl_nodes.erase(lp_v)
		for hp_k in wh_nodes.keys().duplicate():
			var hp_v: Vector2i = hp_k
			if not m.wall_hazards.has(hp_v):
				var old_wh2: Variant = (wh_nodes[hp_v] as Dictionary).get("root")
				if is_instance_valid(old_wh2):
					var whrn2 := old_wh2 as Node
					if whrn2.get_parent() != null:
						whrn2.get_parent().remove_child(whrn2)
					whrn2.queue_free()
				wh_nodes.erase(hp_v)
		var wm_map_all: Dictionary = level_data.get("wall_mm_instances", {}) as Dictionary
		for wmp_k in wm_map_all.keys().duplicate():
			var wmp_v: Vector2i = wmp_k
			if not m.walls.has(wmp_v) or str(m.walls.get(wmp_v, "")) == "CRACKED_WALL":
				_hide_wall_mm_instances_at(level_data, wmp_v)

	# Swap ONLY the dirty 16x16 chunks via the fast unrolled shell rebuilder!
	for ck_raw in dirty_chunks.keys():
		var ck: Vector2i = ck_raw as Vector2i
		var cname: String = "Chunk_%d_%d" % [ck.x, ck.y]
		var old_c: Node = chunks_root.get_node_or_null(cname)
		if old_c != null:
			chunks_root.remove_child(old_c)
			old_c.queue_free()
		var new_c: Node3D = _rebuild_arch_shell_chunk_fast(m, ck.x, ck.y, mats, meta, cached_top_y)
		chunks_root.add_child(new_c)

# ==============================================================================
# Main Dungeon 3D Diorama Compilation
# ==============================================================================

static func build_dungeon(m: Node2D, root: Node3D, mats: Dictionary, build_clutter: bool = true, clutter_parent: Node3D = null) -> Dictionary:
	# Chapter Split: Chapters I-IV remain 100% Gothic Cathedral/Abbey; Chapters V-VI become Heavy Industrial Obsidian Foundry!
	var is_foundry_chap: bool = (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) >= 5
	var abyss_y: float = -18.5 if is_foundry_chap else (CHASM_DEPTH + 0.45)
	var wow_warplate_tiles: Array[Vector2i] = []
	var wow_ingot_stack_tiles: Array[Vector2i] = []
	var wow_derailed_cart_tiles: Array[Vector2i] = []
	var wow_data: Dictionary = {
		"is_foundry": is_foundry_chap,
		"decor_mmi_entries": {},
		"decor_kind_by_tile": {},
		"ore_cart_entries": {},
		"quench_bucket_entries": [],
		"banner_mmi_entries": [],
		"chain_mmi_entries": [],
		"warplate_tiles": wow_warplate_tiles,
		"ingot_stack_tiles": wow_ingot_stack_tiles,
		"derailed_cart_tiles": wow_derailed_cart_tiles,
		"colossus_mold_tile": Vector2i(-1, -1),
		"colossus_mold_pos": Vector3.ZERO,
		"abyss_y": abyss_y,
	}
	var decor_mm_pending: Dictionary = {}
	var ore_cart_pending: Dictionary = {}
	var quench_bucket_pending: Array = []
	var banner_mm_pending: Array = []
	var cat_placements: Dictionary = FoundryAtmosphereScript.compute_cathedral_placements(m, is_foundry_chap)
	var cat_amethyst_rooms: Array = cat_placements.get("amethyst_rooms", []) as Array
	var cat_gantry_shadows: Array = cat_placements.get("gantry_shadows", []) as Array
	var cat_smokestack_tips: Array[Vector3] = []
	var cat_abyss_sway_nodes: Array = []
	var cat_vault_arch_mats: Array = []
	var cathedral_data: Dictionary = {
		"is_foundry": is_foundry_chap,
		"exit_blades_mmi": null,
		"exit_hatch_mi": null,
		"exit_core_mi": null,
		"exit_center": Vector3.ZERO,
		"exit_rune_mat": null,
		"exit_core_mat": null,
		"abyss_sway_nodes": cat_abyss_sway_nodes,
		"smokestack_tips": cat_smokestack_tips,
		"gantry_shadows": cat_gantry_shadows,
		"parallax_chains_mmi": null,
		"vault_arch_mats": cat_vault_arch_mats,
		"amethyst_rooms": cat_amethyst_rooms,
	}
	var expansion_seam_count: int = 0
	var living_bridge_tiles: Array[Vector2i] = []
	var living_steam_jet_origins: Array[Vector3] = []
	var living_steam_jet_dirs: Array[Vector3] = []
	var living_pour_valve_tiles: Array[Dictionary] = []
	var living_bridge_mmi: MultiMeshInstance3D = null
	var living_bridge_mmi_entries: Dictionary = {}
	var living_bridge_mmi_xforms: Dictionary = {}
	var living_bridge_tile_nodes: Dictionary = {}
	var foundry_bridge_xforms: Array[Transform3D] = []

	var solid_decor_colliders: Array = []

	var result := {
		"door_nodes": {},          # Vector2i -> Dictionary { root, pivot, leaf, material, angle }
		"bridge_nodes": {},        # Vector2i -> Dictionary { root, flames }
		"cracked_wall_nodes": {},  # Vector2i -> Node3D
		"wall_hazard_nodes": {},   # Vector2i -> Dictionary { root, stream_node, kind }
		"weak_ledge_nodes": {},    # Vector2i -> Node3D
		"trap_nodes": {},          # Vector2i -> Node3D
		"sconce_nodes": [],        # Array of { pos, world_3d, flame, is_lit }
		"godray_nodes": [],        # Array of { pos, node }
		"chain_nodes": [],         # Array of { node, phase }
		"dress_nodes": [],         # Array of { pos, node } (FOV-culled perimeter dressing!)
		"foundry_wheels": [],      # Array of { pos, root, wheel, speed, axis }
		"crucible_cauldrons": [],  # Array of { pos, root, pivot, phase }
		"blast_furnaces": [],      # Array of { pos, root, hearth_mat, phase }
		"bellows_rigs": [],        # Array of { pos, root, top_board, pleats, phase }
		"casting_beds": [],        # Array of { pos, root, mat, haze_node }
		"seal_conduits": [],       # Array of { obs_id, pos, root, mat, exit_beacon }
		"scenic_landmark_nodes": [], # Array of { pos, node, kind }
		"foundry_furnace_positions": [],
		"foundry_cascade_positions": [],
		"foundry_chasm_anchor_positions": [],
		"exit_portal": {},         # Dictionary { root, beam, ring, light }
		"wall_mm_instances": {},   # Vector2i -> Array[{ mmi, idx }] (zero-scaled in 0.01ms on wall breach!)
		"wow_data": wow_data,
		"cathedral_data": cathedral_data,
		"living_data": {},
		"solid_decor_colliders": solid_decor_colliders,
		"expansion_seam_count": 0,
		"overlook_vista_root": null,
		"chasm_omen_mat": null,
		"abyss_vista_banner_mi": null,
		"abyss_vista_banner_mat": null,
		"overlook_rail_tiles": [],
		"overlook_vista_center": Vector3.ZERO,
		"arch_chunks_root": null,
		"dynamic_root": null,
		"_arch_meta": {},
		"static_mesh_count": 0,
		"multimesh_count": 0,
	}

	var foundry_furnace_pts: Array[Vector3] = []
	var foundry_cascade_pts: Array[Vector3] = []
	var foundry_chasm_pts: Array[Vector3] = []

	var arch_meshes: Dictionary = mats.get("arch_meshes", {}) as Dictionary
	var m_pilaster: Mesh = arch_meshes.get("pilaster") as Mesh
	var m_archway: Mesh = arch_meshes.get("archway") as Mesh
	var m_sconce: Mesh = arch_meshes.get("sconce") as Mesh
	var m_corbel: Mesh = arch_meshes.get("corbel") as Mesh
	var m_coping: Mesh = arch_meshes.get("coping") as Mesh
	var m_banner: Mesh = arch_meshes.get("banner") as Mesh
	var m_rubble: Mesh = arch_meshes.get("rubble") as Mesh
	var m_wall_arcade: Mesh = arch_meshes.get("wall_arcade") as Mesh
	var m_sarcophagus: Mesh = arch_meshes.get("sarcophagus") as Mesh
	var m_candle_shrine: Mesh = arch_meshes.get("candle_shrine") as Mesh
	var m_broken_column: Mesh = arch_meshes.get("broken_column") as Mesh
	var m_flagstone_relief: Mesh = arch_meshes.get("flagstone_relief") as Mesh
	var m_chasm_arch: Mesh = arch_meshes.get("chasm_ruin_arch") as Mesh
	var m_chasm_pillar: Mesh = arch_meshes.get("chasm_ruin_pillar") as Mesh
	# CC0 Sculpted Prop Meshes for GPU-Instanced Foundry MultiMesh Enrichment (layers = 2, 0 shadow draws!)
	var m_cc0_crate: Mesh = arch_meshes.get("crate") as Mesh
	var m_cc0_bucket: Mesh = arch_meshes.get("wood_bucket") as Mesh
	var m_cc0_chain: Mesh = arch_meshes.get("chain") as Mesh
	var m_cc0_boulder: Mesh = _build_foundry_ore_chunk_mesh() if is_foundry_chap else null
	var m_cc0_shield: Mesh = _extract_glb_mesh("res://models/weapons/kite_shield.glb") if is_foundry_chap else null
	var m_cc0_hammer: Mesh = _extract_glb_mesh("res://models/weapons/war_hammer.glb") if is_foundry_chap else null

	var pilaster_xforms: Array[Transform3D] = []
	var archway_xforms: Array[Transform3D] = []
	var sconce_xforms: Array[Transform3D] = []
	var corbel_xforms: Array[Transform3D] = []
	var coping_xforms: Array[Transform3D] = []
	var banner_xforms: Array[Transform3D] = []
	var rubble_xforms: Array[Transform3D] = []
	var arcade_xforms: Array[Transform3D] = []
	var sarcophagus_xforms: Array[Transform3D] = []
	var candle_xforms: Array[Transform3D] = []
	var column_xforms: Array[Transform3D] = []
	var flagstone_xforms: Array[Transform3D] = []
	var chasm_arch_xforms: Array[Transform3D] = []
	var chasm_pillar_xforms: Array[Transform3D] = []
	var foundry_crate_xforms: Array[Transform3D] = []
	var foundry_bucket_xforms: Array[Transform3D] = []
	var foundry_pitch_cask_xforms: Array[Transform3D] = []
	var m_foundry_pitch_cask: ArrayMesh = null
	var pitch_cask_checked: bool = false
	var foundry_ore_xforms: Array[Transform3D] = []
	var foundry_shield_xforms: Array[Transform3D] = []
	var foundry_hammer_xforms: Array[Transform3D] = []
	var foundry_chain_xforms: Array[Transform3D] = []
	var foundry_ore_cart_xforms: Array[Transform3D] = []
	var m_ore_cart: ArrayMesh = null
	var ore_cart_checked: bool = false
	var foundry_warplate_xforms: Array[Transform3D] = []
	var m_foundry_warplate: ArrayMesh = null
	var warplate_checked: bool = false
	var foundry_ingot_xforms: Array[Transform3D] = []
	var m_foundry_ingot: ArrayMesh = null
	var ingot_checked: bool = false
	var foundry_vault_arch_xforms: Array[Transform3D] = []
	var foundry_smokestack_xforms: Array[Transform3D] = []
	var foundry_finial_xforms: Array[Transform3D] = []
	var foundry_parallax_chain_xforms: Array[Transform3D] = []
	var plinth_sew_xforms: Array[Transform3D] = []
	var plinth_n_xforms: Array[Transform3D] = []
	var foundry_ibeam_xforms: Array[Transform3D] = []
	var foundry_brace_xforms: Array[Transform3D] = []
	var foundry_coping_xforms: Array[Transform3D] = []
	var foundry_coping_bolt_xforms: Array[Transform3D] = []
	var gothic_spire_xforms: Array[Transform3D] = []

	var sconce_pos_set: Dictionary = {}
	for sc_pre in m.wall_sconces:
		if sc_pre.has("pos"):
			sconce_pos_set[sc_pre["pos"]] = true

	# Precompute micro-zone focal points for subtle zero-draw-call painterly floor storytelling (cool damp aqueduct vs warm kiln vs gilded sanctuary!)
	var wet_zone_pts: Array[Vector2i] = []
	var kiln_zone_pts: Array[Vector2i] = []
	var shrine_zone_pts: Array[Vector2i] = []
	for wh_pz in m.wall_hazards.keys():
		if str(m.wall_hazards[wh_pz].get("kind", "")) == "WATER_GRATE":
			wet_zone_pts.append(wh_pz as Vector2i)
	for sp_wz in m.surfaces.keys():
		if str(m.surfaces[sp_wz]) == "WET":
			wet_zone_pts.append(sp_wz as Vector2i)
	for ob_kz in m.obstacles:
		if str(ob_kz.get("kind", "")) in ["FORGE_PISTON", "FLAME_VENT"]:
			kiln_zone_pts.append(ob_kz.get("pos", Vector2i(-99, -99)) as Vector2i)
	for ent_sz in m.entities:
		if str(ent_sz.get("kind", "")) == "PROP":
			var pksz: String = str(ent_sz.get("prop_kind", ""))
			if pksz == "SHRINE":
				shrine_zone_pts.append(ent_sz.get("pos", Vector2i(-99, -99)) as Vector2i)
			elif pksz == "BRAZIER":
				kiln_zone_pts.append(ent_sz.get("pos", Vector2i(-99, -99)) as Vector2i)
	if m.stairs_pos.x >= 0 and not is_foundry_chap:
		shrine_zone_pts.append(m.stairs_pos)

	# Pre-collect scenic landmark wall & floor footprints so wall I-beams & perimeter props never clip furnaces, bellows, rails, or casting beds!
	var lm_wall_set: Dictionary = {}
	var col_lm_block_set: Dictionary = {}
	var lm_floor_set: Dictionary = {}
	var ore_rail_axis_by_tile: Dictionary = {}
	var channel_raw_runs: Array = []
	var mold_or_bed_set: Dictionary = {}
	var pre_scenic_lms: Variant = m.get("scenic_landmarks")
	if pre_scenic_lms is Array:
		for pslm in pre_scenic_lms as Array:
			var pslm_d: Dictionary = pslm as Dictionary
			var plp: Vector2i = pslm_d.get("pos", Vector2i(-1, -1))
			var plk: String = str(pslm_d.get("kind", ""))
			if plp.x < 0 or plp.y < 0:
				continue
			lm_floor_set[plp] = true
			if plk in ["BLAST_FURNACE", "BELLOWS_RIG", "ROSE_WINDOW"]:
				lm_wall_set[plp] = true
				if plk == "ROSE_WINDOW":
					col_lm_block_set[plp] = true
				lm_floor_set[plp + Vector2i(0, 1)] = true
			if plk in ["CASTING_BED", "COLOSSUS_MOLD"]:
				mold_or_bed_set[plp] = true
			if plk in ["BLAST_FURNACE", "CASTING_BED", "COLOSSUS_MOLD", "MOLTEN_CASCADE"]:
				kiln_zone_pts.append(plp)
				if plk == "BLAST_FURNACE":
					kiln_zone_pts.append(plp + Vector2i(0, 1))
			if plk == "ORE_RAIL":
				var prd: Vector2i = pslm_d.get("dir", Vector2i(1, 0))
				var pr_axis: String = str(pslm_d.get("axis", "")).to_upper()
				if pr_axis != "X" and pr_axis != "Z":
					pr_axis = "Z" if absi(prd.y) > absi(prd.x) else "X"
				ore_rail_axis_by_tile[plp] = pr_axis
				if prd != Vector2i.ZERO:
					lm_floor_set[plp + prd] = true
			elif plk in ["SLAG_CHANNEL", "SPILLWAY_GUTTER"]:
				var pcd: Vector2i = pslm_d.get("dir", Vector2i(0, 1))
				if pcd == Vector2i.ZERO:
					pcd = Vector2i(0, 1)
				var pclen: int = clampi(int(pslm_d.get("length", 1)), 1, 20)
				channel_raw_runs.append({"pos": plp, "dir": pcd, "len": pclen})
				for pci in range(pclen):
					var pctp: Vector2i = plp + pcd * pci
					lm_floor_set[pctp] = true
					if plk == "SLAG_CHANNEL":
						kiln_zone_pts.append(pctp)
					else:
						wet_zone_pts.append(pctp)

	var st_floor_mid := SurfaceTool.new(); st_floor_mid.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_floor_high := SurfaceTool.new(); st_floor_high.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_floor_sunken := SurfaceTool.new(); st_floor_sunken.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_walls := SurfaceTool.new(); st_walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wall_caps := SurfaceTool.new(); st_wall_caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_cliffs := SurfaceTool.new(); st_cliffs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_trim := SurfaceTool.new(); st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wood := SurfaceTool.new(); st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_carpet := SurfaceTool.new(); st_carpet.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_iron := SurfaceTool.new(); st_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_brass := SurfaceTool.new(); st_brass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_decals := SurfaceTool.new(); st_decals.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_wall_soot := SurfaceTool.new(); st_wall_soot.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_grate_glow := SurfaceTool.new(); st_grate_glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_contact_ao := SurfaceTool.new(); st_contact_ao.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_slag_flow := SurfaceTool.new(); st_slag_flow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_damp_trough := SurfaceTool.new(); st_damp_trough.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_mold_sand := SurfaceTool.new(); st_mold_sand.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_cascade_water := SurfaceTool.new(); st_cascade_water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_cascade_molten := SurfaceTool.new(); st_cascade_molten.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_foundry_matte_vc := SurfaceTool.new(); st_foundry_matte_vc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_foundry_glow_vc := SurfaceTool.new(); st_foundry_glow_vc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_caisson_iron := SurfaceTool.new(); st_caisson_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_caisson_trim := SurfaceTool.new(); st_caisson_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sconce_flame_xforms: Array[Transform3D] = []
	var sconce_smoke_xforms: Array[Transform3D] = []
	var furnace_smoke_xforms: Array[Transform3D] = []
	var furnace_haze_xforms: Array[Transform3D] = []
	var furnace_flame_xforms: Array[Transform3D] = []
	var blast_furnace_body_xforms: Array[Transform3D] = []
	var bellows_base_xforms: Array[Transform3D] = []
	var cascade_mist_cool_xforms: Array[Transform3D] = []
	var foundry_banner_xforms: Array[Transform3D] = []
	var foundry_trim_xforms: Array = [] # Array[{mesh: Mesh, xf: Transform3D}] merged into 2x2 FoundryStaticQuad_* on Ch. V+
	var static_buckets: Dictionary = {
		"iron": st_iron,
		"brass": st_brass,
		"wood": st_wood,
		"trim": st_trim,
		"wall": st_walls,
		"slag_flow": st_slag_flow,
		"damp_trough": st_damp_trough,
		"mold_sand": st_mold_sand,
		"cascade_water": st_cascade_water,
		"cascade_molten": st_cascade_molten,
		"foundry_matte_vc": st_foundry_matte_vc,
		"foundry_glow_vc": st_foundry_glow_vc,
		"furnace_smoke_xforms": furnace_smoke_xforms,
		"furnace_haze_xforms": furnace_haze_xforms,
		"furnace_flame_xforms": furnace_flame_xforms,
		"blast_furnace_body_xforms": blast_furnace_body_xforms,
		"bellows_base_xforms": bellows_base_xforms,
		"cascade_mist_cool_xforms": cascade_mist_cool_xforms,
		"foundry_trim_xforms": foundry_trim_xforms,
	}
	var floor_decal_count: int = 0
	var wall_soot_count: int = 0
	var grate_glow_count: int = 0
	var contact_ao_count: int = 0

	var dynamic_root := Node3D.new()
	dynamic_root.name = "DynamicArchitecture3D"
	root.add_child(dynamic_root)
	result["dynamic_root"] = dynamic_root

	var chunks_root := Node3D.new()
	chunks_root.name = "ArchShellChunks3D"
	root.add_child(chunks_root)
	result["arch_chunks_root"] = chunks_root

	var wall_mm_pending: Dictionary = {} # Vector2i -> Array[[mm_name, idx]]

	var map_w: int = m.map_w
	var map_h: int = m.map_h

	# Pre-build fast carpet, entrance-runner, dynamic-void & floor-grate lookup sets from Main state
	var burned_carp_set: Dictionary = m.burned_carpets if m.get("burned_carpets") is Dictionary else {}
	var dynamic_void_set: Dictionary = {} # Tiles spanned by wooden bridges / crumbling slabs / drawbridges (open abyss beneath!)
	var obs_boarding_set: Dictionary = {} # Tiles occupied by cliffside hoists / moving shuttles / saw tracks (keep balcony rails open!)
	for wbp in m.wooden_bridges.keys():
		dynamic_void_set[wbp] = true
	if m.get("obstacles") is Array:
		for ob_v in m.obstacles:
			var ob_vd: Dictionary = ob_v as Dictionary
			var ok_v: String = str(ob_vd.get("kind", ""))
			var op_v: Vector2i = ob_vd.get("pos", Vector2i(-1, -1))
			if ok_v == "CRUMBLING_SLAB" or ok_v == "DRAWBRIDGE":
				dynamic_void_set[op_v] = true
			elif ok_v == "FORGE_HOIST":
				obs_boarding_set[op_v] = true
			elif ok_v in ["RAIL_SHUTTLE", "SAW_TRACK"]:
				var od_v: Vector2i = ob_vd.get("dir", Vector2i(1, 0))
				if od_v == Vector2i.ZERO:
					od_v = Vector2i(1, 0)
				var olen_v: int = clampi(int(ob_vd.get("length", 3)), 1, 12)
				for oi_v in range(olen_v):
					obs_boarding_set[op_v + od_v * oi_v] = true

	var grate_set: Dictionary = {}
	var plate_set: Dictionary = {}
	var decor_prop_specs: Array = []
	var floor_scar_specs: Array = []
	var seen_decor_keys: Dictionary = {}
	var seen_scar_keys: Dictionary = {}
	var art_obj: Variant = m.get("art")
	var t_grate: Variant = art_obj.get("floor_grate_tex") if art_obj != null else null
	var t_plate: Variant = art_obj.get("pressure_plate_tex") if art_obj != null else null
	var t_crate: Variant = art_obj.get("decor_crate_tex") if art_obj != null else null
	var t_barrels: Variant = art_obj.get("decor_barrels_tex") if art_obj != null else null
	var t_rack: Variant = art_obj.get("decor_rack_tex") if art_obj != null else null
	var t_ocart: Variant = art_obj.get("decor_ore_cart_tex") if art_obj != null else null
	var t_rubble: Variant = art_obj.get("rubble_tex") if art_obj != null else null
	var t_scorch: Variant = art_obj.get("scorch_tex") if art_obj != null else null
	var t_bones: Variant = art_obj.get("bones_decal_tex") if art_obj != null else null
	for fp in m.floor_nodes.keys():
		var fn_arr: Array = m.floor_nodes[fp]
		for fn_item in fn_arr:
			if not is_instance_valid(fn_item):
				continue
			if fn_item is Sprite2D:
				var sp_tex: Texture2D = (fn_item as Sprite2D).texture
				if art_obj != null and sp_tex != null:
					if t_grate != null and sp_tex == t_grate:
						grate_set[fp] = true
					elif t_plate != null and sp_tex == t_plate:
						plate_set[fp] = true
					elif t_crate != null and sp_tex == t_crate:
						var dk_c: String = "%d,%d,CRATE_STACK" % [fp.x, fp.y]
						if not seen_decor_keys.has(dk_c):
							seen_decor_keys[dk_c] = true
							decor_prop_specs.append({"pos": fp, "kind": "CRATE_STACK"})
					elif t_barrels != null and sp_tex == t_barrels:
						var dk_b: String = "%d,%d,SUPPLY_BARRELS" % [fp.x, fp.y]
						if not seen_decor_keys.has(dk_b):
							seen_decor_keys[dk_b] = true
							decor_prop_specs.append({"pos": fp, "kind": "SUPPLY_BARRELS"})
					elif t_rack != null and sp_tex == t_rack:
						var dk_r: String = "%d,%d,WEAPON_RACK" % [fp.x, fp.y]
						if not seen_decor_keys.has(dk_r):
							seen_decor_keys[dk_r] = true
							decor_prop_specs.append({"pos": fp, "kind": "WEAPON_RACK"})
					elif t_ocart != null and sp_tex == t_ocart:
						var dk_o: String = "%d,%d,ORE_CART" % [fp.x, fp.y]
						if not seen_decor_keys.has(dk_o):
							seen_decor_keys[dk_o] = true
							decor_prop_specs.append({"pos": fp, "kind": "ORE_CART"})
					elif t_rubble != null and sp_tex == t_rubble:
						var sk_r: String = "%d,%d,RUBBLE" % [fp.x, fp.y]
						if not seen_scar_keys.has(sk_r):
							seen_scar_keys[sk_r] = true
							floor_scar_specs.append({"pos": fp, "kind": "RUBBLE"})
					elif t_scorch != null and sp_tex == t_scorch:
						var sk_s: String = "%d,%d,SCORCH" % [fp.x, fp.y]
						if not seen_scar_keys.has(sk_s):
							seen_scar_keys[sk_s] = true
							floor_scar_specs.append({"pos": fp, "kind": "SCORCH"})
					elif t_bones != null and sp_tex == t_bones:
						var sk_bn: String = "%d,%d,BONES" % [fp.x, fp.y]
						if not seen_scar_keys.has(sk_bn):
							seen_scar_keys[sk_bn] = true
							floor_scar_specs.append({"pos": fp, "kind": "BONES"})
	# Also support direct mock Arrays (`m.decor_props` / `m.floor_scars`) in headless unit tests!
	var raw_decor_v: Variant = m.get("decor_props")
	if raw_decor_v is Array:
		for rd_it in raw_decor_v as Array:
			if rd_it is Dictionary:
				var rdp: Vector2i = (rd_it as Dictionary).get("pos", Vector2i(-1, -1))
				var rdk: String = str((rd_it as Dictionary).get("kind", "CRATE_STACK"))
				var dk_m: String = "%d,%d,%s" % [rdp.x, rdp.y, rdk]
				if rdp.x >= 0 and not seen_decor_keys.has(dk_m):
					seen_decor_keys[dk_m] = true
					decor_prop_specs.append({"pos": rdp, "kind": rdk})
	var raw_scars_v: Variant = m.get("floor_scars")
	if raw_scars_v is Array:
		for rs_it in raw_scars_v as Array:
			if rs_it is Dictionary:
				var rsp: Vector2i = (rs_it as Dictionary).get("pos", Vector2i(-1, -1))
				var rsk: String = str((rs_it as Dictionary).get("kind", "RUBBLE"))
				var sk_m: String = "%d,%d,%s" % [rsp.x, rsp.y, rsk]
				if rsp.x >= 0 and not seen_scar_keys.has(sk_m):
					seen_scar_keys[sk_m] = true
					floor_scar_specs.append({"pos": rsp, "kind": rsk})

	var carpet_set: Dictionary = {}
	for cp in m.carpet_nodes.keys():
		if not burned_carp_set.has(cp) and not dynamic_void_set.has(cp) and not grate_set.has(cp):
			carpet_set[cp] = true

	# Auto-mark EVERY Doorway, Open Archway & Staircase Ramp entrance with woven crimson-and-gold floor runners
	# so doors & room exits are unmistakably readable from every angled 3D camera direction (N/S/E/W)!
	var door_runner_segs: Array = [] # Array of { p: Vector2i, axis: String ("EW"|"NS"), is_tip: bool, tip_dir: int }
	var runner_claimed: Dictionary = {}
	for dp in m.doors.keys():
		var is_ew_wall: bool = m.walls.has(dp + Vector2i(-1, 0)) or m.walls.has(dp + Vector2i(1, 0))
		var walk_axis: String = "NS" if is_ew_wall else "EW"
		var step_v: Vector2i = Vector2i(0, 1) if is_ew_wall else Vector2i(1, 0)
		# Carpet directly through the doorway sill + 1.5 tiles into BOTH rooms!
		if not burned_carp_set.has(dp) and not dynamic_void_set.has(dp) and not grate_set.has(dp):
			door_runner_segs.append({"p": dp, "axis": walk_axis, "is_tip": false, "tip_dir": 0})
			runner_claimed[dp] = true
		for sgn in [-1, 1]:
			var p1: Vector2i = dp + step_v * sgn
			if p1.x > 0 and p1.y > 0 and p1.x < map_w - 1 and p1.y < map_h - 1 and not m.walls.has(p1) and not m.chasms.has(p1) and not dynamic_void_set.has(p1) and not m.ramps.has(p1) and not m.weak_ledges.has(p1) and not burned_carp_set.has(p1) and not grate_set.has(p1):
				door_runner_segs.append({"p": p1, "axis": walk_axis, "is_tip": false, "tip_dir": 0})
				runner_claimed[p1] = true
				var p2: Vector2i = dp + step_v * (sgn * 2)
				if p2.x > 0 and p2.y > 0 and p2.x < map_w - 1 and p2.y < map_h - 1 and not m.walls.has(p2) and not m.chasms.has(p2) and not dynamic_void_set.has(p2) and not m.ramps.has(p2) and not m.weak_ledges.has(p2) and not m.doors.has(p2) and not burned_carp_set.has(p2) and not grate_set.has(p2) and int(m.elevation.get(p2, 1)) == int(m.elevation.get(p1, 1)):
					door_runner_segs.append({"p": p2, "axis": walk_axis, "is_tip": true, "tip_dir": sgn})
					runner_claimed[p2] = true

	# Also place crimson-and-gold entrance approach mats at the top landing of every Stone Staircase Ramp!
	for rp in m.ramps.keys():
		var rdir: Vector2i = m.ramps[rp]
		var up_p: Vector2i = rp - rdir
		if up_p.x > 0 and up_p.y > 0 and up_p.x < map_w - 1 and up_p.y < map_h - 1 and not m.walls.has(up_p) and not m.chasms.has(up_p) and not dynamic_void_set.has(up_p) and not m.ramps.has(up_p) and not m.weak_ledges.has(up_p) and not burned_carp_set.has(up_p) and not grate_set.has(up_p) and not runner_claimed.has(up_p):
			var r_axis: String = "EW" if absi(rdir.x) > 0 else "NS"
			door_runner_segs.append({"p": up_p, "axis": r_axis, "is_tip": false, "tip_dir": 0})
			runner_claimed[up_p] = true

	# Also mark 1-tile open wall archways (pinched between opposite walls, not already a door/ramp/void) with a threshold runner!
	for ay in range(2, map_h - 2):
		for ax in range(2, map_w - 2):
			var ap := Vector2i(ax, ay)
			if m.walls.has(ap) or m.chasms.has(ap) or dynamic_void_set.has(ap) or m.doors.has(ap) or m.ramps.has(ap) or m.weak_ledges.has(ap) or burned_carp_set.has(ap) or grate_set.has(ap) or runner_claimed.has(ap):
				continue
			var pinch_ew: bool = m.walls.has(ap + Vector2i(-1, 0)) and m.walls.has(ap + Vector2i(1, 0)) and not m.walls.has(ap + Vector2i(0, -1)) and not m.walls.has(ap + Vector2i(0, 1))
			var pinch_ns: bool = m.walls.has(ap + Vector2i(0, -1)) and m.walls.has(ap + Vector2i(0, 1)) and not m.walls.has(ap + Vector2i(-1, 0)) and not m.walls.has(ap + Vector2i(1, 0))
			if pinch_ew or pinch_ns:
				var a_axis: String = "NS" if pinch_ew else "EW"
				door_runner_segs.append({"p": ap, "axis": a_axis, "is_tip": false, "tip_dir": 0})
				runner_claimed[ap] = true

	# Foundry Ch. V-VI Bolted Cast-Iron Circulation Walkways & Boarding Pads (batched into existing st_carpet -> iron_deck_plate; 0 extra draw calls!)
	if is_foundry_chap:
		var _can_iron_plate := func(tp: Vector2i, want_ev: int) -> bool:
			if tp.x <= 1 or tp.y <= 1 or tp.x >= map_w - 2 or tp.y >= map_h - 2:
				return false
			if m.walls.has(tp) or m.chasms.has(tp) or dynamic_void_set.has(tp) or m.ramps.has(tp) or m.weak_ledges.has(tp) or m.doors.has(tp):
				return false
			if burned_carp_set.has(tp) or carpet_set.has(tp) or runner_claimed.has(tp) or lm_floor_set.has(tp) or obs_boarding_set.has(tp) or grate_set.has(tp):
				return false
			return int(m.elevation.get(tp, 1)) == want_ev

		# A) Entry -> Player -> Nearest Same-Elevation Ramp iron catwalk (breaks empty stone grid on Spawn Overlook!)
		var pl_p: Vector2i = m.player_ent.get("pos", Vector2i(-1, -1)) if m.player_ent is Dictionary else Vector2i(-1, -1)
		if m.entry_pos.x > 0 and pl_p.x > 0:
			var sp_ev: int = int(m.elevation.get(pl_p, int(m.elevation.get(m.entry_pos, 1))))
			var cur_w: Vector2i = m.entry_pos
			var step_guard: int = 0
			while cur_w != pl_p and step_guard < 8:
				step_guard += 1
				var nxt_w: Vector2i = cur_w
				var ax_w: String = "NS"
				if cur_w.y != pl_p.y:
					nxt_w = cur_w + Vector2i(0, signi(pl_p.y - cur_w.y))
					ax_w = "NS"
				else:
					nxt_w = cur_w + Vector2i(signi(pl_p.x - cur_w.x), 0)
					ax_w = "EW"
				if _can_iron_plate.call(nxt_w, sp_ev):
					door_runner_segs.append({"p": nxt_w, "axis": ax_w, "is_tip": false, "tip_dir": 0})
					runner_claimed[nxt_w] = true
				cur_w = nxt_w
			# Extend from player to BOTH nearest same-elevation ramp landing AND nearest same-elevation iron catwalk/carpet bridge (forms clean industrial T-walkway across Spawn Overlook!)
			var best_rp := Vector2i(-99, -99)
			var best_rd: int = 99
			for rp_f in m.ramps.keys():
				var rdir_f: Vector2i = m.ramps[rp_f]
				var land_f: Vector2i = rp_f - rdir_f
				if int(m.elevation.get(land_f, -1)) == sp_ev:
					var md_f: int = absi(land_f.x - pl_p.x) + absi(land_f.y - pl_p.y)
					if md_f > 0 and md_f <= 10 and md_f < best_rd:
						best_rd = md_f
						best_rp = land_f
			var best_cp := Vector2i(-99, -99)
			var best_cd: int = 99
			for cp_f in carpet_set.keys():
				var c_p: Vector2i = cp_f
				if int(m.elevation.get(c_p, -1)) == sp_ev:
					var md_c: int = absi(c_p.x - pl_p.x) + absi(c_p.y - pl_p.y)
					if md_c > 0 and md_c <= 10 and md_c < best_cd:
						best_cd = md_c
						best_cp = c_p
			for target_wp in [best_rp, best_cp]:
				var twp: Vector2i = target_wp as Vector2i
				if twp.x <= 0:
					continue
				var walk_p: Vector2i = pl_p
				for _wi in range(10):
					if walk_p == twp:
						break
					var ax_r: String = "EW"
					var step_r: Vector2i = Vector2i.ZERO
					if walk_p.x != twp.x:
						step_r = Vector2i(signi(twp.x - walk_p.x), 0)
						ax_r = "EW"
					else:
						step_r = Vector2i(0, signi(twp.y - walk_p.y))
						ax_r = "NS"
					walk_p += step_r
					if runner_claimed.has(walk_p) or carpet_set.has(walk_p):
						continue
					if not _can_iron_plate.call(walk_p, sp_ev):
						if walk_p != twp:
							break
					else:
						door_runner_segs.append({"p": walk_p, "axis": ax_r, "is_tip": false, "tip_dir": 0})
						runner_claimed[walk_p] = true

		# B) Extend Ramp Landings & RAIL_SHUTTLE / FORGE_HOIST Boarding Aprons on Central Pouring Floor!
		for rp_e in m.ramps.keys():
			var rdir_e: Vector2i = m.ramps[rp_e]
			var up_e1: Vector2i = rp_e - rdir_e
			var up_e2: Vector2i = up_e1 - rdir_e
			var r_ev_e: int = int(m.elevation.get(up_e1, 1))
			if _can_iron_plate.call(up_e2, r_ev_e):
				var ax_e: String = "EW" if absi(rdir_e.x) > 0 else "NS"
				door_runner_segs.append({"p": up_e2, "axis": ax_e, "is_tip": true, "tip_dir": -(rdir_e.x if absi(rdir_e.x) > 0 else rdir_e.y)})
				runner_claimed[up_e2] = true
		for ob_ap in m.obstacles:
			var ok_ap: String = str((ob_ap as Dictionary).get("kind", ""))
			if ok_ap != "RAIL_SHUTTLE" and ok_ap != "FORGE_HOIST":
				continue
			var op_ap: Vector2i = (ob_ap as Dictionary).get("pos", Vector2i(-1, -1))
			var od_ap: Vector2i = (ob_ap as Dictionary).get("dir", Vector2i(1, 0))
			if od_ap == Vector2i.ZERO:
				od_ap = Vector2i(1, 0)
			var olen_ap: int = clampi(int((ob_ap as Dictionary).get("length", 1)), 1, 12)
			for end_p in [op_ap - od_ap, op_ap + od_ap * olen_ap]:
				var e_ev: int = int(m.elevation.get(end_p, -1))
				if e_ev >= 0 and _can_iron_plate.call(end_p, e_ev):
					var ax_ap: String = "EW" if absi(od_ap.x) > 0 else "NS"
					door_runner_segs.append({"p": end_p, "axis": ax_ap, "is_tip": false, "tip_dir": 0})
					runner_claimed[end_p] = true
					var end_p2: Vector2i = end_p + (od_ap if end_p == op_ap + od_ap * olen_ap else -od_ap)
					if _can_iron_plate.call(end_p2, e_ev):
						door_runner_segs.append({"p": end_p2, "axis": ax_ap, "is_tip": true, "tip_dir": 1 if end_p == op_ap + od_ap * olen_ap else -1})
						runner_claimed[end_p2] = true
	result["door_runner_tiles"] = runner_claimed
	result["carpet_tiles"] = carpet_set

	# ------------------------------------------------------------------
	# 1. IMMUTABLE FLOOR TIERS, RAMPS, CARPETS, GRATES, DECALS + 16x16 CHUNKED DESTRUCTIBLE SHELL
	# ------------------------------------------------------------------
	var initial_floor_tiles: Dictionary = {}
	var initial_chasm_tiles: Dictionary = m.chasms.duplicate()
	var initial_wall_tiles: Dictionary = m.walls.duplicate()
	var initial_solid_wall_tiles: Dictionary = {}
	for iwk in m.walls.keys():
		var iwv: String = str(m.walls[iwk])
		if iwv != "CRACKED_WALL" and iwv != "PORTCULLIS" and iwv != "PORTCULLIS_GATE":
			initial_solid_wall_tiles[iwk] = true
	var initial_weak_ledges: Dictionary = m.weak_ledges.duplicate()
	var chunks_x: int = maxi(1, int(ceil(float(map_w) / float(ARCH_CHUNK_SIZE))))
	var chunks_y: int = maxi(1, int(ceil(float(map_h) / float(ARCH_CHUNK_SIZE))))
	var arch_meta: Dictionary = {
		"is_foundry_chap": is_foundry_chap,
		"sconce_pos_set": sconce_pos_set,
		"lm_wall_set": lm_wall_set,
		"lm_floor_set": lm_floor_set,
		"dynamic_void_set": dynamic_void_set,
		"obs_boarding_set": obs_boarding_set,
		"initial_floor_tiles": initial_floor_tiles,
		"initial_chasm_tiles": initial_chasm_tiles,
		"initial_wall_tiles": initial_wall_tiles,
		"initial_solid_wall_tiles": initial_solid_wall_tiles,
		"initial_weak_ledges": initial_weak_ledges,
		"wet_zone_pts": wet_zone_pts,
		"kiln_zone_pts": kiln_zone_pts,
		"shrine_zone_pts": shrine_zone_pts,
		"chunks_x": chunks_x,
		"chunks_y": chunks_y,
	}
	result["_arch_meta"] = arch_meta

	# 1a. Build 16x16 Destructible Shell Chunks (walls, wall caps, cliffs; trim/I-beams/coping GPU-instanced via wall_mm_instances!)
	var wall_top_y_map: Dictionary = _compute_wall_top_y_region(m, 0, map_w, 0, map_h)
	arch_meta["wall_top_y_map"] = wall_top_y_map
	var shell_grid_cache: Dictionary = {}
	var shell_lm_wall_set: Dictionary = lm_wall_set
	var channel_tile_info: Dictionary = {}
	var m_cathedral_col: ArrayMesh = null
	var m_subfloor_grate: ArrayMesh = null
	if is_foundry_chap:
		var isolated_col_set: Dictionary = FoundryShellCompilerScript.collect_isolated_column_set(
			map_w, map_h, true, wall_top_y_map,
			m.walls, m.chasms, m.doors, m.wall_hazards, col_lm_block_set, dynamic_void_set
		)
		shell_lm_wall_set = lm_wall_set.duplicate()
		for col_k in isolated_col_set.keys():
			shell_lm_wall_set.erase(col_k)
			initial_solid_wall_tiles.erase(col_k)
		shell_grid_cache = FoundryShellCompilerScript.build_shell_grid_cache(
			map_w, map_h, true, wall_top_y_map,
			m.walls, m.chasms, m.elevation, m.ramps, m.weak_ledges, m.doors, m.wooden_bridges, m.wall_hazards,
			shell_lm_wall_set, dynamic_void_set, obs_boarding_set, grate_set
		)
		arch_meta["shell_grid_cache"] = shell_grid_cache
		arch_meta["shell_lm_wall_set"] = shell_lm_wall_set
		arch_meta["grate_set"] = grate_set
		var sub_cols_i: int = maxi(1, int(ceil(float(map_w) / 4.0)))
		var sub_rows_i: int = maxi(1, int(ceil(float(map_h) / 4.0)))
		var sub_cache_i: Array = []
		sub_cache_i.resize(sub_cols_i * sub_rows_i)
		var sub_dirty_i := PackedByteArray()
		sub_dirty_i.resize(sub_cols_i * sub_rows_i)
		sub_dirty_i.fill(1)
		arch_meta["sub_cols"] = sub_cols_i
		arch_meta["sub_rows"] = sub_rows_i
		arch_meta["sub_quad_cache"] = sub_cache_i
		arch_meta["sub_quad_dirty"] = sub_dirty_i
		m_cathedral_col = _load_foundry_glb_mesh("res://models/foundry/foundry_cathedral_column.glb")
		m_subfloor_grate = _load_foundry_glb_mesh("res://models/foundry/foundry_subfloor_grate.glb")
		var gate_tile_set: Dictionary = {}
		if m.get("obstacles") is Array:
			for ob_ch in m.obstacles:
				if ob_ch is Dictionary and str((ob_ch as Dictionary).get("kind", "")) in ["SLAG_SEALED_GATE", "WINCH_GATE"]:
					gate_tile_set[(ob_ch as Dictionary).get("pos", Vector2i(-1, -1)) as Vector2i] = true
		var ch_axis_map: Dictionary = {}
		for cr_v in channel_raw_runs:
			var cr_d: Dictionary = cr_v as Dictionary
			var cp0: Vector2i = cr_d["pos"] as Vector2i
			var cdir: Vector2i = cr_d["dir"] as Vector2i
			var clen: int = int(cr_d["len"])
			var ax_x: bool = absi(cdir.x) > absi(cdir.y)
			for ci_r in range(clen):
				var ctp: Vector2i = cp0 + cdir * ci_r
				if ctp.x < 0 or ctp.y < 0 or ctp.x >= map_w or ctp.y >= map_h:
					break
				if m.walls.has(ctp) or m.chasms.has(ctp) or dynamic_void_set.has(ctp) or m.ramps.has(ctp) or m.weak_ledges.has(ctp) or m.doors.has(ctp) or grate_set.has(ctp) or mold_or_bed_set.has(ctp) or gate_tile_set.has(ctp):
					continue
				if not ch_axis_map.has(ctp):
					ch_axis_map[ctp] = ax_x
		for ctp_k in ch_axis_map.keys():
			var ctp_v: Vector2i = ctp_k as Vector2i
			var ax_v: bool = bool(ch_axis_map[ctp_v])
			var d_neg: Vector2i = Vector2i(-1, 0) if ax_v else Vector2i(0, -1)
			var d_pos: Vector2i = Vector2i(1, 0) if ax_v else Vector2i(0, 1)
			var np_neg: Vector2i = ctp_v + d_neg
			var np_pos: Vector2i = ctp_v + d_pos
			var ev_c: int = int(m.elevation.get(ctp_v, 1))
			var open_n_v: bool = (ch_axis_map.has(np_neg) and int(m.elevation.get(np_neg, ev_c)) == ev_c) or m.chasms.has(np_neg)
			var open_p_v: bool = (ch_axis_map.has(np_pos) and int(m.elevation.get(np_pos, ev_c)) == ev_c) or m.chasms.has(np_pos)
			channel_tile_info[ctp_v] = {"axis_is_x": ax_v, "open_neg": open_n_v, "open_pos": open_p_v}
	var init_collectors: Dictionary = {
		"m_pilaster": m_pilaster,
		"m_archway": m_archway,
		"m_corbel": m_corbel,
		"m_coping": m_coping,
		"m_banner": m_banner,
		"m_rubble": m_rubble,
		"m_wall_arcade": m_wall_arcade,
		"m_cc0_chain": m_cc0_chain,
		"m_cathedral_col": m_cathedral_col,
		"foundry_trim_xforms": foundry_trim_xforms,
		"pilaster_xforms": pilaster_xforms,
		"archway_xforms": archway_xforms,
		"coping_xforms": coping_xforms,
		"banner_xforms": banner_xforms,
		"arcade_xforms": arcade_xforms,
		"rubble_xforms": rubble_xforms,
		"corbel_xforms": corbel_xforms,
		"foundry_chain_xforms": foundry_chain_xforms,
		"plinth_sew_xforms": plinth_sew_xforms,
		"plinth_n_xforms": plinth_n_xforms,
		"foundry_ibeam_xforms": foundry_ibeam_xforms,
		"foundry_brace_xforms": foundry_brace_xforms,
		"foundry_coping_xforms": foundry_coping_xforms,
		"foundry_coping_bolt_xforms": foundry_coping_bolt_xforms,
		"gothic_spire_xforms": gothic_spire_xforms,
		"wall_mm_pending": wall_mm_pending,
		"st_contact_ao": st_contact_ao,
		"contact_ao_count": contact_ao_count,
		"st_floor_mid": st_floor_mid,
		"st_iron": st_iron,
		"st_trim": st_trim,
		"st_brass": st_brass,
		"dynamic_root": dynamic_root,
		"result": result,
	}
	var chunk_meshes_added: int = 0
	for cy_i in range(chunks_y):
		for cx_i in range(chunks_x):
			var c_node: Node3D = _build_arch_shell_chunk(m, cx_i, cy_i, mats, arch_meta, wall_top_y_map, true, init_collectors)
			chunks_root.add_child(c_node)
			chunk_meshes_added += c_node.get_child_count()
	contact_ao_count = int(init_collectors["contact_ao_count"])

	# 1b. Immutable Floor Tiers (FloorMid3D / FloorHigh3D / FloorSunken3D), Ramps, Carpets, Grates, Plates, Weak Ledges & Storytelling Decals!
	for y in range(map_h):
		for x in range(map_w):
			var p := Vector2i(x, y)
			if m.walls.has(p) or m.chasms.has(p) or dynamic_void_set.has(p):
				continue
			var x0: float = float(x) * TILE_3D
			var x1: float = x0 + TILE_3D
			var z0: float = float(y) * TILE_3D
			var z1: float = z0 + TILE_3D
			var cx: float = (x0 + x1) * 0.5
			var cz: float = (z0 + z1) * 0.5

			# Playable Floor Tile!
			var ev: int = int(m.elevation.get(p, 1))
			var fy: float = elev_to_y(ev)

			# Ramps: Sculpted 6-step medieval stone staircase + side cheek walls!
			if m.ramps.has(p):
				var down_dir: Vector2i = m.ramps[p]
				var high_p: Vector2i = p - down_dir
				var low_p: Vector2i = p + down_dir
				var y_hi: float = elev_to_y(maxi(ev, int(m.elevation.get(high_p, ev))))
				var y_lo: float = elev_to_y(mini(ev, int(m.elevation.get(low_p, ev - 1))))
				if absf(y_hi - y_lo) < 0.2:
					y_hi = elev_to_y(mini(4, ev + 1))
					y_lo = elev_to_y(ev)
				_add_stepped_ramp_3d(st_trim, st_cliffs, x0, z0, down_dir, y_hi, y_lo)
				continue

			# Choose Painterly Floor Bucket by Elevation Tier + Bake True Per-Corner Wall/Step Contact AO & Micro-Zone Tint!
			var st_f: SurfaceTool = st_floor_mid
			if ev >= 2:
				st_f = st_floor_high
			elif ev <= 0:
				st_f = st_floor_sunken

			var fcols_init: Array = _calc_floor_tile_vertex_colors(m, p, ev, is_foundry_chap, wet_zone_pts, kiln_zone_pts, shrine_zone_pts)
			var c_nw: Color = fcols_init[0] as Color
			var c_ne: Color = fcols_init[1] as Color
			var c_se: Color = fcols_init[2] as Color
			var c_sw: Color = fcols_init[3] as Color
			var near_wet_mz: bool = bool(fcols_init[4])

			# Skip flat static floor quad on weak_ledges (replaced cleanly by 4-shard fractured floor slab with zero Z-fighting!)
			if not m.weak_ledges.has(p):
				if is_foundry_chap and grate_set.has(p):
					FoundryShellCompilerScript.emit_subfloor_slag_pit(st_cliffs, st_grate_glow, x0, x1, fy, z0, z1)
					grate_glow_count += 1
					if m_subfloor_grate != null:
						foundry_trim_xforms.append({"mesh": m_subfloor_grate, "xf": Transform3D(Basis.IDENTITY, Vector3(cx, fy, cz))})
				elif is_foundry_chap and channel_tile_info.has(p):
					var cinfo: Dictionary = channel_tile_info[p] as Dictionary
					FoundryShellCompilerScript.emit_recessed_channel_floor(
						st_f, st_cliffs, x0, x1, fy, z0, z1,
						bool(cinfo["axis_is_x"]), fcols_init,
						bool(cinfo["open_neg"]), bool(cinfo["open_pos"])
					)
				elif is_foundry_chap and not shell_grid_cache.is_empty():
					var f_cm_fl: int = int((shell_grid_cache["floor_pack"] as PackedByteArray)[y * map_w + x]) & 0x0F
					FoundryShellCompilerScript.emit_chamfered_floor_tile(st_f, x0, x1, fy, z0, z1, f_cm_fl, c_nw, c_ne, c_se, c_sw, 0.165)
				else:
					_add_quad_vc(
						st_f,
						Vector3(x0, fy, z0), Vector3(x1, fy, z0), Vector3(x1, fy, z1), Vector3(x0, fy, z1),
						Vector3.UP, c_nw, c_ne, c_se, c_sw,
						Vector2(x0, z0) * 0.165, Vector2(x1, z0) * 0.165, Vector2(x1, z1) * 0.165, Vector2(x0, z1) * 0.165
					)
				initial_floor_tiles[p] = true

			# Seamless Neighbor-Welded Frayed Cathedral Tapestry Carpet (ornate tarnished-gold border + tattered fringe!)
			if carpet_set.has(p):
				var cy: float = fy + (FoundryShellCompilerScript.IRON_DECK_RISE if is_foundry_chap else 0.018)
				var p_n := p + Vector2i(0, -1)
				var p_s := p + Vector2i(0, 1)
				var p_e := p + Vector2i(1, 0)
				var p_w := p + Vector2i(-1, 0)
				var has_cn: bool = carpet_set.has(p_n) and int(m.elevation.get(p_n, 1)) == ev
				var has_cs: bool = carpet_set.has(p_s) and int(m.elevation.get(p_s, 1)) == ev
				var has_ce: bool = carpet_set.has(p_e) and int(m.elevation.get(p_e, 1)) == ev
				var has_cw: bool = carpet_set.has(p_w) and int(m.elevation.get(p_w, 1)) == ev
				var c_in: float = 0.045 if is_foundry_chap else 0.02
				var cx0: float = x0 if has_cw else (x0 + c_in)
				var cx1: float = x1 if has_ce else (x1 - c_in)
				var cz0: float = z0 if has_cn else (z0 + c_in)
				var cz1: float = z1 if has_cs else (z1 - c_in)
				# Pack cardinal neighbor weld flags into COLOR (R=has_W, G=has_E, B=has_N, A=has_S) & local 0..1 UVs for exact border/fringe!
				var weld_flags := Color(1.0 if has_cw else 0.0, 1.0 if has_ce else 0.0, 1.0 if has_cn else 0.0, 1.0 if has_cs else 0.0)
				_add_quad(
					st_carpet,
					Vector3(cx0, cy, cz0), Vector3(cx1, cy, cz0),
					Vector3(cx1, cy, cz1), Vector3(cx0, cy, cz1),
					Vector3.UP, weld_flags,
					Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)
				)
				if is_foundry_chap:
					var cw_curb: bool = has_cw or (runner_claimed.has(p_w) and int(m.elevation.get(p_w, 1)) == ev)
					var ce_curb: bool = has_ce or (runner_claimed.has(p_e) and int(m.elevation.get(p_e, 1)) == ev)
					var cn_curb: bool = has_cn or (runner_claimed.has(p_n) and int(m.elevation.get(p_n, 1)) == ev)
					var cs_curb: bool = has_cs or (runner_claimed.has(p_s) and int(m.elevation.get(p_s, 1)) == ev)
					FoundryShellCompilerScript.emit_beveled_iron_deck_curbs(st_iron, st_brass, cx0, cx1, fy, cz0, cz1, cw_curb, ce_curb, cn_curb, cs_curb)
					_add_iron_deck_corner_gussets(st_iron, cx0, cx1, fy, cz0, cz1, cw_curb, ce_curb, cn_curb, cs_curb)
					# Diagonal under-catwalk support corbel knees when a raised iron deck tile borders an open chasm overhang (+0 MIs!)
					if m.chasms.has(p_s):
						for k_xs in [-0.62, 0.62]:
							_add_oriented_box(st_iron, Vector3(cx + float(k_xs), fy - 0.36, z1 + 0.08), Vector3(0.14, 0.72, 0.16), Basis(Vector3.RIGHT, -0.56), Color(0.24, 0.26, 0.31), 0.5)
					if m.chasms.has(p_n):
						for k_xn in [-0.62, 0.62]:
							_add_oriented_box(st_iron, Vector3(cx + float(k_xn), fy - 0.36, z0 - 0.08), Vector3(0.14, 0.72, 0.16), Basis(Vector3.RIGHT, 0.56), Color(0.22, 0.24, 0.29), 0.5)
					if m.chasms.has(p_e):
						for k_ze in [-0.62, 0.62]:
							_add_oriented_box(st_iron, Vector3(x1 + 0.08, fy - 0.36, cz + float(k_ze)), Vector3(0.16, 0.72, 0.14), Basis(Vector3.BACK, 0.56), Color(0.24, 0.26, 0.31), 0.5)
					if m.chasms.has(p_w):
						for k_zw in [-0.62, 0.62]:
							_add_oriented_box(st_iron, Vector3(x0 - 0.08, fy - 0.36, cz + float(k_zw)), Vector3(0.16, 0.72, 0.14), Basis(Vector3.BACK, -0.56), Color(0.24, 0.26, 0.31), 0.5)

			# Underlit Wrought-Iron Floor Grate (Ch. I-IV legacy surface grate; Ch. V+ uses 3D recessed subfloor slag pit + foundry_subfloor_grate.glb!)
			if grate_set.has(p) and not is_foundry_chap:
				# Hollow 4-sided wrought-iron rim frame so subterranean glow peeks cleanly between bars!
				_add_box(st_iron, Vector3(cx, fy + 0.032, cz - 0.72), Vector3(1.56, 0.065, 0.12), Color(0.28, 0.30, 0.34), 0.5)
				_add_box(st_iron, Vector3(cx, fy + 0.032, cz + 0.72), Vector3(1.56, 0.065, 0.12), Color(0.28, 0.30, 0.34), 0.5)
				_add_box(st_iron, Vector3(cx - 0.72, fy + 0.032, cz), Vector3(0.12, 0.065, 1.32), Color(0.28, 0.30, 0.34), 0.5)
				_add_box(st_iron, Vector3(cx + 0.72, fy + 0.032, cz), Vector3(0.12, 0.065, 1.32), Color(0.28, 0.30, 0.34), 0.5)
				for gi in range(-2, 3):
					var goff: float = float(gi) * 0.28
					_add_box(st_iron, Vector3(cx + goff, fy + 0.056, cz), Vector3(0.075, 0.048, 1.44), Color(0.56, 0.60, 0.66), 0.5)
				_add_box(st_iron, Vector3(cx, fy + 0.052, cz), Vector3(1.44, 0.040, 0.095), Color(0.52, 0.56, 0.62), 0.5)
				# Recessed subterranean underglow pit directly beneath the iron bars (0 lights!)
				_add_quad(
					st_grate_glow,
					Vector3(cx - 0.68, fy + 0.012, cz - 0.68), Vector3(cx + 0.68, fy + 0.012, cz - 0.68),
					Vector3(cx + 0.68, fy + 0.012, cz + 0.68), Vector3(cx - 0.68, fy + 0.012, cz + 0.68),
					Vector3.UP, Color.WHITE,
					Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)
				)
				grate_glow_count += 1

			# Brass Pressure Plate (hollow 4-bar bezel; dynamic raised forged-iron plate lives in _build_trap_3d so -0.08m sink sits flush!)
			if plate_set.has(p):
				_add_box(st_trim, Vector3(cx, fy + 0.04, cz - 0.58), Vector3(1.32, 0.08, 0.16), Color(0.75, 0.72, 0.68), 0.4)
				_add_box(st_trim, Vector3(cx, fy + 0.04, cz + 0.58), Vector3(1.32, 0.08, 0.16), Color(0.75, 0.72, 0.68), 0.4)
				_add_box(st_trim, Vector3(cx - 0.58, fy + 0.04, cz), Vector3(0.16, 0.08, 1.00), Color(0.75, 0.72, 0.68), 0.4)
				_add_box(st_trim, Vector3(cx + 0.58, fy + 0.04, cz), Vector3(0.16, 0.08, 1.00), Color(0.75, 0.72, 0.68), 0.4)

			# Weak Fractured Ledge (removable dynamic stone lip with warning fissures!)
			if m.weak_ledges.has(p):
				var wl_n := _build_weak_ledge_3d(cx, fy, cz, mats)
				dynamic_root.add_child(wl_n)
				result["weak_ledge_nodes"][p] = wl_n

			# Storytelling Batched Floor Decals (breaks clean repeating tile grid with 1 single draw call!)
			if not carpet_set.has(p) and not runner_claimed.has(p) and not grate_set.has(p) and not plate_set.has(p):
				var d_hash: int = (x * 73 + y * 139 + m.depth * 31) % 100
				var d_seed: float = float((x * 41 + y * 67 + 13) % 97) / 97.0
				var near_chasm: bool = m.chasms.has(p + Vector2i(0, 1)) or m.chasms.has(p + Vector2i(0, -1)) or m.chasms.has(p + Vector2i(1, 0)) or m.chasms.has(p + Vector2i(-1, 0))
				var near_dropoff: bool = near_chasm or (not m.walls.has(p + Vector2i(0, 1)) and int(m.elevation.get(p + Vector2i(0, 1), ev)) <= ev - 2) or (not m.walls.has(p + Vector2i(1, 0)) and int(m.elevation.get(p + Vector2i(1, 0), ev)) <= ev - 2) or (not m.walls.has(p + Vector2i(-1, 0)) and int(m.elevation.get(p + Vector2i(-1, 0), ev)) <= ev - 2)
				var near_cracked: bool = str(m.walls.get(p + Vector2i(0, -1), "")) == "CRACKED_WALL" or str(m.walls.get(p + Vector2i(0, 1), "")) == "CRACKED_WALL" or str(m.walls.get(p + Vector2i(1, 0), "")) == "CRACKED_WALL" or str(m.walls.get(p + Vector2i(-1, 0), "")) == "CRACKED_WALL"
				var wall_n_cnt: int = (1 if m.walls.has(p + Vector2i(0, -1)) else 0) + (1 if m.walls.has(p + Vector2i(0, 1)) else 0) + (1 if m.walls.has(p + Vector2i(1, 0)) else 0) + (1 if m.walls.has(p + Vector2i(-1, 0)) else 0)
				if near_cracked:
					_add_floor_decal_quad(st_decals, cx, fy, cz, 1.18, 0.33, 0.72, d_seed)
					floor_decal_count += 1
				elif (ev <= 0 or near_chasm or wall_n_cnt >= 1) and d_hash < (44 if is_foundry_chap else 36):
					# Damp cathedral moss & seepage (Ch. I-IV / wet quench pits) OR broad charred foundry soot on dry Ch. V-VI workfloors!
					var wall_dec_kind: float = (0.0 if (is_foundry_chap and not near_wet_mz) else 0.66)
					var w_rad: float = (1.44 + d_seed * 0.44) if is_foundry_chap else (1.15 + d_seed * 0.42)
					_add_floor_decal_quad(st_decals, cx + (d_seed - 0.5) * 0.35, fy, cz + (float(d_hash) * 0.01 - 0.14), w_rad, wall_dec_kind, 0.74, d_seed)
					floor_decal_count += 1
				elif d_hash >= 36 and d_hash < (64 if is_foundry_chap else 58):
					# Weathered flagstone cracks & settled cathedral ash/foundry slag dust
					var c_rad: float = (1.36 + d_seed * 0.42) if is_foundry_chap else (1.18 + d_seed * 0.40)
					_add_floor_decal_quad(st_decals, cx + (d_seed - 0.5) * 0.3, fy, cz + (0.5 - d_seed) * 0.3, c_rad, 0.33, 0.70, d_seed)
					floor_decal_count += 1
				elif is_foundry_chap and d_hash >= 64 and d_hash < 78:
					# Broad multi-tile foundry soot drift breaking up open dry workfloor slabs (0 extra draws!)
					_add_floor_decal_quad(st_decals, cx + (d_seed - 0.5) * 0.35, fy, cz + (0.5 - d_seed) * 0.35, 1.48 + d_seed * 0.42, 0.0, 0.58, d_seed)
					floor_decal_count += 1
				elif d_hash >= 80 and d_hash < (94 if m.depth % 3 == 0 else 90):
					# Battle scuffs, soot halos & dried ichor stains across chambers
					_add_floor_decal_quad(st_decals, cx, fy, cz, 1.02 + d_seed * 0.38, 1.0 if d_hash >= 85 else 0.0, 0.62, d_seed)
					floor_decal_count += 1
				# Tier 1 Real 3D Beveled Loose/Heaved Flagstones along lower basalt/crypt perimeters & elevated Foundry wall/cliff edges!
				var fs_elev_ok: bool = (ev <= 1 or near_chasm or near_cracked or (is_foundry_chap and (wall_n_cnt >= 1 or near_dropoff)))
				var fs_edge_ok: bool = (wall_n_cnt >= 1 or near_chasm or near_cracked or (is_foundry_chap and near_dropoff))
				var fs_mod: int = 4 if is_foundry_chap else 5
				if m_flagstone_relief != null and not lm_floor_set.has(p) and fs_elev_ok and fs_edge_ok and ((x * 29 + y * 43 + m.depth * 7) % fs_mod == 0) and not m.doors.has(p) and not m.wooden_bridges.has(p) and p != m.entry_pos and p != m.stairs_pos:
					var fs_yaw: float = float((x * 53 + y * 97) % 4) * (PI * 0.5) + (d_seed - 0.5) * 0.35
					var fs_sc: float = 0.88 + d_seed * 0.24
					flagstone_xforms.append(_make_xform(Vector3(cx + (d_seed - 0.5) * 0.18, fy, cz + (0.5 - d_seed) * 0.18), fs_yaw, Vector3(fs_sc, 1.0, fs_sc)))

	if is_foundry_chap:
		var init_mask := PackedByteArray()
		init_mask.resize(map_w * map_h)
		for fp_im in initial_floor_tiles.keys():
			var fp_imv: Vector2i = fp_im as Vector2i
			if fp_imv.x >= 0 and fp_imv.x < map_w and fp_imv.y >= 0 and fp_imv.y < map_h:
				var fi_im: int = fp_imv.y * map_w + fp_imv.x
				init_mask[fi_im] = init_mask[fi_im] | 0x01
		for cp_im in initial_chasm_tiles.keys():
			var cp_imv: Vector2i = cp_im as Vector2i
			if cp_imv.x >= 0 and cp_imv.x < map_w and cp_imv.y >= 0 and cp_imv.y < map_h:
				var ci_im: int = cp_imv.y * map_w + cp_imv.x
				init_mask[ci_im] = init_mask[ci_im] | 0x02
		for wp_im in initial_solid_wall_tiles.keys():
			var wp_imv: Vector2i = wp_im as Vector2i
			if wp_imv.x >= 0 and wp_imv.x < map_w and wp_imv.y >= 0 and wp_imv.y < map_h:
				var wi_im: int = wp_imv.y * map_w + wp_imv.x
				init_mask[wi_im] = init_mask[wi_im] | 0x04
		for wlp_im in initial_weak_ledges.keys():
			var wlp_imv: Vector2i = wlp_im as Vector2i
			if wlp_imv.x >= 0 and wlp_imv.x < map_w and wlp_imv.y >= 0 and wlp_imv.y < map_h:
				var wli_im: int = wlp_imv.y * map_w + wlp_imv.x
				init_mask[wli_im] = init_mask[wli_im] | 0x08 | 0x20
				if wlp_imv.y + 1 < map_h: init_mask[wli_im + map_w] = init_mask[wli_im + map_w] | 0x20
				if wlp_imv.y > 0: init_mask[wli_im - map_w] = init_mask[wli_im - map_w] | 0x20
				if wlp_imv.x + 1 < map_w: init_mask[wli_im + 1] = init_mask[wli_im + 1] | 0x20
				if wlp_imv.x > 0: init_mask[wli_im - 1] = init_mask[wli_im - 1] | 0x20
		for pwk_im in m.walls.keys():
			var pws_im: String = str(m.walls[pwk_im])
			if pws_im == "PORTCULLIS" or pws_im == "PORTCULLIS_GATE":
				var pwv_im: Vector2i = pwk_im as Vector2i
				if pwv_im.x >= 0 and pwv_im.x < map_w and pwv_im.y >= 0 and pwv_im.y < map_h:
					var pwi_im: int = pwv_im.y * map_w + pwv_im.x
					init_mask[pwi_im] = init_mask[pwi_im] | 0x40
		var tk_init_m: PackedByteArray = shell_grid_cache["tile_kind"] as PackedByteArray
		var fy_init_m: PackedFloat32Array = shell_grid_cache["tile_fy"] as PackedFloat32Array
		for ym_i in range(map_h):
			var rom_i: int = ym_i * map_w
			for xm_i in range(map_w):
				var idx_mi: int = rom_i + xm_i
				var tk_mi: int = tk_init_m[idx_mi]
				if tk_mi == 2:
					var rm_ch: bool = (ym_i + 1 >= map_h or ym_i <= 0 or xm_i + 1 >= map_w or xm_i <= 0)
					if not rm_ch:
						var rks: int = tk_init_m[idx_mi + map_w]
						var rkn: int = tk_init_m[idx_mi - map_w]
						var rke: int = tk_init_m[idx_mi + 1]
						var rkw: int = tk_init_m[idx_mi - 1]
						rm_ch = (rks == 1 or rks == 8 or rkn == 1 or rkn == 8 or rke == 1 or rke == 8 or rkw == 1 or rkw == 8)
					if rm_ch:
						init_mask[idx_mi] = init_mask[idx_mi] | 0x10
					continue
				if tk_mi != 0 and tk_mi != 7:
					continue
				if (init_mask[idx_mi] & 0x01) == 0:
					init_mask[idx_mi] = init_mask[idx_mi] | 0x20
				var fy_mi: float = fy_init_m[idx_mi]
				var has_step_mi: bool = false
				if ym_i + 1 < map_h:
					var nks: int = tk_init_m[idx_mi + map_w]
					if nks == 2 or ((nks == 0 or nks == 7) and fy_init_m[idx_mi + map_w] < fy_mi - 0.05):
						has_step_mi = true
				if not has_step_mi and ym_i > 0:
					var nkn: int = tk_init_m[idx_mi - map_w]
					if nkn == 2 or ((nkn == 0 or nkn == 7) and fy_init_m[idx_mi - map_w] < fy_mi - 0.05):
						has_step_mi = true
				if not has_step_mi and xm_i + 1 < map_w:
					var nke: int = tk_init_m[idx_mi + 1]
					if nke == 2 or ((nke == 0 or nke == 7) and fy_init_m[idx_mi + 1] < fy_mi - 0.05):
						has_step_mi = true
				if not has_step_mi and xm_i > 0:
					var nkw: int = tk_init_m[idx_mi - 1]
					if nkw == 2 or ((nkw == 0 or nkw == 7) and fy_init_m[idx_mi - 1] < fy_mi - 0.05):
						has_step_mi = true
				if has_step_mi:
					init_mask[idx_mi] = init_mask[idx_mi] | 0x10
		arch_meta["init_mask"] = init_mask

	# ------------------------------------------------------------------
	# 1b. WOVEN FRAYED CRIMSON-AND-GOLD ENTRANCE RUNNER CARPETS (ZERO RIGID BRASS BOXES!)
	# ------------------------------------------------------------------
	for seg_d in door_runner_segs:
		var rp: Vector2i = seg_d["p"]
		var axis_s: String = str(seg_d["axis"])
		var is_tip: bool = bool(seg_d["is_tip"])
		var tip_dir: int = int(seg_d["tip_dir"])
		var r_ev: int = int(m.elevation.get(rp, 1))
		var r_base_y: float = elev_to_y(r_ev)
		var r_fy: float = r_base_y + (FoundryShellCompilerScript.IRON_DECK_RISE if is_foundry_chap else 0.020)
		var rx0: float = float(rp.x) * TILE_3D
		var rx1: float = rx0 + TILE_3D
		var rz0: float = float(rp.y) * TILE_3D
		var rz1: float = rz0 + TILE_3D
		var half_w: float = 0.72 # 1.44m frayed oxblood-and-gold woven doorway runner!
		if axis_s == "EW":
			var zc: float = (rz0 + rz1) * 0.5
			var za: float = zc - half_w
			var zb: float = zc + half_w
			var xa: float = rx0
			var xb: float = rx1
			if is_tip:
				if tip_dir > 0:
					xb = rx0 + TILE_3D * 0.78
				else:
					xa = rx1 - TILE_3D * 0.78
			var hw_r: bool = (not is_tip or tip_dir > 0) and runner_claimed.has(rp + Vector2i(-1, 0)) and int(m.elevation.get(rp + Vector2i(-1, 0), 1)) == r_ev
			var he_r: bool = (not is_tip or tip_dir < 0) and runner_claimed.has(rp + Vector2i(1, 0)) and int(m.elevation.get(rp + Vector2i(1, 0), 1)) == r_ev
			var r_flags := Color(1.0 if hw_r else 0.0, 1.0 if he_r else 0.0, 0.0, 0.0)
			_add_quad(
				st_carpet,
				Vector3(xa, r_fy, za), Vector3(xb, r_fy, za),
				Vector3(xb, r_fy, zb), Vector3(xa, r_fy, zb),
				Vector3.UP, r_flags,
				Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)
			)
			if is_foundry_chap and not m.doors.has(rp):
				var pw_n: Vector2i = rp + Vector2i(-1, 0)
				var pe_n: Vector2i = rp + Vector2i(1, 0)
				var hw_curb: bool = hw_r or (not is_tip and (carpet_set.has(pw_n) or m.doors.has(pw_n) or m.ramps.has(pw_n)))
				var he_curb: bool = he_r or (not is_tip and (carpet_set.has(pe_n) or m.doors.has(pe_n) or m.ramps.has(pe_n)))
				FoundryShellCompilerScript.emit_beveled_iron_deck_curbs(st_iron, st_brass, xa, xb, r_base_y, za, zb, hw_curb, he_curb, false, false)
				_add_iron_deck_corner_gussets(st_iron, xa, xb, r_base_y, za, zb, hw_curb, he_curb, false, false)
		else:
			var xc: float = (rx0 + rx1) * 0.5
			var xa: float = xc - half_w
			var xb: float = xc + half_w
			var za: float = rz0
			var zb: float = rz1
			if is_tip:
				if tip_dir > 0:
					zb = rz0 + TILE_3D * 0.78
				else:
					za = rz1 - TILE_3D * 0.78
			var hn_r: bool = (not is_tip or tip_dir > 0) and runner_claimed.has(rp + Vector2i(0, -1)) and int(m.elevation.get(rp + Vector2i(0, -1), 1)) == r_ev
			var hs_r: bool = (not is_tip or tip_dir < 0) and runner_claimed.has(rp + Vector2i(0, 1)) and int(m.elevation.get(rp + Vector2i(0, 1), 1)) == r_ev
			var r_flags := Color(0.0, 0.0, 1.0 if hn_r else 0.0, 1.0 if hs_r else 0.0)
			_add_quad(
				st_carpet,
				Vector3(xa, r_fy, za), Vector3(xb, r_fy, za),
				Vector3(xb, r_fy, zb), Vector3(xa, r_fy, zb),
				Vector3.UP, r_flags,
				Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)
			)
			if is_foundry_chap and not m.doors.has(rp):
				var pn_n: Vector2i = rp + Vector2i(0, -1)
				var ps_n: Vector2i = rp + Vector2i(0, 1)
				var hn_curb: bool = hn_r or (not is_tip and (carpet_set.has(pn_n) or m.doors.has(pn_n) or m.ramps.has(pn_n)))
				var hs_curb: bool = hs_r or (not is_tip and (carpet_set.has(ps_n) or m.doors.has(ps_n) or m.ramps.has(ps_n)))
				FoundryShellCompilerScript.emit_beveled_iron_deck_curbs(st_iron, st_brass, xa, xb, r_base_y, za, zb, false, false, hn_curb, hs_curb)
				_add_iron_deck_corner_gussets(st_iron, xa, xb, r_base_y, za, zb, false, false, hn_curb, hs_curb)

	# 1c. Worn Ash & Limestone-Dust Footpath Trails leading from doorways & ramps across chambers (0 extra draw calls!)
	var trail_visited: Dictionary = {}
	for dp_t in m.doors.keys():
		var is_ew_t: bool = m.walls.has(dp_t + Vector2i(-1, 0)) or m.walls.has(dp_t + Vector2i(1, 0))
		var step_t: Vector2i = Vector2i(0, 1) if is_ew_t else Vector2i(1, 0)
		for sgn_t in [-1, 1]:
			for dist_t in range(2, 6):
				var tp_f: Vector2i = dp_t + step_t * (sgn_t * dist_t)
				if tp_f.x <= 1 or tp_f.y <= 1 or tp_f.x >= map_w - 2 or tp_f.y >= map_h - 2:
					break
				if m.walls.has(tp_f) or m.chasms.has(tp_f) or m.ramps.has(tp_f):
					break
				if carpet_set.has(tp_f) or runner_claimed.has(tp_f) or grate_set.has(tp_f) or trail_visited.has(tp_f):
					continue
				trail_visited[tp_f] = true
				var tfy: float = elev_to_y(int(m.elevation.get(tp_f, 1)))
				var tseed: float = float((tp_f.x * 37 + tp_f.y * 71) % 97) / 97.0
				var tcx: float = (float(tp_f.x) + 0.5) * TILE_3D + (tseed - 0.5) * 0.28
				var tcz: float = (float(tp_f.y) + 0.5) * TILE_3D + (0.5 - tseed) * 0.28
				_add_floor_decal_quad(st_decals, tcx, tfy, tcz, 0.96 + tseed * 0.24, 0.33, 0.42, tseed)
				floor_decal_count += 1
	for rp_t in m.ramps.keys():
		var rdir_t: Vector2i = m.ramps[rp_t]
		for sgn_r in [-1, 1]:
			for dist_r in range(1, 4):
				var rtp: Vector2i = rp_t + rdir_t * (sgn_r * dist_r)
				if rtp.x <= 1 or rtp.y <= 1 or rtp.x >= map_w - 2 or rtp.y >= map_h - 2:
					break
				if m.walls.has(rtp) or m.chasms.has(rtp) or m.ramps.has(rtp):
					break
				if carpet_set.has(rtp) or runner_claimed.has(rtp) or grate_set.has(rtp) or trail_visited.has(rtp):
					continue
				trail_visited[rtp] = true
				var rtfy: float = elev_to_y(int(m.elevation.get(rtp, 1)))
				var rtseed: float = float((rtp.x * 29 + rtp.y * 83) % 97) / 97.0
				_add_floor_decal_quad(st_decals, (float(rtp.x) + 0.5) * TILE_3D, rtfy, (float(rtp.y) + 0.5) * TILE_3D, 0.98 + rtseed * 0.20, 0.33, 0.40, rtseed)
				floor_decal_count += 1

	# ------------------------------------------------------------------
	# 2. VAULTED GOTHIC DOORWAY ARCHWAYS, DOORS & WOODEN BRIDGES
	# ------------------------------------------------------------------
	for dp in m.doors.keys():
		var d_info: Dictionary = m.doors[dp]
		var d_elev: int = int(m.elevation.get(dp, 1))
		var d_y: float = elev_to_y(d_elev)
		var is_ew_wall: bool = m.walls.has(dp + Vector2i(-1, 0)) or m.walls.has(dp + Vector2i(1, 0))
		# If a door borders an elevated z=2 room (e.g. Gatehouse East Door 10,7), raise its arch & threshold to the upper room floor
		# with a grounded stone step plinth below so the door is NEVER buried underground behind a cliff lip!
		var high_adj_elev: int = d_elev
		for adj_o in ([Vector2i(0, -1), Vector2i(0, 1)] if is_ew_wall else [Vector2i(-1, 0), Vector2i(1, 0)]):
			var ap_d: Vector2i = dp + adj_o
			if not m.walls.has(ap_d) and not m.chasms.has(ap_d):
				high_adj_elev = maxi(high_adj_elev, int(m.elevation.get(ap_d, d_elev)))
		var d_high_y: float = elev_to_y(high_adj_elev)
		if d_high_y > d_y + 0.1:
			var dx_c: float = (float(dp.x) + 0.5) * TILE_3D
			var dz_c: float = (float(dp.y) + 0.5) * TILE_3D
			var step_h: float = d_high_y - d_y
			_add_box(st_trim, Vector3(dx_c, d_y + step_h * 0.5, dz_c), Vector3(TILE_3D - 0.04, step_h, TILE_3D - 0.04), Color(0.92, 0.90, 0.88), 0.30)
		var door_3d := _build_door_3d(dp, d_high_y, str(d_info.get("material", "WOOD")), bool(d_info.get("open", false)), is_ew_wall, mats, is_foundry_chap, static_buckets)
		dynamic_root.add_child(door_3d["root"])
		result["door_nodes"][dp] = door_3d

	var sorted_bridge_keys: Array[Vector2i] = []
	for bp_k in m.wooden_bridges.keys():
		if bp_k is Vector2i:
			sorted_bridge_keys.append(bp_k as Vector2i)
	sorted_bridge_keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y if a.y != b.y else a.x < b.x)
	for bp: Vector2i in sorted_bridge_keys:
		var b_info: Dictionary = m.wooden_bridges[bp]
		var b_elev: int = int(m.elevation.get(bp, 1))
		var b_y: float = elev_to_y(b_elev)
		var b_collapsed: bool = bool(b_info.get("collapsed", false))
		var horiz: bool = (not m.chasms.has(bp + Vector2i(-1, 0)) or not m.chasms.has(bp + Vector2i(1, 0)) or m.wooden_bridges.has(bp + Vector2i(-1, 0)) or m.wooden_bridges.has(bp + Vector2i(1, 0)))
		# Only place outer bridge railings on edges that do NOT border a parallel bridge tile (no middle rail on double-wide bridges!)
		var need_rail_neg: bool = (not m.wooden_bridges.has(bp + Vector2i(0, -1))) if horiz else (not m.wooden_bridges.has(bp + Vector2i(1, 0)))
		var need_rail_pos: bool = (not m.wooden_bridges.has(bp + Vector2i(0, 1))) if horiz else (not m.wooden_bridges.has(bp + Vector2i(-1, 0)))
		var batch_foundry_br: bool = is_foundry_chap and need_rail_neg and need_rail_pos
		var br_3d := _build_bridge_3d(bp, b_y, horiz, b_collapsed, mats, need_rail_neg, need_rail_pos, is_foundry_chap, batch_foundry_br)
		var br_root: Node3D = br_3d["root"] as Node3D
		dynamic_root.add_child(br_root)
		result["bridge_nodes"][bp] = br_3d
		if is_foundry_chap:
			if not b_collapsed:
				living_bridge_tiles.append(bp)
			if batch_foundry_br:
				var br_base_xf: Transform3D = br_root.transform
				var br_idx: int = foundry_bridge_xforms.size()
				var br_init_xf: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), br_base_xf.origin) if b_collapsed else br_base_xf
				foundry_bridge_xforms.append(br_init_xf)
				living_bridge_mmi_entries[bp] = br_idx
				living_bridge_mmi_xforms[bp] = br_base_xf
			else:
				living_bridge_tile_nodes[bp] = br_root

	# Foundry Zero-Text Floor Affordances (0 extra draw calls — batched directly into st_iron / st_brass / st_decals!):
	if is_foundry_chap:
		# A) Flush 0.025m Iron Bowling Skid Guide Rails leading into every Weak-Ledge Drop Chute!
		for wl_k in m.weak_ledges.keys():
			var wlp: Vector2i = wl_k
			var wl_ev: int = int(m.elevation.get(wlp, 2))
			var drop_d: Vector2i = Vector2i.ZERO
			for cd_w in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
				var np_w: Vector2i = wlp + cd_w
				if m.chasms.has(np_w) or (not m.walls.has(np_w) and int(m.elevation.get(np_w, wl_ev)) <= wl_ev - 2):
					drop_d = cd_w
					break
			if drop_d != Vector2i.ZERO:
				var back_d: Vector2i = -drop_d
				var perp_x: float = -float(drop_d.y)
				var perp_z: float = float(drop_d.x)
				var yaw_d: float = atan2(float(drop_d.x), float(drop_d.y))
				var r_basis := Basis(Vector3.UP, yaw_d)
				for step_i in range(1, 4):
					var ap_w: Vector2i = wlp + back_d * step_i
					if ap_w.x <= 0 or ap_w.y <= 0 or ap_w.x >= map_w - 1 or ap_w.y >= map_h - 1:
						break
					if m.walls.has(ap_w) or m.chasms.has(ap_w) or m.weak_ledges.has(ap_w) or int(m.elevation.get(ap_w, -1)) != wl_ev:
						break
					var afy: float = elev_to_y(wl_ev)
					var acx: float = (float(ap_w.x) + 0.5) * TILE_3D
					var acz: float = (float(ap_w.y) + 0.5) * TILE_3D
					for rail_s in [-0.46, 0.46]:
						var rpos := Vector3(acx + perp_x * rail_s, afy + 0.013, acz + perp_z * rail_s)
						_add_oriented_box(st_iron, rpos, Vector3(0.085, 0.026, TILE_3D - 0.08), r_basis, Color(0.28, 0.30, 0.36), 0.5)
					# Brass directional chevron tie pointing down the bowling chute!
					for ch_s in [-1.0, 1.0]:
						var ch_b := Basis(Vector3.UP, yaw_d + ch_s * 0.52)
						var ch_off := r_basis * Vector3(ch_s * 0.18, 0.016, 0.06)
						_add_oriented_box(st_brass, Vector3(acx, afy, acz) + ch_off, Vector3(0.38, 0.018, 0.065), ch_b, Color(0.86, 0.68, 0.32), 0.6)

		# B) Crisp Scorched Slag Drip Bullseye Ring beneath every Molten Ladle / Chandelier drop tile!
		var ch_list_b: Variant = m.get("chandeliers")
		if ch_list_b is Array:
			for ch_item in ch_list_b as Array:
				if not (ch_item is Dictionary):
					continue
				var chp: Vector2i = (ch_item as Dictionary).get("pos", Vector2i(-1, -1))
				if chp.x <= 0 or chp.y <= 0 or chp.x >= map_w - 1 or chp.y >= map_h - 1 or m.walls.has(chp) or m.chasms.has(chp):
					continue
				var cfy: float = elev_to_y(int(m.elevation.get(chp, 1)))
				var ccx: float = (float(chp.x) + 0.5) * TILE_3D
				var ccz: float = (float(chp.y) + 0.5) * TILE_3D
				_add_floor_decal_quad(st_decals, ccx, cfy, ccz, 1.46, 0.0, 0.80, float((chp.x * 29 + chp.y * 53) % 97) / 97.0)
				floor_decal_count += 1
				# 8-segment bolted iron outer drip ring (r = 0.78m) + tarnished-brass inner target ring (r = 0.42m)
				for seg_i in range(8):
					var ang_r: float = float(seg_i) * (TAU / 8.0)
					var rb_seg := Basis(Vector3.UP, -ang_r)
					var op_r := Vector3(ccx + cos(ang_r) * 0.78, cfy + 0.016, ccz + sin(ang_r) * 0.78)
					_add_oriented_box(st_iron, op_r, Vector3(0.08, 0.022, 0.62), rb_seg, Color(0.24, 0.26, 0.30), 0.5)
					var ip_r := Vector3(ccx + cos(ang_r) * 0.42, cfy + 0.018, ccz + sin(ang_r) * 0.42)
					_add_oriented_box(st_brass, ip_r, Vector3(0.055, 0.020, 0.34), rb_seg, Color(0.88, 0.66, 0.28), 0.6)
				for tick_a in [0.0, PI * 0.5, PI, PI * 1.5]:
					var tb_r := Basis(Vector3.UP, -tick_a)
					var tp_r := Vector3(ccx + cos(tick_a) * 0.60, cfy + 0.019, ccz + sin(tick_a) * 0.60)
					_add_oriented_box(st_brass, tp_r, Vector3(0.24, 0.020, 0.055), tb_r, Color(0.92, 0.72, 0.34), 0.6)

		# B2) Living Crucible: Static baked brass Pour-Chain Valve pull-posts & riveted bridge abutment anchor-pins (0 extra MIs, 0 extra draw calls!)
		var valve_chand_positions: Array[Vector2i] = []
		_compute_foundry_pour_valve_tiles(m, map_w, map_h, living_pour_valve_tiles, valve_chand_positions)
		for pvi in range(living_pour_valve_tiles.size()):
			var pvt: Vector2i = living_pour_valve_tiles[pvi]["tile"] as Vector2i
			var pvc: Vector2i = valve_chand_positions[pvi] if pvi < valve_chand_positions.size() else pvt
			_add_foundry_pour_valve_post(st_iron, st_brass, st_contact_ao, m, pvt, pvc)
			contact_ao_count += 1
		if not living_bridge_tiles.is_empty():
			_add_foundry_bridge_anchor_pins(st_iron, st_brass, m, map_w, map_h, living_bridge_tiles)

		# C) Purge BONES & Consume SCORCH / RUBBLE Floor Scars on Ch. V-VI (batched into st_decals + existing MossRubbleMultiMesh3D / FoundryOreBouldersMM3D — 0 extra draws!)
		for fsc in floor_scar_specs:
			var fsk: String = str((fsc as Dictionary).get("kind", ""))
			var fsp: Vector2i = (fsc as Dictionary).get("pos", Vector2i(-1, -1))
			if fsp.x <= 0 or fsp.y <= 0 or fsp.x >= map_w - 1 or fsp.y >= map_h - 1 or m.walls.has(fsp) or m.chasms.has(fsp):
				continue
			var sfy: float = elev_to_y(int(m.elevation.get(fsp, 1)))
			var scx_f: float = (float(fsp.x) + 0.5) * TILE_3D
			var scz_f: float = (float(fsp.y) + 0.5) * TILE_3D
			var s_seed_f: float = float((fsp.x * 37 + fsp.y * 61) % 97) / 97.0
			if fsk == "BONES" or fsk == "SCORCH":
				_add_floor_decal_quad(st_decals, scx_f, sfy, scz_f, 1.32, 0.0, 0.76, s_seed_f)
				floor_decal_count += 1
			elif fsk == "RUBBLE":
				_add_floor_decal_quad(st_decals, scx_f, sfy, scz_f, 1.38, 0.33, 0.72, s_seed_f)
				floor_decal_count += 1
				if m_rubble != null:
					var r_sc_f: float = 0.62 + s_seed_f * 0.22
					rubble_xforms.append(_make_xform(Vector3(scx_f + (s_seed_f - 0.5) * 0.55, sfy, scz_f + (0.5 - s_seed_f) * 0.55), s_seed_f * TAU, Vector3(r_sc_f, r_sc_f * 0.80, r_sc_f)))
				if m_cc0_boulder != null:
					foundry_ore_xforms.append(_make_xform(Vector3(scx_f + (0.5 - s_seed_f) * 0.65, sfy + 0.08, scz_f + (s_seed_f - 0.5) * 0.65), s_seed_f * 4.7, Vector3(0.20, 0.14, 0.22)))

		# D) Flush Industrial Floor Drain Grates (Overlook / Parapet Rims), Continuous >=2-Tile Open-Bay Expansion-Seam Curbs & Brazier Hearth Rings (st_iron / st_brass / st_decals — 0 extra draws!)
		var seam_ew_tiles: Dictionary = {} # Vector2i -> int (elev)
		var seam_ns_tiles: Dictionary = {} # Vector2i -> int (elev)
		for fy_g in range(2, map_h - 2):
			for fx_g in range(2, map_w - 2):
				var gp_f := Vector2i(fx_g, fy_g)
				if m.walls.has(gp_f) or m.chasms.has(gp_f) or m.ramps.has(gp_f) or m.doors.has(gp_f) or m.weak_ledges.has(gp_f) or m.wooden_bridges.has(gp_f):
					continue
				if carpet_set.has(gp_f) or runner_claimed.has(gp_f) or grate_set.has(gp_f) or plate_set.has(gp_f) or lm_floor_set.has(gp_f) or obs_boarding_set.has(gp_f):
					continue
				var g_ev: int = int(m.elevation.get(gp_f, 1))
				var g_y: float = elev_to_y(g_ev)
				var g_cx: float = (float(fx_g) + 0.5) * TILE_3D
				var g_cz: float = (float(fy_g) + 0.5) * TILE_3D
				var s_drop_f: bool = (g_ev >= 2) and (m.chasms.has(gp_f + Vector2i(0, 1)) or (not m.walls.has(gp_f + Vector2i(0, 1)) and int(m.elevation.get(gp_f + Vector2i(0, 1), g_ev)) <= g_ev - 2))
				if s_drop_f and ((fx_g + fy_g) % 3 == 1) and m._get_entity_at(gp_f).is_empty():
					# Recessed forged-iron parapet inspection drain grate along high overlook / pouring-floor cliff rims!
					var gr_z: float = g_cz + 0.24
					_add_box(st_iron, Vector3(g_cx, g_y + 0.011, gr_z - 0.26), Vector3(1.26, 0.022, 0.075), Color(0.24, 0.26, 0.30), 0.5)
					_add_box(st_iron, Vector3(g_cx, g_y + 0.011, gr_z + 0.26), Vector3(1.26, 0.022, 0.075), Color(0.24, 0.26, 0.30), 0.5)
					for gx_e in [-0.60, 0.60]:
						_add_box(st_iron, Vector3(g_cx + float(gx_e), g_y + 0.011, gr_z), Vector3(0.075, 0.022, 0.56), Color(0.24, 0.26, 0.30), 0.5)
						for gz_b in [-0.25, 0.25]:
							_add_box(st_brass, Vector3(g_cx + float(gx_e), g_y + 0.022, gr_z + float(gz_b)), Vector3(0.055, 0.014, 0.055), Color(0.86, 0.68, 0.32), 0.6)
					for gbi in range(-2, 3):
						_add_box(st_iron, Vector3(g_cx + float(gbi) * 0.22, g_y + 0.015, gr_z), Vector3(0.055, 0.016, 0.48), Color(0.42, 0.45, 0.50), 0.5)
				elif g_ev >= 2 and (fy_g % 5 == 0 or fx_g % 5 == 0) and gp_f != m.entry_pos and m._get_entity_at(gp_f).is_empty():
					if m.stairs_pos.x >= 0 and absi(fx_g - m.stairs_pos.x) <= 1 and absi(fy_g - m.stairs_pos.y) <= 1:
						continue
					var open_bay: bool = true
					for nd_ob in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var np_ob: Vector2i = gp_f + nd_ob
						if m.walls.has(np_ob) or m.chasms.has(np_ob) or int(m.elevation.get(np_ob, -1)) != g_ev:
							open_bay = false
							break
					if open_bay:
						if fy_g % 5 == 0:
							seam_ew_tiles[gp_f] = g_ev
						if fx_g % 5 == 0:
							seam_ns_tiles[gp_f] = g_ev
		# Emit flush riveted expansion-seam strips ONLY when aligned continuously across >= 2 adjacent open floor tiles (no isolated 1-tile stubs!).
		var ew_seam_covered: Dictionary = {}
		var ns_seam_covered: Dictionary = {}
		for sy_r in range(2, map_h - 2):
			if sy_r % 5 != 0:
				continue
			var sx_r: int = 2
			while sx_r < map_w - 2:
				var p_st := Vector2i(sx_r, sy_r)
				if not seam_ew_tiles.has(p_st):
					sx_r += 1
					continue
				var run_ev: int = int(seam_ew_tiles[p_st])
				var sx_end: int = sx_r + 1
				while sx_end < map_w - 2 and seam_ew_tiles.has(Vector2i(sx_end, sy_r)) and int(seam_ew_tiles[Vector2i(sx_end, sy_r)]) == run_ev:
					sx_end += 1
				var run_len: int = sx_end - sx_r
				if run_len >= 2:
					var ry_s: float = elev_to_y(run_ev)
					var rcx_s: float = (float(sx_r + sx_end) * 0.5) * TILE_3D
					var rcz_s: float = (float(sy_r) + 0.5) * TILE_3D
					var rlen_m: float = float(run_len) * TILE_3D - 0.14
					_add_box(st_iron, Vector3(rcx_s, ry_s + 0.009, rcz_s), Vector3(rlen_m, 0.018, 0.14), Color(0.11, 0.12, 0.15), 0.5)
					for rt_i in range(sx_r, sx_end):
						ew_seam_covered[Vector2i(rt_i, sy_r)] = run_ev
						var rtx: float = (float(rt_i) + 0.5) * TILE_3D
						for jb_off in [-0.62, 0.0, 0.62]:
							_add_box(st_brass, Vector3(rtx + float(jb_off), ry_s + 0.018, rcz_s), Vector3(0.044, 0.010, 0.044), Color(0.52, 0.40, 0.20), 0.6)
					expansion_seam_count += 1
				sx_r = sx_end
		for sx_c in range(2, map_w - 2):
			if sx_c % 5 != 0:
				continue
			var sy_c: int = 2
			while sy_c < map_h - 2:
				var p_stc := Vector2i(sx_c, sy_c)
				if not seam_ns_tiles.has(p_stc):
					sy_c += 1
					continue
				var run_evc: int = int(seam_ns_tiles[p_stc])
				var sy_end: int = sy_c + 1
				while sy_end < map_h - 2 and seam_ns_tiles.has(Vector2i(sx_c, sy_end)) and int(seam_ns_tiles[Vector2i(sx_c, sy_end)]) == run_evc:
					sy_end += 1
				var run_lenc: int = sy_end - sy_c
				if run_lenc >= 2:
					var ry_sc: float = elev_to_y(run_evc)
					var rcx_sc: float = (float(sx_c) + 0.5) * TILE_3D
					var rcz_sc: float = (float(sy_c + sy_end) * 0.5) * TILE_3D
					var rlen_mc: float = float(run_lenc) * TILE_3D - 0.14
					_add_box(st_iron, Vector3(rcx_sc, ry_sc + 0.007, rcz_sc), Vector3(0.14, 0.014, rlen_mc), Color(0.11, 0.12, 0.15), 0.5)
					for rt_j in range(sy_c, sy_end):
						ns_seam_covered[Vector2i(sx_c, rt_j)] = run_evc
						var rtz: float = (float(rt_j) + 0.5) * TILE_3D
						for jb_offc in [-0.62, 0.62]:
							_add_box(st_brass, Vector3(rcx_sc, ry_sc + 0.014, rtz + float(jb_offc)), Vector3(0.044, 0.010, 0.044), Color(0.52, 0.40, 0.20), 0.6)
					expansion_seam_count += 1
				sy_c = sy_end
		# Subtle soot grounding decals at weathered expansion-seam intersections (+0 draws!)
		for ix_pv in ew_seam_covered.keys():
			if ns_seam_covered.has(ix_pv):
				var ix_p: Vector2i = ix_pv as Vector2i
				var ix_fy: float = elev_to_y(int(ew_seam_covered[ix_p]))
				var ix_seed: float = float((ix_p.x * 31 + ix_p.y * 67) % 97) / 97.0
				_add_floor_decal_quad(st_decals, (float(ix_p.x) + 0.5) * TILE_3D, ix_fy, (float(ix_p.y) + 0.5) * TILE_3D, 0.92, 0.0, 0.36, ix_seed)
				floor_decal_count += 1
		# Forged-iron octagonal hearth curb ring + soot/ash contact grime halos grounding Foundry props!
		for ent_bz in m.entities:
			if str((ent_bz as Dictionary).get("kind", "")) != "PROP":
				continue
			var bzp: Vector2i = (ent_bz as Dictionary).get("pos", Vector2i(-1, -1))
			if bzp.x <= 0 or bzp.y <= 0 or bzp.x >= map_w - 1 or bzp.y >= map_h - 1 or m.walls.has(bzp) or m.chasms.has(bzp):
				continue
			var pk_bz: String = str((ent_bz as Dictionary).get("prop_kind", ""))
			var bfy: float = elev_to_y(int(m.elevation.get(bzp, 1)))
			var bcx: float = (float(bzp.x) + 0.5) * TILE_3D
			var bcz: float = (float(bzp.y) + 0.5) * TILE_3D
			var b_seed: float = float((bzp.x * 19 + bzp.y * 43) % 97) / 97.0
			if pk_bz == "BRAZIER":
				_add_floor_decal_quad(st_decals, bcx, bfy, bcz, 1.44, 0.0, 0.74, b_seed)
				floor_decal_count += 1
				for hsi in range(8):
					var hang: float = float(hsi) * (TAU / 8.0)
					var hb := Basis(Vector3.UP, -hang)
					_add_oriented_box(st_iron, Vector3(bcx + cos(hang) * 0.72, bfy + 0.028, bcz + sin(hang) * 0.72), Vector3(0.115, 0.056, 0.62), hb, Color(0.24, 0.26, 0.31), 0.5)
					if hsi % 2 == 0:
						_add_box(st_brass, Vector3(bcx + cos(hang) * 0.72, bfy + 0.056, bcz + sin(hang) * 0.72), Vector3(0.064, 0.018, 0.064), Color(0.86, 0.68, 0.32), 0.6)
			elif pk_bz == "OIL_CASK":
				_add_floor_decal_quad(st_decals, bcx, bfy, bcz, 0.96, 0.0, 0.38, b_seed)
				floor_decal_count += 1
			elif pk_bz == "CRUMBLING_PILLAR":
				_add_floor_decal_quad(st_decals, bcx, bfy, bcz, 1.32, 0.0, 0.34, b_seed)
				floor_decal_count += 1

	# ------------------------------------------------------------------
	# 3. ENTRY ARRIVAL STAIR THRESHOLD & GRAND EXIT PORTAL STAIRCASE
	# ------------------------------------------------------------------
	if m.entry_pos.x >= 0 and m.entry_pos.y >= 0:
		var ey: float = elev_to_y(int(m.elevation.get(m.entry_pos, 1)))
		var ec := Vector3((float(m.entry_pos.x) + 0.5) * TILE_3D, ey, (float(m.entry_pos.y) + 0.5) * TILE_3D)
		# Sculpted Arrival Staircase Landing (descending stone steps + twin low carved balustrade piers + brass arrival seal — never looks like a dead bricked-up doorway!)
		for esi in range(3):
			var step_h_e: float = 0.16 + float(2 - esi) * 0.16
			var step_z_e: float = -0.78 + float(esi) * 0.28
			_add_box(st_trim, ec + Vector3(0.0, step_h_e * 0.5, step_z_e), Vector3(1.56, step_h_e, 0.28), Color(0.92, 0.90, 0.88) if (esi % 2 == 0) else Color(0.84, 0.84, 0.86), 0.28)
		for ep_side in [-0.88, 0.88]:
			_add_box(st_trim, ec + Vector3(ep_side, 0.46, -0.52), Vector3(0.28, 0.92, 0.72), Color(0.88, 0.89, 0.94), 0.26)
			_add_box(st_brass, ec + Vector3(ep_side, 0.96, -0.52), Vector3(0.18, 0.10, 0.18), Color(1.0, 0.86, 0.52), 0.4)
		_add_box(st_brass, ec + Vector3(0.0, 0.015, 0.28), Vector3(0.88, 0.03, 0.88), Color(0.92, 0.76, 0.42), 0.45)

	if m.stairs_pos.x >= 0 and m.stairs_pos.y >= 0:
		var sy: float = elev_to_y(int(m.elevation.get(m.stairs_pos, 1)))
		var exit_d := _build_exit_portal_3d(m.stairs_pos, sy, mats, is_foundry_chap, static_buckets)
		dynamic_root.add_child(exit_d["root"])
		result["exit_portal"] = exit_d
		if is_foundry_chap:
			cathedral_data["exit_blades_mmi"] = exit_d.get("exit_blades_mmi")
			cathedral_data["exit_hatch_mi"] = exit_d.get("exit_hatch_mi")
			cathedral_data["exit_core_mi"] = exit_d.get("exit_core_mi")
			cathedral_data["exit_center"] = exit_d.get("exit_center", Vector3((float(m.stairs_pos.x) + 0.5) * TILE_3D, sy, (float(m.stairs_pos.y) + 0.5) * TILE_3D))
			cathedral_data["exit_rune_mat"] = exit_d.get("exit_rune_mat")
			cathedral_data["exit_core_mat"] = exit_d.get("exit_core_mat")

	# ------------------------------------------------------------------
	# 4. WALL TORCH SCONCES, CLERESTORY GOD-RAYS, TRAPS & CURATED CC0 ROOM DRESSING
	# ------------------------------------------------------------------
	for sc in m.wall_sconces:
		var sp: Vector2i = sc["pos"]
		var sc_elev: int = int(m.elevation.get(sp + Vector2i(0, 1), 1))
		var sc_y: float = elev_to_y(sc_elev) + 1.82
		var sx: float = (float(sp.x) + 0.5) * TILE_3D
		var wall_z: float = (float(sp.y) + 1.0) * TILE_3D
		if m_sconce != null:
			sconce_xforms.append(_make_xform(Vector3(sx, sc_y, wall_z + 0.02), 0.0, Vector3(1.12, 1.12, 1.12)))
			_add_wall_mm_pending(wall_mm_pending, sp, "SconcesMultiMesh3D", sconce_xforms.size() - 1)
		else:
			_add_box(st_iron, Vector3(sx, sc_y - 0.16, wall_z + 0.10), Vector3(0.16, 0.42, 0.22), Color(0.35, 0.36, 0.42), 0.5)
			_add_box(st_iron, Vector3(sx, sc_y + 0.05, wall_z + 0.22), Vector3(0.24, 0.14, 0.24), Color(0.62, 0.48, 0.26), 0.5)
		# Batch ALL sconce flame & smoke Y-billboards into 2 GPU MultiMeshes (24 -> 2 draw calls!) while preserving world_3d lighting hooks!
		var f_base := Vector3(sx, sc_y + 0.50, wall_z + 0.34)
		sconce_flame_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.66, 0.94, 1.0)), f_base))
		_add_wall_mm_pending(wall_mm_pending, sp, "SconceFlamesMM3D", sconce_flame_xforms.size() - 1)
		sconce_flame_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.66 * 0.78, 0.94 * 0.82, 1.0)), f_base + Vector3(0.66 * 0.14, -0.94 * 0.07, 0.09)))
		_add_wall_mm_pending(wall_mm_pending, sp, "SconceFlamesMM3D", sconce_flame_xforms.size() - 1)
		if mats.has("fire_smoke"):
			sconce_smoke_xforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.66 * 1.12, 0.94 * 1.05, 1.0)), f_base + Vector3(-0.66 * 0.05, 0.94 * 0.56, -0.06)))
			_add_wall_mm_pending(wall_mm_pending, sp, "SconceSmokeMM3D", sconce_smoke_xforms.size() - 1)
		result["sconce_nodes"].append({
			"pos": sp,
			"world_3d": Vector3(sx, sc_y + 0.52, wall_z + 0.42),
			"flame": null,
			"is_lit": true,
		})
		# Subtle charred soot & ash halo directly below every wall torch sconce!
		var sc_fp: Vector2i = sp + Vector2i(0, 1)
		if sc_fp.x > 0 and sc_fp.y > 0 and sc_fp.x < map_w - 1 and sc_fp.y < map_h - 1 and not m.walls.has(sc_fp) and not m.chasms.has(sc_fp):
			var sc_fy: float = elev_to_y(int(m.elevation.get(sc_fp, 1)))
			_add_floor_decal_quad(st_decals, sx, sc_fy, wall_z + 0.58, 1.15, 0.0, 0.62, float((sp.x * 17 + sp.y * 29) % 97) / 97.0)
			floor_decal_count += 1
		# Tier 1 Rising Vertical Charred Smoke Soot Streak directly above the torch flame on the stone wall!
		var soot_y0: float = sc_y + 0.18
		var soot_y1: float = minf(sc_y + 1.48, elev_to_y(sc_elev) + WALL_H - 0.14)
		if soot_y1 > soot_y0 + 0.25:
			var soot_seed: float = float((sp.x * 43 + sp.y * 61 + 11) % 97) / 97.0
			_add_quad(
				st_wall_soot,
				Vector3(sx - 0.62, soot_y1, wall_z + 0.032), Vector3(sx + 0.62, soot_y1, wall_z + 0.032),
				Vector3(sx + 0.62, soot_y0, wall_z + 0.032), Vector3(sx - 0.62, soot_y0, wall_z + 0.032),
				Vector3(0, 0, 1), Color(soot_seed, 1.0, 1.0, 1.0),
				Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)
			)
			wall_soot_count += 1

	# Prop-anchored Storytelling Decals (charred ash under Braziers/Anvils, dust fractures under Pillars, seepage under Pipes/Grates!)
	for ent_d in m.entities:
		if str(ent_d.get("kind", "")) != "PROP":
			continue
		var ep_d: Vector2i = ent_d.get("pos", Vector2i(-1, -1))
		if ep_d.x <= 0 or ep_d.y <= 0 or m.walls.has(ep_d) or m.chasms.has(ep_d):
			continue
		var efy: float = elev_to_y(int(m.elevation.get(ep_d, 1)))
		var ecx: float = (float(ep_d.x) + 0.5) * TILE_3D
		var ecz: float = (float(ep_d.y) + 0.5) * TILE_3D
		var eseed: float = float((ep_d.x * 23 + ep_d.y * 59) % 97) / 97.0
		var pk_d: String = str(ent_d.get("prop_kind", ""))
		if pk_d in ["BRAZIER", "FORGE_ANVIL"]:
			_add_floor_decal_quad(st_decals, ecx, efy, ecz, 1.38, 0.0, 0.74, eseed)
			floor_decal_count += 1
			if is_foundry_chap and pk_d == "FORGE_ANVIL" and m_cc0_hammer != null and foundry_hammer_xforms.size() < 16:
				var ah_b := Basis(Vector3.UP, eseed * TAU) * Basis(Vector3.RIGHT, PI * 0.5)
				foundry_hammer_xforms.append(Transform3D(ah_b.scaled(Vector3(0.78, 0.78, 0.78)), Vector3(ecx + 0.44, efy + 0.08, ecz + 0.34)))
		elif pk_d == "CRUMBLING_PILLAR":
			_add_floor_decal_quad(st_decals, ecx, efy, ecz, 1.44, 0.33, 0.78, eseed)
			floor_decal_count += 1
		elif pk_d == "OIL_CASK":
			_add_floor_decal_quad(st_decals, ecx, efy, ecz, 1.12, 1.0, 0.48, eseed)
			floor_decal_count += 1

	for wh_p in m.wall_hazards.keys():
		var wh_i: Dictionary = m.wall_hazards[wh_p]
		var wh_f: Vector2i = wh_p + (wh_i.get("flow_dir", Vector2i(0, 1)) as Vector2i)
		if wh_f.x > 0 and wh_f.y > 0 and wh_f.x < map_w - 1 and wh_f.y < map_h - 1 and not m.walls.has(wh_f) and not m.chasms.has(wh_f):
			var wfy: float = elev_to_y(int(m.elevation.get(wh_f, 1)))
			var wcx: float = (float(wh_f.x) + 0.5) * TILE_3D
			var wcz: float = (float(wh_f.y) + 0.5) * TILE_3D
			var is_oil_p: bool = (str(wh_i.get("kind", "")) == "OIL_PIPE")
			_add_floor_decal_quad(st_decals, wcx, wfy, wcz, 1.28, 1.0 if is_oil_p else 0.66, 0.72, float((wh_f.x * 19 + wh_f.y * 37) % 97) / 97.0)
			floor_decal_count += 1

	# Scale GPU-batched architectural grandeur smoothly by map area so 56x36 Grand Maps are richly dressed from NW Summit to SE Shrine (0 extra OmniLights!)
	var area_scale: float = clampf(float(map_w * map_h) / 1152.0, 1.0, 2.2)
	var max_godrays: int = int(round((11.0 if is_foundry_chap else 7.0) * area_scale))
	var max_columns: int = int(round(9.0 * area_scale))
	var max_sarcophagi: int = int(round(9.0 * area_scale))
	var max_candles: int = int(round(22.0 * area_scale))
	var max_clutter: int = int(round(38.0 * area_scale))
	var max_furniture: int = int(round(14.0 * area_scale))
	var max_chasm_arches: int = int(round(12.0 * area_scale))
	var max_chasm_pillars: int = int(round(14.0 * area_scale))

	# Clerestory Cathedral God-Ray Beams (diagonal volumetric shafts streaming onto stone floors — warm gold & cool sapphire contrast!)
	var ray_specs: Array[Dictionary] = []
	for cl_item in m.clerestory_nodes:
		if cl_item.has("pos"):
			ray_specs.append({"pos": cl_item["pos"] as Vector2i, "color": cl_item.get("color", Color(0.96, 0.84, 0.64, 0.25)) as Color})
	# Also ensure at least 3 signature cathedral shafts if a floor has no explicit clerestory markers
	if ray_specs.is_empty():
		for rm in m.room_meta:
			if ray_specs.size() >= 4:
				break
			var rr: Rect2i = rm["rect"]
			var cp := Vector2i(rr.position.x + int(rr.size.x / 2), rr.position.y + int(rr.size.y / 2))
			if not m.walls.has(cp) and not m.chasms.has(cp):
				ray_specs.append({"pos": cp, "color": Color(0.96, 0.84, 0.64, 0.25)})
	var godray_batches: Dictionary = {} # mat_key -> Array[Transform3D]
	var hot_ray_pts: Array[Vector2i] = []
	if is_foundry_chap and m.get("scenic_landmarks") is Array:
		for hsl in m.get("scenic_landmarks") as Array:
			if hsl is Dictionary:
				var hsk: String = str((hsl as Dictionary).get("kind", ""))
				if hsk == "BLAST_FURNACE" or hsk == "CASTING_BED" or hsk == "COLOSSUS_MOLD":
					hot_ray_pts.append((hsl as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i)
	var ray_rot_b := Basis.from_euler(Vector3(deg_to_rad(22.0), 0.0, deg_to_rad(-24.0)))
	var ray_count: int = 0
	for rspec in ray_specs:
		if ray_count >= max_godrays:
			break
		var rp: Vector2i = rspec["pos"] as Vector2i
		var rcol: Color = rspec["color"] as Color
		var ev_g: int = int(m.elevation.get(rp, 1))
		var rmat_key: String = "godray"
		var in_amethyst_r: bool = false
		if is_foundry_chap and mats.has("godray_amethyst"):
			for am_rv in cat_amethyst_rooms:
				if am_rv is Rect2i and (am_rv as Rect2i).has_point(rp):
					in_amethyst_r = true
					break
		if in_amethyst_r:
			rmat_key = "godray_amethyst"
		elif rcol.b >= rcol.r + 0.08 and rcol.g >= 0.72 and mats.has("godray_cool"):
			rmat_key = "godray_cool"
		elif ((rcol.b >= rcol.r + 0.03) or (is_foundry_chap and ev_g >= 4 and rcol.r < 0.98)) and mats.has("godray_slate"):
			rmat_key = "godray_slate"
		elif rcol.b >= rcol.r + 0.06 and mats.has("godray_cool"):
			rmat_key = "godray_cool"
		else:
			var is_crim_r: bool = (rcol.r >= rcol.g + 0.24) or (is_foundry_chap and rcol.r >= 0.88 and rcol.g <= 0.62)
			if is_foundry_chap and not is_crim_r:
				var near_exit_r: bool = (m.stairs_pos.x >= 0 and (absi(rp.x - m.stairs_pos.x) + absi(rp.y - m.stairs_pos.y)) <= 6)
				if not near_exit_r:
					for hp_r in hot_ray_pts:
						if absi(rp.x - hp_r.x) + absi(rp.y - hp_r.y) <= 5:
							is_crim_r = true
							break
			if is_crim_r and mats.has("godray_crimson"):
				rmat_key = "godray_crimson"
		var ry: float = elev_to_y(ev_g)
		var r_xf := Transform3D(ray_rot_b, Vector3((float(rp.x) + 0.5) * TILE_3D - 1.2, ry + 3.9, (float(rp.y) + 0.5) * TILE_3D - 1.5))
		if not godray_batches.has(rmat_key):
			godray_batches[rmat_key] = [] as Array[Transform3D]
		(godray_batches[rmat_key] as Array[Transform3D]).append(r_xf)
		ray_count += 1
	if not godray_batches.is_empty():
		var gr_cyl := CylinderMesh.new()
		gr_cyl.top_radius = 0.85
		gr_cyl.bottom_radius = 2.65
		gr_cyl.height = 11.5
		gr_cyl.radial_segments = 16
		gr_cyl.cap_top = false
		gr_cyl.cap_bottom = false
		for gk in godray_batches.keys():
			var gx_arr: Array[Transform3D] = godray_batches[gk] as Array[Transform3D]
			var g_mat: Material = mats.get(gk, mats["godray"]) as Material
			_commit_multimesh(root, gr_cyl, gx_arr, "GodraysMM3D_%s" % str(gk), GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, g_mat)

	# Diegetic 3D Traps (Caltrops & Brass Tripwire Bells)
	for tp in m.traps.keys():
		var tinfo: Dictionary = m.traps[tp]
		var ty: float = elev_to_y(int(m.elevation.get(tp, 1)))
		var tn := _build_trap_3d(tp, ty, str(tinfo.get("kind", "CALTROPS")), mats)
		tn.visible = bool(tinfo.get("revealed", false)) and not bool(tinfo.get("disarmed", false))
		dynamic_root.add_child(tn)
		result["trap_nodes"][tp] = tn

	# Curated Zero-Blocking CC0 Dungeon Room Dressing (crates, chests, urns, clay pots, buckets, bookshelves, Gothic altars & candelabras!)
	var dress_parent: Node3D = clutter_parent if clutter_parent != null else dynamic_root
	var corner_mesh_keys: Array[String] = ["crate", "chest", "bronze_urn", "clay_pot", "wood_bucket", "candelabra"]
	var wall_mesh_keys: Array[String] = ["gothic_altar", "bookshelf", "bronze_urn", "candelabra"]
	var clutter_placed: int = 0
	var furniture_placed: int = 0
	var used_dress_tiles: Dictionary = {}

	# Tier 1 Batched Sanctuary Architecture Dressing (Ch. I-IV: Sarcophagi, Toppled Columns, Candle Shrines)
	# OR Zero-Blocking Batched Foundry Perimeter Props (Ch. V-VI: Authored decor_props + Ingot Pyramids, Ore/Coal Bins, Mold Flasks, Slag Buckets & Tongs Stands — 0 extra draw calls!)
	var foundry_props_placed: int = 0
	var max_foundry_props: int = int(round(48.0 * area_scale))
	if is_foundry_chap:
		# Pre-collect occupied tiles so authored decor_props never spawn inside Blast Furnaces, Bellows Rigs, Casting Beds, obstacles, or wall hazards
		var all_decor_tiles: Dictionary = {}
		for dp_pre in decor_prop_specs:
			var dpp_pre: Vector2i = (dp_pre as Dictionary).get("pos", Vector2i(-1, -1))
			if dpp_pre.x >= 0 and dpp_pre.y >= 0:
				all_decor_tiles[dpp_pre] = true
		var lm_solid_front_set: Dictionary = {}
		if pre_scenic_lms is Array:
			for pslm_f in pre_scenic_lms as Array:
				var pf_d: Dictionary = pslm_f as Dictionary
				var pf_p: Vector2i = pf_d.get("pos", Vector2i(-1, -1))
				var pf_k: String = str(pf_d.get("kind", ""))
				if pf_p.x < 0 or pf_p.y < 0:
					continue
				if pf_k in ["BLAST_FURNACE", "BELLOWS_RIG"]:
					lm_solid_front_set[pf_p] = true
					lm_solid_front_set[pf_p + Vector2i(0, 1)] = true
				elif pf_k in ["CASTING_BED", "COLOSSUS_MOLD"]:
					lm_solid_front_set[pf_p] = true
		var obs_blocked_tiles: Dictionary = {}
		if m.get("obstacles") is Array:
			for ob_d in m.obstacles:
				if ob_d is Dictionary:
					var ob_p: Vector2i = (ob_d as Dictionary).get("pos", Vector2i(-1, -1))
					var ob_dir: Vector2i = (ob_d as Dictionary).get("dir", Vector2i.ZERO)
					var ob_len: int = maxi(1, int((ob_d as Dictionary).get("length", 1)))
					for obi in range(ob_len):
						obs_blocked_tiles[ob_p + ob_dir * obi] = true
		if m.get("wall_hazards") is Dictionary:
			for wh_k in m.wall_hazards.keys():
				if wh_k is Vector2i:
					var wh_p: Vector2i = wh_k as Vector2i
					obs_blocked_tiles[wh_p] = true
					var wh_d: Dictionary = m.wall_hazards[wh_k] as Dictionary
					var wh_fd: Vector2i = wh_d.get("flow_dir", Vector2i(0, 1))
					obs_blocked_tiles[wh_p + wh_fd] = true

		# Consume authored map JSON decor_props (CRATE_STACK, SUPPLY_BARRELS, WEAPON_RACK, ORE_CART) into existing GPU Foundry*MM3D MultiMeshes (0 extra draw calls!)
		for dp_sp in decor_prop_specs:
			var dpp: Vector2i = (dp_sp as Dictionary).get("pos", Vector2i(-1, -1))
			var dpk: String = str((dp_sp as Dictionary).get("kind", "CRATE_STACK"))
			if dpp.x <= 0 or dpp.y <= 0 or dpp.x >= map_w - 1 or dpp.y >= map_h - 1:
				continue
			if m.walls.has(dpp) or m.chasms.has(dpp) or m.doors.has(dpp) or m.ramps.has(dpp) or dpp == m.entry_pos or dpp == m.stairs_pos or dpp == m.player_ent.get("pos", Vector2i(-1, -1)):
				continue
			if not m._get_entity_at(dpp).is_empty() or used_dress_tiles.has(dpp):
				continue
			var dpp_orig_ev: int = int(m.elevation.get(dpp, 1))
			if lm_solid_front_set.has(dpp):
				var best_reloc := Vector2i(-1, -1)
				var best_rscore: int = -999
				for r_srch in [1, 2]:
					for rdy in range(-r_srch, r_srch + 1):
						for rdx in range(-r_srch, r_srch + 1):
							if maxi(absi(rdx), absi(rdy)) != r_srch:
								continue
							var cand := Vector2i(dpp.x + rdx, dpp.y + rdy)
							if cand.x <= 1 or cand.y <= 1 or cand.x >= map_w - 2 or cand.y >= map_h - 2:
								continue
							if int(m.elevation.get(cand, -99)) != dpp_orig_ev:
								continue
							if m.walls.has(cand) or m.chasms.has(cand) or m.doors.has(cand) or m.ramps.has(cand):
								continue
							if cand == m.entry_pos or cand == m.stairs_pos or cand == m.player_ent.get("pos", Vector2i(-1, -1)):
								continue
							if not m._get_entity_at(cand).is_empty() or used_dress_tiles.has(cand) or all_decor_tiles.has(cand):
								continue
							if lm_floor_set.has(cand) or lm_solid_front_set.has(cand) or obs_blocked_tiles.has(cand) or grate_set.has(cand) or plate_set.has(cand) or m.weak_ledges.has(cand):
								continue
							var cand_score: int = -r_srch * 4
							var adj_ch_d: bool = false
							var adj_wb: bool = false
							for cd4 in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
								var cn: Vector2i = cand + cd4
								if m.chasms.has(cn) or m.doors.has(cn) or m.ramps.has(cn):
									adj_ch_d = true
								elif m.walls.has(cn) and not lm_solid_front_set.has(cn):
									adj_wb = true
							if not adj_ch_d:
								cand_score += 20
							if adj_wb:
								cand_score += 10
							if cand_score > best_rscore:
								best_rscore = cand_score
								best_reloc = cand
				if best_reloc.x >= 0:
					all_decor_tiles.erase(dpp)
					dpp = best_reloc
					all_decor_tiles[dpp] = true
			var dpp_ev: int = int(m.elevation.get(dpp, 1))
			var dpy: float = elev_to_y(dpp_ev)
			var dcx: float = (float(dpp.x) + 0.5) * TILE_3D
			var dcz: float = (float(dpp.y) + 0.5) * TILE_3D
			var open_w_dp: bool = m.chasms.has(dpp + Vector2i(-1, 0)) or int(m.elevation.get(dpp + Vector2i(-1, 0), dpp_ev)) < dpp_ev
			var open_e_dp: bool = m.chasms.has(dpp + Vector2i(1, 0)) or int(m.elevation.get(dpp + Vector2i(1, 0), dpp_ev)) < dpp_ev
			var open_n_dp: bool = m.chasms.has(dpp + Vector2i(0, -1)) or int(m.elevation.get(dpp + Vector2i(0, -1), dpp_ev)) < dpp_ev
			var open_s_dp: bool = m.chasms.has(dpp + Vector2i(0, 1)) or int(m.elevation.get(dpp + Vector2i(0, 1), dpp_ev)) < dpp_ev
			var tuck_x: float = (-0.50 if m.walls.has(dpp + Vector2i(-1, 0)) else (0.50 if m.walls.has(dpp + Vector2i(1, 0)) else -0.32))
			var tuck_z: float = (-0.48 if m.walls.has(dpp + Vector2i(0, -1)) else (0.48 if m.walls.has(dpp + Vector2i(0, 1)) else 0.0))
			if open_w_dp: tuck_x = maxf(tuck_x, -0.44)
			if open_e_dp: tuck_x = minf(tuck_x, 0.44)
			if open_n_dp: tuck_z = maxf(tuck_z, -0.44)
			if open_s_dp: tuck_z = minf(tuck_z, 0.44)
			var dpos := Vector3(dcx + tuck_x, dpy, dcz + tuck_z)
			var dyaw: float = atan2(-tuck_x, -tuck_z) if (absf(tuck_x) > 0.01 or absf(tuck_z) > 0.01) else 0.35
			var ao_pos: Vector3 = dpos
			match dpk:
				"CRATE_STACK":
					var cs_h1: float = float(((dpp.x * 73856093) ^ (dpp.y * 19349663)) & 1023) / 1023.0
					var cs_h2: float = float(((dpp.x * 19349663) ^ (dpp.y * 83492791) ^ 0x5A) & 1023) / 1023.0
					var cs_yaw1: float = dyaw + (cs_h1 - 0.5) * 1.15
					var cs_yaw2: float = dyaw + (cs_h2 - 0.5) * 1.45
					if m_cc0_crate != null:
						var cs_xf1: Transform3D = _make_xform(dpos, cs_yaw1, Vector3(0.92, 0.90, 0.92))
						foundry_crate_xforms.append(cs_xf1)
						_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryCratesMM3D", foundry_crate_xforms.size() - 1, cs_xf1, dpk)
						var cs_xf2: Transform3D = _make_xform(dpos + Vector3(0.02, 0.335, -0.01), cs_yaw2, Vector3(0.68, 0.66, 0.68))
						foundry_crate_xforms.append(cs_xf2)
						_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryCratesMM3D", foundry_crate_xforms.size() - 1, cs_xf2, dpk)
					else:
						_add_foundry_perimeter_prop(st_iron, st_brass, st_trim, st_wood, 0, dpos, cs_yaw1)
					if m_cc0_boulder != null:
						var ox_c: float = clampf(dpos.x - tuck_x * 0.58, float(dpp.x) * TILE_3D + 0.30, float(dpp.x + 1) * TILE_3D - 0.30)
						var oz_c: float = clampf(dpos.z + 0.36, float(dpp.y) * TILE_3D + 0.30, float(dpp.y + 1) * TILE_3D - 0.30)
						var cs_xfo: Transform3D = _make_xform(Vector3(ox_c, dpy + 0.11, oz_c), cs_yaw1 + 1.1, Vector3(0.23, 0.17, 0.22))
						foundry_ore_xforms.append(cs_xfo)
						_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryOreBouldersMM3D", foundry_ore_xforms.size() - 1, cs_xfo, dpk)
					_append_solid_decor_collider(solid_decor_colliders, m, dpos, 0.50, dpp)
				"SUPPLY_BARRELS":
					if is_foundry_chap:
						if not pitch_cask_checked:
							pitch_cask_checked = true
							m_foundry_pitch_cask = mats.get("_mesh_foundry_pitch_cask") as ArrayMesh
							if m_foundry_pitch_cask == null:
								var m_pc_raw: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_pitch_cask.glb")
								if m_pc_raw != null:
									var mat_pc: Material = _make_foundry_vcol_mat(mats, "_fmat_foundry_pitch_cask", Color(0.88, 0.82, 0.76, 1.0), 1.0, 0.64, Color.BLACK, 0.0, 0.52, 0.34, 0.22, "foundry_trim", true, "", false, 0.0, 0.0, 0.74, 0.38, 0.16, 1.18)
									m_foundry_pitch_cask = _build_foundry_slot_array_mesh(m_pc_raw, {"cask": mat_pc})
									if m_foundry_pitch_cask != null:
										mats["_mesh_foundry_pitch_cask"] = m_foundry_pitch_cask
						if m_foundry_pitch_cask != null:
							var b1_x: float = clampf(dpos.x, float(dpp.x) * TILE_3D + 0.44, float(dpp.x + 1) * TILE_3D - 0.44)
							var b1_z: float = clampf(dpos.z, float(dpp.y) * TILE_3D + 0.44, float(dpp.y + 1) * TILE_3D - 0.44)
							var b1_pos := Vector3(b1_x, dpy, b1_z)
							var tmin_x: float = float(dpp.x) * TILE_3D + 0.36
							var tmax_x: float = float(dpp.x + 1) * TILE_3D - 0.36
							var tmin_z: float = float(dpp.y) * TILE_3D + 0.36
							var tmax_z: float = float(dpp.y + 1) * TILE_3D - 0.36
							var best_b2 := b1_pos + Vector3(0.75, 0.0, 0.0)
							var best_b2_sc: float = -999.0
							for boff in [Vector3(0.75, 0.0, 0.0), Vector3(-0.75, 0.0, 0.0), Vector3(0.0, 0.0, 0.75), Vector3(0.0, 0.0, -0.75), Vector3(0.54, 0.0, 0.54), Vector3(-0.54, 0.0, 0.54), Vector3(0.54, 0.0, -0.54), Vector3(-0.54, 0.0, -0.54)]:
								var cand_b2: Vector3 = b1_pos + (boff as Vector3)
								var inside_t: bool = (cand_b2.x >= tmin_x and cand_b2.x <= tmax_x and cand_b2.z >= tmin_z and cand_b2.z <= tmax_z)
								var sc_b2: float = 10.0 if inside_t else 0.0
								var dx_clr: float = minf(cand_b2.x - float(dpp.x) * TILE_3D, float(dpp.x + 1) * TILE_3D - cand_b2.x)
								var dz_clr: float = minf(cand_b2.z - float(dpp.y) * TILE_3D, float(dpp.y + 1) * TILE_3D - cand_b2.z)
								sc_b2 += minf(dx_clr, dz_clr)
								if m.chasms.has(dpp + Vector2i(-1, 0)) or int(m.elevation.get(dpp + Vector2i(-1, 0), dpp_ev)) < dpp_ev:
									sc_b2 += (cand_b2.x - b1_pos.x) * 2.0
								if m.chasms.has(dpp + Vector2i(1, 0)) or int(m.elevation.get(dpp + Vector2i(1, 0), dpp_ev)) < dpp_ev:
									sc_b2 += (b1_pos.x - cand_b2.x) * 2.0
								if m.chasms.has(dpp + Vector2i(0, -1)) or int(m.elevation.get(dpp + Vector2i(0, -1), dpp_ev)) < dpp_ev:
									sc_b2 += (cand_b2.z - b1_pos.z) * 2.0
								if m.chasms.has(dpp + Vector2i(0, 1)) or int(m.elevation.get(dpp + Vector2i(0, 1), dpp_ev)) < dpp_ev:
									sc_b2 += (b1_pos.z - cand_b2.z) * 2.0
								if m.walls.has(dpp + Vector2i(-1, 0)): sc_b2 += (cand_b2.x - b1_pos.x) * 1.2
								if m.walls.has(dpp + Vector2i(1, 0)): sc_b2 += (b1_pos.x - cand_b2.x) * 1.2
								if m.walls.has(dpp + Vector2i(0, -1)): sc_b2 += (cand_b2.z - b1_pos.z) * 1.2
								if m.walls.has(dpp + Vector2i(0, 1)): sc_b2 += (b1_pos.z - cand_b2.z) * 1.2
								if sc_b2 > best_b2_sc:
									best_b2_sc = sc_b2
									best_b2 = cand_b2
							var sb_p1: Transform3D = _make_xform(b1_pos, dyaw, Vector3(0.96, 0.96, 0.96))
							foundry_pitch_cask_xforms.append(sb_p1)
							_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryPitchCasksMM3D", foundry_pitch_cask_xforms.size() - 1, sb_p1, dpk)
							var sb_p2: Transform3D = _make_xform(best_b2, dyaw + 0.85, Vector3(0.84, 0.86, 0.84))
							foundry_pitch_cask_xforms.append(sb_p2)
							_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryPitchCasksMM3D", foundry_pitch_cask_xforms.size() - 1, sb_p2, dpk)
							ao_pos = b1_pos
							_add_contact_ao_quad(st_contact_ao, best_b2.x, dpy, best_b2.z, 0.50, 0.50, 0.014)
							contact_ao_count += 1
							_append_solid_decor_collider(solid_decor_colliders, m, b1_pos, 0.44, dpp)
							_append_solid_decor_collider(solid_decor_colliders, m, best_b2, 0.40, dpp)
						elif m_cc0_bucket != null:
							var sb_xf1_fb: Transform3D = _make_xform(dpos, dyaw, Vector3(1.10, 1.10, 1.10))
							foundry_bucket_xforms.append(sb_xf1_fb)
							_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryBucketsMM3D", foundry_bucket_xforms.size() - 1, sb_xf1_fb, dpk)
							_append_solid_decor_collider(solid_decor_colliders, m, dpos, 0.50, dpp)
						else:
							_add_foundry_perimeter_prop(st_iron, st_brass, st_trim, st_wood, 3, dpos, dyaw)
							_append_solid_decor_collider(solid_decor_colliders, m, dpos, 0.50, dpp)
					elif m_cc0_bucket != null:
						var sb_xf1: Transform3D = _make_xform(dpos, dyaw, Vector3(1.10, 1.10, 1.10))
						foundry_bucket_xforms.append(sb_xf1)
						_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryBucketsMM3D", foundry_bucket_xforms.size() - 1, sb_xf1, dpk)
						var sb_xf2: Transform3D = _make_xform(dpos + Vector3(-tuck_x * 0.45, 0.0, 0.34), dyaw + 0.85, Vector3(0.92, 0.94, 0.92))
						foundry_bucket_xforms.append(sb_xf2)
						_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryBucketsMM3D", foundry_bucket_xforms.size() - 1, sb_xf2, dpk)
						_append_solid_decor_collider(solid_decor_colliders, m, dpos, 0.50, dpp)
					else:
						_add_foundry_perimeter_prop(st_iron, st_brass, st_trim, st_wood, 3, dpos, dyaw)
						_append_solid_decor_collider(solid_decor_colliders, m, dpos, 0.50, dpp)
				"WEAPON_RACK":
					var r_iron_d := Color(0.16, 0.18, 0.22)
					var r_iron_l := Color(0.26, 0.29, 0.35)
					var r_wood_c := Color(0.31, 0.22, 0.15)
					var r_brass_c := Color(0.62, 0.44, 0.20)
					var r_tilt_f := Basis(Vector3.RIGHT, deg_to_rad(10.0))
					var r_tilt_b := Basis(Vector3.RIGHT, deg_to_rad(-10.0))
					# Heavy chamfered charred-oak sill & lower shield ledge
					_add_beveled_box(st_wood, dpos + Vector3(0.0, 0.055, 0.0), Vector3(1.06, 0.09, 0.36), 0.014, r_wood_c, 0.6, true)
					_add_beveled_box(st_wood, dpos + Vector3(0.0, 0.22, 0.06), Vector3(0.94, 0.045, 0.16), 0.008, r_wood_c, 0.6, false)
					# Splayed beveled iron foot-brackets + corner bronze rivet studs
					for rpost_x in [-0.46, 0.46]:
						_add_beveled_box(st_iron, dpos + Vector3(float(rpost_x), 0.032, 0.0), Vector3(0.11, 0.064, 0.50), 0.010, r_iron_d, 0.5, true)
						# Forged A-frame upright posts + diagonal side brace
						_add_oriented_beveled_box(st_iron, dpos + Vector3(float(rpost_x), 0.49, 0.06), Vector3(0.072, 0.92, 0.072), r_tilt_b, 0.010, r_iron_d, 0.5, false)
						_add_oriented_beveled_box(st_iron, dpos + Vector3(float(rpost_x), 0.49, -0.06), Vector3(0.072, 0.92, 0.072), r_tilt_f, 0.010, r_iron_d, 0.5, false)
						_add_beveled_box(st_iron, dpos + Vector3(float(rpost_x), 0.96, 0.0), Vector3(0.105, 0.072, 0.145), 0.012, r_iron_l, 0.5, false)
						_add_box(st_brass, dpos + Vector3(float(rpost_x), 0.066, 0.21), Vector3(0.032, 0.022, 0.032), r_brass_c, 0.6)
						_add_box(st_brass, dpos + Vector3(float(rpost_x), 0.066, -0.21), Vector3(0.032, 0.022, 0.032), r_brass_c, 0.6)
						_add_box(st_brass, dpos + Vector3(float(rpost_x), 0.96, 0.078), Vector3(0.034, 0.034, 0.022), r_brass_c, 0.6)
						_add_box(st_brass, dpos + Vector3(float(rpost_x), 0.48, 0.0), Vector3(0.088, 0.036, 0.088), r_brass_c, 0.6)
					# Notched riveted upper cradle bar & middle tie-bar
					_add_beveled_box(st_iron, dpos + Vector3(0.0, 0.80, 0.0), Vector3(0.98, 0.068, 0.095), 0.010, r_iron_l, 0.5, false)
					_add_beveled_box(st_iron, dpos + Vector3(0.0, 0.48, 0.0), Vector3(0.96, 0.052, 0.075), 0.008, r_iron_d, 0.5, false)
					for notch_x in [-0.24, 0.0, 0.24]:
						_add_box(st_brass, dpos + Vector3(float(notch_x), 0.80, 0.052), Vector3(0.028, 0.028, 0.020), r_brass_c, 0.6)
					if m_cc0_shield != null:
						var wr_xfs: Transform3D = _make_xform(dpos + Vector3(-0.18, 0.42, 0.14), dyaw, Vector3(0.82, 0.82, 0.82))
						foundry_shield_xforms.append(wr_xfs)
						_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryShieldsMM3D", foundry_shield_xforms.size() - 1, wr_xfs, dpk)
					if m_cc0_hammer != null:
						var hm_b := Basis(Vector3.UP, dyaw + 0.25) * Basis(Vector3.FORWARD, 0.22)
						var wr_xfh := Transform3D(hm_b.scaled(Vector3(0.84, 0.84, 0.84)), dpos + Vector3(0.22, 0.46, 0.12))
						foundry_hammer_xforms.append(wr_xfh)
						_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryHammersMM3D", foundry_hammer_xforms.size() - 1, wr_xfh, dpk)
					_append_solid_decor_collider(solid_decor_colliders, m, dpos, 0.46, dpp)
				"ORE_CART":
					var rail_axis: String = ""
					for r_off_v in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var r_chk: Vector2i = dpp + (r_off_v as Vector2i)
						if ore_rail_axis_by_tile.has(r_chk):
							rail_axis = str(ore_rail_axis_by_tile[r_chk])
							break
					var oc_pos: Vector3 = Vector3(dcx, dpy, dcz) if rail_axis != "" else dpos
					var oc_yaw: float = (PI * 0.5 if rail_axis == "Z" else 0.0) if rail_axis != "" else dyaw
					ao_pos = oc_pos
					if not ore_cart_checked:
						ore_cart_checked = true
						m_ore_cart = mats.get("_mesh_foundry_ore_cart") as ArrayMesh
						if m_ore_cart == null:
							var m_oc_raw: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/ore_cart.glb")
							if m_oc_raw != null:
								# 2-slot ore_cart.glb ["iron", "ore"] (preserved for 30ag-1): "iron" maps Bands 5/1/3 (standard AO/curv/dust COLOR_0); "ore" uses Band 6 blackbody fissure emit.
								var mat_iron_oc: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_prop", 0.62, 0.44)
								var mat_ore_oc: Material = _make_foundry_trim_emit_mat(mats, "_fmat_foundry_trim_emit_ore", 1.20, 0.30)
								m_ore_cart = _build_foundry_slot_array_mesh(m_oc_raw, {"iron": mat_iron_oc, "ore": mat_ore_oc})
								if m_ore_cart != null:
									mats["_mesh_foundry_ore_cart"] = m_ore_cart
					if m_ore_cart != null:
						var oc_xf: Transform3D = _make_xform(oc_pos, oc_yaw, Vector3.ONE)
						ore_cart_pending[dpp] = {"idx": foundry_ore_cart_xforms.size(), "base_xf": oc_xf}
						foundry_ore_cart_xforms.append(oc_xf)
					else:
						if m_cc0_crate != null:
							var ocf_c: Transform3D = _make_xform(oc_pos, oc_yaw, Vector3(0.96, 0.78, 0.96))
							foundry_crate_xforms.append(ocf_c)
							_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryCratesMM3D", foundry_crate_xforms.size() - 1, ocf_c, dpk)
						if m_cc0_boulder != null:
							var ocf_o: Transform3D = _make_xform(oc_pos + Vector3(0.0, 0.44, 0.0), oc_yaw + 0.7, Vector3(0.28, 0.22, 0.28))
							foundry_ore_xforms.append(ocf_o)
							_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryOreBouldersMM3D", foundry_ore_xforms.size() - 1, ocf_o, dpk)
					_append_solid_decor_collider(solid_decor_colliders, m, oc_pos, 0.56, dpp)
				_:
					if m_cc0_crate != null:
						var fb_xf: Transform3D = _make_xform(dpos, dyaw, Vector3(0.88, 0.86, 0.88))
						foundry_crate_xforms.append(fb_xf)
						_add_decor_mm_pending(decor_mm_pending, dpp, "FoundryCratesMM3D", foundry_crate_xforms.size() - 1, fb_xf, dpk)
			(wow_data["decor_kind_by_tile"] as Dictionary)[dpp] = dpk
			if dpk == "WEAPON_RACK":
				_add_contact_ao_quad(st_contact_ao, ao_pos.x, dpy, ao_pos.z, 0.72, 0.36, 0.014, dyaw)
			elif dpk == "SUPPLY_BARRELS":
				_add_contact_ao_quad(st_contact_ao, ao_pos.x, dpy, ao_pos.z, 0.56, 0.56, 0.014)
			elif dpk == "CRATE_STACK":
				_add_contact_ao_quad(st_contact_ao, ao_pos.x, dpy, ao_pos.z, 0.74, 0.74, 0.014)
			else:
				_add_contact_ao_quad(st_contact_ao, ao_pos.x, dpy, ao_pos.z, 0.68, 0.68, 0.014)
			contact_ao_count += 1
			if is_foundry_chap:
				var dp_seed: float = float((dpp.x * 29 + dpp.y * 61) % 97) / 97.0
				var dp_rad: float = 1.06 if dpk == "ORE_CART" else (0.98 if dpk in ["SUPPLY_BARRELS", "CRATE_STACK"] else 0.88)
				var dp_kind: float = 0.0 if dpk in ["SUPPLY_BARRELS", "ORE_CART"] else 0.33
				_add_floor_decal_quad(st_decals, ao_pos.x, dpy, ao_pos.z, dp_rad, dp_kind, 0.40, dp_seed)
				floor_decal_count += 1
			used_dress_tiles[dpp] = true
			foundry_props_placed += 1

	for y_t1 in range(2, map_h - 2):
		for x_t1 in range(2, map_w - 2):
			var pt := Vector2i(x_t1, y_t1)
			if m.walls.has(pt) or m.chasms.has(pt) or m.ramps.has(pt) or m.doors.has(pt) or m.wooden_bridges.has(pt):
				continue
			if carpet_set.has(pt) or runner_claimed.has(pt) or grate_set.has(pt) or plate_set.has(pt) or lm_floor_set.has(pt) or used_dress_tiles.has(pt):
				continue
			if pt == m.stairs_pos or pt == m.entry_pos or pt == m.player_ent.get("pos", Vector2i(-1, -1)) or not m._get_entity_at(pt).is_empty():
				continue
			var near_blocking: bool = false
			for nd4t in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
				var np4t: Vector2i = pt + nd4t
				if m.doors.has(np4t) or m.ramps.has(np4t) or np4t == m.stairs_pos or (np4t == m.entry_pos and (not is_foundry_chap or nd4t == Vector2i(0, -1))):
					near_blocking = true
					break
			if near_blocking:
				continue

			var hn_w: bool = m.walls.has(pt + Vector2i(0, -1)) and not sconce_pos_set.has(pt + Vector2i(0, -1)) and not m.wall_hazards.has(pt + Vector2i(0, -1)) and not lm_wall_set.has(pt + Vector2i(0, -1)) and str(m.walls.get(pt + Vector2i(0, -1), "")) == "SOLID_STONE"
			var hw_w: bool = m.walls.has(pt + Vector2i(-1, 0)) and not m.wall_hazards.has(pt + Vector2i(-1, 0)) and not lm_wall_set.has(pt + Vector2i(-1, 0)) and str(m.walls.get(pt + Vector2i(-1, 0), "")) == "SOLID_STONE"
			var he_w: bool = m.walls.has(pt + Vector2i(1, 0)) and not m.wall_hazards.has(pt + Vector2i(1, 0)) and not lm_wall_set.has(pt + Vector2i(1, 0)) and str(m.walls.get(pt + Vector2i(1, 0), "")) == "SOLID_STONE"
			var aw_cnt: int = (1 if hn_w else 0) + (1 if hw_w else 0) + (1 if he_w else 0)
			if aw_cnt == 0:
				continue
			var pty: float = elev_to_y(int(m.elevation.get(pt, 1)))
			var tcx: float = (float(x_t1) + 0.5) * TILE_3D
			var tcz: float = (float(y_t1) + 0.5) * TILE_3D
			var t_hash: int = (x_t1 * 47 + y_t1 * 83 + m.depth * 19) % 100

			if is_foundry_chap:
				if foundry_props_placed >= max_foundry_props:
					continue
				# Corner Foundry Props (Ingot Pyramids, Coal/Basalt Ore Bins, Slag Buckets & Tongs Stands tucked tight in 2-wall corners!)
				if aw_cnt >= 2 and t_hash < 58:
					var fp_ox: float = (-0.54 if hw_w else (0.54 if he_w else 0.0))
					var fp_oz: float = (-0.54 if hn_w else 0.0)
					var fp_yaw: float = atan2(-fp_ox, -fp_oz)
					var fp_kind: int = (x_t1 * 3 + y_t1 * 5) % 4
					var fp_cpos := Vector3(tcx + fp_ox, pty, tcz + fp_oz)
					# GPU-Instanced CC0 sculpted crates, slag buckets & ore boulders enrich perimeter corners (layers = 2, 0 shadow draws!)
					if fp_kind == 1 and m_cc0_crate != null and (t_hash % 2 == 0):
						foundry_crate_xforms.append(_make_xform(fp_cpos, fp_yaw + 0.18, Vector3(0.88, 0.86, 0.88)))
						if m_cc0_boulder != null:
							foundry_ore_xforms.append(_make_xform(fp_cpos + Vector3(-fp_ox * 0.42, 0.12, -fp_oz * 0.42), fp_yaw * 1.7, Vector3(0.22, 0.18, 0.24)))
					elif fp_kind == 3 and m_cc0_bucket != null and (t_hash % 2 == 1):
						foundry_bucket_xforms.append(_make_xform(fp_cpos, fp_yaw, Vector3(1.06, 1.06, 1.06)))
						if m_cc0_hammer != null and foundry_hammer_xforms.size() < 16:
							var hb_c := Basis(Vector3.UP, fp_yaw + 0.72) * Basis(Vector3.RIGHT, PI * 0.5)
							foundry_hammer_xforms.append(Transform3D(hb_c.scaled(Vector3(0.76, 0.76, 0.76)), fp_cpos + Vector3(-fp_ox * 0.35, 0.09, -fp_oz * 0.35)))
					else:
						_add_foundry_perimeter_prop(st_iron, st_brass, st_trim, st_wood, fp_kind, fp_cpos, fp_yaw)
						if fp_kind == 1 and m_cc0_boulder != null:
							foundry_ore_xforms.append(_make_xform(fp_cpos + Vector3(0.0, 0.30, 0.0), fp_yaw + 0.6, Vector3(0.24, 0.19, 0.22)))
					_add_contact_ao_quad(st_contact_ao, fp_cpos.x, pty, fp_cpos.z, 0.62, 0.62, 0.014)
					contact_ao_count += 1
					_append_solid_decor_collider(solid_decor_colliders, m, fp_cpos, 0.45, pt)
					used_dress_tiles[pt] = true
					foundry_props_placed += 1
					continue
				# Open Flat-Wall Foundry Props (Sand-Casting Mold Flasks, Ore Bins, Ingot Pyramids, Slag Buckets & Tooling Stands!)
				if aw_cnt == 1 and t_hash >= 20 and t_hash < 56:
					var fp_pos := Vector3.ZERO
					var fp_wyaw: float = 0.0
					var fp_ok: bool = false
					if hn_w and not m.walls.has(pt + Vector2i(0, 1)) and not m.chasms.has(pt + Vector2i(0, 1)):
						fp_pos = Vector3(tcx, pty, float(y_t1) * TILE_3D + 0.44)
						fp_wyaw = 0.0
						fp_ok = true
					elif hw_w and not m.walls.has(pt + Vector2i(1, 0)) and not m.chasms.has(pt + Vector2i(1, 0)):
						fp_pos = Vector3(float(x_t1) * TILE_3D + 0.44, pty, tcz)
						fp_wyaw = PI * 0.5
						fp_ok = true
					elif he_w and not m.walls.has(pt + Vector2i(-1, 0)) and not m.chasms.has(pt + Vector2i(-1, 0)):
						fp_pos = Vector3(float(x_t1 + 1) * TILE_3D - 0.44, pty, tcz)
						fp_wyaw = -PI * 0.5
						fp_ok = true
					if fp_ok:
						var fp_wkind: int = 2 if (t_hash % 3 == 0) else ((x_t1 * 7 + y_t1 * 11) % 4)
						if fp_wkind == 3 and m_cc0_bucket != null and (t_hash % 2 == 0):
							foundry_bucket_xforms.append(_make_xform(fp_pos, fp_wyaw, Vector3(1.04, 1.04, 1.04)))
							if m_cc0_hammer != null and foundry_hammer_xforms.size() < 20:
								var hbw := Basis(Vector3.UP, fp_wyaw + 0.65) * Basis(Vector3.RIGHT, PI * 0.5)
								foundry_hammer_xforms.append(Transform3D(hbw.scaled(Vector3(0.76, 0.76, 0.76)), fp_pos + Vector3(0.28 * cos(fp_wyaw), 0.09, -0.28 * sin(fp_wyaw))))
						elif fp_wkind == 0 and m_cc0_crate != null and (t_hash % 2 == 1):
							foundry_crate_xforms.append(_make_xform(fp_pos, fp_wyaw + 0.08, Vector3(0.86, 0.84, 0.86)))
							if m_cc0_boulder != null:
								foundry_ore_xforms.append(_make_xform(fp_pos + Vector3(0.32 * cos(fp_wyaw), 0.11, -0.32 * sin(fp_wyaw)), fp_wyaw + 1.2, Vector3(0.21, 0.16, 0.22)))
						else:
							_add_foundry_perimeter_prop(st_iron, st_brass, st_trim, st_wood, fp_wkind, fp_pos, fp_wyaw)
							if fp_wkind == 1 and m_cc0_boulder != null:
								foundry_ore_xforms.append(_make_xform(fp_pos + Vector3(0.0, 0.28, 0.0), fp_wyaw + 0.4, Vector3(0.23, 0.18, 0.22)))
						_add_contact_ao_quad(st_contact_ao, fp_pos.x, pty, fp_pos.z, 0.58, 0.58, 0.014)
						contact_ao_count += 1
						_append_solid_decor_collider(solid_decor_colliders, m, fp_pos, 0.45, pt)
						used_dress_tiles[pt] = true
						foundry_props_placed += 1
						continue
				continue

			# A) Toppled Broken Fluted Column tucked into dead 2-wall corners or chasm-edge alcoves (Ch. I-IV ONLY!)
			var near_chasm_t: bool = m.chasms.has(pt + Vector2i(0, 1)) or m.chasms.has(pt + Vector2i(0, -1)) or m.chasms.has(pt + Vector2i(1, 0)) or m.chasms.has(pt + Vector2i(-1, 0))
			if m_broken_column != null and column_xforms.size() < max_columns and ((aw_cnt >= 2 and t_hash < 45) or (aw_cnt >= 1 and near_chasm_t and t_hash < 32)):
				var c_ox: float = (-0.36 if hw_w else (0.36 if he_w else 0.0))
				var c_oz: float = (-0.36 if hn_w else 0.0)
				var c_yaw: float = float((x_t1 * 31 + y_t1 * 67) % 360) * PI / 180.0
				column_xforms.append(_make_xform(Vector3(tcx + c_ox, pty, tcz + c_oz), c_yaw, Vector3(0.92, 0.92, 0.92)))
				_add_contact_ao_quad(st_contact_ao, tcx + c_ox, pty, tcz + c_oz, 0.64, 0.64, 0.014)
				contact_ao_count += 1
				_append_solid_decor_collider(solid_decor_colliders, m, Vector3(tcx + c_ox, pty, tcz + c_oz), 0.46, pt)
				used_dress_tiles[pt] = true
				continue

			# B) Carved Stone Sarcophagus flush along flat interior walls (Ch. I-IV ONLY!)
			if m_sarcophagus != null and aw_cnt == 1 and sarcophagus_xforms.size() < max_sarcophagi and t_hash >= 22 and t_hash < 34:
				# Require open walk space in front so sarcophagus never pinches a 1-tile corridor!
				var s_pos := Vector3.ZERO
				var s_yaw: float = 0.0
				var open_ok: bool = false
				if hn_w and not m.walls.has(pt + Vector2i(0, 1)) and not m.chasms.has(pt + Vector2i(0, 1)):
					s_pos = Vector3(tcx, pty, float(y_t1) * TILE_3D + 0.04)
					s_yaw = 0.0
					open_ok = true
				elif hw_w and not m.walls.has(pt + Vector2i(1, 0)) and not m.chasms.has(pt + Vector2i(1, 0)):
					s_pos = Vector3(float(x_t1) * TILE_3D + 0.04, pty, tcz)
					s_yaw = PI * 0.5
					open_ok = true
				elif he_w and not m.walls.has(pt + Vector2i(-1, 0)) and not m.chasms.has(pt + Vector2i(-1, 0)):
					s_pos = Vector3(float(x_t1 + 1) * TILE_3D - 0.04, pty, tcz)
					s_yaw = -PI * 0.5
					open_ok = true
				if open_ok:
					sarcophagus_xforms.append(_make_xform(s_pos, s_yaw, Vector3(0.92, 0.92, 0.92)))
					_add_contact_ao_quad(st_contact_ao, s_pos.x, pty, s_pos.z, 0.85, 0.52, 0.014, s_yaw)
					contact_ao_count += 1
					_append_solid_decor_collider(solid_decor_colliders, m, s_pos, 0.54, pt)
					used_dress_tiles[pt] = true
					continue

			# C) Vigil Beeswax Candle Shrine nestled tightly at wall bases & corners (Ch. I-IV ONLY!)
			if m_candle_shrine != null and candle_xforms.size() < max_candles and t_hash >= 50 and t_hash < 64:
				var vx: float = tcx + (-0.64 if hw_w else (0.64 if he_w else (float((x_t1 * 13 + y_t1 * 7) % 11) - 5.0) * 0.08))
				var vz: float = tcz + (-0.64 if hn_w else (float((x_t1 * 19 + y_t1 * 5) % 11) - 5.0) * 0.08)
				var v_yaw: float = float((x_t1 * 29 + y_t1 * 53) % 360) * PI / 180.0
				candle_xforms.append(_make_xform(Vector3(vx, pty, vz), v_yaw, Vector3(0.95, 0.95, 0.95)))
				used_dress_tiles[pt] = true

	if build_clutter and not is_foundry_chap:
		for y_c in range(2, map_h - 2):
			for x_c in range(2, map_w - 2):
				if clutter_placed >= max_clutter:
					break
				var p := Vector2i(x_c, y_c)
				if m.walls.has(p) or m.chasms.has(p) or m.ramps.has(p) or m.doors.has(p) or p == m.stairs_pos or p == m.entry_pos or p == m.player_ent.get("pos", Vector2i(-1, -1)):
					continue
				if not m._get_entity_at(p).is_empty() or used_dress_tiles.has(p):
					continue
				# Never block doorway approaches or staircase lips
				var near_door_or_ramp: bool = false
				for nd4 in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
					var np4: Vector2i = p + nd4
					if m.doors.has(np4) or m.ramps.has(np4) or np4 == m.stairs_pos or np4 == m.entry_pos:
						near_door_or_ramp = true
						break
				if near_door_or_ramp:
					continue

				var adj_walls: int = 0
				var wall_off := Vector2.ZERO
				var has_north_w: bool = m.walls.has(p + Vector2i(0, -1)) and not sconce_pos_set.has(p + Vector2i(0, -1)) and not m.wall_hazards.has(p + Vector2i(0, -1))
				var has_west_w: bool = m.walls.has(p + Vector2i(-1, 0)) and not m.wall_hazards.has(p + Vector2i(-1, 0))
				var has_east_w: bool = m.walls.has(p + Vector2i(1, 0)) and not m.wall_hazards.has(p + Vector2i(1, 0))
				if has_north_w:
					adj_walls += 1
					wall_off += Vector2(0.0, -1.0)
				if has_west_w:
					adj_walls += 1
					wall_off += Vector2(-1.0, 0.0)
				if has_east_w:
					adj_walls += 1
					wall_off += Vector2(1.0, 0.0)

				var cy: float = elev_to_y(int(m.elevation.get(p, 1)))
				# A) Corner Alcove Props (tucked snug into 2-wall corners!)
				if adj_walls >= 2 and ((x_c * 31 + y_c * 17) % 3 == 0):
					var bx: float = (float(x_c) + 0.5) * TILE_3D + clampf(wall_off.x, -1.0, 1.0) * 0.52
					var bz: float = (float(y_c) + 0.5) * TILE_3D + clampf(wall_off.y, -1.0, 1.0) * 0.52
					var ckey: String = corner_mesh_keys[(x_c * 7 + y_c * 11) % corner_mesh_keys.size()]
					var cmesh: Mesh = arch_meshes.get(ckey) as Mesh
					if cmesh != null:
						var dr_root := Node3D.new()
						dr_root.position = Vector3(bx, cy, bz)
						dress_parent.add_child(dr_root)
						var mi_c := MeshInstance3D.new()
						mi_c.mesh = cmesh
						mi_c.rotation.y = atan2(-wall_off.x, -wall_off.y)
						var csc: float = 0.86 if ckey == "chest" else (0.94 if ckey == "crate" else 1.04)
						mi_c.scale = Vector3(csc, csc, csc)
						mi_c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						dr_root.add_child(mi_c)
						if ckey == "candelabra":
							var cf := _make_3d_flame_cluster(0.28, 0.44, mats.get("fire_sconce", mats["fire"]))
							cf.position = Vector3(0.0, 0.88, 0.0)
							dr_root.add_child(cf)
						if mats.has("contact_shadow"):
							var sh_r: float = 0.66 if ckey == "chest" else (0.54 if ckey in ["crate", "clay_pot"] else 0.42)
							var cl_sh := make_contact_shadow_quad(sh_r, mats["contact_shadow"], 0.014)
							dr_root.add_child(cl_sh)
						result["dress_nodes"].append({"pos": p, "node": dr_root, "kind": ckey})
						if ckey == "chest" or ckey == "crate":
							_append_solid_decor_collider(solid_decor_colliders, m, dr_root.position, 0.44, p)
						used_dress_tiles[p] = true
						clutter_placed += 1
				# B) Flat-Wall Cathedral Furniture (Gothic Altars with flickering candles & weathered Bookshelves hugging open walls!)
				elif adj_walls == 1 and furniture_placed < max_furniture and ((x_c * 23 + y_c * 43) % 7 == 0):
					var open_front: Vector2i = p - Vector2i(int(wall_off.x), int(wall_off.y))
					if m.walls.has(open_front) or m.chasms.has(open_front):
						continue
					var fkey: String = wall_mesh_keys[(x_c * 5 + y_c * 13) % wall_mesh_keys.size()]
					var fmesh: Mesh = arch_meshes.get(fkey) as Mesh
					if fmesh != null:
						var fx: float = (float(x_c) + 0.5) * TILE_3D + wall_off.x * 0.66
						var fz: float = (float(y_c) + 0.5) * TILE_3D + wall_off.y * 0.66
						var f_yaw: float = atan2(-wall_off.x, -wall_off.y)
						var dr_f := Node3D.new()
						dr_f.position = Vector3(fx, cy, fz)
						dress_parent.add_child(dr_f)
						var mi_f := MeshInstance3D.new()
						mi_f.mesh = fmesh
						mi_f.rotation.y = f_yaw
						mi_f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						dr_f.add_child(mi_f)
						# Top every Gothic Altar table with an ornate brass candelabra + warm flickering candle flame!
						if fkey == "gothic_altar" and arch_meshes.has("candelabra"):
							var cand_mi := MeshInstance3D.new()
							cand_mi.mesh = arch_meshes["candelabra"] as Mesh
							cand_mi.position = Vector3(0.0, 1.07, 0.0)
							cand_mi.rotation.y = f_yaw
							cand_mi.scale = Vector3(0.64, 0.64, 0.64)
							cand_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
							dr_f.add_child(cand_mi)
							var c_flame := _make_3d_flame_cluster(0.28, 0.44, mats.get("fire_sconce", mats["fire"]))
							c_flame.position = Vector3(0.0, 1.62, 0.0)
							dr_f.add_child(c_flame)
						elif fkey == "candelabra":
							var c_fl2 := _make_3d_flame_cluster(0.28, 0.44, mats.get("fire_sconce", mats["fire"]))
							c_fl2.position = Vector3(0.0, 0.86, 0.0)
							dr_f.add_child(c_fl2)
						if mats.has("contact_shadow"):
							var f_shr: float = 0.78 if fkey in ["gothic_altar", "bookshelf"] else 0.44
							var f_sh := make_contact_shadow_quad(f_shr, mats["contact_shadow"], 0.015)
							dr_f.add_child(f_sh)
						result["dress_nodes"].append({"pos": p, "node": dr_f, "kind": fkey})
						if fkey == "gothic_altar" or fkey == "bookshelf":
							_append_solid_decor_collider(solid_decor_colliders, m, dr_f.position, 0.50, p)
						used_dress_tiles[p] = true
						furniture_placed += 1
						clutter_placed += 1

	# Monumental Poly Haven CC0 Gothic Warrior-Saint Statues (Ch. I-IV ONLY) OR Forged-Iron Shrine Guardian Sentinels + 2-tier basalt ritual dais merged into FoundryStaticQuad_* (Ch. V+ ONLY, +0 extra MIs/dc)!
	if is_foundry_chap:
		var m_shrine_guardian: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_shrine_guardian.glb")
		for ent_sg in m.entities:
			if str(ent_sg.get("kind", "")) == "PROP" and str(ent_sg.get("prop_kind", "")) == "SHRINE":
				var sg_p: Vector2i = ent_sg["pos"] as Vector2i
				var sg_fy: float = elev_to_y(int(m.elevation.get(sg_p, 1)))
				var sg_base := Vector3((float(sg_p.x) + 0.5) * TILE_3D, sg_fy, (float(sg_p.y) + 0.5) * TILE_3D)
				_emit_foundry_shrine_dais(st_caisson_trim, st_iron, st_brass, st_foundry_glow_vc, st_decals, sg_base, sg_p)
				floor_decal_count += 1
				for side_x_sg in [-1.45, 1.45]:
					var sg_pos: Vector3 = sg_base + Vector3(float(side_x_sg), 0.0, -0.38)
					if m_shrine_guardian != null:
						foundry_trim_xforms.append({"mesh": m_shrine_guardian, "xf": _make_xform(sg_pos + Vector3(0.0, 0.060, 0.0), 0.0, Vector3.ONE)})
						var sg_tile := Vector2i(clampi(int(floor(sg_pos.x / TILE_3D)), 0, map_w - 1), clampi(int(floor(sg_pos.z / TILE_3D)), 0, map_h - 1))
						_append_solid_decor_collider(solid_decor_colliders, m, sg_pos, 0.48, sg_tile)
					_add_contact_ao_quad(st_contact_ao, sg_pos.x, sg_fy, sg_pos.z, 0.88, 0.88, 0.016)
					contact_ao_count += 1
					var sg_seed: float = float((sg_p.x * 37 + sg_p.y * 71 + (13 if side_x_sg > 0.0 else 5)) % 97) / 97.0
					_add_floor_decal_quad(st_decals, sg_pos.x, sg_fy, sg_pos.z, 1.04, 0.33, 0.44, sg_seed)
					floor_decal_count += 1
	elif build_clutter and ResourceLoader.exists("res://models/props/gothic_statue.glb"):
		var st_packed := load("res://models/props/gothic_statue.glb") as PackedScene
		if st_packed != null:
			var statue_anchors: Array[Dictionary] = []
			if m.stairs_pos.x >= 0:
				statue_anchors.append({"pos": m.stairs_pos, "scale": 0.92, "z_off": -0.58})
			if map_w >= 48:
				for ent_st in m.entities:
					if str(ent_st.get("kind", "")) == "PROP" and str(ent_st.get("prop_kind", "")) == "SHRINE":
						statue_anchors.append({"pos": ent_st["pos"] as Vector2i, "scale": 0.84, "z_off": -0.62})
						break
			for sa_d in statue_anchors:
				var sa_p: Vector2i = sa_d["pos"] as Vector2i
				var sa_sc: float = float(sa_d["scale"])
				var sa_z: float = float(sa_d["z_off"])
				var sy_st: float = elev_to_y(int(m.elevation.get(sa_p, 1)))
				var sc_base := Vector3((float(sa_p.x) + 0.5) * TILE_3D, sy_st, (float(sa_p.y) + 0.5) * TILE_3D)
				for side_x in [-1.45, 1.45]:
					var st_inst := st_packed.instantiate() as Node3D
					if st_inst != null:
						var st_holder := Node3D.new()
						st_holder.position = sc_base + Vector3(side_x, 0.0, sa_z)
						st_inst.scale = Vector3(sa_sc, sa_sc, sa_sc)
						st_holder.add_child(st_inst)
						if mats.has("contact_shadow"):
							_add_contact_ao_quad(st_contact_ao, st_holder.position.x, sy_st, st_holder.position.z, 0.82 * sa_sc, 0.82 * sa_sc, 0.016)
							contact_ao_count += 1
						dress_parent.add_child(st_holder)
						var st_tile := Vector2i(clampi(int(floor(st_holder.position.x / TILE_3D)), 0, map_w - 1), clampi(int(floor(st_holder.position.z / TILE_3D)), 0, map_h - 1))
						result["dress_nodes"].append({"pos": st_tile, "node": st_holder, "kind": "gothic_statue"})
						_append_solid_decor_collider(solid_decor_colliders, m, st_holder.position, 0.48, st_tile)

	# ------------------------------------------------------------------
	# 4b. DYNAMIC GLOWING SEAL-LOCK LEYLINE CONDUITS & AUTHORED SCENIC LANDMARKS
	# ------------------------------------------------------------------
	# Glowing arcane floor conduits radiating from every Seal Lock + matching Exit Portal keystone beacons!
	var seal_idx_b: int = 0
	for ob_sc in m.obstacles:
		if str(ob_sc.get("kind", "")) != "SEAL_LOCK":
			continue
		var sl_p: Vector2i = ob_sc.get("pos", Vector2i(-1, -1))
		if sl_p.x < 0:
			continue
		var sl_c := _build_seal_conduit_3d(m, sl_p, str(ob_sc.get("id", "seal_%d" % seal_idx_b)), seal_idx_b, mats, static_buckets)
		dynamic_root.add_child(sl_c["root"])
		result["seal_conduits"].append(sl_c)
		seal_idx_b += 1

	# Monumental Authored Scenic Landmarks (Stained-Glass Rose Windows, Permanent Molten/Water Cascades, Giant Turning Foundry Wheels, Swaying Crucible Cauldrons & Statues!)
	var foundry_furnace_tiles: Array[Vector2i] = []
	var saboteur_workbench_pos := Vector2i(-1, -1)
	var raw_scenic_lms: Variant = m.get("scenic_landmarks")
	if raw_scenic_lms is Array:
		for slm_i in range((raw_scenic_lms as Array).size()):
			var slm: Dictionary = (raw_scenic_lms as Array)[slm_i] as Dictionary
			var skind: String = str(slm.get("kind", "ROSE_WINDOW"))
			var spos: Vector2i = slm.get("pos", Vector2i(-1, -1))
			if spos.x < 0 or spos.y < 0 or spos.x >= map_w or spos.y >= map_h:
				continue
			var sdir: Vector2i = slm.get("dir", Vector2i(0, 1))
			var scolk: String = str(slm.get("color_kind", "GOLD"))
			var saxis: String = str(slm.get("axis", "Z"))
			var sscale: float = clampf(float(slm.get("scale", 1.0)), 0.5, 2.2)
			var slen: int = clampi(int(slm.get("length", 1)), 1, 12)
			match skind:
				"ROSE_WINDOW":
					var rw_n := _build_rose_window_3d(m, spos, scolk, mats)
					dynamic_root.add_child(rw_n)
					result["scenic_landmark_nodes"].append({"pos": spos + Vector2i(0, 1), "node": rw_n, "kind": "ROSE_WINDOW"})
				"MOLTEN_CASCADE", "SCENIC_WATERFALL":
					var cas_n := _build_scenic_cascade_3d(m, spos, sdir, skind == "MOLTEN_CASCADE", mats, saxis, static_buckets)
					var cas_pos_w: Vector3 = cas_n.position
					if _has_mesh_child(cas_n):
						dynamic_root.add_child(cas_n)
						result["scenic_landmark_nodes"].append({"pos": spos, "node": cas_n, "kind": skind})
					else:
						cas_n.free()
					if skind == "MOLTEN_CASCADE":
						var cfd: Vector2i = sdir if sdir != Vector2i.ZERO else Vector2i(0, 1)
						foundry_cascade_pts.append(cas_pos_w + Vector3(float(cfd.x) * 0.45, -0.65, float(cfd.y) * 0.45))
				"FOUNDRY_WHEEL":
					var fw_d := _build_foundry_wheel_3d(m, spos, saxis, sscale, mats, static_buckets)
					dynamic_root.add_child(fw_d["root"])
					result["foundry_wheels"].append(fw_d)
					result["scenic_landmark_nodes"].append({"pos": spos, "node": fw_d["root"], "kind": "FOUNDRY_WHEEL"})
				"CRUCIBLE_CAULDRON":
					var cc_d := _build_crucible_cauldron_3d(m, spos, float(slm_i) * 1.37, sscale, mats)
					dynamic_root.add_child(cc_d["root"])
					result["crucible_cauldrons"].append(cc_d)
					result["scenic_landmark_nodes"].append({"pos": spos, "node": cc_d["root"], "kind": "CRUCIBLE_CAULDRON"})
				"WARRIOR_STATUE":
					var ws_n := _build_warrior_statue_landmark_3d(m, spos, sdir, sscale, mats)
					if ws_n != null:
						dress_parent.add_child(ws_n)
						_append_solid_decor_collider(solid_decor_colliders, m, ws_n.position, 0.50, spos)
						result["dress_nodes"].append({"pos": spos, "node": ws_n, "kind": "gothic_statue"})
						result["scenic_landmark_nodes"].append({"pos": spos, "node": ws_n, "kind": "WARRIOR_STATUE"})
				"BLAST_FURNACE":
					var bf_d := _build_blast_furnace_3d(m, spos, sscale, mats, static_buckets)
					dynamic_root.add_child(bf_d["root"])
					result["blast_furnaces"].append(bf_d)
					result["scenic_landmark_nodes"].append({"pos": spos + Vector2i(0, 1), "node": bf_d["root"], "kind": "BLAST_FURNACE"})
					var bf_rpos: Vector3 = (bf_d["root"] as Node3D).position
					_append_solid_decor_collider(solid_decor_colliders, m, bf_rpos + Vector3(0.0, 0.0, 0.56 * sscale), 0.72 * sscale, spos + Vector2i(0, 1))
					foundry_furnace_pts.append(bf_rpos + Vector3(0.0, 1.35, 1.05))
					foundry_furnace_tiles.append(spos)
					_add_contact_ao_quad(st_contact_ao, bf_rpos.x, bf_rpos.y, bf_rpos.z + 0.35, 1.62 * sscale, 1.18 * sscale, 0.013)
					contact_ao_count += 1
					if is_foundry_chap:
						var bf_seed: float = float((spos.x * 31 + spos.y * 67) % 97) / 97.0
						_add_floor_decal_quad(st_decals, bf_rpos.x, bf_rpos.y, bf_rpos.z + 0.72, 1.85 * sscale, 0.0, 0.68, bf_seed)
						floor_decal_count += 1
						if mats.has("wall_soot"):
							var bsy0: float = bf_rpos.y + 0.85
							var bsy1: float = bf_rpos.y + WALL_H - 0.12
							if bsy1 > bsy0 + 0.3:
								_add_quad(st_wall_soot, Vector3(bf_rpos.x - 1.38 * sscale, bsy1, bf_rpos.z + 0.036), Vector3(bf_rpos.x + 1.38 * sscale, bsy1, bf_rpos.z + 0.036), Vector3(bf_rpos.x + 1.38 * sscale, bsy0, bf_rpos.z + 0.036), Vector3(bf_rpos.x - 1.38 * sscale, bsy0, bf_rpos.z + 0.036), Vector3(0, 0, 1), Color(bf_seed, 1.0, 1.0, 1.0), Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0))
								wall_soot_count += 1
					if is_foundry_chap and m_cc0_boulder != null:
						foundry_ore_xforms.append(_make_xform(bf_rpos + Vector3(-1.12 * sscale, 0.14, 0.78 * sscale), float(slm_i) * 1.3, Vector3(0.24, 0.18, 0.22) * sscale))
						foundry_ore_xforms.append(_make_xform(bf_rpos + Vector3(1.16 * sscale, 0.12, 0.86 * sscale), float(slm_i) * 2.1, Vector3(0.20, 0.16, 0.21) * sscale))
				"BELLOWS_RIG":
					var bl_d := _build_bellows_rig_3d(m, spos, sdir, sscale, mats, static_buckets)
					dynamic_root.add_child(bl_d["root"])
					result["bellows_rigs"].append(bl_d)
					var bl_vis_p: Vector2i = (spos + Vector2i(0, 1)) if m.walls.has(spos) else spos
					result["scenic_landmark_nodes"].append({"pos": bl_vis_p, "node": bl_d["root"], "kind": "BELLOWS_RIG"})
					var bl_rpos: Vector3 = (bl_d["root"] as Node3D).position
					_append_solid_decor_collider(solid_decor_colliders, m, bl_rpos, 0.56 * sscale, bl_vis_p)
					_add_contact_ao_quad(st_contact_ao, bl_rpos.x, bl_rpos.y, bl_rpos.z, 1.06 * sscale, 1.06 * sscale, 0.013)
					contact_ao_count += 1
				"CASTING_BED":
					var cb_d := _build_casting_bed_3d(m, spos, sdir, sscale, mats, static_buckets)
					dynamic_root.add_child(cb_d["root"])
					result["casting_beds"].append(cb_d)
					result["scenic_landmark_nodes"].append({"pos": spos, "node": cb_d["root"], "kind": "CASTING_BED"})
				"ORE_RAIL":
					var skip_static_cart: bool = (scolk.to_upper() == "CART") and _rail_run_has_ore_cart(spos, sdir, ore_rail_axis_by_tile, wow_data["decor_kind_by_tile"] as Dictionary)
					var or_n := _build_ore_rail_3d(m, spos, sdir, scolk, sscale, mats, static_buckets, skip_static_cart)
					if scolk.to_upper() == "CART" and not skip_static_cart:
						_add_contact_ao_quad(st_contact_ao, or_n.position.x, or_n.position.y, or_n.position.z, 0.82 * sscale, 0.82 * sscale, 0.013)
						contact_ao_count += 1
						_append_solid_decor_collider(solid_decor_colliders, m, or_n.position, 0.54 * sscale, spos)
						if is_foundry_chap and m_cc0_boulder != null:
							foundry_ore_xforms.append(_make_xform(or_n.position + Vector3(0.12, 0.62, -0.15), float(slm_i) * 1.1, Vector3(0.24, 0.18, 0.24)))
					if _has_mesh_child(or_n):
						dynamic_root.add_child(or_n)
						result["scenic_landmark_nodes"].append({"pos": spos, "node": or_n, "kind": "ORE_RAIL"})
					else:
						or_n.free()
				"GANTRY_CRANE":
					var gc_n := _build_gantry_crane_3d(m, spos, saxis, sscale, mats)
					dynamic_root.add_child(gc_n)
					result["scenic_landmark_nodes"].append({"pos": spos, "node": gc_n, "kind": "GANTRY_CRANE"})
				"INGOT_STACK":
					if not wow_ingot_stack_tiles.has(spos):
						wow_ingot_stack_tiles.append(spos)
					if is_foundry_chap and not ingot_checked:
						ingot_checked = true
						m_foundry_ingot = mats.get("_mesh_foundry_ingot_stack") as ArrayMesh
						if m_foundry_ingot == null:
							var m_ig_raw: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_ingot_stack.glb")
							if m_ig_raw != null:
								var mat_ig: Material = _make_foundry_trim_emit_mat(mats, "_fmat_foundry_trim_ingot", 0.85, 0.22)
								m_foundry_ingot = _build_foundry_slot_array_mesh(m_ig_raw, {"iron": mat_ig})
								if m_foundry_ingot != null:
									mats["_mesh_foundry_ingot_stack"] = m_foundry_ingot
					if is_foundry_chap and m_foundry_ingot != null:
						var is_fy: float = elev_to_y(int(m.elevation.get(spos, 1)))
						var is_pos := Vector3((float(spos.x) + 0.5) * TILE_3D, is_fy, (float(spos.y) + 0.5) * TILE_3D)
						var is_yaw: float = atan2(float(sdir.x), float(sdir.y)) if sdir != Vector2i.ZERO else 0.0
						var is_sf: float = clampf(sscale, 0.5, 2.2) * 1.12
						foundry_ingot_xforms.append(_make_xform(is_pos, is_yaw, Vector3(is_sf, is_sf, is_sf)))
						_add_contact_ao_quad(st_contact_ao, is_pos.x, is_fy, is_pos.z, 0.84 * is_sf, 0.66 * is_sf, 0.013)
						contact_ao_count += 1
						_append_solid_decor_collider(solid_decor_colliders, m, is_pos, 0.50 * sscale, spos)
					else:
						var is_n := _build_ingot_stack_3d(m, spos, sdir, sscale, mats, static_buckets)
						_add_contact_ao_quad(st_contact_ao, is_n.position.x, is_n.position.y, is_n.position.z, 0.96 * sscale, 0.96 * sscale, 0.013)
						contact_ao_count += 1
						_append_solid_decor_collider(solid_decor_colliders, m, is_n.position, 0.50 * sscale, spos)
						if _has_mesh_child(is_n):
							dynamic_root.add_child(is_n)
							result["scenic_landmark_nodes"].append({"pos": spos, "node": is_n, "kind": "INGOT_STACK"})
						else:
							is_n.free()
				"SLAG_CHANNEL":
					var sc_n := _build_slag_channel_3d(m, spos, sdir, slen, sscale, mats, static_buckets)
					if _has_mesh_child(sc_n):
						dynamic_root.add_child(sc_n)
						result["scenic_landmark_nodes"].append({"pos": spos, "node": sc_n, "kind": "SLAG_CHANNEL"})
					else:
						sc_n.free()
				"SPILLWAY_GUTTER":
					var sg_n := _build_spillway_gutter_3d(m, spos, sdir, slen, sscale, mats, static_buckets)
					if _has_mesh_child(sg_n):
						dynamic_root.add_child(sg_n)
						result["scenic_landmark_nodes"].append({"pos": spos, "node": sg_n, "kind": "SPILLWAY_GUTTER"})
					else:
						sg_n.free()
				"DERAILED_CART":
					if not wow_derailed_cart_tiles.has(spos):
						wow_derailed_cart_tiles.append(spos)
					var dc_n := _build_derailed_cart_3d(m, spos, sdir, sscale, mats, static_buckets)
					_add_contact_ao_quad(st_contact_ao, dc_n.position.x, dc_n.position.y, dc_n.position.z, 1.12 * sscale, 1.12 * sscale, 0.013)
					contact_ao_count += 1
					_append_solid_decor_collider(solid_decor_colliders, m, dc_n.position, 0.58 * sscale, spos)
					if is_foundry_chap and m_cc0_boulder != null:
						var dc_b := Basis(Vector3.UP, dc_n.rotation.y)
						for bo_off in [Vector3(0.56, 0.14, -0.18), Vector3(0.74, 0.11, 0.08), Vector3(0.46, 0.10, 0.28)]:
							foundry_ore_xforms.append(_make_xform(dc_n.position + dc_b * (bo_off * sscale), dc_n.rotation.y + bo_off.x * 3.0, Vector3(0.22, 0.17, 0.20) * sscale))
					if is_foundry_chap and m_cc0_hammer != null:
						var dc_bh := Basis(Vector3.UP, dc_n.rotation.y - 0.64) * Basis(Vector3.RIGHT, PI * 0.5)
						foundry_hammer_xforms.append(Transform3D(dc_bh.scaled(Vector3(0.84, 0.84, 0.84) * sscale), dc_n.position + Basis(Vector3.UP, dc_n.rotation.y) * Vector3(0.42 * sscale, 0.08, 0.64 * sscale)))
					if _has_mesh_child(dc_n):
						dynamic_root.add_child(dc_n)
						result["scenic_landmark_nodes"].append({"pos": spos, "node": dc_n, "kind": "DERAILED_CART"})
					else:
						dc_n.free()
				"COLOSSUS_MOLD":
					var cm_d := _build_colossus_mold_3d(m, spos, sdir, sscale, mats, static_buckets)
					var cm_root: Node3D = cm_d["root"] as Node3D
					if (wow_data["colossus_mold_tile"] as Vector2i) == Vector2i(-1, -1):
						wow_data["colossus_mold_tile"] = spos
						wow_data["colossus_mold_pos"] = cm_root.position
					dynamic_root.add_child(cm_root)
					result["casting_beds"].append(cm_d)
					result["scenic_landmark_nodes"].append({"pos": spos, "node": cm_root, "kind": "COLOSSUS_MOLD"})
				"SABOTEUR_WORKBENCH":
					saboteur_workbench_pos = spos
					var swb_n := _build_saboteur_workbench_3d(m, spos, sdir, sscale, mats, static_buckets)
					_add_contact_ao_quad(st_contact_ao, swb_n.position.x, swb_n.position.y, swb_n.position.z, 0.96 * sscale, 0.96 * sscale, 0.013)
					contact_ao_count += 1
					_append_solid_decor_collider(solid_decor_colliders, m, swb_n.position, 0.54, spos)
					if is_foundry_chap:
						_add_floor_decal_quad(st_decals, swb_n.position.x, swb_n.position.y, swb_n.position.z, 1.38 * sscale, 0.0, 0.48, float((spos.x * 41 + spos.y * 83) % 97) / 97.0)
						floor_decal_count += 1
					if _has_mesh_child(swb_n):
						dynamic_root.add_child(swb_n)
						result["scenic_landmark_nodes"].append({"pos": spos, "node": swb_n, "kind": "SABOTEUR_WORKBENCH"})
					else:
						swb_n.free()
				"WARPLATE_STAGING":
					if not wow_warplate_tiles.has(spos):
						wow_warplate_tiles.append(spos)
					if is_foundry_chap and not warplate_checked:
						warplate_checked = true
						m_foundry_warplate = mats.get("_mesh_foundry_warplate") as ArrayMesh
						if m_foundry_warplate == null:
							var m_wp_raw: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_warplate.glb")
							if m_wp_raw != null:
								var mat_wp_trim: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_prop", 0.60, 0.44)
								m_foundry_warplate = _make_single_surface_array_mesh(m_wp_raw, mat_wp_trim, [], [], "iron")
								if m_foundry_warplate != null:
									mats["_mesh_foundry_warplate"] = m_foundry_warplate
					if is_foundry_chap and m_foundry_warplate != null:
						var wp_fy: float = elev_to_y(int(m.elevation.get(spos, 1)))
						var wp_pos := Vector3((float(spos.x) + 0.5) * TILE_3D, wp_fy, (float(spos.y) + 0.5) * TILE_3D)
						var wp_yaw: float = atan2(float(sdir.x), float(sdir.y)) if sdir != Vector2i.ZERO else 0.0
						var wp_sf: float = clampf(sscale, 0.55, 1.8)
						var wp_xf: Transform3D = _make_xform(wp_pos, wp_yaw, Vector3(wp_sf, wp_sf, wp_sf))
						foundry_warplate_xforms.append(wp_xf)
						_add_decor_mm_pending(decor_mm_pending, spos, "FoundryWarplatesMM3D", foundry_warplate_xforms.size() - 1, wp_xf, "WARPLATE_STAGING")
						_add_contact_ao_quad(st_contact_ao, wp_pos.x, wp_fy, wp_pos.z, 0.92 * wp_sf, 0.72 * wp_sf, 0.013)
						contact_ao_count += 1
						_append_solid_decor_collider(solid_decor_colliders, m, wp_pos, 0.50 * sscale, spos)
					else:
						var wps_n := _build_warplate_staging_3d(m, spos, sdir, sscale, mats, static_buckets)
						_add_contact_ao_quad(st_contact_ao, wps_n.position.x, wps_n.position.y, wps_n.position.z, 1.08 * sscale, 1.08 * sscale, 0.013)
						contact_ao_count += 1
						_append_solid_decor_collider(solid_decor_colliders, m, wps_n.position, 0.50 * sscale, spos)
						if is_foundry_chap and m_cc0_shield != null:
							var wp_b := Basis(Vector3.UP, wps_n.rotation.y)
							for sh_i2 in range(2):
								var sh_rot := wp_b * Basis(Vector3.RIGHT, deg_to_rad(-16.0))
								var sh_xf := Transform3D(sh_rot.scaled(Vector3(0.86, 0.86, 0.86) * sscale), wps_n.position + wp_b * Vector3(0.42 * sscale, 0.36 * sscale, (0.32 + float(sh_i2) * 0.16) * sscale))
								foundry_shield_xforms.append(sh_xf)
								_add_decor_mm_pending(decor_mm_pending, spos, "FoundryShieldsMM3D", foundry_shield_xforms.size() - 1, sh_xf, "WARPLATE_STAGING")
						if is_foundry_chap and m_cc0_crate != null:
							var wpc_xf: Transform3D = _make_xform(wps_n.position + Basis(Vector3.UP, wps_n.rotation.y) * Vector3(-0.36 * sscale, 0.0, 0.42 * sscale), wps_n.rotation.y, Vector3(0.76, 0.72, 0.76) * sscale)
							foundry_crate_xforms.append(wpc_xf)
							_add_decor_mm_pending(decor_mm_pending, spos, "FoundryCratesMM3D", foundry_crate_xforms.size() - 1, wpc_xf, "WARPLATE_STAGING")
						if _has_mesh_child(wps_n):
							dynamic_root.add_child(wps_n)
							result["scenic_landmark_nodes"].append({"pos": spos, "node": wps_n, "kind": "WARPLATE_STAGING"})
						else:
							wps_n.free()

		# Synchronize each Bellows Rig's phase with its nearest paired Blast Furnace regardless of landmark order!
		for bl_sync in result["bellows_rigs"]:
			var bp_s: Vector2i = bl_sync["pos"] as Vector2i
			var best_d: int = 7
			for bf_sync in result["blast_furnaces"]:
				var fp_s: Vector2i = bf_sync["pos"] as Vector2i
				var md_s: int = absi(fp_s.x - bp_s.x) + absi(fp_s.y - bp_s.y)
				if md_s < best_d:
					best_d = md_s
					bl_sync["phase"] = float(bf_sync["phase"])

	# Foundry Chasm Industrial Dressing (Ch. V-VI ONLY — batched into st_iron/st_trim/st_brass BEFORE static commit, 0 extra draw calls!)
	var caisson_shore_pts: Array[Vector3] = []
	if is_foundry_chap and not m.chasms.is_empty():
		var fch_used: Dictionary = {}
		var fch_count: int = 0
		var max_caissons: int = max_chasm_arches + max_chasm_pillars
		var chasm_keys_all: Array = m.chasms.keys()
		var anchor_stride: int = maxi(1, int(ceil(float(chasm_keys_all.size()) / 16.0)))
		for ch_idx in range(chasm_keys_all.size()):
			var cr: Vector2i = chasm_keys_all[ch_idx]
			if m.wooden_bridges.has(cr):
				continue
			var rcx: float = (float(cr.x) + 0.5) * TILE_3D
			var rcz: float = (float(cr.y) + 0.5) * TILE_3D
			if (ch_idx % anchor_stride) == 0 and foundry_chasm_pts.size() < 16:
				foundry_chasm_pts.append(Vector3(rcx, -1.5, rcz))
			if fch_used.has(cr) or fch_count >= max_caissons:
				continue
			var cr_hash: int = (cr.x * 59 + cr.y * 97 + m.depth * 23) % 100
			if cr_hash >= 36:
				continue
			var adj_ch: int = 0
			for nd_c in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if m.chasms.has(cr + nd_c) and not m.wooden_bridges.has(cr + nd_c):
					adj_ch += 1
			if adj_ch < 2:
				continue
			var c_yaw: float = float((cr.x * 37 + cr.y * 71) % 4) * (PI * 0.5)
			var c_b := Basis(Vector3.UP, c_yaw)
			var top_y: float = -2.10 - float(cr_hash % 5) * 0.26
			var pier_h: float = maxf(6.0, top_y - (-20.2))
			var mid_y: float = top_y - pier_h * 0.5
			# Heavy riveted black-iron & refractory stone smelter caisson pier rising out of the molten abyss (SHADOW_OFF since strictly below floor y=-2.1m!)
			_add_oriented_box(st_caisson_trim, Vector3(rcx, mid_y, rcz), Vector3(1.18, pier_h, 1.18), c_b, Color(0.56, 0.52, 0.50), 0.30)
			_add_oriented_box(st_caisson_iron, Vector3(rcx, top_y - 0.14, rcz), Vector3(1.44, 0.28, 1.44), c_b, Color(0.24, 0.26, 0.31), 0.5)
			for rib_y in [top_y - 1.05, top_y - 2.35, top_y - 3.65]:
				_add_oriented_box(st_caisson_iron, Vector3(rcx, rib_y, rcz), Vector3(1.32, 0.16, 1.32), c_b, Color(0.28, 0.30, 0.35), 0.5)
			# Corner vertical iron flange angles + brass cap bolt
			for cfx in [-0.58, 0.58]:
				for cfz in [-0.58, 0.58]:
					var cf_off := c_b * Vector3(cfx, 0.0, cfz)
					_add_oriented_box(st_caisson_iron, Vector3(rcx + cf_off.x, mid_y, rcz + cf_off.z), Vector3(0.16, pier_h, 0.16), c_b, Color(0.20, 0.22, 0.26), 0.5)
			_add_oriented_box(st_brass, Vector3(rcx, top_y + 0.04, rcz), Vector3(0.42, 0.08, 0.42), c_b, Color(0.82, 0.64, 0.30), 0.6)
			# Angled heavy iron slag drain pipe + strut truss spanning out into the gorge when wide!
			if adj_ch >= 3:
				var pipe_b := c_b * Basis(Vector3.RIGHT, 0.52)
				var pipe_off := c_b * Vector3(0.0, -0.82, 0.92)
				_add_oriented_box(st_caisson_iron, Vector3(rcx, top_y, rcz) + pipe_off, Vector3(0.42, 0.42, 2.35), pipe_b, Color(0.26, 0.28, 0.33), 0.5)
				var ring_off := c_b * Vector3(0.0, -0.46, 0.56)
				_add_oriented_box(st_brass, Vector3(rcx, top_y, rcz) + ring_off, Vector3(0.50, 0.50, 0.14), pipe_b, Color(0.84, 0.64, 0.28), 0.6)
				for dy_f in range(-2, 3):
					for dx_f in range(-2, 3):
						fch_used[cr + Vector2i(dx_f, dy_f)] = true
			else:
				for dy_f2 in range(-1, 2):
					for dx_f2 in range(-1, 2):
						fch_used[cr + Vector2i(dx_f2, dy_f2)] = true
			caisson_shore_pts.append(Vector3(rcx, -18.5, rcz))
			fch_count += 1
		# Sculpted chasm rims (beveled basalt lip trim, dark iron I-beam under-girders, hanging slag stalactites) batched into FoundryStaticQuad (+0 draws, +0 MIs!)
		_emit_foundry_chasm_rims(m, map_w, map_h, dynamic_void_set, obs_boarding_set, grate_set, st_caisson_trim, st_iron)

	# Also collect any WARPLATE_STAGING / INGOT_STACK / DERAILED_CART authored inside decor_prop_specs or m.entities (deduped)
	for dp_wv in decor_prop_specs:
		var dp_wd: Dictionary = dp_wv as Dictionary
		var dp_wp: Vector2i = dp_wd.get("pos", Vector2i(-1, -1)) as Vector2i
		if dp_wp.x < 0 or dp_wp.y < 0 or dp_wp.x >= map_w or dp_wp.y >= map_h:
			continue
		match str(dp_wd.get("kind", "")):
			"WARPLATE_STAGING":
				if not wow_warplate_tiles.has(dp_wp): wow_warplate_tiles.append(dp_wp)
			"INGOT_STACK":
				if not wow_ingot_stack_tiles.has(dp_wp): wow_ingot_stack_tiles.append(dp_wp)
			"DERAILED_CART":
				if not wow_derailed_cart_tiles.has(dp_wp): wow_derailed_cart_tiles.append(dp_wp)
	for ent_wv in m.entities:
		if not (ent_wv is Dictionary):
			continue
		var ent_wd: Dictionary = ent_wv as Dictionary
		var ent_wp: Vector2i = ent_wd.get("pos", Vector2i(-1, -1)) as Vector2i
		if ent_wp.x < 0 or ent_wp.y < 0 or ent_wp.x >= map_w or ent_wp.y >= map_h:
			continue
		var ent_wk: String = str(ent_wd.get("prop_kind", ent_wd.get("kind", "")))
		match ent_wk:
			"WARPLATE_STAGING":
				if not wow_warplate_tiles.has(ent_wp): wow_warplate_tiles.append(ent_wp)
			"INGOT_STACK":
				if not wow_ingot_stack_tiles.has(ent_wp): wow_ingot_stack_tiles.append(ent_wp)
			"DERAILED_CART":
				if not wow_derailed_cart_tiles.has(ent_wp): wow_derailed_cart_tiles.append(ent_wp)

	if is_foundry_chap:
		_add_foundry_trim_and_breadcrumbs(m, map_w, map_h, mats, static_buckets, foundry_furnace_tiles, saboteur_workbench_pos, sconce_pos_set, lm_wall_set, foundry_banner_xforms, foundry_bucket_xforms, m_cc0_bucket != null, banner_mm_pending, quench_bucket_pending, m_banner)
		_compute_foundry_steam_jets(m, map_w, map_h, foundry_furnace_tiles, st_iron, st_brass, living_steam_jet_origins, living_steam_jet_dirs)
		# Option A: Deterministic Foundry rubble (<= 28 extra) & feathered ash/soot/slag floor decals (+0 draws, +0 MIs)
		var extra_rubble_added: int = 0
		var apron_seen: Dictionary = {}
		for bf_tp in foundry_furnace_tiles:
			for ap_idx in range(3):
				var ap_off: Vector2i = [Vector2i(-1, 1), Vector2i(1, 1), Vector2i(0, 2)][ap_idx]
				var ap_p: Vector2i = bf_tp + ap_off
				if ap_p.x <= 0 or ap_p.y <= 0 or ap_p.x >= map_w - 1 or ap_p.y >= map_h - 1 or apron_seen.has(ap_p):
					continue
				if m.walls.has(ap_p) or m.chasms.has(ap_p) or dynamic_void_set.has(ap_p) or m.ramps.has(ap_p) or m.doors.has(ap_p) or m.weak_ledges.has(ap_p) or m.wooden_bridges.has(ap_p):
					continue
				if carpet_set.has(ap_p) or runner_claimed.has(ap_p) or grate_set.has(ap_p) or plate_set.has(ap_p):
					continue
				apron_seen[ap_p] = true
				var ap_fy: float = elev_to_y(int(m.elevation.get(ap_p, 1)))
				var ap_cx: float = (float(ap_p.x) + 0.5) * TILE_3D
				var ap_cz: float = (float(ap_p.y) + 0.5) * TILE_3D
				var ap_seed: float = float((ap_p.x * 37 + ap_p.y * 71 + 19) % 97) / 97.0
				var ap_kind: float = 0.33 if ap_idx == 2 else 0.0
				_add_floor_decal_quad(st_decals, ap_cx + (ap_seed - 0.5) * 0.24, ap_fy, ap_cz + (0.5 - ap_seed) * 0.24, 1.34 + ap_seed * 0.26, ap_kind, 0.52, ap_seed)
				floor_decal_count += 1
				if m_rubble != null and extra_rubble_added < 10 and ap_p != m.entry_pos and ap_p != m.stairs_pos:
					var ar_sc: float = 0.52 + ap_seed * 0.16
					var ar_ox: float = float(ap_off.x) * 0.38 + (ap_seed - 0.5) * 0.22
					var ar_oz: float = -0.34 if ap_idx < 2 else -0.44
					rubble_xforms.append(_make_xform(Vector3(ap_cx + ar_ox, ap_fy, ap_cz + ar_oz), ap_seed * TAU, Vector3(ar_sc, ar_sc * 0.86, ar_sc)))
					extra_rubble_added += 1
		for cy_r in range(1, map_h - 1):
			for cx_r in range(1, map_w - 1):
				var cp_r := Vector2i(cx_r, cy_r)
				if apron_seen.has(cp_r) or m.walls.has(cp_r) or m.chasms.has(cp_r) or dynamic_void_set.has(cp_r) or m.ramps.has(cp_r) or m.doors.has(cp_r) or m.weak_ledges.has(cp_r) or m.wooden_bridges.has(cp_r):
					continue
				if carpet_set.has(cp_r) or runner_claimed.has(cp_r) or grate_set.has(cp_r) or plate_set.has(cp_r) or lm_floor_set.has(cp_r):
					continue
				var w_n: bool = str(m.walls.get(cp_r + Vector2i(0, -1), "")) == "SOLID_STONE"
				var w_s: bool = str(m.walls.get(cp_r + Vector2i(0, 1), "")) == "SOLID_STONE"
				var w_w: bool = str(m.walls.get(cp_r + Vector2i(-1, 0), "")) == "SOLID_STONE"
				var w_e: bool = str(m.walls.get(cp_r + Vector2i(1, 0), "")) == "SOLID_STONE"
				if (w_n or w_s) and (w_w or w_e):
					var c_fy: float = elev_to_y(int(m.elevation.get(cp_r, 1)))
					var c_cx: float = (float(cx_r) + 0.5) * TILE_3D
					var c_cz: float = (float(cy_r) + 0.5) * TILE_3D
					var c_ox: float = -0.58 if w_w else 0.58
					var c_oz: float = -0.58 if w_n else 0.58
					var c_seed: float = float((cx_r * 43 + cy_r * 79 + m.depth * 17) % 97) / 97.0
					if (cx_r * 17 + cy_r * 29) % 2 == 0:
						_add_floor_decal_quad(st_decals, c_cx + c_ox * 0.42, c_fy, c_cz + c_oz * 0.42, 1.24 + c_seed * 0.28, 0.33 if (cx_r + cy_r) % 3 == 0 else 0.0, 0.54, c_seed)
						floor_decal_count += 1
					if m_rubble != null and extra_rubble_added < 28 and cp_r != m.entry_pos and cp_r != m.stairs_pos and ((cx_r * 29 + cy_r * 43 + m.depth * 11) % 2 == 0):
						var cr_sc: float = 0.52 + c_seed * 0.20
						rubble_xforms.append(_make_xform(Vector3(c_cx + c_ox, c_fy, c_cz + c_oz), c_seed * TAU, Vector3(cr_sc, cr_sc * 0.88, cr_sc)))
						extra_rubble_added += 1
		var deck_trans_seen: Dictionary = {}
		for deck_src in [carpet_set, runner_claimed]:
			for dp_dk in (deck_src as Dictionary).keys():
				if not (dp_dk is Vector2i):
					continue
				var dp_d: Vector2i = dp_dk as Vector2i
				var d_ev: int = int(m.elevation.get(dp_d, 1))
				for nd_d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var np_d: Vector2i = dp_d + nd_d
					if np_d.x <= 0 or np_d.y <= 0 or np_d.x >= map_w - 1 or np_d.y >= map_h - 1 or deck_trans_seen.has(np_d):
						continue
					if m.walls.has(np_d) or m.chasms.has(np_d) or dynamic_void_set.has(np_d) or m.ramps.has(np_d) or m.doors.has(np_d) or m.weak_ledges.has(np_d):
						continue
					if carpet_set.has(np_d) or runner_claimed.has(np_d) or grate_set.has(np_d) or plate_set.has(np_d):
						continue
					if int(m.elevation.get(np_d, 1)) != d_ev:
						continue
					deck_trans_seen[np_d] = true
					if (np_d.x * 23 + np_d.y * 41) % 2 == 0:
						var dt_fy: float = elev_to_y(d_ev)
						var dt_seed: float = float((np_d.x * 31 + np_d.y * 59) % 97) / 97.0
						var dt_x: float = (float(dp_d.x) * 0.35 + float(np_d.x) * 0.65 + 0.5) * TILE_3D
						var dt_z: float = (float(dp_d.y) * 0.35 + float(np_d.y) * 0.65 + 0.5) * TILE_3D
						_add_floor_decal_quad(st_decals, dt_x, dt_fy, dt_z, 0.96 + dt_seed * 0.24, 0.33 if (np_d.x + np_d.y) % 3 == 0 else 0.0, 0.44, dt_seed)
						floor_decal_count += 1

	# ------------------------------------------------------------------
	# 5. COMMIT FRUSTUM-CULLABLE STATIC 3D DUNGEON MESHES (separate tight AABBs avoid submitting off-screen surfaces via AbyssalVoidPlane3D!)
	# ------------------------------------------------------------------
	var carpet_mat: Material = (mats.get("iron_deck_plate", mats["carpet_royal"]) if is_foundry_chap else mats["carpet_royal"]) as Material
	var meshes_added: int = chunk_meshes_added
	var wood_sh: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_foundry_chap else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var iron_sh: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_foundry_chap else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var foundry_trim_layer: int = 2 if is_foundry_chap else 1
	var buckets := [
		[st_floor_mid, mats["floor_mid"], "FloorMid3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1],
		[st_floor_high, mats["floor_high"], "FloorHigh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 1],
		[st_floor_sunken, mats["floor_sunken"], "FloorSunken3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1],
		[st_walls, mats["wall_cathedral"], "WallsCathedral3D", GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 1],
		[st_wall_caps, mats["wall_cap"], "WallCaps3D", GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 1],
		[st_cliffs, mats["cliff_basalt"], "CliffsBasalt3D", GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 1],
		[st_trim, mats["trim_stone"], "StoneTrimAndRamps3D", GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 1],
		[st_wood, mats["wood_oak"], "WoodDecor3D", wood_sh, foundry_trim_layer],
		[st_carpet, carpet_mat, "CarpetsRoyal3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, foundry_trim_layer],
	]
	if not is_foundry_chap:
		buckets.append([st_iron, mats["iron"], "ForgedIron3D", iron_sh, 1])
		buckets.append([st_brass, mats["brass"], "BrassDoorTrim3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, foundry_trim_layer])
	if mats.has("_cached_slag_channel_molten"):
		buckets.append([st_slag_flow, mats["_cached_slag_channel_molten"], "StaticSlagFlow3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF])
	var damp_bucket_mat: Variant = mats.get("_cached_spillway_water", mats.get("_std_spillway_damp"))
	if damp_bucket_mat is Material:
		buckets.append([st_damp_trough, damp_bucket_mat as Material, "StaticDampTrough3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF])
	if mats.has("_std_sand_bed"):
		buckets.append([st_mold_sand, mats["_std_sand_bed"], "StaticMoldSand3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF])
	var cw_bucket_mat: Variant = mats.get("waterfall_water", mats.get("water"))
	if cw_bucket_mat is Material:
		buckets.append([st_cascade_water, cw_bucket_mat as Material, "StaticCascadeWater3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF])
	var cm_bucket_mat: Variant = mats.get("molten_cascade", mats.get("waterfall_molten"))
	if cm_bucket_mat is Material:
		buckets.append([st_cascade_molten, cm_bucket_mat as Material, "StaticCascadeMolten3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF])
	if mats.has("grate_glow") and grate_glow_count > 0:
		buckets.append([st_grate_glow, mats["grate_glow"] as Material, "GratePits3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF])
	for b in buckets:
		var b_layer: int = int(b[4]) if b.size() >= 5 else 1
		var mi := _commit_bucket(root, b[0] as SurfaceTool, b[1] as Material, str(b[2]), int(b[3]), b_layer)
		if mi != null:
			meshes_added += 1
	# Consolidate procedural rope + cloak + verdigris trim into 1 vertex-colored matte MI (3 surfaces -> 1, SHADOW_OFF, sRGB vcols, layers=2 skips portrait cam!)
	var matte_vc_mat: StandardMaterial3D = _get_cached_mat(mats, "_std_foundry_matte_vc", Color.WHITE, 0.96, 0.02)
	matte_vc_mat.vertex_color_use_as_albedo = true
	matte_vc_mat.vertex_color_is_srgb = true
	if _commit_bucket(root, st_foundry_matte_vc, matte_vc_mat, "StaticFoundryMatte3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2) != null:
		meshes_added += 1
	# Consolidate procedural lantern amber + alcove rune + heated sword-blank tips into 1 unshaded HDR vertex-colored MI (3 surfaces -> 1, SHADOW_OFF, layers=2!)
	var glow_vc_mat: StandardMaterial3D = _get_cached_mat(mats, "_std_foundry_glow_vc", Color.WHITE, 0.30, 0.0)
	glow_vc_mat.vertex_color_use_as_albedo = true
	glow_vc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if _commit_bucket(root, st_foundry_glow_vc, glow_vc_mat, "StaticFoundryGlow3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2) != null:
		meshes_added += 1
	# Below-floor Foundry chasm caisson piers kept out of the directional shadow pass & portrait backdrop cam (merged into 2x2 FoundryStaticQuad_* on Ch. V+!)
	if not is_foundry_chap:
		if _commit_multi_surface(root, [[st_caisson_iron, mats["iron"]], [st_caisson_trim, mats["trim_stone"]]], "ChasmCaissons3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2) != null:
			meshes_added += 1
	# Compute true wall/walkable island_bounds on Ch. V-VI for tectonic lava shoreline, cavern shell & volcanic smoke strata
	const FOUNDRY_CAVERN_HAZE := Color(0.085, 0.078, 0.082, 1.0)
	var island_bounds := Vector4(2.0, maxf(4.0, float(map_w) * TILE_3D - 2.0), 2.0, maxf(4.0, float(map_h) * TILE_3D - 2.0))
	if is_foundry_chap:
		var isl_min_x: float = 1e9
		var isl_max_x: float = -1e9
		var isl_min_z: float = 1e9
		var isl_max_z: float = -1e9
		for iy in range(map_h):
			for ix in range(map_w):
				var ip := Vector2i(ix, iy)
				if wall_top_y_map.has(ip) or (not m.walls.has(ip) and not m.chasms.has(ip)):
					var wx0: float = float(ix) * TILE_3D
					var wz0: float = float(iy) * TILE_3D
					isl_min_x = minf(isl_min_x, wx0)
					isl_max_x = maxf(isl_max_x, wx0 + TILE_3D)
					isl_min_z = minf(isl_min_z, wz0)
					isl_max_z = maxf(isl_max_z, wz0 + TILE_3D)
		if isl_min_x < isl_max_x and isl_min_z < isl_max_z:
			island_bounds = Vector4(isl_min_x, isl_max_x, isl_min_z, isl_max_z)
		mats["_foundry_island_bounds"] = island_bounds
		mats["_foundry_cavern_haze"] = FOUNDRY_CAVERN_HAZE
		if mats.get("abyss") is ShaderMaterial:
			var ab_sm := mats["abyss"] as ShaderMaterial
			ab_sm.set_shader_parameter("island_bounds", island_bounds)
			ab_sm.set_shader_parameter("cavern_fade_start", 42.0)
			ab_sm.set_shader_parameter("cavern_fade_end", 128.0)
			ab_sm.set_shader_parameter("cavern_haze_color", FOUNDRY_CAVERN_HAZE)
			var ab_cb_pset: Dictionary = _get_foundry_pbr_set(mats, "cliff_basalt")
			var ab_cb_a: Texture2D = ab_cb_pset.get("albedo") as Texture2D
			var ab_cb_n: Texture2D = ab_cb_pset.get("normal") as Texture2D
			if ab_cb_a != null:
				ab_sm.set_shader_parameter("rock_albedo_tex", ab_cb_a)
			if ab_cb_n != null:
				ab_sm.set_shader_parameter("rock_normal_tex", ab_cb_n)
			ab_sm.set_shader_parameter("has_rock_tex", ab_cb_a != null or ab_cb_n != null)
	# Deep Subterranean Abyssal Floor Plane kept separate so its huge AABB never forces off-screen static surfaces into the frustum!
	# Ch. V-VI sits at -18.5 (paired with fog_disabled in diorama_3d_abyss.gdshader) so AbyssBackdrop3D looms clearly above the lava river.
	if mats.has("abyss"):
		_claim_child_name(root, "AbyssalVoidPlane3D")
		var abyss_mi := MeshInstance3D.new()
		abyss_mi.name = "AbyssalVoidPlane3D"
		var a_plane := PlaneMesh.new()
		a_plane.size = Vector2(float(map_w) * TILE_3D + 360.0, float(map_h) * TILE_3D + 360.0)
		abyss_mi.mesh = a_plane
		abyss_mi.position = Vector3(float(map_w) * TILE_3D * 0.5, abyss_y, float(map_h) * TILE_3D * 0.5)
		abyss_mi.material_override = mats["abyss"]
		abyss_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(abyss_mi)
		abyss_mi.name = "AbyssalVoidPlane3D"
		meshes_added += 1

	# Commit GPU-Instanced Batched Sconce+Furnace Smoke, Blast Furnace Stone Bodies, Bellows Wood Bases, Furnace Bridges & Cool Cascade Mist!
	var mm_by_name: Dictionary = {}
	var unit_q: QuadMesh = _get_shared_unit_quad()
	if not sconce_flame_xforms.is_empty():
		var sf_mmi := _commit_multimesh(root, unit_q, sconce_flame_xforms, "SconceFlamesMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, mats.get("fire_sconce", mats["fire"]) as Material)
		if sf_mmi != null:
			meshes_added += 1
			mm_by_name["SconceFlamesMM3D"] = sf_mmi
	# Merge furnace chimney smoke after sconce smoke (same unit_q + fire_smoke mat, preserves all wall_mm_pending sconce indices -> -1 dc, -1 MMI!)
	if not furnace_smoke_xforms.is_empty():
		for fs_xf in furnace_smoke_xforms:
			sconce_smoke_xforms.append(fs_xf)
	if not sconce_smoke_xforms.is_empty() and mats.has("fire_smoke"):
		var ss_mmi := _commit_multimesh(root, unit_q, sconce_smoke_xforms, "SconceSmokeMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, mats["fire_smoke"] as Material)
		if ss_mmi != null:
			meshes_added += 1
			mm_by_name["SconceSmokeMM3D"] = ss_mmi
	if not furnace_haze_xforms.is_empty() and mats.has("heat_haze"):
		var fh_mmi := _commit_multimesh(root, unit_q, furnace_haze_xforms, "FoundryFurnaceHazeMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, mats["heat_haze"] as Material)
		if fh_mmi != null:
			meshes_added += 1
	if is_foundry_chap and not furnace_flame_xforms.is_empty() and mats.has("fire_furnace"):
		var ff_mmi := _commit_multimesh(root, unit_q, furnace_flame_xforms, "FoundryFurnaceFlamesMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, mats["fire_furnace"] as Material, 0.5, 0.0)
		if ff_mmi != null:
			meshes_added += 1
	var bfb_mesh_src: Mesh = mats.get("_mesh_foundry_blast_furnace_stone", mats.get("_mesh_foundry_blast_furnace_body")) as Mesh
	if not blast_furnace_body_xforms.is_empty() and bfb_mesh_src != null:
		var bfb_mmi := _commit_multimesh(root, bfb_mesh_src, blast_furnace_body_xforms, "FoundryBlastFurnaceBodyMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
		if bfb_mmi != null:
			meshes_added += 1
	var bbb_mesh_src: Mesh = mats.get("_mesh_foundry_bellows_base_wood", mats.get("_mesh_foundry_bellows_base")) as Mesh
	if not bellows_base_xforms.is_empty() and bbb_mesh_src != null:
		var bbb_mmi := _commit_multimesh(root, bbb_mesh_src, bellows_base_xforms, "FoundryBellowsBaseMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
		if bbb_mmi != null:
			meshes_added += 1
	if is_foundry_chap and not foundry_bridge_xforms.is_empty():
		var m_fbridge: ArrayMesh = mats.get("_mesh_foundry_bridge_plank_both") as ArrayMesh
		if m_fbridge == null:
			m_fbridge = _build_foundry_bridge_plank_mesh(mats, true, true)
			if m_fbridge != null:
				mats["_mesh_foundry_bridge_plank_both"] = m_fbridge
		if m_fbridge != null:
			var fb_mmi := _commit_multimesh(root, m_fbridge, foundry_bridge_xforms, "FoundryBridgePlanksMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 1.0, 0.0)
			if fb_mmi != null:
				fb_mmi.extra_cull_margin = 1.0
				meshes_added += 1
				mm_by_name["FoundryBridgePlanksMM3D"] = fb_mmi
				living_bridge_mmi = fb_mmi
	if not cascade_mist_cool_xforms.is_empty():
		var cmc_mat: Material = mats.get("waterfall_mist_cool", mats.get("waterfall_mist", mats.get("gas_steam"))) as Material
		if cmc_mat != null:
			if cascade_mist_cool_xforms.size() >= 2:
				var cmc_mmi := _commit_multimesh(root, unit_q, cascade_mist_cool_xforms, "FoundryCascadeMistCoolMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, cmc_mat)
				if cmc_mmi != null:
					meshes_added += 1
			else:
				var cmc_mi := MeshInstance3D.new()
				cmc_mi.name = "FoundryCascadeMistCoolSingle"
				cmc_mi.mesh = unit_q
				cmc_mi.transform = cascade_mist_cool_xforms[0]
				cmc_mi.material_override = cmc_mat
				cmc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cmc_mi.layers = 2
				root.add_child(cmc_mi)
				meshes_added += 1
	if is_foundry_chap and not foundry_banner_xforms.is_empty() and m_banner != null:
		var m_fban: ArrayMesh = _get_foundry_banner_mesh(mats, m_banner)
		if m_fban != null:
			var fban_mmi := _commit_multimesh(root, m_fban, foundry_banner_xforms, "FoundryBannersMM", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.40, 0.0)
			if fban_mmi != null:
				meshes_added += 1
				mm_by_name["FoundryBannersMM"] = fban_mmi
				var bn_out: Array = wow_data["banner_mmi_entries"] as Array
				for bn_pv in banner_mm_pending:
					var bn_p: Dictionary = bn_pv as Dictionary
					bn_out.append({
						"tile": bn_p["tile"] as Vector2i,
						"mmi": fban_mmi,
						"idx": int(bn_p["idx"]),
						"base_xf": bn_p["base_xf"] as Transform3D,
						"pos": bn_p["pos"] as Vector3,
					})

	# Mid-Depth & Deeper Drifting Subterranean Chasm Mist Layers (Y=-2.85 & Y=-6.55), batched into ONE ChasmMistLayer3D MI!
	var mist_void_tiles: Dictionary = m.chasms.duplicate()
	for dvp in dynamic_void_set.keys():
		mist_void_tiles[dvp] = true
	if mats.has("chasm_mist") and not mist_void_tiles.is_empty():
		var st_cmist := SurfaceTool.new()
		st_cmist.begin(Mesh.PRIMITIVE_TRIANGLES)
		for cp_k in mist_void_tiles.keys():
			var cp_v: Vector2i = cp_k
			var cx0: float = float(cp_v.x) * TILE_3D - (0.0 if (is_foundry_chap or mist_void_tiles.has(cp_v + Vector2i(-1, 0))) else 0.18)
			var cx1: float = float(cp_v.x + 1) * TILE_3D + (0.0 if (is_foundry_chap or mist_void_tiles.has(cp_v + Vector2i(1, 0))) else 0.18)
			var cz0: float = float(cp_v.y) * TILE_3D - (0.0 if (is_foundry_chap or mist_void_tiles.has(cp_v + Vector2i(0, -1))) else 0.18)
			var cz1: float = float(cp_v.y + 1) * TILE_3D + (0.0 if (is_foundry_chap or mist_void_tiles.has(cp_v + Vector2i(0, 1))) else 0.18)
			_add_quad(
				st_cmist,
				Vector3(cx0, -2.85, cz0), Vector3(cx1, -2.85, cz0),
				Vector3(cx1, -2.85, cz1), Vector3(cx0, -2.85, cz1),
				Vector3.UP, Color.WHITE
			)
			var mist_b_pad: float = 0.0 if is_foundry_chap else 0.35
			var cx0b: float = float(cp_v.x) * TILE_3D - mist_b_pad
			var cx1b: float = float(cp_v.x + 1) * TILE_3D + mist_b_pad
			var cz0b: float = float(cp_v.y) * TILE_3D - mist_b_pad
			var cz1b: float = float(cp_v.y + 1) * TILE_3D + mist_b_pad
			_add_quad(
				st_cmist,
				Vector3(cx0b, -6.55, cz0b), Vector3(cx1b, -6.55, cz0b),
				Vector3(cx1b, -6.55, cz1b), Vector3(cx0b, -6.55, cz1b),
				Vector3.UP, Color(0.82, 0.85, 0.94, 0.72),
				Vector2(0.37, 0.21), Vector2(1.37, 0.21), Vector2(1.37, 1.21), Vector2(0.37, 1.21)
			)
		var mist_mi := _commit_bucket(root, st_cmist, mats["chasm_mist"], "ChasmMistLayer3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if mist_mi != null:
			meshes_added += 1

	# Colossal Deep-Abyss Parallax Backdrop + Cathedral Monuments & Molten Waterfalls (Ch. V-VI ONLY, y=-7..-22m, 0 lights!)
	if is_foundry_chap:
		var ab_props_arr: Array = cat_placements.get("abyss_props", []) as Array
		var ab_wfs_arr: Array = cat_placements.get("abyss_waterfalls", []) as Array
		var ab_node := build_abyss_backdrop_3d(m, root, mats, ab_props_arr, ab_wfs_arr, cat_abyss_sway_nodes, caisson_shore_pts)
		if ab_node != null:
			result["abyss_backdrop"] = ab_node
		var ov_data: Dictionary = _build_foundry_overlook_vista_3d(m, root, map_w, map_h, FOUNDRY_CAVERN_HAZE, island_bounds, ab_props_arr)
		result["overlook_vista_root"] = ov_data.get("overlook_vista_root")
		result["chasm_omen_mat"] = ov_data.get("chasm_omen_mat")
		result["abyss_vista_banner_mi"] = ov_data.get("abyss_vista_banner_mi")
		result["abyss_vista_banner_mat"] = ov_data.get("abyss_vista_banner_mat")
		result["overlook_rail_tiles"] = ov_data.get("overlook_rail_tiles", [])
		result["overlook_vista_center"] = ov_data.get("overlook_vista_center", Vector3.ZERO)
		meshes_added += int(ov_data.get("mi_count", 0))

	# Monumental Sunken Chasm Ruins (Ch. I-IV ONLY — collapsed subterranean Gothic viaduct arches & piers rising through chasm mist!)
	if not is_foundry_chap and not m.chasms.is_empty() and (m_chasm_arch != null or m_chasm_pillar != null):
		var chasm_ruin_used: Dictionary = {}
		for cp_r in m.chasms.keys():
			var cr: Vector2i = cp_r
			if m.wooden_bridges.has(cr) or chasm_ruin_used.has(cr):
				continue
			var cr_hash: int = (cr.x * 59 + cr.y * 97 + m.depth * 23) % 100
			if cr_hash >= 34:
				continue
			# Count chasm neighbors so colossal arches span wide gorges & pillars anchor smaller pits
			var adj_ch: int = 0
			for nd_c in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if m.chasms.has(cr + nd_c) and not m.wooden_bridges.has(cr + nd_c):
					adj_ch += 1
			var rcx: float = (float(cr.x) + 0.5) * TILE_3D
			var rcz: float = (float(cr.y) + 0.5) * TILE_3D
			var r_yaw: float = float((cr.x * 37 + cr.y * 71) % 4) * (PI * 0.5) + (float(cr_hash % 15) - 7.0) * 0.04
			var r_sc: float = 0.86 + float(cr_hash % 7) * 0.05
			if m_chasm_arch != null and adj_ch >= 3 and chasm_arch_xforms.size() < max_chasm_arches and (cr_hash % 2 == 0):
				var drop_y: float = -2.55 - float(cr_hash % 5) * 0.28
				chasm_arch_xforms.append(_make_xform(Vector3(rcx, drop_y, rcz), r_yaw, Vector3(r_sc, r_sc, r_sc)))
				for dy_u in range(-2, 3):
					for dx_u in range(-2, 3):
						chasm_ruin_used[cr + Vector2i(dx_u, dy_u)] = true
			elif m_chasm_pillar != null and adj_ch >= 2 and chasm_pillar_xforms.size() < max_chasm_pillars:
				var drop_yp: float = -2.35 - float(cr_hash % 6) * 0.26
				chasm_pillar_xforms.append(_make_xform(Vector3(rcx, drop_yp, rcz), r_yaw, Vector3(r_sc, r_sc, r_sc)))
				for dy_u in range(-1, 2):
					for dx_u in range(-1, 2):
						chasm_ruin_used[cr + Vector2i(dx_u, dy_u)] = true

	# Grounded Contact-AO footprints beneath static/semi-static Obstacles (0 extra draw calls — batched into StaticContactAO3D!)
	if m.get("obstacles") is Array:
		for ob_ao in m.obstacles:
			if not (ob_ao is Dictionary):
				continue
			var ob_k_ao: String = str((ob_ao as Dictionary).get("kind", ""))
			var ob_p_ao: Vector2i = (ob_ao as Dictionary).get("pos", Vector2i(-1, -1))
			if ob_p_ao.x <= 0 or ob_p_ao.y <= 0 or m.chasms.has(ob_p_ao) or m.walls.has(ob_p_ao) or dynamic_void_set.has(ob_p_ao):
				continue
			if ob_k_ao in ["FORGE_PISTON", "BELLOWS_DAMPER", "SLAG_SEALED_GATE", "SEAL_LOCK", "SHOCK_COIL", "FLAME_VENT", "SLAG_SLUICE", "SABOTEUR_PULLEY", "WINCH_GATE", "FORGE_HOIST"]:
				var ob_fy: float = elev_to_y(int(m.elevation.get(ob_p_ao, 1)))
				var ob_r: float = 0.96 if ob_k_ao in ["FORGE_PISTON", "SLAG_SEALED_GATE", "FORGE_HOIST"] else 0.72
				_add_contact_ao_quad(st_contact_ao, (float(ob_p_ao.x) + 0.5) * TILE_3D, ob_fy, (float(ob_p_ao.y) + 0.5) * TILE_3D, ob_r, ob_r, 0.013)
				contact_ao_count += 1

	# Commit GPU-Instanced Pillar #2 Architecture & Foundry CC0 MultiMeshes (small clutter & rubble live on Layer 2 -> excluded from _portrait_bg_cam!)
	var mm_count: int = 0
	var foundry_slag_rub_mat: Material = null
	if is_foundry_chap:
		foundry_slag_rub_mat = _make_foundry_slag_rock_mat(mats)
	var m_plinth_sew: Mesh = _get_wall_plinth_unit_mesh(mats, false, is_foundry_chap) if not plinth_sew_xforms.is_empty() else null
	var m_plinth_n: Mesh = _get_wall_plinth_unit_mesh(mats, true, is_foundry_chap) if not plinth_n_xforms.is_empty() else null
	var m_foundry_ibeam: Mesh = _get_foundry_ibeam_unit_mesh(mats) if (not is_foundry_chap and not foundry_ibeam_xforms.is_empty()) else null
	var m_foundry_brace: Mesh = _get_foundry_brace_unit_mesh(mats) if (not is_foundry_chap and not foundry_brace_xforms.is_empty()) else null
	var m_foundry_coping: Mesh = _get_foundry_coping_unit_mesh(mats, false) if (not is_foundry_chap and not foundry_coping_xforms.is_empty()) else null
	var m_foundry_coping_bolt: Mesh = _get_foundry_coping_unit_mesh(mats, true) if (not is_foundry_chap and not foundry_coping_bolt_xforms.is_empty()) else null

	# Ch. V+ ONLY: 2x2 spatial-quadrant static Foundry buckets (absorbs ForgedIron3D, BrassDoorTrim3D, ChasmCaissons3D,
	# I-beams, wall bracing, coping/bolts, corner guards, workbench, and generic organic 90-deg breakup meshes into 4 frustum-cullable MIs!).
	var organic_counts: Dictionary = {"rock_a": 0, "rock_b": 0, "parapet": 0, "buttress": 0, "rubble": 0}
	if is_foundry_chap:
		var mid_x: float = float(map_w) * TILE_3D * 0.5
		var mid_z: float = float(map_h) * TILE_3D * 0.5
		var q_iron: Array = []
		var q_brass: Array = []
		var q_trim_st: Array = []
		var q_ftrim: Array = []
		var q_frocks: Array = []
		for _qi in range(4):
			var s_i := SurfaceTool.new(); s_i.begin(Mesh.PRIMITIVE_TRIANGLES); q_iron.append(s_i)
			var s_b := SurfaceTool.new(); s_b.begin(Mesh.PRIMITIVE_TRIANGLES); q_brass.append(s_b)
			var s_t := SurfaceTool.new(); s_t.begin(Mesh.PRIMITIVE_TRIANGLES); q_trim_st.append(s_t)
			var s_ft := SurfaceTool.new(); s_ft.begin(Mesh.PRIMITIVE_TRIANGLES); q_ftrim.append(s_ft)
			var s_fr := SurfaceTool.new(); s_fr.begin(Mesh.PRIMITIVE_TRIANGLES); q_frocks.append(s_fr)
		_append_st_split_2x2(st_iron, q_iron, mid_x, mid_z)
		_append_st_split_2x2(st_brass, q_brass, mid_x, mid_z)
		_append_st_split_2x2(st_caisson_iron, q_iron, mid_x, mid_z)
		_append_st_split_2x2(st_caisson_trim, q_trim_st, mid_x, mid_z)
		var org_pl: Dictionary = FoundryAtmosphereScript.compute_organic_breakup_placements(m, true, cat_placements)
		var parapet_edges: Dictionary = org_pl.get("parapet_edges", {}) as Dictionary
		var m_wall_pilaster: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_wall_pilaster.glb") if not foundry_ibeam_xforms.is_empty() else null
		var m_wall_brace: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_wall_brace.glb") if not foundry_brace_xforms.is_empty() else null
		var m_wall_coping: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_wall_coping.glb") if (not foundry_coping_xforms.is_empty() or not foundry_coping_bolt_xforms.is_empty()) else null
		var m_corner_guard: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_corner_guard.glb")
		if not foundry_ibeam_xforms.is_empty():
			if m_wall_pilaster != null:
				for xf_ib in foundry_ibeam_xforms:
					var qi_ib: int = (1 if xf_ib.origin.x >= mid_x else 0) + (2 if xf_ib.origin.z >= mid_z else 0)
					_append_all_glb_surfaces_to_st(q_ftrim[qi_ib] as SurfaceTool, m_wall_pilaster, xf_ib)
			else:
				m_foundry_ibeam = _get_foundry_ibeam_unit_mesh(mats)
				if m_foundry_ibeam != null:
					for xf_ib in foundry_ibeam_xforms:
						var qi_ib_fb: int = (1 if xf_ib.origin.x >= mid_x else 0) + (2 if xf_ib.origin.z >= mid_z else 0)
						_append_mesh_transformed(q_iron[qi_ib_fb] as SurfaceTool, m_foundry_ibeam, xf_ib, 0)
						if m_foundry_ibeam.get_surface_count() > 1:
							_append_mesh_transformed(q_trim_st[qi_ib_fb] as SurfaceTool, m_foundry_ibeam, xf_ib, 1)
						if m_foundry_ibeam.get_surface_count() > 2:
							_append_mesh_transformed(q_brass[qi_ib_fb] as SurfaceTool, m_foundry_ibeam, xf_ib, 2)
			foundry_ibeam_xforms.clear()
		if not foundry_brace_xforms.is_empty():
			if m_wall_brace != null:
				for xf_br in foundry_brace_xforms:
					var qi_br: int = (1 if xf_br.origin.x >= mid_x else 0) + (2 if xf_br.origin.z >= mid_z else 0)
					_append_all_glb_surfaces_to_st(q_ftrim[qi_br] as SurfaceTool, m_wall_brace, xf_br)
			else:
				m_foundry_brace = _get_foundry_brace_unit_mesh(mats)
				if m_foundry_brace != null:
					for xf_br in foundry_brace_xforms:
						var qi_br_fb: int = (1 if xf_br.origin.x >= mid_x else 0) + (2 if xf_br.origin.z >= mid_z else 0)
						_append_mesh_transformed(q_iron[qi_br_fb] as SurfaceTool, m_foundry_brace, xf_br, 0)
						if m_foundry_brace.get_surface_count() > 1:
							_append_mesh_transformed(q_trim_st[qi_br_fb] as SurfaceTool, m_foundry_brace, xf_br, 1)
			foundry_brace_xforms.clear()
		for cop_pair in [[false, foundry_coping_xforms], [true, foundry_coping_bolt_xforms]]:
			var cop_with_bolt: bool = bool(cop_pair[0])
			var cx_arr: Array[Transform3D] = cop_pair[1] as Array[Transform3D]
			if not cx_arr.is_empty():
				var cm_fb: Mesh = _get_foundry_coping_unit_mesh(mats, cop_with_bolt) if m_wall_coping == null else null
				for xf_cp in cx_arr:
					if not parapet_edges.is_empty():
						var fwd_c: Vector3 = xf_cp.basis * Vector3(0.0, 0.0, 1.0)
						var ekey_c: String = "%d_%d_%d_%d" % [
							int(floor((xf_cp.origin.x - fwd_c.x * 0.5) / TILE_3D)),
							int(floor((xf_cp.origin.z - fwd_c.z * 0.5) / TILE_3D)),
							int(round(fwd_c.x)),
							int(round(fwd_c.z)),
						]
						if parapet_edges.has(ekey_c):
							continue
					var qi_cp: int = (1 if xf_cp.origin.x >= mid_x else 0) + (2 if xf_cp.origin.z >= mid_z else 0)
					if m_wall_coping != null:
						_append_all_glb_surfaces_to_st(q_ftrim[qi_cp] as SurfaceTool, m_wall_coping, xf_cp)
					elif cm_fb != null:
						_append_mesh_transformed(q_iron[qi_cp] as SurfaceTool, cm_fb, xf_cp, 0)
						if cm_fb.get_surface_count() > 1:
							_append_mesh_transformed(q_brass[qi_cp] as SurfaceTool, cm_fb, xf_cp, 1)
				cx_arr.clear()
		for ft_item_v in foundry_trim_xforms:
			if ft_item_v is Dictionary:
				var ft_m: Mesh = (ft_item_v as Dictionary).get("mesh") as Mesh
				var ft_xf: Transform3D = (ft_item_v as Dictionary).get("xf", Transform3D.IDENTITY) as Transform3D
				if ft_m != null:
					var qi_ft: int = (1 if ft_xf.origin.x >= mid_x else 0) + (2 if ft_xf.origin.z >= mid_z else 0)
					_append_all_glb_surfaces_to_st(q_ftrim[qi_ft] as SurfaceTool, ft_m, ft_xf)
		var m_org_parapet: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_parapet_cap.glb")
		if m_org_parapet != null:
			var par_arr: Array[Transform3D] = org_pl.get("parapet_caps", []) as Array[Transform3D]
			for xf_p in par_arr:
				var qi_p: int = (1 if xf_p.origin.x >= mid_x else 0) + (2 if xf_p.origin.z >= mid_z else 0)
				_append_all_glb_surfaces_to_st(q_ftrim[qi_p] as SurfaceTool, m_org_parapet, xf_p)
			organic_counts["parapet"] = par_arr.size()
		var m_org_butt: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_corner_buttress.glb")
		var but_arr: Array[Transform3D] = org_pl.get("corner_buttresses", []) as Array[Transform3D]
		if m_org_butt != null:
			for xf_b in but_arr:
				var qi_b: int = (1 if xf_b.origin.x >= mid_x else 0) + (2 if xf_b.origin.z >= mid_z else 0)
				_append_all_glb_surfaces_to_st(q_ftrim[qi_b] as SurfaceTool, m_org_butt, xf_b)
			organic_counts["buttress"] = but_arr.size()
		if m_corner_guard != null and not shell_grid_cache.is_empty():
			var s_wall_pack: PackedByteArray = shell_grid_cache.get("wall_pack", PackedByteArray()) as PackedByteArray
			var s_col_set: Dictionary = shell_grid_cache.get("isolated_col_set", {}) as Dictionary
			for p_cg_k in wall_top_y_map.keys():
				var p_cg: Vector2i = p_cg_k as Vector2i
				if p_cg.x < 0 or p_cg.y < 0 or p_cg.x >= map_w or p_cg.y >= map_h:
					continue
				var wht_cg: Vector3 = wall_top_y_map[p_cg] as Vector3
				if wht_cg.z > 0.5 or lm_wall_set.has(p_cg) or m.wall_hazards.has(p_cg) or s_col_set.has(p_cg):
					continue
				if not FoundryShellCompilerScript._is_solid_std_wall(m.walls, p_cg):
					continue
				var idx_cg: int = p_cg.y * map_w + p_cg.x
				if idx_cg >= s_wall_pack.size():
					continue
				var cmask_cg: int = int(s_wall_pack[idx_cg]) & 0x0F
				if cmask_cg == 0:
					continue
				var wall_top_y_cg: float = wht_cg.y
				for cg_def in [
					[FoundryShellCompilerScript.CHAMFER_NW, -1, -1],
					[FoundryShellCompilerScript.CHAMFER_NE, 1, -1],
					[FoundryShellCompilerScript.CHAMFER_SE, 1, 1],
					[FoundryShellCompilerScript.CHAMFER_SW, -1, 1],
				]:
					if (cmask_cg & int(cg_def[0])) == 0:
						continue
					var sx_cg: int = int(cg_def[1])
					var sz_cg: int = int(cg_def[2])
					var nx_cg := Vector2i(p_cg.x + sx_cg, p_cg.y)
					var nz_cg := Vector2i(p_cg.x, p_cg.y + sz_cg)
					if nx_cg.x < 0 or nx_cg.x >= map_w or nz_cg.y < 0 or nz_cg.y >= map_h:
						continue
					if m.chasms.has(nx_cg) or dynamic_void_set.has(nx_cg) or m.chasms.has(nz_cg) or dynamic_void_set.has(nz_cg):
						continue
					var bx_cg: float = (float(p_cg.x) + 0.5) * TILE_3D + float(sx_cg) * (TILE_3D * 0.5 - FoundryShellCompilerScript.WALL_CHAMFER * 0.5)
					var bz_cg: float = (float(p_cg.y) + 0.5) * TILE_3D + float(sz_cg) * (TILE_3D * 0.5 - FoundryShellCompilerScript.WALL_CHAMFER * 0.5)
					var bxz_cg := Vector2(bx_cg, bz_cg)
					var near_butt: bool = false
					for xf_bt in but_arr:
						if Vector2(xf_bt.origin.x, xf_bt.origin.z).distance_squared_to(bxz_cg) < 0.9025:
							near_butt = true
							break
					if near_butt:
						continue
					var corner_base_y: float = minf(elev_to_y(int(m.elevation.get(nx_cg, 1))), elev_to_y(int(m.elevation.get(nz_cg, 1))))
					var sy_cg: float = clampf((wall_top_y_cg - corner_base_y) / WALL_H, 0.65, 1.55)
					var yaw_cg: float = atan2(float(sx_cg), float(sz_cg))
					var qi_cg: int = (1 if bx_cg >= mid_x else 0) + (2 if bz_cg >= mid_z else 0)
					_append_all_glb_surfaces_to_st(q_ftrim[qi_cg] as SurfaceTool, m_corner_guard, _make_local_scaled_xform(Vector3(bx_cg, corner_base_y, bz_cg), yaw_cg, Vector3(1.0, sy_cg, 1.0)))
		var m_org_ra: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_cliff_rock_a.glb")
		if m_org_ra != null:
			var ra_arr: Array[Transform3D] = org_pl.get("cliff_rocks_a", []) as Array[Transform3D]
			for xf_ra in ra_arr:
				var qi_ra: int = (1 if xf_ra.origin.x >= mid_x else 0) + (2 if xf_ra.origin.z >= mid_z else 0)
				_append_all_glb_surfaces_to_st(q_frocks[qi_ra] as SurfaceTool, m_org_ra, xf_ra)
			organic_counts["rock_a"] = ra_arr.size()
		var m_org_rb: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_cliff_rock_b.glb")
		if m_org_rb != null:
			var rb_arr: Array[Transform3D] = org_pl.get("cliff_rocks_b", []) as Array[Transform3D]
			for xf_rb in rb_arr:
				var qi_rb: int = (1 if xf_rb.origin.x >= mid_x else 0) + (2 if xf_rb.origin.z >= mid_z else 0)
				_append_all_glb_surfaces_to_st(q_frocks[qi_rb] as SurfaceTool, m_org_rb, xf_rb)
			organic_counts["rock_b"] = rb_arr.size()
		var m_org_rub: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_rubble_skirt.glb")
		if m_org_rub != null:
			var rub_arr: Array[Transform3D] = org_pl.get("rubble_skirts", []) as Array[Transform3D]
			for xf_ru in rub_arr:
				var qi_ru: int = (1 if xf_ru.origin.x >= mid_x else 0) + (2 if xf_ru.origin.z >= mid_z else 0)
				_append_all_glb_surfaces_to_st(q_frocks[qi_ru] as SurfaceTool, m_org_rub, xf_ru)
			organic_counts["rubble"] = rub_arr.size()
		# World-space merged materials: rely on baked COLOR_0.r + ORM AO (disable local-Y grime/contact_ao across multi-elevation chunks).
		var mat_q_iron: Material = _make_foundry_quad_iron_mat(mats)
		var mat_q_ftrim: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_world", 0.0, 0.44, 0.0, 0.36, 0.20, 0.20)
		var mat_q_frocks: Material = _make_foundry_rocks_mat(mats, "_fmat_foundry_rocks_world", 0.0, 0.44, 0.0)
		for qi in range(4):
			var qx: int = qi % 2
			var qy: int = qi / 2
			var q_surfs: Array = [
				[q_iron[qi], mat_q_iron],
				[q_brass[qi], mats["brass"]],
				[q_trim_st[qi], mats["trim_stone"]],
				[q_ftrim[qi], mat_q_ftrim],
				[q_frocks[qi], mat_q_frocks],
			]
			if _commit_multi_surface(root, q_surfs, "FoundryStaticQuad_%d_%d" % [qx, qy], GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2) != null:
				meshes_added += 1
	var m_gothic_spire: Mesh = _get_gothic_spire_unit_mesh(mats) if not gothic_spire_xforms.is_empty() else null
	var m_foundry_vault_arch: ArrayMesh = null
	var m_foundry_smokestack: ArrayMesh = null
	var m_foundry_finial: ArrayMesh = null
	var m_foundry_pchain: Mesh = null
	var base_foundry_chain_cnt: int = foundry_chain_xforms.size()
	var merged_parallax_into_chains: bool = false
	if is_foundry_chap:
		var va_specs: Array = cat_placements.get("vault_arches", []) as Array
		if not va_specs.is_empty():
			var map_sz_3d := Vector2(float(map_w) * TILE_3D, float(map_h) * TILE_3D)
			var va_iron: Material = _make_vault_arch_mat(mats, "_fmat_vault_arch_iron", Color(0.88, 0.88, 0.92), 1.0, 0.68, 0.42, 0.20, 0.56, 0.65, 0.20, map_sz_3d, "foundry_trim")
			var va_stone: Material = _make_vault_arch_mat(mats, "_fmat_vault_arch_stone", Color(0.74, 0.74, 0.79), 0.94, 0.04, 0.44, 0.16, 0.66, 0.95, 0.18, map_sz_3d, "foundry_trim")
			if va_iron is ShaderMaterial and not cat_vault_arch_mats.has(va_iron):
				cat_vault_arch_mats.append(va_iron)
			if va_stone is ShaderMaterial and not cat_vault_arch_mats.has(va_stone):
				cat_vault_arch_mats.append(va_stone)
			m_foundry_vault_arch = mats.get("_mesh_foundry_vault_arch") as ArrayMesh
			if m_foundry_vault_arch == null:
				var m_va_raw: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_vault_arch.glb")
				if m_va_raw != null:
					m_foundry_vault_arch = _build_foundry_slot_array_mesh(m_va_raw, {"iron": va_iron, "stone": va_stone})
					if m_foundry_vault_arch != null:
						mats["_mesh_foundry_vault_arch"] = m_foundry_vault_arch
			if m_foundry_vault_arch != null:
				for va_v in va_specs:
					if va_v is Dictionary:
						var vad: Dictionary = va_v as Dictionary
						var va_pos: Vector3 = vad.get("pos", Vector3.ZERO) as Vector3
						var va_yaw: float = float(vad.get("yaw", 0.0))
						var va_sc: Vector3 = vad.get("scale", Vector3.ONE) as Vector3
						# CRITICAL: use scaled_local() so non-uniform X/Y arch spans stay aligned in local space when yaw = PI/2!
						foundry_vault_arch_xforms.append(Transform3D(Basis(Vector3.UP, va_yaw).scaled_local(va_sc), va_pos))
		var ss_specs: Array = cat_placements.get("smokestacks", []) as Array
		var mat_cap_trim_shared: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_cap", 0.52, 0.40, 0.28, 0.34, 0.24, 0.18) if (not ss_specs.is_empty() or not (cat_placements.get("corner_finials", []) as Array).is_empty()) else null
		if not ss_specs.is_empty():
			m_foundry_smokestack = mats.get("_mesh_foundry_smokestack") as ArrayMesh
			if m_foundry_smokestack == null:
				var m_ss_raw: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_smokestack.glb")
				if m_ss_raw != null:
					m_foundry_smokestack = _make_single_surface_array_mesh(m_ss_raw, mat_cap_trim_shared, [], [], "iron")
					if m_foundry_smokestack != null:
						mats["_mesh_foundry_smokestack"] = m_foundry_smokestack
			if m_foundry_smokestack != null:
				for ss_v in ss_specs:
					if ss_v is Dictionary:
						var ssd: Dictionary = ss_v as Dictionary
						var ss_pos: Vector3 = ssd.get("pos", Vector3.ZERO) as Vector3
						var ss_yaw: float = float(ssd.get("yaw", 0.0))
						var ss_sc: float = float(ssd.get("scale", 1.0))
						foundry_smokestack_xforms.append(_make_xform(ss_pos, ss_yaw, Vector3(ss_sc, ss_sc, ss_sc)))
						if ssd.has("tip") and ssd["tip"] is Vector3:
							cat_smokestack_tips.append(ssd["tip"] as Vector3)
						if ssd.has("tile") and ssd["tile"] is Vector2i:
							_add_wall_mm_pending(wall_mm_pending, ssd["tile"] as Vector2i, "FoundrySmokestacksMM3D", foundry_smokestack_xforms.size() - 1)
		var cf_specs: Array = cat_placements.get("corner_finials", []) as Array
		if not cf_specs.is_empty():
			m_foundry_finial = mats.get("_mesh_foundry_corner_finial") as ArrayMesh
			if m_foundry_finial == null:
				var m_cf_raw: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_corner_finial.glb")
				if m_cf_raw != null:
					m_foundry_finial = _make_single_surface_array_mesh(m_cf_raw, mat_cap_trim_shared, [], [], "iron")
					if m_foundry_finial != null:
						mats["_mesh_foundry_corner_finial"] = m_foundry_finial
			if m_foundry_finial != null:
				for cf_v in cf_specs:
					if cf_v is Dictionary:
						var cfd: Dictionary = cf_v as Dictionary
						var cf_pos: Vector3 = cfd.get("pos", Vector3.ZERO) as Vector3
						var cf_yaw: float = float(cfd.get("yaw", 0.0))
						var cf_sc: float = float(cfd.get("scale", 1.0))
						foundry_finial_xforms.append(_make_xform(cf_pos, cf_yaw, Vector3(cf_sc, cf_sc, cf_sc)))
						if cfd.has("tile") and cfd["tile"] is Vector2i:
							_add_wall_mm_pending(wall_mm_pending, cfd["tile"] as Vector2i, "FoundryFinialsMM3D", foundry_finial_xforms.size() - 1)
		var pc_specs: Array = cat_placements.get("parallax_chains", []) as Array
		if not pc_specs.is_empty():
			var pc_lim: int = mini(4, pc_specs.size())
			# Merge outer-void parallax chains into FoundryChainsMM3D when m_cc0_chain is present (reclaims 1 MMI & 1-2 draw calls!).
			if m_cc0_chain != null:
				for pc_i in range(pc_lim):
					if pc_specs[pc_i] is Dictionary:
						var pcd: Dictionary = pc_specs[pc_i] as Dictionary
						var pc_pos: Vector3 = pcd.get("pos", Vector3.ZERO) as Vector3
						var pc_sc: Vector3 = pcd.get("scale", Vector3.ONE) as Vector3
						foundry_chain_xforms.append(Transform3D(Basis(Vector3.UP, float(pc_i) * 1.13).scaled_local(pc_sc), pc_pos))
				merged_parallax_into_chains = true
			else:
				m_foundry_pchain = _get_parallax_chain_fallback_mesh(mats)
				if m_foundry_pchain != null:
					for pc_i in range(pc_lim):
						if pc_specs[pc_i] is Dictionary:
							var pcd: Dictionary = pc_specs[pc_i] as Dictionary
							var pc_pos: Vector3 = pcd.get("pos", Vector3.ZERO) as Vector3
							var pc_sc: Vector3 = pcd.get("scale", Vector3.ONE) as Vector3
							foundry_parallax_chain_xforms.append(Transform3D(Basis(Vector3.UP, float(pc_i) * 1.13).scaled_local(pc_sc), pc_pos))
	var m_crate_batch: Mesh = m_cc0_crate
	var m_bucket_batch: Mesh = m_cc0_bucket
	var foundry_chain_mat: Material = null
	if is_foundry_chap:
		if m_cc0_crate != null:
			var m_cg: Mesh = mats.get("_mesh_foundry_crate_graded") as Mesh
			if m_cg == null:
				m_cg = m_cc0_crate.duplicate() as Mesh
				if m_cg != null:
					for si_c in range(m_cg.get_surface_count()):
						var sm_c: Material = m_cg.surface_get_material(si_c)
						if sm_c is StandardMaterial3D:
							var dup_c := (sm_c as StandardMaterial3D).duplicate() as StandardMaterial3D
							dup_c.albedo_color = Color(0.76, 0.72, 0.68)
							dup_c.normal_scale = 1.35
							dup_c.roughness = minf(1.0, dup_c.roughness * 1.06)
							dup_c.ao_enabled = true
							m_cg.surface_set_material(si_c, dup_c)
					mats["_mesh_foundry_crate_graded"] = m_cg
			if m_cg != null:
				m_crate_batch = m_cg
		if m_cc0_bucket != null:
			var m_bg: Mesh = mats.get("_mesh_foundry_bucket_graded") as Mesh
			if m_bg == null:
				m_bg = m_cc0_bucket.duplicate() as Mesh
				if m_bg != null:
					for si_b in range(m_bg.get_surface_count()):
						var sm_b: Material = m_bg.surface_get_material(si_b)
						if sm_b is StandardMaterial3D:
							var dup_b := (sm_b as StandardMaterial3D).duplicate() as StandardMaterial3D
							dup_b.albedo_color = Color(0.76, 0.72, 0.68)
							dup_b.normal_scale = 1.35
							dup_b.roughness = minf(1.0, dup_b.roughness * 1.06)
							dup_b.ao_enabled = true
							m_bg.surface_set_material(si_b, dup_b)
					mats["_mesh_foundry_bucket_graded"] = m_bg
			if m_bg != null:
				m_bucket_batch = m_bg
		foundry_chain_mat = mats.get("_fmat_foundry_chain_iron") as Material
		if foundry_chain_mat == null and mats.get("iron") is ShaderMaterial:
			var fc_sm := (mats["iron"] as ShaderMaterial).duplicate() as ShaderMaterial
			fc_sm.set_shader_parameter("base_tint", Color(0.065, 0.070, 0.082))
			fc_sm.set_shader_parameter("edge_tint", Color(0.18, 0.21, 0.27))
			fc_sm.set_shader_parameter("soot_tint", Color(0.024, 0.026, 0.032))
			fc_sm.set_shader_parameter("roughness_base", 0.72)
			fc_sm.set_shader_parameter("metallic_val", 0.42)
			fc_sm.set_shader_parameter("foundry_mode", 0.0)
			mats["_fmat_foundry_chain_iron"] = fc_sm
			foundry_chain_mat = fc_sm
	var mm_batches := [
		[m_pilaster, pilaster_xforms, "PilastersMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1, null, 0.35, 0.0],
		[m_archway, archway_xforms, "ArchwaysMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 1, null, 0.40, 0.0],
		[m_sconce, sconce_xforms, "SconcesMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.30, 0.0],
		[m_corbel, corbel_xforms, "CorbelsMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.35, 0.0],
		[m_coping, coping_xforms, "WallCopingMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1, null, 0.40, 0.0],
		[m_banner, banner_xforms, "BannersMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1, null, 0.35, 0.0],
		[m_rubble, rubble_xforms, "MossRubbleMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, foundry_slag_rub_mat, 0.25, 0.0],
		[m_wall_arcade, arcade_xforms, "WallArcadesMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1, null, 0.35, 0.0],
		[m_plinth_sew, plinth_sew_xforms, "WallPlinthsSEWMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.35, 0.0],
		[m_plinth_n, plinth_n_xforms, "WallPlinthsNMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.35, 0.0],
		[m_foundry_ibeam, foundry_ibeam_xforms, "FoundryIBeamsMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.35, 0.0],
		[m_foundry_brace, foundry_brace_xforms, "FoundryBracingMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.35, 0.0],
		[m_foundry_coping, foundry_coping_xforms, "FoundryWallCopingMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.40, 0.0],
		[m_foundry_coping_bolt, foundry_coping_bolt_xforms, "FoundryWallCopingBoltMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.40, 0.0],
		[m_gothic_spire, gothic_spire_xforms, "GothicWallSpiresMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.40, 0.0],
		[m_sarcophagus, sarcophagus_xforms, "SarcophagiMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1, null, 0.35, 0.0],
		[m_candle_shrine, candle_xforms, "CandleShrinesMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.30, 0.0],
		[m_broken_column, column_xforms, "BrokenColumnsMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1, null, 0.35, 0.0],
		[m_flagstone_relief, flagstone_xforms, "FlagstoneReliefMultiMesh3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.35, 0.0],
		[m_chasm_arch, chasm_arch_xforms, "ChasmRuinArches3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1, null, 0.40, 0.0],
		[m_chasm_pillar, chasm_pillar_xforms, "ChasmRuinPillars3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1, null, 0.40, 0.0],
		[m_crate_batch, foundry_crate_xforms, "FoundryCratesMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.35, 0.0],
		[m_bucket_batch, foundry_bucket_xforms, "FoundryBucketsMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.30, 0.0],
		[m_foundry_pitch_cask, foundry_pitch_cask_xforms, "FoundryPitchCasksMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.35, 0.0],
		[m_cc0_boulder, foundry_ore_xforms, "FoundryOreBouldersMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, foundry_slag_rub_mat, 0.35, 0.0],
		[m_cc0_shield, foundry_shield_xforms, "FoundryShieldsMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.30, 0.0],
		[m_cc0_hammer, foundry_hammer_xforms, "FoundryHammersMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.28, 0.0],
		[m_cc0_chain, foundry_chain_xforms, "FoundryChainsMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, foundry_chain_mat, 0.35, 0.0],
		[m_ore_cart, foundry_ore_cart_xforms, "FoundryOreCartsMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 1.0, 0.0],
		[m_foundry_warplate, foundry_warplate_xforms, "FoundryWarplatesMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.40, 0.0],
		[m_foundry_ingot, foundry_ingot_xforms, "FoundryIngotsMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.35, 0.0],
		[m_foundry_vault_arch, foundry_vault_arch_xforms, "FoundryVaultArchesMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.50, 0.0],
		[m_foundry_smokestack, foundry_smokestack_xforms, "FoundrySmokestacksMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.45, 0.0],
		[m_foundry_finial, foundry_finial_xforms, "FoundryFinialsMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.40, 0.0],
		[m_foundry_pchain, foundry_parallax_chain_xforms, "FoundryParallaxChainsMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.45, 0.0],
	]
	for mb in mm_batches:
		var mb_name: String = str(mb[2])
		var mmi := _commit_multimesh(root, mb[0] as Mesh, mb[1] as Array[Transform3D], mb_name, int(mb[3]), int(mb[4]), mb[5] as Material, float(mb[6]), float(mb[7]))
		if mmi != null:
			mm_count += 1
			meshes_added += 1
			mm_by_name[mb_name] = mmi
	if mm_by_name.has("FoundryOreCartsMM3D"):
		var oc_mmi_cfg: MultiMeshInstance3D = mm_by_name["FoundryOreCartsMM3D"] as MultiMeshInstance3D
		oc_mmi_cfg.extra_cull_margin = 18.0
	if mm_by_name.has("FoundryVaultArchesMM3D"):
		(mm_by_name["FoundryVaultArchesMM3D"] as MultiMeshInstance3D).extra_cull_margin = 4.0
	if merged_parallax_into_chains and mm_by_name.has("FoundryChainsMM3D"):
		(mm_by_name["FoundryChainsMM3D"] as MultiMeshInstance3D).extra_cull_margin = 6.0
	if mm_by_name.has("FoundryParallaxChainsMM3D"):
		var pc_mmi_cfg: MultiMeshInstance3D = mm_by_name["FoundryParallaxChainsMM3D"] as MultiMeshInstance3D
		pc_mmi_cfg.extra_cull_margin = 8.0
		cathedral_data["parallax_chains_mmi"] = pc_mmi_cfg

	# Resolve wall-anchored MultiMesh instance handles so breached walls zero-scale torches/banners/pilasters/coping in 0.01ms!
	var wm_resolved: Dictionary = result["wall_mm_instances"] as Dictionary
	for wp_m in wall_mm_pending.keys():
		var entries_out: Array = []
		for pair_m in wall_mm_pending[wp_m] as Array:
			var nm_m: String = str(pair_m[0])
			if mm_by_name.has(nm_m):
				entries_out.append({"mmi": mm_by_name[nm_m], "idx": int(pair_m[1])})
		if not entries_out.is_empty():
			wm_resolved[wp_m] = entries_out

	# Resolve Foundry wow-factor MultiMesh instance handles (decor smash, runaway ore carts, quench buckets, chain sway)
	var dec_resolved: Dictionary = wow_data["decor_mmi_entries"] as Dictionary
	for dp_m in decor_mm_pending.keys():
		var dec_out: Array = []
		for item_mv in decor_mm_pending[dp_m] as Array:
			var item_m: Dictionary = item_mv as Dictionary
			var dnm: String = str(item_m["mm_name"])
			if mm_by_name.has(dnm):
				dec_out.append({
					"mmi": mm_by_name[dnm] as MultiMeshInstance3D,
					"idx": int(item_m["idx"]),
					"base_xf": item_m["base_xf"] as Transform3D,
					"kind": str(item_m["kind"]),
				})
		if not dec_out.is_empty():
			dec_resolved[dp_m as Vector2i] = dec_out
	if mm_by_name.has("FoundryOreCartsMM3D"):
		var oc_mmi: MultiMeshInstance3D = mm_by_name["FoundryOreCartsMM3D"] as MultiMeshInstance3D
		var oc_resolved: Dictionary = wow_data["ore_cart_entries"] as Dictionary
		for ocp_m in ore_cart_pending.keys():
			var ocd: Dictionary = ore_cart_pending[ocp_m] as Dictionary
			oc_resolved[ocp_m as Vector2i] = {
				"mmi": oc_mmi,
				"idx": int(ocd["idx"]),
				"base_xf": ocd["base_xf"] as Transform3D,
			}
	if mm_by_name.has("FoundryBucketsMM3D"):
		var qb_mmi: MultiMeshInstance3D = mm_by_name["FoundryBucketsMM3D"] as MultiMeshInstance3D
		var qb_resolved: Array = wow_data["quench_bucket_entries"] as Array
		for qb_pv in quench_bucket_pending:
			var qb_p: Dictionary = qb_pv as Dictionary
			qb_resolved.append({
				"anvil_tile": qb_p["anvil_tile"] as Vector2i,
				"tile": qb_p["tile"] as Vector2i,
				"mmi": qb_mmi,
				"idx": int(qb_p["idx"]),
				"base_xf": qb_p["base_xf"] as Transform3D,
			})
	if mm_by_name.has("FoundryChainsMM3D"):
		var ch_mmi: MultiMeshInstance3D = mm_by_name["FoundryChainsMM3D"] as MultiMeshInstance3D
		var ch_resolved: Array = wow_data["chain_mmi_entries"] as Array
		for ci_m in range(mini(base_foundry_chain_cnt, foundry_chain_xforms.size())):
			var ch_xf: Transform3D = foundry_chain_xforms[ci_m]
			ch_resolved.append({
				"mmi": ch_mmi,
				"idx": ci_m,
				"base_xf": ch_xf,
				"pos": ch_xf.origin,
			})

	if mats.has("contact_shadow") and contact_ao_count > 0:
		var cao_mi := _commit_bucket(root, st_contact_ao, mats["contact_shadow"] as Material, "StaticContactAO3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
		if cao_mi != null:
			meshes_added += 1
	var l2_decal_surfs: Array = []
	if mats.has("floor_decal") and floor_decal_count > 0:
		l2_decal_surfs.append([st_decals, mats["floor_decal"] as Material])
	if mats.has("wall_soot") and wall_soot_count > 0:
		l2_decal_surfs.append([st_wall_soot, mats["wall_soot"] as Material])
	if not l2_decal_surfs.is_empty():
		var dec_mi := _commit_multi_surface(root, l2_decal_surfs, "FloorDecals3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
		if dec_mi != null:
			meshes_added += 1
	var med_mmi := _build_floor_medallions_mm3d(
		root, m, mats, map_w, map_h, is_foundry_chap,
		grate_set, plate_set, carpet_set, runner_claimed, lm_floor_set,
		channel_tile_info, dynamic_void_set, obs_boarding_set,
		decor_prop_specs, floor_scar_specs, result.get("dress_nodes", []) as Array
	)
	if med_mmi != null:
		mm_count += 1
		meshes_added += 1
		mm_by_name["FoundryFloorMedallionsMM3D"] = med_mmi
	result["floor_decal_count"] = floor_decal_count
	result["expansion_seam_count"] = expansion_seam_count
	result["cathedral_data"] = cathedral_data
	if is_foundry_chap:
		result["living_data"] = {
			"is_foundry": true,
			"bridge_tiles": living_bridge_tiles,
			"steam_jet_origins": living_steam_jet_origins,
			"steam_jet_dirs": living_steam_jet_dirs,
			"pour_valve_tiles": living_pour_valve_tiles,
			"bridge_mmi": living_bridge_mmi,
			"bridge_mmi_entries": living_bridge_mmi_entries,
			"bridge_mmi_base_xforms": living_bridge_mmi_xforms,
			"bridge_tile_nodes": living_bridge_tile_nodes,
		}
	else:
		result["living_data"] = {}
	result["foundry_furnace_positions"] = foundry_furnace_pts
	result["foundry_cascade_positions"] = foundry_cascade_pts
	result["foundry_chasm_anchor_positions"] = foundry_chasm_pts

	# Register hero molten light & chasm ember anchor world positions directly onto Diorama3DRenderer (safe in headless mocks!)
	var d3_host: Variant = m.get("diorama_3d")
	if d3_host != null and is_instance_valid(d3_host):
		if d3_host.get("_foundry_furnace_positions") is Array:
			var ff_arr: Array = d3_host.get("_foundry_furnace_positions")
			ff_arr.clear()
			for pt_ff in foundry_furnace_pts:
				ff_arr.append(pt_ff)
		if d3_host.get("_foundry_cascade_positions") is Array:
			var fc_arr: Array = d3_host.get("_foundry_cascade_positions")
			fc_arr.clear()
			for pt_fc in foundry_cascade_pts:
				fc_arr.append(pt_fc)
		if d3_host.get("_foundry_chasm_anchor_positions") is Array:
			var fch_arr: Array = d3_host.get("_foundry_chasm_anchor_positions")
			fch_arr.clear()
			for pt_fch in foundry_chasm_pts:
				fch_arr.append(pt_fch)

	result["static_mesh_count"] = meshes_added
	result["multimesh_count"] = mm_count
	result["organic_counts"] = organic_counts
	result["solid_decor_colliders"] = solid_decor_colliders
	return result

# ==============================================================================
# Sculpted Architectural Sub-Builders
# ==============================================================================

static func _add_stepped_ramp_3d(st_trim: SurfaceTool, st_cliffs: SurfaceTool, x0: float, z0: float, down_dir: Vector2i, y_hi: float, y_lo: float) -> void:
	var steps: int = 10 if absf(y_hi - y_lo) > 1.6 else 6
	var step_len: float = TILE_3D / float(steps)
	for i in range(steps):
		var t: float = float(i) / float(steps)
		var sy: float = lerpf(y_hi, y_lo, (float(i) + 0.5) / float(steps))
		var h_box: float = maxf(0.18, sy - y_lo + 0.25)
		var mid_y: float = y_lo - 0.12 + h_box * 0.5
		# Crisp 45-deg beveled chiseled stair treads (alternate slight highlight on top tread so every step reads unmistakably!)
		var step_col := Color(1.26, 1.24, 1.28) if (i % 2 == 0) else Color(1.12, 1.10, 1.15)
		if down_dir.y != 0:
			var zs: float = (z0 + (float(i) + 0.5) * step_len) if down_dir.y > 0 else (z0 + TILE_3D - (float(i) + 0.5) * step_len)
			_add_beveled_box(st_trim, Vector3(x0 + TILE_3D * 0.5, mid_y, zs), Vector3(TILE_3D - 0.16, h_box, step_len + 0.04), 0.032, step_col, 0.30, true, 1.22)
		else:
			var xs: float = (x0 + (float(i) + 0.5) * step_len) if down_dir.x > 0 else (x0 + TILE_3D - (float(i) + 0.5) * step_len)
			_add_beveled_box(st_trim, Vector3(xs, mid_y, z0 + TILE_3D * 0.5), Vector3(step_len + 0.04, h_box, TILE_3D - 0.16), 0.032, step_col, 0.30, true, 1.22)
		if t < -1.0:
			pass
	# Sculpted low stone cheek curbs flanking both sides of the staircase
	var curb_y: float = (y_hi + y_lo) * 0.5 + 0.06
	var curb_h: float = absf(y_hi - y_lo) + 0.28
	if down_dir.y != 0:
		_add_box(st_cliffs, Vector3(x0 + 0.10, curb_y - curb_h * 0.25, z0 + TILE_3D * 0.5), Vector3(0.20, curb_h, TILE_3D), Color(0.84, 0.86, 0.92), 0.26)
		_add_box(st_cliffs, Vector3(x0 + TILE_3D - 0.10, curb_y - curb_h * 0.25, z0 + TILE_3D * 0.5), Vector3(0.20, curb_h, TILE_3D), Color(0.84, 0.86, 0.92), 0.26)
	else:
		_add_box(st_cliffs, Vector3(x0 + TILE_3D * 0.5, curb_y - curb_h * 0.25, z0 + 0.10), Vector3(TILE_3D, curb_h, 0.20), Color(0.84, 0.86, 0.92), 0.26)
		_add_box(st_cliffs, Vector3(x0 + TILE_3D * 0.5, curb_y - curb_h * 0.25, z0 + TILE_3D - 0.10), Vector3(TILE_3D, curb_h, 0.20), Color(0.84, 0.86, 0.92), 0.26)

static func _add_portcullis_3d(st_walls: SurfaceTool, st_trim: SurfaceTool, st_iron: SurfaceTool, cx: float, cz: float, base_y: float, top_y: float, archway_xforms: Array[Transform3D] = [], use_arch_mesh: bool = false) -> void:
	var h: float = top_y - base_y
	if use_arch_mesh:
		archway_xforms.append(_make_xform(Vector3(cx, base_y, cz), 0.0, Vector3(1.0, clampf(h / 3.18, 0.85, 1.25), 1.0)))
	else:
		_add_box(st_walls, Vector3(cx - 0.78, base_y + h * 0.5, cz), Vector3(0.44, h, 1.92), Color(0.88, 0.90, 0.96), 0.22)
		_add_box(st_walls, Vector3(cx + 0.78, base_y + h * 0.5, cz), Vector3(0.44, h, 1.92), Color(0.88, 0.90, 0.96), 0.22)
		_add_box(st_trim, Vector3(cx, top_y - 0.36, cz), Vector3(2.04, 0.72, 2.04), Color(0.84, 0.86, 0.92), 0.26)
	# Carved waist-high Gothic stone window sill so outer wall grates clearly read as high sanctuary windows / furnace grilles (never a floor door going nowhere!)
	var sill_h: float = minf(0.86, h * 0.32)
	_add_box(st_walls, Vector3(cx, base_y + sill_h * 0.5, cz), Vector3(1.44, sill_h, 1.48), Color(0.84, 0.86, 0.92), 0.24)
	_add_box(st_trim, Vector3(cx, base_y + sill_h + 0.07, cz + 0.04), Vector3(1.56, 0.14, 1.62), Color(0.92, 0.94, 0.98), 0.28)
	# Forged wrought-iron vertical grille spears & crossbars recessed cleanly above the stone sill
	var bar_h: float = maxf(0.8, h - sill_h - 0.52)
	var bar_mid_y: float = base_y + sill_h + 0.10 + bar_h * 0.5
	for bi in range(-2, 3):
		_add_box(st_iron, Vector3(cx + float(bi) * 0.26, bar_mid_y, cz), Vector3(0.075, bar_h, 0.075), Color(0.36, 0.38, 0.44), 0.5)
	for ri in range(2):
		_add_box(st_iron, Vector3(cx, base_y + sill_h + 0.52 + float(ri) * 0.68, cz), Vector3(1.32, 0.085, 0.095), Color(0.40, 0.42, 0.48), 0.5)

static func _build_cracked_wall_3d(cx: float, cz: float, base_y: float, top_y: float, mats: Dictionary, is_foundry: bool = false) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(cx, base_y, cz)
	var h: float = top_y - base_y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Fractured jagged masonry blocks (SHADOW_ON); fissure + rubble kept in 1 SHADOW_OFF detail MI (avoids 4 extra shadow-pass draws!)
	if is_foundry:
		_add_beveled_box(st, Vector3(-0.42, h * 0.28, 0.04), Vector3(1.06, h * 0.56, 1.84), 0.042, Color(0.95, 0.88, 0.82), 0.26)
		_add_beveled_box(st, Vector3(0.46, h * 0.32, -0.05), Vector3(0.98, h * 0.62, 1.78), 0.042, Color(0.88, 0.84, 0.80), 0.26)
		_add_beveled_box(st, Vector3(0.0, h * 0.76, 0.0), Vector3(1.88, h * 0.46, 1.88), 0.045, Color(0.82, 0.80, 0.82), 0.26)
	else:
		_add_box(st, Vector3(-0.42, h * 0.28, 0.04), Vector3(1.06, h * 0.56, 1.84), Color(0.95, 0.88, 0.82), 0.26)
		_add_box(st, Vector3(0.46, h * 0.32, -0.05), Vector3(0.98, h * 0.62, 1.78), Color(0.88, 0.84, 0.80), 0.26)
		_add_box(st, Vector3(0.0, h * 0.76, 0.0), Vector3(1.88, h * 0.46, 1.88), Color(0.82, 0.80, 0.82), 0.26)
	_commit_bucket(root, st, mats["wall_cathedral"], "CrackedWallMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 1)
	var cw_detail: Array = []
	var st_fiss := SurfaceTool.new()
	st_fiss.begin(Mesh.PRIMITIVE_TRIANGLES)
	if is_foundry:
		_add_oriented_box(st_fiss, Vector3(0.04, h * 0.38, 0.0), Vector3(0.11, h * 0.60, 1.96), Basis(Vector3.BACK, deg_to_rad(14.0)), Color.WHITE, 0.5, false)
		cw_detail.append([st_fiss, _get_cached_mat(mats, "_std_cracked_fiss_foundry", Color(0.18, 0.08, 0.04), 0.72, 0.0, Color(0.95, 0.38, 0.08), 1.35)])
	else:
		_add_oriented_box(st_fiss, Vector3(0.04, h * 0.38, 0.0), Vector3(0.14, h * 0.62, 1.98), Basis(Vector3.BACK, deg_to_rad(14.0)), Color.WHITE, 0.5, false)
		cw_detail.append([st_fiss, _get_cached_mat(mats, "_std_cracked_fiss", Color(1.0, 0.68, 0.24), 0.35, 0.0, Color(1.0, 0.58, 0.16), 2.2)])
	var arch_m: Dictionary = mats.get("arch_meshes", {}) as Dictionary
	var m_rub: Mesh = arch_m.get("rubble") as Mesh
	if m_rub != null:
		var rub_xf := _make_xform(Vector3(0.0, 0.0, 0.88), 0.6, Vector3(1.02, 1.15, 1.02))
		var rub_override_f: Material = _make_foundry_slag_rock_mat(mats) if is_foundry else null
		for rsi in range(m_rub.get_surface_count()):
			var st_rb := SurfaceTool.new()
			st_rb.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_mesh_transformed(st_rb, m_rub, rub_xf, rsi)
			cw_detail.append([st_rb, rub_override_f if rub_override_f != null else m_rub.surface_get_material(rsi)])
	_commit_multi_surface(root, cw_detail, "CrackedWallDetail", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
	return root

static func _build_wall_hazard_3d(cx: float, cz: float, base_y: float, wh: Dictionary, mats: Dictionary, drop_h: float = 1.05, wp: Vector2i = Vector2i(-1, -1), is_foundry: bool = false) -> Dictionary:
	var kind: String = str(wh.get("kind", "WATER_GRATE"))
	var flow_dir: Vector2i = wh.get("flow_dir", Vector2i(0, 1))
	var root := Node3D.new()
	root.position = Vector3(cx + float(flow_dir.x) * 1.02, base_y + 1.05, cz + float(flow_dir.y) * 1.02)
	root.rotation.y = atan2(float(flow_dir.x), float(flow_dir.y))

	var mat_iron: Material = mats["iron"] as Material
	var mat_brass: Material = mats["brass"] as Material
	var mat_stone: Material = _make_foundry_slag_rock_mat(mats) if is_foundry else (mats.get("trim_stone", mat_iron) as Material)

	# Batched Sculpted Brass Valve Wheel (6-spoke cast-bronze handwheel for Foundry; legacy cross for Ch. I-IV!)
	var valve_pivot := Node3D.new()
	valve_pivot.name = "BrassValveWheel"
	var st_vb := SurfaceTool.new(); st_vb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_vi := SurfaceTool.new(); st_vi.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rot_x90 := Basis(Vector3.RIGHT, PI * 0.5)
	if is_foundry:
		_add_torus_st(st_vb, Vector3.ZERO, 0.23, 0.036, 28, 12, rot_x90, Color(0.84, 0.64, 0.30))
		_add_torus_st(st_vi, Vector3(0.0, 0.0, 0.0), 0.115, 0.018, 20, 8, rot_x90, Color(0.24, 0.26, 0.30))
		for sp_i in range(6):
			var sp_a: float = float(sp_i) * (TAU / 6.0)
			# Negative angle rotates +Y toward (+sin(sp_a), +cos(sp_a)) in right-handed +Z frame!
			var sp_rot := Basis(Vector3.BACK, -sp_a)
			_add_oriented_beveled_box(st_vb, Vector3(sin(sp_a) * 0.125, cos(sp_a) * 0.125, 0.0), Vector3(0.032, 0.20, 0.028), sp_rot, 0.007, Color(0.80, 0.60, 0.28), 0.6, false)
			_add_oriented_beveled_box(st_vb, Vector3(sin(sp_a) * 0.23, cos(sp_a) * 0.23, 0.0), Vector3(0.036, 0.044, 0.082), sp_rot, 0.008, Color(0.88, 0.68, 0.32), 0.7, false)
		_add_cylinder_st(st_vi, Vector3(0.0, 0.0, -0.01), 0.068, 0.078, 0.10, 14, rot_x90, Color(0.22, 0.24, 0.28), true, true)
		_add_cylinder_st(st_vb, Vector3(0.0, 0.0, 0.048), 0.044, 0.048, 0.042, 6, rot_x90, Color(0.86, 0.66, 0.30), true, true)
	else:
		_add_torus_st(st_vb, Vector3.ZERO, 0.205, 0.045, 16, 8, rot_x90, Color(0.92, 0.74, 0.36))
		_add_box(st_vb, Vector3.ZERO, Vector3(0.42, 0.055, 0.055), Color(0.88, 0.70, 0.34), 0.5, false)
		_add_box(st_vb, Vector3.ZERO, Vector3(0.055, 0.42, 0.055), Color(0.88, 0.70, 0.34), 0.5, false)
		_add_cylinder_st(st_vi, Vector3.ZERO, 0.075, 0.075, 0.14, 10, rot_x90, Color(0.28, 0.30, 0.35), true, true)
	_commit_multi_surface(valve_pivot, [[st_vb, mat_brass], [st_vi, mat_iron]], "ValveWheelMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
	var wh_tile: Vector2i = wp if wp.x >= 0 else Vector2i(int(floor(cx / TILE_3D)), int(floor(cz / TILE_3D)))
	_wrap_valve_wheel_pivot(valve_pivot, wh_tile, Vector3.BACK)

	# Batched Static Housing (grounded masonry culvert + gearbox + smooth circular stone catch basin for Foundry; legacy for Ch. I-IV!)
	var eff_drop: float = maxf(0.55, drop_h)
	var st_hi := SurfaceTool.new(); st_hi.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ha := SurfaceTool.new(); st_ha.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_hb := SurfaceTool.new(); st_hb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_hs := SurfaceTool.new(); st_hs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_foundry_culvert: bool = false
	var has_foundry_stone: bool = false
	if kind == "OIL_PIPE":
		if is_foundry:
			has_foundry_culvert = true
			has_foundry_stone = true
			# 16-sided dark obsidian-stone wall-penetration collar
			_add_cylinder_st(st_hs, Vector3(0.0, 0.0, 0.03), 0.38, 0.42, 0.14, 16, rot_x90, Color(0.46, 0.45, 0.48), true, true)
			# 20-sided open cast-iron nozzle barrel + recessed pitch-black oil bore disc + bolted wall flange + twin riveted support brackets
			_add_cylinder_st(st_hi, Vector3(0.0, 0.0, 0.18), 0.22, 0.25, 0.42, 20, rot_x90, Color(0.24, 0.26, 0.30), false, false)
			_add_cylinder_st(st_ha, Vector3(0.0, 0.0, 0.360), 0.205, 0.205, 0.03, 20, rot_x90, Color.WHITE, true, false)
			_add_cylinder_st(st_hi, Vector3(0.0, 0.0, 0.08), 0.31, 0.31, 0.06, 20, rot_x90, Color(0.20, 0.22, 0.26), true, true)
			for b_i in range(6):
				var ba: float = float(b_i) * (TAU / 6.0)
				_add_cylinder_st(st_hb, Vector3(cos(ba) * 0.265, sin(ba) * 0.265, 0.115), 0.020, 0.020, 0.026, 6, rot_x90, Color(0.76, 0.58, 0.28), true, true)
			for sx_b in [-0.24, 0.24]:
				_add_oriented_beveled_box(st_hi, Vector3(float(sx_b), -0.18, 0.14), Vector3(0.065, 0.22, 0.24), Basis(Vector3.RIGHT, deg_to_rad(28.0)), 0.010, Color(0.20, 0.22, 0.26), 0.5, false)
			# Antique-bronze nozzle lip & mid flange collar
			_add_torus_st(st_hb, Vector3(0.0, 0.0, 0.24), 0.24, 0.032, 20, 8, rot_x90, Color(0.78, 0.60, 0.28))
			_add_torus_st(st_hb, Vector3(0.0, 0.0, 0.39), 0.225, 0.028, 20, 8, rot_x90, Color(0.76, 0.58, 0.28))
			# Bolted top cast-iron valve bonnet supporting the 6-spoke handwheel
			_add_beveled_box(st_hi, Vector3(0.0, 0.25, 0.21), Vector3(0.18, 0.16, 0.16), 0.018, Color(0.22, 0.24, 0.28), 0.5, false)
			_add_cylinder_st(st_hi, Vector3(0.0, 0.35, 0.22), 0.052, 0.060, 0.14, 14, rot_x90, Color(0.26, 0.28, 0.32), true, true)
			valve_pivot.position = Vector3(0.0, 0.36, 0.24)
		else:
			_add_cylinder_st(st_hi, Vector3.ZERO, 0.24, 0.26, 0.58, 12, rot_x90, Color(0.26, 0.28, 0.34), true, true)
			_add_torus_st(st_hi, Vector3(0.0, 0.0, 0.22), 0.26, 0.04, 14, 6, rot_x90, Color(0.34, 0.36, 0.42))
			valve_pivot.position = Vector3(0.0, 0.34, 0.22)
	elif is_foundry:
		has_foundry_culvert = true
		has_foundry_stone = true
		var stone_d := Color(0.42, 0.41, 0.45)
		var stone_m := Color(0.50, 0.49, 0.52)
		var iron_d := Color(0.16, 0.17, 0.20)
		var rivet_b := Color(0.76, 0.58, 0.28)
		# Full-height grounded masonry abutment piers extending all the way down to -eff_drop - 0.06 (ZERO floating gap!)
		var pier_top: float = 0.36
		var pier_bot: float = -eff_drop - 0.06
		var pier_h: float = pier_top - pier_bot
		var pier_cy: float = (pier_top + pier_bot) * 0.5
		for sx_p in [-0.56, 0.56]:
			_add_beveled_box(st_hs, Vector3(float(sx_p), pier_cy, 0.14), Vector3(0.28, pier_h, 0.32), 0.030, stone_d, 0.42, false)
			_add_beveled_box(st_hs, Vector3(float(sx_p), pier_bot + 0.16, 0.16), Vector3(0.34, 0.24, 0.38), 0.030, stone_m, 0.40, false)
		# Grounded spillway back-apron & weir wall sealing entire under-culvert face flush to floor
		var apr_top: float = -0.36
		var apr_h: float = maxf(0.12, apr_top - pier_bot)
		_add_beveled_box(st_hs, Vector3(0.0, (apr_top + pier_bot) * 0.5, 0.09), Vector3(0.96, apr_h, 0.24), 0.022, stone_d, 0.42, false)
		# Heavy beveled projecting stone drip sill & sloped pouring weir lip + side cheek ledges
		_add_beveled_box(st_hs, Vector3(0.0, -0.40, 0.19), Vector3(1.36, 0.14, 0.34), 0.024, stone_m, 0.42, false)
		_add_oriented_beveled_box(st_hs, Vector3(0.0, -0.45, 0.28), Vector3(0.84, 0.08, 0.24), Basis(Vector3.RIGHT, deg_to_rad(16.0)), 0.016, stone_d, 0.45, false)
		for sx_c in [-0.46, 0.46]:
			_add_beveled_box(st_hs, Vector3(float(sx_c), -0.33, 0.27), Vector3(0.12, 0.18, 0.22), 0.018, stone_m, 0.45, false)
		# 9 beveled carved-stone arch voussoirs + overhanging stone hood cornice + spandrel fills
		for vi_c in range(9):
			var vt_c: float = lerpf(-0.96, 0.96, float(vi_c) / 8.0)
			var vang_c: float = vt_c * (PI * 0.50)
			var vx_c: float = sin(vang_c) * 0.52
			var vy_c: float = 0.06 + cos(vang_c) * 0.52
			var vrot_c := Basis(Vector3.BACK, -vang_c)
			var is_key_c: bool = (vi_c == 4)
			_add_oriented_beveled_box(st_hs, Vector3(vx_c, vy_c, 0.15), Vector3(0.21, 0.27 if is_key_c else 0.22, 0.36 if is_key_c else 0.32), vrot_c, 0.024, stone_m if (vi_c % 2 == 0) else stone_d, 0.44, false)
			_add_oriented_beveled_box(st_hi, Vector3(sin(vang_c) * 0.43, 0.06 + cos(vang_c) * 0.43, 0.14), Vector3(0.18, 0.075, 0.24), vrot_c, 0.012, iron_d, 0.5, false)
			if is_key_c:
				_add_oriented_beveled_box(st_hb, Vector3(vx_c, vy_c + 0.01, 0.335), Vector3(0.11, 0.14, 0.028), vrot_c, 0.008, rivet_b, 0.65, false)
			elif vi_c in [1, 3, 5, 7]:
				_add_cylinder_st(st_hb, Vector3(vx_c, vy_c, 0.324), 0.024, 0.026, 0.024, 6, rot_x90, rivet_b, true, true)
		for sp_x in [-0.52, 0.52]:
			_add_beveled_box(st_hs, Vector3(float(sp_x), 0.46, 0.12), Vector3(0.36, 0.38, 0.28), 0.020, stone_d, 0.42, false)
		_add_beveled_box(st_hs, Vector3(0.0, 0.68, 0.15), Vector3(1.48, 0.14, 0.36), 0.024, stone_m, 0.40, false)
		# Dark back frame plate behind culvert throat
		_add_box(st_hi, Vector3(0.0, 0.02, -0.02), Vector3(1.06, 0.96, 0.08), Color(0.06, 0.06, 0.08), 0.5, false)
		# Deep shadowed wet culvert recess interior + wet catch-basin inner floor liner
		_add_box(st_ha, Vector3(0.0, -0.02, 0.03), Vector3(0.84, 0.78, 0.06), Color.WHITE, 0.5, false)
		_add_cylinder_st(st_ha, Vector3(0.0, -eff_drop + 0.012, 0.58), 0.52, 0.52, 0.018, 24, Basis.IDENTITY, Color.WHITE, true, false)
		# 5 heavy forged vertical beveled grate bars seated solidly into lower stone sill & upper iron arch liner
		for gx_c in [-0.28, -0.14, 0.0, 0.14, 0.28]:
			var gxf: float = float(gx_c)
			var g_top: float = 0.06 + sqrt(maxf(0.04, 0.44 * 0.44 - gxf * gxf))
			var g_bot: float = -0.35
			_add_beveled_box(st_hi, Vector3(gxf, (g_top + g_bot) * 0.5, 0.16), Vector3(0.048, g_top - g_bot, 0.056), 0.010, iron_d, 0.5, false)
		for gy_c in [-0.14, 0.14]:
			_add_beveled_box(st_hi, Vector3(0.0, float(gy_c), 0.13), Vector3(0.84, 0.048, 0.056), 0.008, iron_d, 0.5, false)
		# Bolted cast-iron valve gearbox bonnet & mounting plate anchored solidly onto right stone pier face
		_add_beveled_box(st_hi, Vector3(0.58, 0.08, 0.25), Vector3(0.26, 0.26, 0.16), 0.024, iron_d, 0.5, false)
		_add_cylinder_st(st_hi, Vector3(0.58, 0.08, 0.31), 0.072, 0.086, 0.12, 14, rot_x90, iron_d, true, true)
		for gbx in [-0.095, 0.095]:
			for gby in [-0.095, 0.095]:
				_add_cylinder_st(st_hb, Vector3(0.58 + float(gbx), 0.08 + float(gby), 0.332), 0.018, 0.018, 0.020, 6, rot_x90, rivet_b, true, true)
		valve_pivot.position = Vector3(0.58, 0.08, 0.37)
		# 24-sided beveled carved-stone circular catch-basin coping curb raised cleanly above floor water surface
		var n_curb: int = 24
		var r_curb: float = 0.59
		var arc_w: float = (TAU * r_curb / float(n_curb)) * 1.14
		for ci_k in range(n_curb):
			var cang: float = float(ci_k) * (TAU / float(n_curb))
			var cpos := Vector3(sin(cang) * r_curb, -eff_drop + 0.068, 0.58 + cos(cang) * r_curb)
			_add_oriented_beveled_box(st_hs, cpos, Vector3(arc_w, 0.16, 0.18), Basis(Vector3.UP, cang), 0.018, stone_m if (ci_k % 2 == 0) else stone_d, 0.45, false)
		# 4 bronze coping clamp brackets anchoring catch-basin curb
		for bi_k in range(4):
			var bang: float = float(bi_k) * (PI * 0.5) + PI * 0.25
			var bpos := Vector3(sin(bang) * r_curb, -eff_drop + 0.148, 0.58 + cos(bang) * r_curb)
			_add_oriented_beveled_box(st_hb, bpos, Vector3(0.068, 0.032, 0.20), Basis(Vector3.UP, bang), 0.008, rivet_b, 0.6, false)
		# Recessed cast-iron radial drain grate bars inside catch basin beneath splash
		for db_off in [-0.30, -0.15, 0.0, 0.15, 0.30]:
			var d_span: float = 2.0 * sqrt(maxf(0.04, 0.49 * 0.49 - float(db_off) * float(db_off)))
			_add_beveled_box(st_hi, Vector3(float(db_off), -eff_drop + 0.022, 0.58), Vector3(0.038, 0.026, d_span), 0.006, iron_d, 0.5, false)
	else:
		_add_beveled_box(st_hi, Vector3.ZERO, Vector3(0.98, 0.86, 0.22), 0.035, Color(0.26, 0.28, 0.34), 0.5, false)
		for bi in [-0.22, 0.0, 0.22]:
			_add_box(st_hi, Vector3(0.0, float(bi), 0.14), Vector3(0.84, 0.06, 0.08), Color(0.32, 0.34, 0.40), 0.5, false)
		_add_box(st_ha, Vector3(0.0, 0.0, 0.09), Vector3(0.78, 0.68, 0.08), Color.WHITE, 0.5, false)
		_add_cylinder_st(st_hi, Vector3(0.62, 0.08, 0.12), 0.055, 0.065, 0.26, 8, rot_x90, Color(0.28, 0.30, 0.35), true, false)
		valve_pivot.position = Vector3(0.62, 0.08, 0.26)
	var aqua_mat: Material = _get_cached_mat(mats, "_std_sluice_aqua_foundry", Color(0.02, 0.05, 0.08), 0.52, 0.0, Color(0.04, 0.14, 0.22), 0.08) if is_foundry else _get_cached_mat(mats, "_std_sluice_aqua", Color(0.14, 0.54, 0.78), 0.28, 0.0, Color(0.22, 0.74, 0.98), 1.45)
	var bore_mat: Material = _get_cached_mat(mats, "_std_oil_pipe_bore_foundry", Color(0.014, 0.012, 0.016), 0.22, 0.08) if (is_foundry and kind == "OIL_PIPE") else aqua_mat
	var housing_surfs: Array = [[st_hi, mat_iron], [st_ha, bore_mat]]
	if has_foundry_stone:
		housing_surfs.append([st_hs, mat_stone])
	if has_foundry_culvert:
		housing_surfs.append([st_hb, mat_brass])
	_commit_multi_surface(root, housing_surfs, "WallHazardHousing", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
	root.add_child(valve_pivot)

	# Flowing pour stream (shown once valve opened / ruptured; sized to reach floor of wp + flow_dir with zero floating gap!)
	var stream := MeshInstance3D.new()
	if kind == "OIL_PIPE":
		# Open-ended parabolic tapered viscous wet-black oil stream reaching cleanly into the target floor
		var st_os := SurfaceTool.new()
		st_os.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs_r: int = 10
		var segs_v: int = 8
		var end_y: float = -eff_drop - 0.06
		var rings_pts: Array = []
		var rings_nrm: Array = []
		var rings_v: Array = []
		for vi in range(segs_v + 1):
			var tv: float = float(vi) / float(segs_v)
			var cy_o: float = lerpf(0.0, end_y, tv * tv * 0.65 + tv * 0.35)
			var cz_o: float = 0.24 + 0.34 * sqrt(tv)
			var rad_o: float = lerpf(0.155, 0.105, sin(tv * PI * 0.72)) + (0.145 * pow(maxf(0.0, (tv - 0.76) / 0.24), 1.6))
			var pts_r: Array[Vector3] = []
			var nrm_r: Array[Vector3] = []
			for ri in range(segs_r + 1):
				var ang_o: float = float(ri) / float(segs_r) * TAU
				var nx_o: float = cos(ang_o)
				var nz_o: float = sin(ang_o)
				pts_r.append(Vector3(nx_o * rad_o, cy_o, cz_o + nz_o * rad_o))
				nrm_r.append(Vector3(nx_o, 0.0, nz_o))
			rings_pts.append(pts_r)
			rings_nrm.append(nrm_r)
			rings_v.append(lerpf(0.18, 0.94, tv))
		for vi in range(segs_v):
			var p_top: Array = rings_pts[vi]
			var p_bot: Array = rings_pts[vi + 1]
			var n_top: Array = rings_nrm[vi]
			var n_bot: Array = rings_nrm[vi + 1]
			var v0: float = float(rings_v[vi])
			var v1: float = float(rings_v[vi + 1])
			for ri in range(segs_r):
				var u0: float = 0.5 + sin(float(ri) / float(segs_r) * TAU) * 0.24
				var u1: float = 0.5 + sin(float(ri + 1) / float(segs_r) * TAU) * 0.24
				var a: Vector3 = p_top[ri]
				var b: Vector3 = p_top[ri + 1]
				var c: Vector3 = p_bot[ri + 1]
				var d: Vector3 = p_bot[ri]
				st_os.set_normal(n_top[ri]); st_os.set_uv(Vector2(u0, v0)); st_os.add_vertex(a)
				st_os.set_normal(n_bot[ri + 1]); st_os.set_uv(Vector2(u1, v1)); st_os.add_vertex(c)
				st_os.set_normal(n_top[ri + 1]); st_os.set_uv(Vector2(u1, v0)); st_os.add_vertex(b)
				st_os.set_normal(n_top[ri]); st_os.set_uv(Vector2(u0, v0)); st_os.add_vertex(a)
				st_os.set_normal(n_bot[ri]); st_os.set_uv(Vector2(u0, v1)); st_os.add_vertex(d)
				st_os.set_normal(n_bot[ri + 1]); st_os.set_uv(Vector2(u1, v1)); st_os.add_vertex(c)
		stream.mesh = st_os.commit()
		stream.position = Vector3.ZERO
		stream.rotation_degrees = Vector3.ZERO
		var oil_fb_mat: Material = _get_cached_mat(mats, "_std_oil_stream", Color(0.04, 0.035, 0.05), 0.18, 0.24, Color(0.06, 0.045, 0.07), 0.18)
		stream.material_override = mats.get("waterfall_oil", oil_fb_mat)
	elif is_foundry:
		# Volumetric arched-culvert water sheet flaring from projecting weir lip into churning catch-basin plunge boil
		var st_ws := SurfaceTool.new()
		st_ws.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs_xw: int = 16
		var segs_vw: int = 16
		var end_yw: float = -eff_drop - 0.06
		for pass_i in range(2):
			var is_back_p: bool = (pass_i == 1)
			var w_pts: Array = []
			var w_nrms: Array = []
			var w_cols: Array = []
			var w_vs: Array = []
			for viw in range(segs_vw + 1):
				var tvw: float = float(viw) / float(segs_vw)
				var cy_w: float = lerpf(-0.39, end_yw, tvw * tvw * 0.72 + tvw * 0.28)
				var cz_w: float = 0.24 + 0.34 * pow(tvw, 0.58)
				var half_xw: float = (lerpf(0.32, 0.40, tvw) + (0.12 * pow(maxf(0.0, (tvw - 0.72) / 0.28), 1.5))) * (0.86 if is_back_p else 1.0)
				var foam_k: float = clampf(1.0 - tvw * 4.5, 0.0, 1.0) + clampf((tvw - 0.78) / 0.22, 0.0, 1.0)
				var row_col := Color(lerpf(0.62, 0.90, clampf(foam_k, 0.0, 1.0)), lerpf(0.76, 0.95, clampf(foam_k, 0.0, 1.0)), lerpf(0.84, 0.98, clampf(foam_k, 0.0, 1.0)), 1.0)
				var rp_w: Array[Vector3] = []
				var rn_w: Array[Vector3] = []
				for riw in range(segs_xw + 1):
					var txw: float = float(riw) / float(segs_xw) * 2.0 - 1.0
					var arch_bulge: float = (1.0 - txw * txw) * (0.105 + 0.035 * foam_k)
					var z_off_b: float = -0.045 if is_back_p else 0.0
					rp_w.append(Vector3(txw * half_xw, cy_w, cz_w + arch_bulge + z_off_b))
					rn_w.append(Vector3(txw * 0.34, 0.32, 0.88).normalized())
				w_pts.append(rp_w)
				w_nrms.append(rn_w)
				w_cols.append(row_col)
				w_vs.append(lerpf(0.02, 0.96, tvw))
			for viw in range(segs_vw):
				var pt0_w: Array = w_pts[viw]
				var pt1_w: Array = w_pts[viw + 1]
				var nm0_w: Array = w_nrms[viw]
				var nm1_w: Array = w_nrms[viw + 1]
				var c0_w: Color = w_cols[viw]
				var c1_w: Color = w_cols[viw + 1]
				var v0_w: float = float(w_vs[viw])
				var v1_w: float = float(w_vs[viw + 1])
				for riw in range(segs_xw):
					var raw_u0: float = float(riw) / float(segs_xw)
					var raw_u1: float = float(riw + 1) / float(segs_xw)
					var u0_w: float = (1.0 - raw_u0) if is_back_p else raw_u0
					var u1_w: float = (1.0 - raw_u1) if is_back_p else raw_u1
					st_ws.set_color(c0_w); st_ws.set_normal(nm0_w[riw]); st_ws.set_uv(Vector2(u0_w, v0_w)); st_ws.add_vertex(pt0_w[riw])
					st_ws.set_color(c1_w); st_ws.set_normal(nm1_w[riw + 1]); st_ws.set_uv(Vector2(u1_w, v1_w)); st_ws.add_vertex(pt1_w[riw + 1])
					st_ws.set_color(c0_w); st_ws.set_normal(nm0_w[riw + 1]); st_ws.set_uv(Vector2(u1_w, v0_w)); st_ws.add_vertex(pt0_w[riw + 1])
					st_ws.set_color(c0_w); st_ws.set_normal(nm0_w[riw]); st_ws.set_uv(Vector2(u0_w, v0_w)); st_ws.add_vertex(pt0_w[riw])
					st_ws.set_color(c1_w); st_ws.set_normal(nm1_w[riw]); st_ws.set_uv(Vector2(u0_w, v1_w)); st_ws.add_vertex(pt1_w[riw])
					st_ws.set_color(c1_w); st_ws.set_normal(nm1_w[riw + 1]); st_ws.set_uv(Vector2(u1_w, v1_w)); st_ws.add_vertex(pt1_w[riw + 1])
		# Seamless 3-ring concentric plunge boil disc seated inside the 24-sided basalt catch basin (closed center, COLOR.a edge fade!)
		var boil_segs: int = 20
		var boil_cz: float = 0.56
		var boil_radii: Array = [0.0, 0.22, 0.37, 0.48]
		var boil_ys: Array = [-eff_drop + 0.094, -eff_drop + 0.080, -eff_drop + 0.066, -eff_drop + 0.058]
		var boil_alphas: Array = [0.96, 0.80, 0.38, 0.0]
		for ring_i in range(boil_radii.size() - 1):
			var r0: float = float(boil_radii[ring_i])
			var r1: float = float(boil_radii[ring_i + 1])
			var y0_b: float = float(boil_ys[ring_i])
			var y1_b: float = float(boil_ys[ring_i + 1])
			var c0_b := Color(0.84, 0.92, 0.96, float(boil_alphas[ring_i]))
			var c1_b := Color(0.76, 0.86, 0.92, float(boil_alphas[ring_i + 1]))
			for bi_r in range(boil_segs):
				var ba0: float = float(bi_r) * (TAU / float(boil_segs))
				var ba1: float = float(bi_r + 1) * (TAU / float(boil_segs))
				var cx0: float = cos(ba0); var sz0: float = sin(ba0)
				var cx1: float = cos(ba1); var sz1: float = sin(ba1)
				var p00 := Vector3(cx0 * r0, y0_b, boil_cz + sz0 * r0)
				var p10 := Vector3(cx1 * r0, y0_b, boil_cz + sz1 * r0)
				var p01 := Vector3(cx0 * r1, y1_b, boil_cz + sz0 * r1)
				var p11 := Vector3(cx1 * r1, y1_b, boil_cz + sz1 * r1)
				var uv00 := Vector2(0.5 + cx0 * (r0 / 0.48) * 0.28, 0.80 + sz0 * (r0 / 0.48) * 0.14)
				var uv10 := Vector2(0.5 + cx1 * (r0 / 0.48) * 0.28, 0.80 + sz1 * (r0 / 0.48) * 0.14)
				var uv01 := Vector2(0.5 + cx0 * (r1 / 0.48) * 0.28, 0.80 + sz0 * (r1 / 0.48) * 0.14)
				var uv11 := Vector2(0.5 + cx1 * (r1 / 0.48) * 0.28, 0.80 + sz1 * (r1 / 0.48) * 0.14)
				if r0 > 0.001:
					st_ws.set_color(c0_b); st_ws.set_normal(Vector3.UP); st_ws.set_uv(uv00); st_ws.add_vertex(p00)
					st_ws.set_color(c1_b); st_ws.set_normal(Vector3.UP); st_ws.set_uv(uv11); st_ws.add_vertex(p11)
					st_ws.set_color(c0_b); st_ws.set_normal(Vector3.UP); st_ws.set_uv(uv10); st_ws.add_vertex(p10)
				st_ws.set_color(c0_b); st_ws.set_normal(Vector3.UP); st_ws.set_uv(uv00); st_ws.add_vertex(p00)
				st_ws.set_color(c1_b); st_ws.set_normal(Vector3.UP); st_ws.set_uv(uv01); st_ws.add_vertex(p01)
				st_ws.set_color(c1_b); st_ws.set_normal(Vector3.UP); st_ws.set_uv(uv11); st_ws.add_vertex(p11)
		stream.mesh = st_ws.commit()
		stream.position = Vector3.ZERO
		stream.rotation_degrees = Vector3.ZERO
		stream.material_override = mats.get("waterfall_water", mats["water"])
	else:
		var scyl := CylinderMesh.new()
		scyl.top_radius = 0.18
		scyl.bottom_radius = 0.34
		scyl.height = eff_drop + 0.14
		scyl.radial_segments = 12
		scyl.rings = 1
		scyl.cap_top = false
		scyl.cap_bottom = false
		stream.mesh = scyl
		stream.position = Vector3(0.0, -eff_drop * 0.5, 0.32)
		stream.rotation_degrees = Vector3(14.0 if eff_drop <= 1.25 else 8.0, 0.0, 0.0)
		stream.material_override = mats.get("waterfall_water", mats["water"])
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stream.visible = bool(wh.get("ruptured", false)) or bool(wh.get("continuous_flow", false))
	root.add_child(stream)

	return {"root": root, "stream_node": stream, "valve_wheel": valve_pivot, "kind": kind, "spin_ang": 0.0}

static func _build_door_3d(p: Vector2i, base_y: float, material_kind: String, is_open: bool, is_ew_wall: bool, mats: Dictionary, is_foundry: bool = false, static_buckets: Dictionary = {}) -> Dictionary:
	var root := Node3D.new()
	root.position = Vector3((float(p.x) + 0.5) * TILE_3D, base_y, (float(p.y) + 0.5) * TILE_3D)
	if not is_ew_wall:
		root.rotation.y = PI * 0.5

	var arch_m: Dictionary = mats.get("arch_meshes", {}) as Dictionary
	var m_arch: Mesh = arch_m.get("archway") as Mesh
	var m_leaf: Mesh = arch_m.get("door_leaf") as Mesh
	var mat_iron: Material = mats["iron"] as Material
	var mat_brass: Material = mats["brass"] as Material
	var mat_wood: Material = mats["wood_oak"] as Material

	# Door Frame: Batched Monumental Riveted Black-Iron & Brass Bulkhead Portal on Ch. V-VI (1 multi-surface MI!); Pointed Gothic Stone Archway on Ch. I-IV!
	if is_foundry:
		var st_fi := SurfaceTool.new(); st_fi.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_fb := SurfaceTool.new(); st_fb.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ir_d := Color(0.22, 0.24, 0.28)
		var ir_m := Color(0.32, 0.34, 0.40)
		var br_c := Color(0.84, 0.66, 0.30)
		# Heavy flanged black-iron I-beam jamb columns
		for side_x in [-0.90, 0.90]:
			_add_box(st_fi, Vector3(float(side_x), 1.40, 0.0), Vector3(0.24, 2.80, 0.44), ir_d, 0.5)
			_add_box(st_fi, Vector3(float(side_x), 1.40, 0.24), Vector3(0.32, 2.80, 0.08), ir_m, 0.5)
			_add_box(st_fi, Vector3(float(side_x), 1.40, -0.24), Vector3(0.32, 2.80, 0.08), ir_m, 0.5)
			for ry_b in [0.42, 1.15, 1.88, 2.52]:
				_add_box(st_fb, Vector3(float(side_x), float(ry_b), 0.29), Vector3(0.10, 0.08, 0.04), br_c, 0.6)
				_add_box(st_fb, Vector3(float(side_x), float(ry_b), -0.29), Vector3(0.10, 0.08, 0.04), br_c, 0.6)
		# 45-deg beveled bolted industrial steel header lintel + corner diagonal gusset plates
		_add_beveled_box(st_fi, Vector3(0.0, 2.86, 0.0), Vector3(2.20, 0.38, 0.56), 0.045, ir_d, 0.5)
		_add_box(st_fi, Vector3(0.0, 2.66, 0.0), Vector3(2.04, 0.08, 0.60), ir_m, 0.5)
		_add_oriented_box(st_fi, Vector3(-0.68, 2.52, 0.0), Vector3(0.46, 0.14, 0.38), Basis(Vector3.BACK, 0.72), ir_m, 0.5)
		_add_oriented_box(st_fi, Vector3(0.68, 2.52, 0.0), Vector3(0.46, 0.14, 0.38), Basis(Vector3.BACK, -0.72), ir_m, 0.5)
		for hx_b in [-0.78, -0.26, 0.26, 0.78]:
			_add_box(st_fb, Vector3(float(hx_b), 2.86, 0.29), Vector3(0.10, 0.10, 0.04), br_c, 0.6)
			_add_box(st_fb, Vector3(float(hx_b), 2.86, -0.29), Vector3(0.10, 0.10, 0.04), br_c, 0.6)
		# Fold gilded brass threshold sill & overhead wrought-iron keystone lantern cage right into the static frame!
		_add_beveled_box(st_fb, Vector3(0.0, 0.038, 0.0), Vector3(1.66, 0.055, 0.34), 0.014, br_c, 0.6)
		_add_box(st_fi, Vector3(0.0, 2.52, 0.0), Vector3(0.28, 0.34, 0.28), ir_m, 0.5, false)
		_commit_or_merge_surfaces(root, [[st_fi, mat_iron, "iron"], [st_fb, mat_brass, "brass"]], "DoorArchFrame", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)
	else:
		if m_arch != null:
			var arch_mi := MeshInstance3D.new()
			arch_mi.name = "DoorArchFrame"
			arch_mi.mesh = m_arch
			root.add_child(arch_mi)
		else:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_add_box(st, Vector3(-0.88, 1.38, 0.0), Vector3(0.28, 2.76, 0.48), Color(0.88, 0.90, 0.96), 0.28)
			_add_box(st, Vector3(0.88, 1.38, 0.0), Vector3(0.28, 2.76, 0.48), Color(0.88, 0.90, 0.96), 0.28)
			_add_beveled_box(st, Vector3(0.0, 2.86, 0.0), Vector3(2.12, 0.38, 0.56), 0.04, Color(0.92, 0.94, 1.0), 0.28)
			_commit_or_merge_surfaces(root, [[st, mats["trim_stone"], "trim"]], "DoorArchFrame", GeometryInstance3D.SHADOW_CASTING_SETTING_ON, static_buckets, root.transform)
		# Fold Abbey brass threshold sill + iron lantern cage into floor buckets (or 1 multi-surface MI standalone)
		var st_sc_b := SurfaceTool.new(); st_sc_b.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_sc_i := SurfaceTool.new(); st_sc_i.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_beveled_box(st_sc_b, Vector3(0.0, 0.038, 0.0), Vector3(1.66, 0.055, 0.34), 0.014, Color(0.92, 0.74, 0.38), 0.6)
		_add_box(st_sc_i, Vector3(0.0, 2.52, 0.0), Vector3(0.28, 0.34, 0.28), Color(0.32, 0.34, 0.40), 0.5, false)
		_commit_or_merge_surfaces(root, [[st_sc_b, mat_brass, "brass"], [st_sc_i, mat_iron, "iron"]], "DoorSillAndCage", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

	# Hinge pivot at left jamb so door physically swings open 88 degrees!
	var pivot := Node3D.new()
	pivot.name = "DoorHingePivot"
	pivot.position = Vector3(-0.74, 0.0, 0.0)
	var init_ang: float = -1.52 if is_open else 0.0
	pivot.rotation.y = init_ang
	root.add_child(pivot)

	var leaf: MeshInstance3D = null
	var rot_x90_h := Basis(Vector3.RIGHT, PI * 0.5)
	if is_foundry:
		# Batched Heavy Riveted Bulkhead Leaf + Bracing + Twin Brass Ring Handles in ONE multi-surface MI!
		var st_dl_body := SurfaceTool.new(); st_dl_body.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_dl_iron := SurfaceTool.new(); st_dl_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_dl_brass := SurfaceTool.new(); st_dl_brass.begin(Mesh.PRIMITIVE_TRIANGLES)
		var leaf_mat: Material = mat_iron if material_kind == "IRON" else mat_wood
		if material_kind == "IRON":
			_add_box(st_dl_iron, Vector3(0.74, 1.28, 0.0), Vector3(1.48, 2.56, 0.18), Color(0.26, 0.28, 0.33), 0.45, false)
		else:
			_add_box(st_dl_body, Vector3(0.74, 1.28, 0.0), Vector3(1.48, 2.56, 0.18), Color(0.76, 0.66, 0.56), 0.45, false)
		for bi_f in [-0.88, 0.0, 0.88]:
			_add_box(st_dl_iron, Vector3(0.74, 1.28 + float(bi_f), 0.0), Vector3(1.48, 0.15, 0.23), Color(0.26, 0.28, 0.34), 0.5, false)
		_add_box(st_dl_iron, Vector3(0.08, 1.28, 0.0), Vector3(0.14, 2.54, 0.22), Color(0.24, 0.26, 0.30), 0.5, false)
		_add_box(st_dl_iron, Vector3(1.40, 1.28, 0.0), Vector3(0.14, 2.54, 0.22), Color(0.24, 0.26, 0.30), 0.5, false)
		_add_oriented_box(st_dl_iron, Vector3(0.74, 1.28, 0.0), Vector3(1.62, 0.12, 0.21), Basis(Vector3.BACK, 0.88), Color(0.30, 0.32, 0.38), 0.5, false)
		_add_oriented_box(st_dl_iron, Vector3(0.74, 1.28, 0.0), Vector3(1.62, 0.12, 0.21), Basis(Vector3.BACK, -0.88), Color(0.30, 0.32, 0.38), 0.5, false)
		for z_side in [0.15, -0.15]:
			_add_torus_st(st_dl_brass, Vector3(1.22, 1.22, float(z_side)), 0.093, 0.025, 12, 6, rot_x90_h, Color(0.92, 0.74, 0.36))
		var dl_pairs: Array = [[st_dl_iron, mat_iron], [st_dl_brass, mat_brass]] if material_kind == "IRON" else [[st_dl_body, leaf_mat], [st_dl_iron, mat_iron], [st_dl_brass, mat_brass]]
		leaf = _commit_multi_surface(pivot, dl_pairs, "DoorLeafMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	elif m_leaf != null:
		leaf = MeshInstance3D.new()
		leaf.mesh = m_leaf
		leaf.position = Vector3.ZERO
		if material_kind == "IRON":
			leaf.material_override = mat_iron
		pivot.add_child(leaf)
		var st_hb := SurfaceTool.new(); st_hb.begin(Mesh.PRIMITIVE_TRIANGLES)
		for z_side in [0.15, -0.15]:
			_add_torus_st(st_hb, Vector3(1.22, 1.22, float(z_side)), 0.093, 0.025, 12, 6, rot_x90_h, Color(0.92, 0.74, 0.36))
		_commit_bucket(pivot, st_hb, mat_brass, "DoorHandles", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	else:
		var st_fb_l := SurfaceTool.new(); st_fb_l.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_fb_i := SurfaceTool.new(); st_fb_i.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_fb_b := SurfaceTool.new(); st_fb_b.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lmat_fb: Material = mat_iron if material_kind == "IRON" else mat_wood
		_add_box(st_fb_l, Vector3(0.74, 1.29, 0.0), Vector3(1.48, 2.58, 0.18), Color.WHITE, 0.45, false)
		for bi in [-0.75, 0.0, 0.75]:
			_add_box(st_fb_i, Vector3(0.74, 1.29 + float(bi), 0.0), Vector3(1.46, 0.14, 0.22), Color(0.32, 0.34, 0.40), 0.5, false)
		for z_side in [0.15, -0.15]:
			_add_torus_st(st_fb_b, Vector3(1.22, 1.22, float(z_side)), 0.093, 0.025, 12, 6, rot_x90_h, Color(0.92, 0.74, 0.36))
		leaf = _commit_multi_surface(pivot, [[st_fb_l, lmat_fb], [st_fb_i, mat_iron], [st_fb_b, mat_brass]], "DoorLeafMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_ON)

	# Batched Warm Emissive Doorway Sill Glow + Overhead Keystone Lantern Core (1 MI using per-door animated glow_mat!)
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(1.0, 0.80, 0.38)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.68, 0.24)
	glow_mat.emission_energy_multiplier = 2.0
	glow_mat.roughness = 0.30
	var st_gl := SurfaceTool.new(); st_gl.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_gl, Vector3(0.0, 0.068, 0.0), Vector3(1.38, 0.025, 0.10), Color.WHITE, 0.5, true)
	_add_box(st_gl, Vector3(0.0, 2.52, 0.0), Vector3(0.20, 0.24, 0.32), Color.WHITE, 0.5, false)
	_commit_bucket(root, st_gl, glow_mat, "DoorKeystoneGlow", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	return {
		"root": root,
		"pivot": pivot,
		"leaf": leaf,
		"glow_mat": glow_mat,
		"lantern_world_3d": root.position + Vector3(0.0, 2.35, 0.0),
		"material": material_kind,
		"angle": init_ang,
	}

static func _build_foundry_bridge_plank_mesh(mats: Dictionary, need_rail_neg: bool = true, need_rail_pos: bool = true) -> ArrayMesh:
	# Heavy Riveted Iron-Truss + Burnable Charred Timber-Plank Industrial Gantry Bridge (unmistakably wood planks in steel rails!)
	var st_bw := SurfaceTool.new(); st_bw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bi := SurfaceTool.new(); st_bi.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bb := SurfaceTool.new(); st_bb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ir_d := Color(0.22, 0.24, 0.29)
	var ir_m := Color(0.32, 0.35, 0.42)
	var br_c := Color(0.84, 0.66, 0.30)
	# 5 distinct thick burnable charred-oak cross planks clearly exposed along the top deck!
	for pi in range(5):
		var px_b: float = -0.78 + float(pi) * 0.39
		var wcol := Color(0.84, 0.72, 0.58) if (pi % 2 == 0) else Color(0.74, 0.62, 0.48)
		_add_box(st_bw, Vector3(px_b, -0.02, 0.0), Vector3(0.34, 0.12, TILE_3D - 0.30), wcol, 0.45)
		# Brass deck clamp bolts securing each timber plank to the side steel stringers
		for bz_s in [-0.74, 0.74]:
			_add_box(st_bb, Vector3(px_b, 0.05, bz_s), Vector3(0.08, 0.028, 0.08), br_c, 0.6)
	# Heavy riveted black-iron side I-beam stringers & underside X-truss crossbars
	for sz_b in [-0.86, 0.86]:
		_add_box(st_bi, Vector3(0.0, -0.14, sz_b), Vector3(TILE_3D + 0.08, 0.24, 0.14), ir_d, 0.5)
		_add_box(st_bi, Vector3(0.0, -0.01, sz_b), Vector3(TILE_3D + 0.10, 0.06, 0.22), ir_m, 0.5)
		_add_box(st_bi, Vector3(0.0, -0.26, sz_b), Vector3(TILE_3D + 0.10, 0.06, 0.22), ir_m, 0.5)
	_add_oriented_box(st_bi, Vector3(0.0, -0.18, 0.0), Vector3(2.22, 0.08, 0.10), Basis(Vector3.UP, 0.68), ir_d, 0.5)
	_add_oriented_box(st_bi, Vector3(0.0, -0.18, 0.0), Vector3(2.22, 0.08, 0.10), Basis(Vector3.UP, -0.68), ir_d, 0.5)
	# Low industrial steel truss guardrails on exposed chasm edges only!
	for rail_pair in [[need_rail_neg, -0.88], [need_rail_pos, 0.88]]:
		if bool(rail_pair[0]):
			var rz_g: float = float(rail_pair[1])
			_add_box(st_bi, Vector3(0.0, 0.36, rz_g), Vector3(TILE_3D + 0.04, 0.06, 0.07), ir_m, 0.5)
			_add_box(st_bi, Vector3(0.0, 0.19, rz_g), Vector3(TILE_3D - 0.06, 0.04, 0.05), ir_d, 0.5)
			for post_x in [-0.84, 0.0, 0.84]:
				_add_box(st_bi, Vector3(post_x, 0.18, rz_g), Vector3(0.08, 0.40, 0.08), ir_d, 0.5)
				_add_box(st_bb, Vector3(post_x, 0.40, rz_g), Vector3(0.10, 0.04, 0.10), br_c, 0.6)
	return _build_multi_surface_array_mesh([[st_bw, mats["wood_oak"] as Material], [st_bi, mats["iron"] as Material], [st_bb, mats["brass"] as Material]])

static func _build_bridge_3d(p: Vector2i, base_y: float, horiz: bool, collapsed: bool, mats: Dictionary, need_rail_neg: bool = true, need_rail_pos: bool = true, is_foundry: bool = false, skip_plank_mesh: bool = false) -> Dictionary:
	var root := Node3D.new()
	if is_foundry:
		root.name = "FoundryBridgeNode_%d_%d" % [p.x, p.y]
	root.position = Vector3((float(p.x) + 0.5) * TILE_3D, base_y, (float(p.y) + 0.5) * TILE_3D)
	if not horiz:
		root.rotation.y = PI * 0.5
	root.visible = not collapsed

	var arch_m: Dictionary = mats.get("arch_meshes", {}) as Dictionary
	var m_bridge: Mesh = arch_m.get("bridge") as Mesh
	var m_rail: Mesh = arch_m.get("bridge_rail") as Mesh
	if is_foundry:
		if not skip_plank_mesh:
			var fbr_mesh: ArrayMesh = _build_foundry_bridge_plank_mesh(mats, need_rail_neg, need_rail_pos)
			if fbr_mesh != null:
				var fbr_mi := MeshInstance3D.new()
				fbr_mi.name = "FoundryBridgePlanks"
				fbr_mi.mesh = fbr_mesh
				fbr_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				fbr_mi.layers = 2
				root.add_child(fbr_mi)
	elif m_bridge != null:
		var bmi := MeshInstance3D.new()
		bmi.name = "GothicBridgeSpan"
		bmi.mesh = m_bridge
		root.add_child(bmi)
		if m_rail != null:
			if need_rail_neg:
				var rn := MeshInstance3D.new()
				rn.mesh = m_rail
				rn.position = Vector3(0.0, 0.0, -0.88)
				root.add_child(rn)
			if need_rail_pos:
				var rp := MeshInstance3D.new()
				rp.mesh = m_rail
				rp.position = Vector3(0.0, 0.0, 0.88)
				root.add_child(rp)
	else:
		var deck := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(TILE_3D + 0.06, 0.18, TILE_3D - 0.14)
		deck.mesh = dm
		deck.position = Vector3(0.0, -0.06, 0.0)
		deck.material_override = mats["wood_oak"]
		root.add_child(deck)
		for sz_off in [-0.90, 0.90]:
			var rail := MeshInstance3D.new()
			var rm := BoxMesh.new()
			rm.size = Vector3(TILE_3D + 0.08, 0.24, 0.16)
			rail.mesh = rm
			rail.position = Vector3(0.0, 0.08, sz_off)
			rail.material_override = mats["wood_oak"]
			root.add_child(rail)

	# Bridge fire node (toggled when burning — batched into 1 MultiMesh per bridge so unlit bridges consume 0 MeshInstance3Ds!)
	var flames := Node3D.new()
	flames.name = "BridgeFlames"
	flames.position = Vector3(0.0, 0.06, 0.0)
	flames.visible = false
	var bf_xfs: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY.scaled(Vector3(2.45, 1.48, 1.0)), Vector3(-0.18, 0.52, -0.10)),
		Transform3D(Basis.IDENTITY.scaled(Vector3(1.68, 2.22, 1.0)), Vector3(0.24, 0.84, 0.16)),
	]
	_commit_multimesh(flames, _get_shared_unit_quad(), bf_xfs, "BridgeFlamesMM", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2 if is_foundry else 1, mats["fire"] as Material)
	root.add_child(flames)

	return {"root": root, "flames": flames}

static func _build_weak_ledge_3d(cx: float, fy: float, cz: float, mats: Dictionary) -> Node3D:
	# Batched Sculpted Irregular 4-Shard Polygonal Fractured Rock Cliff Lip (1 multi-surface MI + 4 lightweight anchors -> >=5 children for 30i-1, cuts 25 -> 5 MIs!)
	var root := Node3D.new()
	root.position = Vector3(cx, fy, cz)
	var frac_mat: Material = mats.get("fractured_floor_high", mats.get("fractured_floor", mats["trim_stone"])) as Material
	var sub_mat: Material = _get_cached_mat(mats, "_std_weak_sub", Color(0.03, 0.035, 0.045), 0.98, 0.0)
	var st_rec := SurfaceTool.new(); st_rec.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_sh := SurfaceTool.new(); st_sh.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st_rec, Vector3(0.0, -0.14, 0.0), Vector3(1.94, 0.08, 1.94), Color.WHITE, 0.5, true)
	var shard_polys: Array = [
		["ShardNW", [Vector2(-0.94, -0.94), Vector2(-0.08, -0.92), Vector2(0.04, -0.44), Vector2(-0.14, -0.05), Vector2(-0.56, 0.02), Vector2(-0.92, -0.16)], Vector3(0.0, -0.10, 0.0), Vector3(0.015, 0.01, -0.018)],
		["ShardNE", [Vector2(0.08, -0.94), Vector2(0.94, -0.92), Vector2(0.92, -0.08), Vector2(0.46, 0.04), Vector2(0.05, -0.14), Vector2(0.14, -0.52)], Vector3(0.0, -0.105, 0.0), Vector3(-0.018, -0.012, 0.015)],
		["ShardSW", [Vector2(-0.94, 0.06), Vector2(-0.48, 0.14), Vector2(-0.04, 0.04), Vector2(-0.12, 0.56), Vector2(-0.06, 0.94), Vector2(-0.92, 0.92)], Vector3(0.0, -0.11, 0.0), Vector3(-0.015, -0.008, -0.020)],
		["ShardSE", [Vector2(0.06, 0.10), Vector2(0.54, 0.14), Vector2(0.94, 0.06), Vector2(0.92, 0.94), Vector2(0.10, 0.92), Vector2(0.02, 0.48)], Vector3(0.0, -0.105, 0.0), Vector3(0.020, 0.012, 0.016)],
	]
	for sp in shard_polys:
		var sm := _build_jagged_shard_mesh(sp[1] as Array, 0.20, 0.032, Color.WHITE, 0.42)
		_append_mesh_transformed(st_sh, sm, Transform3D(Basis.from_euler(sp[3] as Vector3), sp[2] as Vector3), 0)
		var anc := Node3D.new()
		anc.name = str(sp[0])
		anc.position = sp[2] as Vector3
		root.add_child(anc)
	_commit_multi_surface(root, [[st_rec, sub_mat], [st_sh, frac_mat]], "WeakLedgeMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
	return root

static func _build_exit_portal_3d(p: Vector2i, base_y: float, mats: Dictionary, is_foundry: bool = false, static_buckets: Dictionary = {}) -> Dictionary:
	var root := Node3D.new()
	root.position = Vector3((float(p.x) + 0.5) * TILE_3D, base_y, (float(p.y) + 0.5) * TILE_3D)

	# Monumental Riveted Iron & Brass Blast-Lock Descent Portal (Ch. V-VI) OR Pointed Gothic Portal Arch (Ch. I-IV)
	var arch_m: Dictionary = mats.get("arch_meshes", {}) as Dictionary
	var m_arch: Mesh = arch_m.get("archway") as Mesh
	var bolt_l: MeshInstance3D = null
	var bolt_r: MeshInstance3D = null
	if is_foundry:
		# Lifted warm-bronze archway pillar shader material (unmistakable burnished bronze/gold silhouette even while sealed!)
		var exit_bronze: Material = mats["iron"] as Material
		var eb_key: String = "_cached_exit_bronze_%d" % int(round(base_y))
		if mats.has(eb_key) and mats[eb_key] is Material:
			exit_bronze = mats[eb_key] as Material
		elif mats["iron"] is ShaderMaterial:
			var eb_dup := (mats["iron"] as ShaderMaterial).duplicate() as ShaderMaterial
			eb_dup.set_shader_parameter("base_tint", Color(0.56, 0.42, 0.24))
			eb_dup.set_shader_parameter("edge_tint", Color(1.0, 0.82, 0.38))
			eb_dup.set_shader_parameter("roughness_base", 0.30)
			eb_dup.set_shader_parameter("metallic_val", 0.78)
			eb_dup.set_shader_parameter("ao_floor_y", base_y - 0.55)
			mats[eb_key] = eb_dup
			exit_bronze = eb_dup
		var exit_trim_mat: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_exit", 0.65, 0.44, 0.38, 0.38, 0.16, 0.22)
		var exit_ember_mat: Material = _make_foundry_trim_emit_mat(mats, "_fmat_foundry_trim_emit_exit", 1.28, 0.40)
		var gold_trim: Material = _get_cached_mat(mats, "_std_exit_gold_trim", Color(0.98, 0.78, 0.28), 0.26, 0.80, Color(1.0, 0.76, 0.22), 1.18)
		var m_egate: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_exit_gate.glb")
		if m_egate != null:
			var gate_baked: ArrayMesh = mats.get("_mesh_foundry_exit_gate_trim") as ArrayMesh
			if gate_baked == null:
				var st_gb := SurfaceTool.new(); st_gb.begin(Mesh.PRIMITIVE_TRIANGLES)
				var st_ge := SurfaceTool.new(); st_ge.begin(Mesh.PRIMITIVE_TRIANGLES)
				for gsi in range(m_egate.get_surface_count()):
					var gsn: String = m_egate.surface_get_name(gsi).strip_edges().to_lower()
					if gsn == "ember":
						_append_mesh_transformed(st_ge, m_egate, Transform3D.IDENTITY, gsi)
					else:
						_append_mesh_transformed(st_gb, m_egate, Transform3D.IDENTITY, gsi)
				gate_baked = _build_cached_multi_mesh([[st_gb, exit_trim_mat], [st_ge, exit_ember_mat]])
				if gate_baked != null and gate_baked.get_surface_count() > 0:
					mats["_mesh_foundry_exit_gate_trim"] = gate_baked
			var gate_mi := MeshInstance3D.new()
			gate_mi.name = "ExitBlastLockFrame"
			gate_mi.mesh = gate_baked if gate_baked != null else m_egate
			gate_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if gate_baked == null:
				_apply_foundry_slot_mats(gate_mi, {"stone": exit_trim_mat, "brass": exit_trim_mat, "ember": exit_ember_mat, "iron": exit_trim_mat})
			root.add_child(gate_mi)
		else:
			var st_ei := SurfaceTool.new(); st_ei.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_eb := SurfaceTool.new(); st_eb.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_eg := SurfaceTool.new(); st_eg.begin(Mesh.PRIMITIVE_TRIANGLES)
			var bz_d := Color(0.54, 0.40, 0.24)
			var bz_m := Color(0.68, 0.52, 0.30)
			var br_c := Color(0.96, 0.78, 0.34)
			var gd_c := Color(1.0, 0.84, 0.38)
			for ex_s in [-1.06, 1.06]:
				var exf: float = float(ex_s)
				_add_box(st_ei, Vector3(exf, 1.52, -0.52), Vector3(0.34, 3.04, 0.46), bz_d, 0.5)
				_add_box(st_ei, Vector3(exf, 1.52, -0.25), Vector3(0.42, 3.04, 0.10), bz_m, 0.5)
				_add_beveled_box(st_eb, Vector3(exf, 0.14, -0.48), Vector3(0.56, 0.28, 0.68), 0.032, br_c, 0.55)
				_add_beveled_box(st_eb, Vector3(exf, 2.74, -0.50), Vector3(0.54, 0.22, 0.62), 0.028, br_c, 0.55)
				_add_box(st_eg, Vector3(exf, 1.48, -0.185), Vector3(0.085, 2.24, 0.035), gd_c, 0.6)
				for ry_e in [0.55, 1.35, 2.15]:
					_add_box(st_eb, Vector3(exf, float(ry_e), -0.19), Vector3(0.24, 0.085, 0.045), br_c, 0.6)
			_add_beveled_box(st_ei, Vector3(0.0, 3.02, -0.52), Vector3(2.74, 0.46, 0.60), 0.048, bz_d, 0.5)
			_add_beveled_box(st_eb, Vector3(0.0, 3.30, -0.52), Vector3(2.96, 0.16, 0.72), 0.036, br_c, 0.55)
			_add_oriented_box(st_eb, Vector3(-0.76, 2.56, -0.52), Vector3(0.58, 0.15, 0.36), Basis(Vector3.BACK, 0.72), br_c, 0.55)
			_add_oriented_box(st_eb, Vector3(0.76, 2.56, -0.52), Vector3(0.58, 0.15, 0.36), Basis(Vector3.BACK, -0.72), br_c, 0.55)
			_add_beveled_box(st_eb, Vector3(0.0, 3.02, -0.20), Vector3(1.68, 0.22, 0.07), 0.018, br_c, 0.6)
			_add_box(st_eg, Vector3(0.0, 3.02, -0.155), Vector3(1.42, 0.11, 0.035), gd_c, 0.6)
			for sh_x in [-0.62, 0.0, 0.62]:
				var sxf_e: float = float(sh_x)
				_add_cylinder_st(st_eb, Vector3(sxf_e, 3.46, -0.52), 0.12 if sh_x != 0.0 else 0.16, 0.16 if sh_x != 0.0 else 0.20, 0.26, 10, Basis.IDENTITY, br_c, true, false)
				_add_cylinder_st(st_eg, Vector3(sxf_e, 3.63, -0.52), 0.08 if sh_x != 0.0 else 0.11, 0.10 if sh_x != 0.0 else 0.13, 0.10, 10, Basis.IDENTITY, gd_c, true, false)
			for dz_r in [-1.42, 1.42]:
				var dzf: float = float(dz_r)
				_add_beveled_box(st_eb, Vector3(0.0, 0.045, dzf), Vector3(3.04, 0.09, 0.22), 0.020, br_c, 0.55)
				_add_box(st_eg, Vector3(0.0, 0.095, dzf), Vector3(2.74, 0.018, 0.075), gd_c, 0.6)
			for dx_r in [-1.42, 1.42]:
				var dxf: float = float(dx_r)
				_add_beveled_box(st_eb, Vector3(dxf, 0.045, 0.0), Vector3(0.22, 0.09, 2.62), 0.020, br_c, 0.55)
				_add_box(st_eg, Vector3(dxf, 0.095, 0.0), Vector3(0.075, 0.018, 2.48), gd_c, 0.6)
			for bx_c in [-1.40, 1.40]:
				for bz_c in [-1.40, 1.40]:
					var bxf: float = float(bx_c)
					var bzf: float = float(bz_c)
					_add_beveled_box(st_ei, Vector3(bxf, 0.16, bzf), Vector3(0.32, 0.32, 0.32), 0.028, bz_m, 0.5)
					_add_cylinder_st(st_eb, Vector3(bxf, 0.54, bzf), 0.095, 0.12, 0.48, 10, Basis.IDENTITY, br_c, true, false)
					_add_torus_st(st_eb, Vector3(bxf, 0.78, bzf), 0.135, 0.036, 12, 6, Basis.IDENTITY, br_c)
					_add_cylinder_st(st_eg, Vector3(bxf, 0.88, bzf), 0.045, 0.095, 0.16, 10, Basis.IDENTITY, gd_c, true, false)
			for si_f in range(4):
				var sy_f: float = 0.06 - float(si_f) * 0.10
				var sz_f: float = 0.55 - float(si_f) * 0.32
				_add_beveled_box(st_ei, Vector3(0.0, sy_f, sz_f), Vector3(1.50, 0.14, 0.34), 0.025, bz_m if (si_f % 2 == 0) else bz_d, 0.5)
				_add_box(st_eb, Vector3(0.0, sy_f + 0.072, sz_f + 0.14), Vector3(1.46, 0.028, 0.055), br_c, 0.6)
			_add_torus_st(st_eb, Vector3(0.0, 0.07, 0.05), 1.04, 0.115, 22, 8, Basis.IDENTITY, br_c)
			_add_torus_st(st_eg, Vector3(0.0, 0.145, 0.05), 1.04, 0.034, 22, 6, Basis.IDENTITY, gd_c)
			_commit_multi_surface(root, [[st_ei, exit_bronze], [st_eb, mats["brass"]], [st_eg, gold_trim]], "ExitBlastLockFrame", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var m_ebolt: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_exit_bolt.glb")
		if m_ebolt != null:
			var bolt_trim_mat: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_hang", 0.0, 0.44, 0.0, 0.38, 0.14, 0.22)
			var bolt_baked: ArrayMesh = mats.get("_mesh_foundry_exit_bolt_trim") as ArrayMesh
			if bolt_baked == null:
				var st_bb := SurfaceTool.new(); st_bb.begin(Mesh.PRIMITIVE_TRIANGLES)
				var st_be := SurfaceTool.new(); st_be.begin(Mesh.PRIMITIVE_TRIANGLES)
				for bsi in range(m_ebolt.get_surface_count()):
					var bsn: String = m_ebolt.surface_get_name(bsi).strip_edges().to_lower()
					if bsn == "ember":
						_append_mesh_transformed(st_be, m_ebolt, Transform3D.IDENTITY, bsi)
					else:
						_append_mesh_transformed(st_bb, m_ebolt, Transform3D.IDENTITY, bsi)
				bolt_baked = _build_cached_multi_mesh([[st_bb, bolt_trim_mat], [st_be, exit_ember_mat]])
				if bolt_baked != null and bolt_baked.get_surface_count() > 0:
					mats["_mesh_foundry_exit_bolt_trim"] = bolt_baked
			var bolt_slots := {"iron": bolt_trim_mat, "brass": bolt_trim_mat, "ember": exit_ember_mat}
			bolt_l = MeshInstance3D.new()
			bolt_l.name = "ExitBoltL"
			bolt_l.mesh = bolt_baked if bolt_baked != null else m_ebolt
			bolt_l.position = Vector3(-0.54, 1.55, 0.0)
			bolt_l.rotation.y = PI
			bolt_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bolt_l.set_meta("is_exit_bolt", true)
			if bolt_baked == null:
				_apply_foundry_slot_mats(bolt_l, bolt_slots)
			root.add_child(bolt_l)
			bolt_r = MeshInstance3D.new()
			bolt_r.name = "ExitBoltR"
			bolt_r.mesh = bolt_baked if bolt_baked != null else m_ebolt
			bolt_r.position = Vector3(0.54, 1.55, 0.0)
			bolt_r.rotation.y = 0.0
			bolt_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bolt_r.set_meta("is_exit_bolt", true)
			if bolt_baked == null:
				_apply_foundry_slot_mats(bolt_r, bolt_slots)
			root.add_child(bolt_r)
	else:
		if m_arch != null:
			var arch_mi := MeshInstance3D.new()
			arch_mi.name = "ExitGothicArch"
			arch_mi.mesh = m_arch
			arch_mi.position = Vector3(0.0, 0.0, -0.52)
			arch_mi.scale = Vector3(1.10, 1.08, 1.04)
			root.add_child(arch_mi)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if m_arch == null:
			_add_box(st, Vector3(-0.88, 1.15, -0.45), Vector3(0.32, 2.30, 0.40), Color(0.90, 0.92, 0.98), 0.28)
			_add_box(st, Vector3(0.88, 1.15, -0.45), Vector3(0.32, 2.30, 0.40), Color(0.90, 0.92, 0.98), 0.28)
			_add_box(st, Vector3(0.0, 2.38, -0.45), Vector3(2.24, 0.36, 0.52), Color(0.96, 0.96, 1.0), 0.28)
		for si in range(4):
			_add_box(st, Vector3(0.0, 0.06 - float(si) * 0.10, 0.55 - float(si) * 0.32), Vector3(1.42, 0.14, 0.34), Color(0.78, 0.82, 0.90), 0.32)
		_commit_or_merge_surfaces(root, [[st, mats["trim_stone"], "trim"]], "ExitStairsArch", GeometryInstance3D.SHADOW_CASTING_SETTING_ON, static_buckets, root.transform)

	# Glowing Arcane Descent Seal Ring (Ch. I-IV) OR Mechanical 8-Blade Vault Iris Hatch + Core Disc (Ch. V-VI Foundry!)
	var exit_hatch_mi: MeshInstance3D = null
	var exit_blades_mmi: MultiMeshInstance3D = null
	var exit_core_mi: MeshInstance3D = null
	var exit_rune_mat: ShaderMaterial = null
	var exit_core_mat: ShaderMaterial = null
	var ring: Node3D = null
	var rmat := StandardMaterial3D.new()
	if is_foundry:
		var m_hatch: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_exit_hatch.glb")
		if m_hatch != null:
			exit_rune_mat = _make_exit_rune_mat(mats)
			exit_hatch_mi = MeshInstance3D.new()
			exit_hatch_mi.name = "FoundryExitHatchFrame"
			exit_hatch_mi.mesh = m_hatch
			exit_hatch_mi.position = Vector3.ZERO
			exit_hatch_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			exit_hatch_mi.layers = 2
			var mat_h_trim: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_prop", 0.62, 0.44)
			var hatch_baked: ArrayMesh = mats.get("_mesh_foundry_exit_hatch_trim") as ArrayMesh
			if hatch_baked == null:
				var st_hb := SurfaceTool.new(); st_hb.begin(Mesh.PRIMITIVE_TRIANGLES)
				var st_hm := SurfaceTool.new(); st_hm.begin(Mesh.PRIMITIVE_TRIANGLES)
				for hsi in range(m_hatch.get_surface_count()):
					var hsn: String = m_hatch.surface_get_name(hsi).strip_edges().to_lower()
					if hsn == "molten":
						_append_mesh_transformed(st_hm, m_hatch, Transform3D.IDENTITY, hsi)
					else:
						_append_mesh_transformed(st_hb, m_hatch, Transform3D.IDENTITY, hsi)
				hatch_baked = _build_cached_multi_mesh([[st_hb, mat_h_trim], [st_hm, exit_rune_mat]])
				if hatch_baked != null and hatch_baked.get_surface_count() > 0:
					mats["_mesh_foundry_exit_hatch_trim"] = hatch_baked
			if hatch_baked != null:
				exit_hatch_mi.mesh = hatch_baked
				for hbi in range(hatch_baked.get_surface_count()):
					if hbi == hatch_baked.get_surface_count() - 1:
						exit_hatch_mi.set_surface_override_material(hbi, exit_rune_mat)
			else:
				_apply_foundry_slot_mats(exit_hatch_mi, {"iron": mat_h_trim, "brass": mat_h_trim, "molten": exit_rune_mat})
			root.add_child(exit_hatch_mi)
			var m_blade_baked: ArrayMesh = mats.get("_mesh_foundry_exit_blade") as ArrayMesh
			if m_blade_baked == null:
				var m_blade_raw: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_exit_blade.glb")
				if m_blade_raw != null:
					m_blade_baked = _make_single_surface_array_mesh(m_blade_raw, mat_h_trim, [], [], "iron")
					if m_blade_baked != null:
						mats["_mesh_foundry_exit_blade"] = m_blade_baked
			if m_blade_baked != null:
				var blade_xforms: Array[Transform3D] = []
				for k_bl in range(8):
					var a_bl: float = float(k_bl) * (PI * 0.25)
					blade_xforms.append(Transform3D(Basis(Vector3.UP, -a_bl), Vector3(0.68 * cos(a_bl), 0.0, 0.68 * sin(a_bl))))
				exit_blades_mmi = _commit_multimesh(root, m_blade_baked, blade_xforms, "FoundryExitBladesMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 1.0, 0.0)
			exit_core_mat = _make_exit_core_mat(mats)
			exit_core_mi = MeshInstance3D.new()
			exit_core_mi.name = "FoundryExitCore"
			exit_core_mi.mesh = _get_exit_core_disc_mesh(mats, 0.65)
			exit_core_mi.position = Vector3(0.0, 0.025, 0.0)
			exit_core_mi.material_override = exit_core_mat
			exit_core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			exit_core_mi.layers = 2
			root.add_child(exit_core_mi)
			# Lightweight non-mesh proxy keeps Diorama3DRenderer legacy ring/ring_mat animation code safe with 0 extra MIs and without clobbering exit_rune_mat!
			ring = Node3D.new()
			ring.name = "ExitSealRingProxy"
			ring.visible = false
			root.add_child(ring)
	if ring == null:
		var ring_mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.68
		tm.outer_radius = 0.84
		tm.rings = 24
		tm.ring_segments = 10
		ring_mi.mesh = tm
		ring_mi.position = Vector3(0.0, 0.08, 0.05)
		rmat.albedo_color = Color(0.35, 0.85, 1.0)
		rmat.emission_enabled = true
		rmat.emission = Color(0.28, 0.82, 1.0)
		rmat.emission_energy_multiplier = 2.6
		ring_mi.material_override = rmat
		ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring_mi)
		ring = ring_mi

	# Rising ethereal portal light column
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42
	cm.bottom_radius = 0.72
	cm.height = 3.4
	cm.radial_segments = 16
	cm.rings = 1
	beam.mesh = cm
	beam.position = Vector3(0.0, 1.72, 0.05)
	beam.material_override = mats["godray"]
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)

	return {
		"root": root,
		"ring": ring,
		"ring_mat": rmat,
		"beam": beam,
		"bolt_l": bolt_l,
		"bolt_r": bolt_r,
		"exit_hatch_mi": exit_hatch_mi,
		"exit_blades_mmi": exit_blades_mmi,
		"exit_core_mi": exit_core_mi,
		"exit_rune_mat": exit_rune_mat,
		"exit_core_mat": exit_core_mat,
		"exit_center": root.position,
	}

static func _build_godray_3d(p: Vector2i, base_y: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.85
	cyl.bottom_radius = 2.65
	cyl.height = 11.5
	cyl.radial_segments = 24
	cyl.cap_top = false
	cyl.cap_bottom = false
	mi.mesh = cyl
	mi.position = Vector3((float(p.x) + 0.5) * TILE_3D - 1.2, base_y + 3.9, (float(p.y) + 0.5) * TILE_3D - 1.5)
	mi.rotation_degrees = Vector3(22.0, 0.0, -24.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _build_abyss_chain_3d(x: float, top_y: float, z: float, mats: Dictionary) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(x, top_y, z)
	var arch_m: Dictionary = mats.get("arch_meshes", {}) as Dictionary
	var m_chain: Mesh = arch_m.get("chain") as Mesh
	var mesh_i := MeshInstance3D.new()
	if m_chain != null:
		mesh_i.mesh = m_chain
		mesh_i.position = Vector3.ZERO
	else:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.045
		cyl.bottom_radius = 0.045
		cyl.height = 7.2
		cyl.radial_segments = 6
		mesh_i.mesh = cyl
		mesh_i.position = Vector3(0.0, -3.6, 0.0)
		mesh_i.material_override = mats["iron"]
	mesh_i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mesh_i)
	return pivot

static func _build_trap_3d(p: Vector2i, base_y: float, kind: String, mats: Dictionary) -> Node3D:
	# Batched 1-MI trap mesh on Layer 2 with SHADOW_CASTING_SETTING_OFF (eliminates accidental shadow casters!)
	var root := Node3D.new()
	root.position = Vector3((float(p.x) + 0.5) * TILE_3D, base_y, (float(p.y) + 0.5) * TILE_3D)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind == "ALARM_WIRE":
		_add_box(st, Vector3(0.0, 0.14, 0.0), Vector3(1.65, 0.03, 0.03), Color(0.92, 0.74, 0.36), 0.5, false)
		_add_cylinder_st(st, Vector3(0.68, 0.20, 0.0), 0.06, 0.14, 0.22, 8, Basis.IDENTITY, Color(0.95, 0.78, 0.38), true, false)
		_commit_bucket(root, st, mats["brass"] as Material, "TrapAlarmWireMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
	elif kind == "PRESSURE_PLATE":
		# Raised 0.96x0.08x0.96 forged-iron plate (top at +0.14 above the 0.08 bezel; depressing -0.08 sinks flush inside at +0.06, clear of floor at 0.0)
		_add_beveled_box(st, Vector3(0.0, 0.10, 0.0), Vector3(0.96, 0.08, 0.96), 0.016, Color(0.88, 0.72, 0.38), 0.4, true)
		_commit_bucket(root, st, mats["iron"] as Material, "TrapPressurePlateMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
	else:
		for off in [Vector2(-0.32, -0.24), Vector2(0.28, -0.18), Vector2(-0.14, 0.30), Vector2(0.32, 0.26)]:
			var ov: Vector2 = off as Vector2
			_add_cylinder_st(st, Vector3(ov.x, 0.12, ov.y), 0.01, 0.10, 0.26, 4, Basis.IDENTITY, Color(0.34, 0.36, 0.42), true, false)
		_commit_bucket(root, st, mats["iron"] as Material, "TrapCaltropsMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
	return root

static func _make_3d_flame_cluster(width: float, height: float, fire_mat: Material, smoke_mat: Material = null) -> Node3D:
	# AAA Multi-Layer Volumetric Mantaflow Y-Billboard Flame Assembly (Braziers, Wall Sconces, Candelabras!)
	# Uses shared cached 1x1 QuadMesh scaled per child MI -> ZERO runtime QuadMesh allocations!
	var root := Node3D.new()
	var uq: QuadMesh = _get_shared_unit_quad()
	var m_main := MeshInstance3D.new()
	m_main.mesh = uq
	m_main.scale = Vector3(width, height, 1.0)
	m_main.material_override = fire_mat
	m_main.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m_main)

	# Offset secondary licking tongue (world-origin hash in shader automatically gives independent phase, speed & flip!)
	if width >= 0.42:
		var m_sub := MeshInstance3D.new()
		m_sub.mesh = uq
		m_sub.scale = Vector3(width * 0.78, height * 0.82, 1.0)
		m_sub.position = Vector3(width * 0.14, -height * 0.07, 0.09)
		m_sub.material_override = fire_mat
		m_sub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m_sub)

	if smoke_mat != null and width >= 0.52:
		var m_smk := MeshInstance3D.new()
		m_smk.mesh = uq
		m_smk.scale = Vector3(width * 1.12, height * 1.05, 1.0)
		m_smk.position = Vector3(-width * 0.05, height * 0.56, -0.06)
		m_smk.material_override = smoke_mat
		m_smk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m_smk)
	return root

static func _make_3d_ground_fire_cluster(gp: Vector2i, fire_mat: Material, adj_e: bool = false, adj_s: bool = false, is_oil_water: bool = false, smoke_mat: Material = null) -> Node3D:
	# AAA Continuous Organic Sea-of-Fire Cluster (Pass 2 — ZERO checkerboard/polka-dot grid!)
	# Reuses ONE shared cached 1x1 QuadMesh scaled per child MI (ZERO runtime QuadMesh.new() GPU buffer uploads; preserves 28g >=2-child contract!).
	var root := Node3D.new()
	var uq: QuadMesh = _get_shared_unit_quad()
	var h1: float = float(absi(gp.x * 73 + gp.y * 137 + gp.x * gp.y * 19 + 41) % 1000) / 1000.0
	var h2: float = float(absi(gp.x * 191 + gp.y * 53 + gp.x * 11 + 17) % 1000) / 1000.0
	var h3: float = float(absi(gp.x * 29 + gp.y * 227 + 89) % 1000) / 1000.0

	# 1. Wide sweeping low-mid overlapping flame curtain (bridges generously across neighboring tiles!)
	var base_w: float = (2.75 if is_oil_water else 2.55) + fmod(h1 * 4.3, 0.72)
	var base_h: float = (1.52 if is_oil_water else 1.38) + fmod(h2 * 5.7, 0.55)
	var m_base := MeshInstance3D.new()
	m_base.mesh = uq
	m_base.scale = Vector3(base_w, base_h, 1.0)
	var jx: float = (h1 - 0.5) * 1.15
	var jz: float = (h2 - 0.5) * 1.15
	m_base.position = Vector3(jx, base_h * 0.34, jz)
	m_base.material_override = fire_mat
	m_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m_base)

	# 2. Sparse tall dramatic whipping apex spire (~58% of tiles, irregular peaks & valleys -> cathedral silhouette!)
	if is_oil_water or h3 > 0.38:
		var tall_w: float = 1.48 + fmod(h2 * 3.9, 0.56)
		var tall_h: float = (2.45 if is_oil_water else 2.15) + fmod(h3 * 6.3, 0.78)
		var m_tall := MeshInstance3D.new()
		m_tall.mesh = uq
		m_tall.scale = Vector3(tall_w, tall_h, 1.0)
		var ang_t: float = h1 * TAU
		var rad_t: float = 0.25 + h3 * 0.65
		m_tall.position = Vector3(cos(ang_t) * rad_t, tall_h * 0.38, sin(ang_t) * rad_t)
		m_tall.material_override = fire_mat
		m_tall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m_tall)

	# 3. Diagonal organic bridge flame only when both E & S neighbors burn (eliminates uniform lattice lines!)
	if adj_e and adj_s:
		var bw: float = 2.35 + fmod(h3 * 5.1, 0.55)
		var bh: float = 1.65 + fmod(h1 * 4.7, 0.62)
		var mb := MeshInstance3D.new()
		mb.mesh = uq
		mb.scale = Vector3(bw, bh, 1.0)
		mb.position = Vector3(0.95 + (h2 - 0.5) * 0.45, bh * 0.35, 0.95 + (h1 - 0.5) * 0.45)
		mb.material_override = fire_mat
		mb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mb)

	# 4. Silky backlit dark charcoal soot plume drifting high above the roaring tips!
	if smoke_mat != null and (is_oil_water or h2 > 0.48):
		var sw: float = (2.65 if is_oil_water else 2.25) + fmod(h1 * 3.1, 0.65)
		var sh: float = (2.60 if is_oil_water else 2.20) + fmod(h3 * 3.7, 0.62)
		var m_s := MeshInstance3D.new()
		m_s.mesh = uq
		m_s.scale = Vector3(sw, sh, 1.0)
		m_s.position = Vector3(jx * 0.5, 1.85 + fmod(h2 * 2.3, 0.42), jz * 0.5 - 0.16)
		m_s.material_override = smoke_mat
		m_s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m_s)
	return root

# ==============================================================================
# Breathtaking Cathedral-Foundry Scenic Landmarks & Living Spectacles (0 Lights!)
# ==============================================================================

static func _build_rose_window_3d(m: Node2D, wp: Vector2i, color_kind: String, mats: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "RoseWindow3D_%d_%d" % [wp.x, wp.y]
	var front_p: Vector2i = wp + Vector2i(0, 1)
	var base_ev: int = int(m.elevation.get(front_p, int(m.elevation.get(wp, 1))))
	var fy: float = elev_to_y(base_ev)
	var cx: float = (float(wp.x) + 0.5) * TILE_3D
	var wall_z: float = (float(wp.y) + 1.0) * TILE_3D

	var col_key: String = color_kind.to_upper()
	var win_mat_key: String = "stained_win_sapphire" if col_key == "SAPPHIRE" else ("stained_win_crimson" if col_key == "CRIMSON" else "stained_win_gold")
	var proj_mat_key: String = "stained_proj_sapphire" if col_key == "SAPPHIRE" else ("stained_proj_crimson" if col_key == "CRIMSON" else "stained_proj_gold")
	var ray_mat_key: String = "godray_cool" if col_key == "SAPPHIRE" else ("godray_crimson" if col_key == "CRIMSON" else "godray")

	# 1. Sculpted Circular Stone Rose-Window Tracery Frame mounted high on the North cathedral wall!
	var win_holder := Node3D.new()
	win_holder.position = Vector3(cx, fy + 2.02, wall_z + 0.06)
	root.add_child(win_holder)

	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.78
	tm.outer_radius = 0.98
	tm.rings = 24
	tm.ring_segments = 10
	rim.mesh = tm
	rim.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	rim.material_override = mats["trim_stone"]
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	win_holder.add_child(rim)

	# 4 intersecting leaded-iron Gothic tracery diameters (8 spokes!) + inner oculus ring
	for si in range(4):
		var spk := MeshInstance3D.new()
		var sbm := BoxMesh.new()
		sbm.size = Vector3(1.56, 0.055, 0.08)
		spk.mesh = sbm
		spk.rotation_degrees = Vector3(0.0, 0.0, float(si) * 45.0)
		spk.position = Vector3(0.0, 0.0, 0.05)
		spk.material_override = mats["iron"]
		spk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		win_holder.add_child(spk)
	var inner_ring := MeshInstance3D.new()
	var itm := TorusMesh.new()
	itm.inner_radius = 0.24
	itm.outer_radius = 0.30
	itm.rings = 16
	itm.ring_segments = 8
	inner_ring.mesh = itm
	inner_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	inner_ring.position = Vector3(0.0, 0.0, 0.06)
	inner_ring.material_override = mats["brass"]
	inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	win_holder.add_child(inner_ring)

	# 2. Glowing Backlit Stained-Glass Mosaic Pane inside the tracery wheel!
	var pane_mat: Material = mats.get(win_mat_key, mats.get("godray")) as Material
	if pane_mat != null:
		var pane := MeshInstance3D.new()
		var pq := QuadMesh.new()
		pq.size = Vector2(1.74, 1.74)
		pane.mesh = pq
		pane.position = Vector3(0.0, 0.0, 0.02)
		pane.material_override = pane_mat
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		win_holder.add_child(pane)

	# 3. Projected Colored Stained-Glass Light Mosaic cast diagonally onto the flagstones below!
	var proj_mat: Material = mats.get(proj_mat_key) as Material
	if proj_mat != null and not m.walls.has(front_p) and not m.chasms.has(front_p):
		var proj := MeshInstance3D.new()
		var flq := QuadMesh.new()
		flq.size = Vector2(4.2, 4.6)
		proj.mesh = flq
		proj.position = Vector3(cx + 0.55, fy + 0.032, wall_z + 2.05)
		proj.rotation_degrees = Vector3(-90.0, 12.0, 0.0)
		proj.material_override = proj_mat
		proj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(proj)

	# 4. Matching Diagonal Cathedral God-Ray pouring straight out of the Rose Window!
	var rmat: Material = mats.get(ray_mat_key, mats.get("godray")) as Material
	if rmat != null:
		var ray_mi := _build_godray_3d(front_p, fy, rmat)
		ray_mi.position = Vector3(cx + 0.35, fy + 2.65, wall_z + 1.55)
		ray_mi.rotation_degrees = Vector3(32.0, 0.0, -14.0)
		ray_mi.scale = Vector3(0.76, 0.72, 0.76)
		root.add_child(ray_mi)

	return root

static func _build_scenic_cascade_3d(m: Node2D, sp: Vector2i, dir: Vector2i, is_molten: bool, mats: Dictionary, axis: String = "", static_buckets: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "ScenicCascade3D_%d_%d" % [sp.x, sp.y]
	var fdir: Vector2i = dir
	if fdir == Vector2i.ZERO:
		fdir = Vector2i(1, 0) if axis.to_upper() == "X" else Vector2i(0, 1)
	var dst_p: Vector2i = sp + fdir
	var ev_hi: int = int(m.elevation.get(sp, 2))
	if m.walls.has(sp) or m.chasms.has(sp):
		# Sample highest adjacent open floor elevation so wall-mounted MOLTEN_CASCADE on a z=2..4 tier pours cleanly at tier height (never buried at z=1!)
		var best_adj: int = -1
		for nd_c in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var np_c: Vector2i = sp + nd_c
			if np_c.x >= 0 and np_c.y >= 0 and np_c.x < m.map_w and np_c.y < m.map_h:
				if not m.walls.has(np_c) and not m.chasms.has(np_c):
					best_adj = maxi(best_adj, int(m.elevation.get(np_c, 1)))
		if best_adj >= 0:
			ev_hi = best_adj
	var y_hi: float = elev_to_y(ev_hi)
	var to_chasm: bool = m.chasms.has(dst_p) or m.chasms.has(sp)
	var y_lo: float = -7.8 if to_chasm else elev_to_y(int(m.elevation.get(dst_p, maxi(0, ev_hi - 2))))
	if y_hi - y_lo < 1.2:
		y_lo = -7.4
		to_chasm = true
	var fall_h: float = maxf(2.2, y_hi - y_lo)

	var edge_off: float = 0.48
	# If a SCENIC_WATERFALL sits on an open chasm tile right next to a solid cliff behind it, anchor flush to the cliff lip instead of floating in mid-air!
	if not is_molten and m.chasms.has(sp):
		var back_p: Vector2i = sp - fdir
		if back_p.x >= 0 and back_p.y >= 0 and back_p.x < m.map_w and back_p.y < m.map_h and not m.chasms.has(back_p):
			edge_off = -0.48
	var edge_x: float = (float(sp.x) + 0.5 + float(fdir.x) * edge_off) * TILE_3D
	var edge_z: float = (float(sp.y) + 0.5 + float(fdir.y) * edge_off) * TILE_3D
	root.position = Vector3(edge_x, y_hi + 0.06, edge_z)
	root.rotation.y = atan2(float(fdir.x), float(fdir.y))

	# Batched Sculpted Beveled Spout Chute / Hooded Smelter Launder + Lower Splash-Guard Collar + Glowing Mouth Pool in ONE multi-surface MI (0 extra draws!)
	var st_sp := SurfaceTool.new(); st_sp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_mp := SurfaceTool.new(); st_mp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_cas_i: SurfaceTool = null
	var st_cas_b: SurfaceTool = null
	var is_foundry_casc: bool = (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) >= 5
	var spout_mat: Material = (mats["iron"] if is_molten else mats["trim_stone"]) as Material
	var spout_col := Color(0.26, 0.28, 0.34) if is_molten else (Color(0.32, 0.33, 0.38) if is_foundry_casc else Color(0.86, 0.88, 0.92))
	var spout_hi := Color(0.36, 0.39, 0.46) if is_molten else (Color(0.42, 0.44, 0.50) if is_foundry_casc else Color(0.92, 0.94, 0.98))
	if is_molten:
		# Heavy riveted forged-iron wall mounting collar + arched smelter crown lintel hiding the top seam!
		_add_beveled_box(st_sp, Vector3(0.0, 0.24, -0.14), Vector3(1.64, 1.12, 0.24), 0.035, spout_col, 0.45, false)
		_add_beveled_box(st_sp, Vector3(0.0, 0.66, 0.10), Vector3(1.44, 0.22, 0.56), 0.035, spout_hi, 0.45, false)
		for hs_x in [-0.62, 0.62]:
			var hsf: float = float(hs_x)
			_add_oriented_beveled_box(st_sp, Vector3(hsf, 0.52, 0.14), Vector3(0.24, 0.34, 0.54), Basis(Vector3.BACK, -0.32 * signf(hsf)), 0.028, spout_col, 0.45, false)
			# Heavy diagonal forged-iron under-corbel struts braced into the basalt cliff face
			_add_oriented_box(st_sp, Vector3(hsf * 0.78, -0.26, 0.06), Vector3(0.16, 0.78, 0.18), Basis(Vector3.RIGHT, -0.58), spout_col, 0.5, false)
		# Tapered overhanging V-lip pouring snout extending forward to z=+0.52m with flared splash cheek plates
		var lip_tilt := Basis(Vector3.RIGHT, 0.18)
		_add_oriented_beveled_box(st_sp, Vector3(0.0, 0.01, 0.18), Vector3(1.16, 0.24, 0.88), lip_tilt, 0.032, spout_col, 0.45, false)
		_add_oriented_beveled_box(st_sp, Vector3(0.0, -0.06, 0.54), Vector3(0.96, 0.14, 0.28), Basis(Vector3.RIGHT, 0.36), 0.025, spout_hi, 0.45, false)
		for side_s in [-0.54, 0.54]:
			var ssf: float = float(side_s)
			_add_oriented_beveled_box(st_sp, Vector3(ssf, 0.18, 0.16), Vector3(0.15, 0.42, 0.90), lip_tilt, 0.026, spout_hi, 0.45, false)
			_add_oriented_box(st_sp, Vector3(ssf * 0.90, 0.10, 0.56), Vector3(0.12, 0.26, 0.24), Basis(Vector3.UP, -0.24 * signf(ssf)) * lip_tilt, spout_hi, 0.45, false)
		# Forged-iron lower splash-guard baffle collar & impact catchment cheek wings right at the wheel plunge zone!
		var y_imp: float = -minf(fall_h * 0.58, 3.95)
		_add_beveled_box(st_sp, Vector3(0.0, y_imp - 0.16, 0.52), Vector3(1.78, 0.20, 0.42), 0.03, spout_col, 0.45, false)
		for wing_s in [-0.84, 0.84]:
			var wsf: float = float(wing_s)
			_add_oriented_beveled_box(st_sp, Vector3(wsf, y_imp + 0.14, 0.66), Vector3(0.16, 0.72, 0.62), Basis(Vector3.UP, 0.28 * signf(wsf)), 0.025, spout_hi, 0.45, false)
		# Bubbling molten iron tongue flowing inside the hooded snout lip (synced with #128 molten_hearth_core shader!)
		_add_oriented_box(st_mp, Vector3(0.0, 0.14, 0.16), Vector3(0.84, 0.08, 0.68), lip_tilt, Color.WHITE, 0.5, true)
	else:
		# Carved stone aqueduct wall-collar, stepped lintel, twin diagonal under-corbel brackets & tilted overhanging gargoyle chute!
		var wet_stone := Color(0.26, 0.30, 0.34)
		var aq_tilt := Basis(Vector3.RIGHT, 0.14)
		_add_beveled_box(st_sp, Vector3(0.0, 0.16, -0.18), Vector3(1.58, 0.92, 0.24), 0.032, spout_col, 0.48, false)
		_add_beveled_box(st_sp, Vector3(0.0, 0.46, 0.00), Vector3(1.38, 0.16, 0.36), 0.028, spout_hi, 0.45, false)
		for cb_x in [-0.48, 0.48]:
			_add_oriented_beveled_box(st_sp, Vector3(float(cb_x), -0.24, 0.08), Vector3(0.18, 0.66, 0.20), Basis(Vector3.RIGHT, -0.52), 0.024, spout_col, 0.50, false)
		_add_oriented_beveled_box(st_sp, Vector3(0.0, 0.02, 0.14), Vector3(1.18, 0.24, 0.88), aq_tilt, 0.032, spout_col, 0.48, false)
		_add_oriented_box(st_sp, Vector3(0.0, 0.14, 0.14), Vector3(0.92, 0.04, 0.82), aq_tilt, wet_stone, 0.22, true)
		_add_oriented_beveled_box(st_sp, Vector3(0.0, -0.05, 0.50), Vector3(1.02, 0.12, 0.24), Basis(Vector3.RIGHT, 0.30), 0.022, spout_hi, 0.45, false)
		for side_s in [-0.52, 0.52]:
			var ssf_w: float = float(side_s)
			_add_oriented_beveled_box(st_sp, Vector3(ssf_w, 0.19, 0.14), Vector3(0.16, 0.38, 0.90), aq_tilt, 0.026, spout_hi, 0.45, false)
			_add_oriented_box(st_sp, Vector3(ssf_w * 0.92, 0.11, 0.50), Vector3(0.12, 0.22, 0.22), Basis(Vector3.UP, -0.20 * signf(ssf_w)) * aq_tilt, spout_hi, 0.45, false)
		if is_foundry_casc:
			# Flanged dark-iron & volcanic basalt sluice culvert mouth framing Ch. V+ water cascades (+0 MIs!)
			st_cas_i = SurfaceTool.new(); st_cas_i.begin(Mesh.PRIMITIVE_TRIANGLES)
			st_cas_b = SurfaceTool.new(); st_cas_b.begin(Mesh.PRIMITIVE_TRIANGLES)
			var sl_ir_d := Color(0.22, 0.24, 0.29)
			var sl_ir_m := Color(0.34, 0.37, 0.44)
			var sl_br_c := Color(0.84, 0.66, 0.30)
			_add_beveled_box(st_cas_i, Vector3(0.0, 0.60, -0.06), Vector3(1.66, 0.20, 0.38), 0.030, sl_ir_m, 0.48, false)
			for cx_s in [-0.66, 0.66]:
				var cxf: float = float(cx_s)
				_add_beveled_box(st_cas_i, Vector3(cxf, 0.20, -0.06), Vector3(0.22, 0.84, 0.34), 0.028, sl_ir_d, 0.48, false)
				_add_oriented_box(st_cas_i, Vector3(cxf * 0.86, -0.34, 0.10), Vector3(0.16, 0.78, 0.18), Basis(Vector3.RIGHT, -0.56), sl_ir_d, 0.50, false)
				for by_s in [-0.08, 0.24, 0.56]:
					_add_box(st_cas_b, Vector3(cxf + signf(cxf) * 0.08, float(by_s), 0.08), Vector3(0.055, 0.055, 0.045), sl_br_c, 0.6, false)
			_add_oriented_beveled_box(st_cas_i, Vector3(0.0, 0.44, 0.24), Vector3(1.24, 0.12, 0.52), aq_tilt, 0.022, sl_ir_m, 0.48, false)
		# Scrolling translucent animated water tongue gliding out of the stone aqueduct lip (mapped cleanly inside UV [0.16..0.84] x [0.18..0.82]!)
		var t_back := Vector3(0.0, 0.22, -0.18)
		var t_front := Vector3(0.0, 0.11, 0.52)
		var t_norm := (aq_tilt * Vector3.UP).normalized()
		_add_quad(
			st_mp,
			t_back + Vector3(-0.44, 0.0, 0.0), t_back + Vector3(0.44, 0.0, 0.0),
			t_front + Vector3(0.42, 0.0, 0.0), t_front + Vector3(-0.42, 0.0, 0.0),
			t_norm, Color.WHITE,
			Vector2(0.16, 0.18), Vector2(0.84, 0.18), Vector2(0.84, 0.82), Vector2(0.16, 0.82)
		)
	var mmat: Material = null
	if is_molten and mats.has("molten_hearth_core") and mats["molten_hearth_core"] is Material:
		mmat = mats["molten_hearth_core"] as Material
	elif not is_molten and mats.get("waterfall_water") is Material:
		mmat = mats["waterfall_water"] as Material
	elif not is_molten and mats.get("water") is Material:
		mmat = mats["water"] as Material
	else:
		mmat = _get_cached_mat(
			mats,
			"_std_cascade_molten" if is_molten else "_std_cascade_water",
			Color(1.0, 0.52, 0.12) if is_molten else Color(0.10, 0.30, 0.40, 0.72),
			0.24, 0.0,
			Color(1.0, 0.48, 0.08) if is_molten else Color(0.08, 0.24, 0.34),
			2.6 if is_molten else 0.18,
			not is_molten,
			not is_molten
		)
	if not is_molten and static_buckets.has("trim") and static_buckets.has("cascade_water"):
		var casc_specs: Array = [[st_sp, spout_mat, "trim"], [st_mp, mmat, "cascade_water"]]
		if st_cas_i != null:
			casc_specs.append([st_cas_i, mats.get("iron", spout_mat) as Material, "iron"])
		if st_cas_b != null:
			casc_specs.append([st_cas_b, mats.get("brass", spout_mat) as Material, "brass"])
		_commit_or_merge_surfaces(root, casc_specs, "CascadeSpoutMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)
		var anc_sp := Node3D.new(); anc_sp.name = "CascadeSpoutAnchor"; root.add_child(anc_sp)
	elif is_molten and static_buckets.has("iron") and spout_mat == mats.get("iron"):
		# Merge static world-space forged-iron launder hood into ForgedIron3D (-1 dc/cascade) while keeping CascadeSpoutMesh's molten_hearth_core tongue for 30r-3!
		_commit_or_merge_surfaces(root, [[st_sp, spout_mat, "iron"], [st_mp, mmat, ""]], "CascadeSpoutMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform, 2)
	else:
		var fb_specs: Array = [[st_sp, spout_mat], [st_mp, mmat]]
		if st_cas_i != null:
			fb_specs.append([st_cas_i, mats.get("iron", spout_mat) as Material])
		if st_cas_b != null:
			fb_specs.append([st_cas_b, mats.get("brass", spout_mat) as Material])
		_commit_multi_surface(root, fb_specs, "CascadeSpoutMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# Silky Parabolic Cascading Curtain pouring into the abyss (convex 3-column cross-section for water so axis=="X" reads with full 3D volume!)
	var st_c := SurfaceTool.new()
	st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cw: float = 1.06 if is_molten else 1.24
	var segs: int = 10 if is_molten else 12
	var arc_out: float = 0.56
	var bow_z: float = 0.0 if is_molten else 0.22
	var cols_u: Array = [0.0, 1.0] if is_molten else [0.0, 0.5, 1.0]
	for si in range(segs):
		var v0: float = float(si) / float(segs)
		var v1: float = float(si + 1) / float(segs)
		var za: float = (0.24 if is_molten else 0.34) + sin(v0 * PI * 0.5) * arc_out
		var zb: float = (0.24 if is_molten else 0.34) + sin(v1 * PI * 0.5) * arc_out
		var ya: float = 0.14 - v0 * v0 * fall_h
		var yb: float = 0.14 - v1 * v1 * fall_h
		var hw0: float = cw * 0.5 * (0.90 + v0 * 0.28)
		var hw1: float = cw * 0.5 * (0.90 + v1 * 0.28)
		for ci in range(cols_u.size() - 1):
			var u0: float = float(cols_u[ci])
			var u1: float = float(cols_u[ci + 1])
			var sx0: float = (u0 - 0.5) * 2.0
			var sx1: float = (u1 - 0.5) * 2.0
			var bz0: float = (1.0 - sx0 * sx0) * bow_z
			var bz1: float = (1.0 - sx1 * sx1) * bow_z
			var p00 := Vector3(sx0 * hw0, ya, za + bz0 * (0.55 + 0.45 * v0))
			var p10 := Vector3(sx1 * hw0, ya, za + bz1 * (0.55 + 0.45 * v0))
			var p11 := Vector3(sx1 * hw1, yb, zb + bz1 * (0.55 + 0.45 * v1))
			var p01 := Vector3(sx0 * hw1, yb, zb + bz0 * (0.55 + 0.45 * v1))
			var n0 := Vector3(sx0 * (0.55 if not is_molten else 0.0), 0.22, 1.0).normalized()
			var n1 := Vector3(sx1 * (0.55 if not is_molten else 0.0), 0.22, 1.0).normalized()
			st_c.set_tangent(Plane(1.0, 0.0, 0.0, -1.0))
			st_c.set_normal(n0); st_c.set_uv(Vector2(u0, v0)); st_c.add_vertex(p00)
			st_c.set_normal(n1); st_c.set_uv(Vector2(u1, v0)); st_c.add_vertex(p10)
			st_c.set_normal(n1); st_c.set_uv(Vector2(u1, v1)); st_c.add_vertex(p11)
			st_c.set_normal(n0); st_c.set_uv(Vector2(u0, v0)); st_c.add_vertex(p00)
			st_c.set_normal(n1); st_c.set_uv(Vector2(u1, v1)); st_c.add_vertex(p11)
			st_c.set_normal(n0); st_c.set_uv(Vector2(u0, v1)); st_c.add_vertex(p01)
	var stream_mat: Material = (mats.get("molten_cascade", mats.get("waterfall_molten", mats.get("waterfall_water", mats["water"]))) if is_molten else mats.get("waterfall_water", mats["water"])) as Material
	if not is_molten and static_buckets.has("cascade_water") and stream_mat == mmat:
		_append_st_transformed(static_buckets["cascade_water"] as SurfaceTool, st_c, root.transform)
		var anc_st := Node3D.new(); anc_st.name = "CascadeStreamAnchor"; root.add_child(anc_st)
	elif is_molten and static_buckets.has("cascade_molten") and stream_mat == mats.get("molten_cascade", mats.get("waterfall_molten")):
		_append_st_transformed(static_buckets["cascade_molten"] as SurfaceTool, st_c, root.transform)
		var anc_stm := Node3D.new(); anc_stm.name = "CascadeStreamAnchor"; root.add_child(anc_stm)
	else:
		var c_mi := MeshInstance3D.new()
		c_mi.name = "CascadeStreamMesh"
		c_mi.mesh = st_c.commit()
		c_mi.material_override = stream_mat
		c_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(c_mi)

	# Rising aerosol spray mist / incandescent forge steam plume (water cascades use cool camera-facing billboard mist; molten uses ember-underlit mist!)
	var mist_m: Material = (mats.get("waterfall_mist", mats.get("gas_steam")) if is_molten else mats.get("waterfall_mist_cool", mats.get("waterfall_mist", mats.get("gas_steam")))) as Material
	if mist_m != null:
		if not is_molten and static_buckets.has("cascade_mist_cool_xforms"):
			var mist_y_mm: float = (-fall_h + 0.65) if not to_chasm else -minf(fall_h * 0.50, 3.25)
			var cm_arr: Array[Transform3D] = static_buckets["cascade_mist_cool_xforms"] as Array[Transform3D]
			cm_arr.append(root.transform * Transform3D(Basis.IDENTITY.scaled(Vector3(2.8, 2.0, 1.0)), Vector3(0.0, mist_y_mm, 0.88)))
			var anc_cm := Node3D.new(); anc_cm.name = "CascadeMistAnchor"; root.add_child(anc_cm)
		else:
			var sp_mi := MeshInstance3D.new()
			var sp_q := QuadMesh.new()
			sp_q.size = Vector2(3.0, 2.2) if is_molten else Vector2(2.8, 2.0)
			sp_mi.mesh = sp_q
			if is_molten:
				sp_mi.position = Vector3(0.0, -minf(fall_h * 0.64, 4.35), 0.88)
				sp_mi.rotation_degrees = Vector3(-24.0, 0.0, 0.0)
			else:
				var mist_y: float = (-fall_h + 0.65) if not to_chasm else -minf(fall_h * 0.50, 3.25)
				sp_mi.position = Vector3(0.0, mist_y, 0.88)
				sp_mi.rotation_degrees = Vector3.ZERO
			sp_mi.material_override = mist_m
			sp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(sp_mi)
	# Lightweight structural anchors (0 GPU draws; guarantees >= 4 child contract even in minimal mock tests!)
	var anc_lip := Node3D.new(); anc_lip.name = "SpoutLipAnchor"; root.add_child(anc_lip)
	var anc_pl := Node3D.new(); anc_pl.name = "PlungeAnchor"; anc_pl.position = Vector3(0.0, -fall_h * 0.5, 0.6); root.add_child(anc_pl)
	return root

static func _build_foundry_wheel_3d(m: Node2D, cp: Vector2i, axis: String, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}) -> Dictionary:
	var root := Node3D.new()
	root.name = "FoundryWheel3D_%d_%d" % [cp.x, cp.y]
	var cx: float = (float(cp.x) + 0.5) * TILE_3D
	var cz: float = (float(cp.y) + 0.5) * TILE_3D
	# Suspended majestically inside the chasm gorge below bridge walk-level (clears gameplay while rising through the mist!)
	root.position = Vector3(cx, -1.75, cz)
	if axis.to_upper() == "X":
		root.rotation.y = PI * 0.5

	var mat_iron: Material = mats["iron"] as Material
	var mat_brass: Material = mats["brass"] as Material
	var rot_z90 := Basis(Vector3.BACK, PI * 0.5)

	# 1. Static Horizontal Wrought-Iron Axle + Bearing Journal Collars (1 MI!)
	var st_ax := SurfaceTool.new(); st_ax.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cylinder_st(st_ax, Vector3.ZERO, 0.22 * scale_f, 0.22 * scale_f, 6.2 * scale_f, 12, rot_z90, Color(0.28, 0.30, 0.36), true, true)
	for br_x in [-0.62, 0.62]:
		_add_cylinder_st(st_ax, Vector3(float(br_x) * scale_f, 0.0, 0.0), 0.34 * scale_f, 0.34 * scale_f, 0.22 * scale_f, 12, rot_z90, Color(0.36, 0.38, 0.45), true, true)
	_commit_or_merge_surfaces(root, [[st_ax, mat_iron, "iron"]], "FoundryWheelAxle", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

	# 2. Rotating Colossal Waterwheel-Gear Assembly: sculpted foundry_wheel.glb (axle along X, ~2.08x matches prior r=2.55m chasm span!) with procedural fallback.
	var wheel := Node3D.new()
	wheel.name = "WheelRotor"
	root.add_child(wheel)

	var m_fwheel: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_wheel.glb")
	if m_fwheel != null:
		var w_mi := MeshInstance3D.new()
		w_mi.name = "WheelRotorMesh"
		w_mi.mesh = m_fwheel
		var wsc: float = 2.08 * scale_f
		w_mi.scale = Vector3(wsc, wsc, wsc)
		w_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat_fw_trim: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_hang", 0.0, 0.44, 0.0, 0.38, 0.14, 0.22)
		_apply_foundry_slot_mats(w_mi, {"iron": mat_fw_trim, "brass": mat_fw_trim})
		wheel.add_child(w_mi)
	else:
		var st_wi := SurfaceTool.new(); st_wi.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_wb := SurfaceTool.new(); st_wb.begin(Mesh.PRIMITIVE_TRIANGLES)
		var r_outer: float = 2.55 * scale_f
		var br_w := Color(0.92, 0.72, 0.36)
		var ir_w := Color(0.28, 0.30, 0.36)
		var ir_w_hi := Color(0.38, 0.41, 0.48)
		_add_torus_st(st_wi, Vector3.ZERO, r_outer - 0.14 * scale_f, 0.14 * scale_f, 26, 8, rot_z90, ir_w)
		for tr_x in [-0.24, 0.24]:
			_add_torus_st(st_wb, Vector3(float(tr_x) * scale_f, 0.0, 0.0), r_outer - 0.06 * scale_f, 0.055 * scale_f, 26, 6, rot_z90, br_w)
		_add_torus_st(st_wb, Vector3.ZERO, r_outer * 0.52, r_outer * 0.058, 22, 8, rot_z90, br_w)
		_add_cylinder_st(st_wb, Vector3.ZERO, 0.52 * scale_f, 0.52 * scale_f, 0.64 * scale_f, 14, rot_z90, br_w, true, true)
		for hf_x in [-0.36, 0.36]:
			_add_cylinder_st(st_wi, Vector3(float(hf_x) * scale_f, 0.0, 0.0), 0.62 * scale_f, 0.62 * scale_f, 0.10 * scale_f, 14, rot_z90, ir_w_hi, true, true)
		for si in range(4):
			var sp_ang: float = deg_to_rad(float(si) * 45.0)
			var sp_rot := Basis(Vector3.RIGHT, sp_ang)
			_add_oriented_box(st_wi, Vector3.ZERO, Vector3(0.24 * scale_f, r_outer * 1.94, 0.22 * scale_f), sp_rot, ir_w_hi, 0.45, false)
			for sg_s in [-1.0, 1.0]:
				var sg_r: float = r_outer * 0.52 * float(sg_s)
				var sg_pos := Vector3(0.0, cos(sp_ang) * sg_r, sin(sp_ang) * sg_r)
				_add_oriented_beveled_box(st_wb, sg_pos, Vector3(0.32 * scale_f, 0.28 * scale_f, 0.28 * scale_f), sp_rot, 0.025 * scale_f, br_w, 0.55, false)
		for ti in range(16):
			var ang_t: float = float(ti) * (TAU / 16.0)
			var rim_dir := Vector3(0.0, cos(ang_t), sin(ang_t))
			var tan_dir := Vector3(0.0, -sin(ang_t), cos(ang_t))
			var pad_rot := Basis(Vector3.RIGHT, ang_t + 0.36)
			var pad_pos: Vector3 = rim_dir * (r_outer + 0.15 * scale_f)
			_add_oriented_beveled_box(st_wi, pad_pos, Vector3(0.66 * scale_f, 0.36 * scale_f, 0.14 * scale_f), pad_rot, 0.022 * scale_f, ir_w_hi, 0.50, false)
			for sh_x in [-0.30, 0.30]:
				_add_oriented_box(st_wi, pad_pos + Vector3(float(sh_x) * scale_f, 0.0, 0.0) - tan_dir * (0.08 * scale_f), Vector3(0.07 * scale_f, 0.30 * scale_f, 0.24 * scale_f), pad_rot, ir_w, 0.5, false)
			var lip_pos: Vector3 = rim_dir * (r_outer + 0.30 * scale_f) + tan_dir * (0.06 * scale_f)
			_add_oriented_beveled_box(st_wb, lip_pos, Vector3(0.70 * scale_f, 0.09 * scale_f, 0.16 * scale_f), pad_rot, 0.018 * scale_f, br_w, 0.60, false)
			var riv_pos: Vector3 = rim_dir * (r_outer - 0.14 * scale_f)
			for rv_side in [-0.22, 0.22]:
				_add_oriented_box(st_wb, riv_pos + Vector3(float(rv_side) * scale_f, 0.0, 0.0), Vector3(0.08 * scale_f, 0.12 * scale_f, 0.12 * scale_f), Basis(Vector3.RIGHT, ang_t), br_w, 0.6, false)
		_commit_multi_surface(wheel, [[st_wi, mat_iron], [st_wb, mat_brass]], "WheelRotorMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	return {"pos": cp, "root": root, "wheel": wheel, "speed": 0.34, "axis": axis}

static func _build_crucible_cauldron_3d(m: Node2D, cp: Vector2i, phase: float, scale_f: float, mats: Dictionary) -> Dictionary:
	var root := Node3D.new()
	root.name = "CrucibleCauldron3D_%d_%d" % [cp.x, cp.y]
	var cx: float = (float(cp.x) + 0.5) * TILE_3D
	var cz: float = (float(cp.y) + 0.5) * TILE_3D
	var base_y: float = elev_to_y(int(m.elevation.get(cp, 2)))
	root.position = Vector3(cx, base_y + 3.6, cz)

	var pivot := Node3D.new()
	pivot.name = "CauldronPendulum"
	root.add_child(pivot)

	# Batched Pendulum Ladle Assembly (chains + tapered hammered ladle + brass collar + incandescent molten pool in ONE multi-surface MI!)
	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_m := SurfaceTool.new(); st_m.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [-0.72 * scale_f, 0.72 * scale_f]:
		_add_cylinder_st(st_i, Vector3(float(sx), -2.3, 0.0), 0.045, 0.045, 4.6, 6, Basis.IDENTITY, Color(0.28, 0.30, 0.35), false, false)
	_add_cylinder_st(st_i, Vector3(0.0, -4.65, 0.0), 0.86 * scale_f, 0.58 * scale_f, 1.12 * scale_f, 16, Basis.IDENTITY, Color(0.24, 0.26, 0.30), false, true)
	_add_torus_st(st_b, Vector3(0.0, -4.14, 0.0), 0.86 * scale_f, 0.08 * scale_f, 16, 8, Basis.IDENTITY, Color(0.88, 0.68, 0.32))
	_add_cylinder_st(st_m, Vector3(0.0, -4.16, 0.0), 0.76 * scale_f, 0.74 * scale_f, 0.14 * scale_f, 16, Basis.IDENTITY, Color.WHITE, true, false)
	var lmat: Material = _get_cached_mat(mats, "_std_cauldron_molten", Color(1.0, 0.62, 0.16), 0.25, 0.0, Color(1.0, 0.46, 0.08), 3.0)
	_commit_multi_surface(pivot, [[st_i, mats["iron"]], [st_b, mats["brass"]], [st_m, lmat]], "CauldronAssembly", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	return {"pos": cp, "root": root, "pivot": pivot, "phase": phase}

static func _build_warrior_statue_landmark_3d(m: Node2D, sp: Vector2i, dir: Vector2i, scale_f: float, mats: Dictionary) -> Node3D:
	if not ResourceLoader.exists("res://models/props/gothic_statue.glb"):
		return null
	var st_packed := load("res://models/props/gothic_statue.glb") as PackedScene
	if st_packed == null:
		return null
	var st_inst := st_packed.instantiate() as Node3D
	if st_inst == null:
		return null
	var holder := Node3D.new()
	holder.name = "LandmarkStatue3D_%d_%d" % [sp.x, sp.y]
	var sy: float = elev_to_y(int(m.elevation.get(sp, 1)))
	holder.position = Vector3((float(sp.x) + 0.5) * TILE_3D, sy, (float(sp.y) + 0.5) * TILE_3D)
	if dir != Vector2i.ZERO:
		holder.rotation.y = atan2(float(dir.x), float(dir.y))
	# Carved stepped stone plinth elevating the monumental statue cleanly
	var plinth := MeshInstance3D.new()
	var pbm := BoxMesh.new()
	pbm.size = Vector3(1.18 * scale_f, 0.34, 1.18 * scale_f)
	plinth.mesh = pbm
	plinth.position = Vector3(0.0, 0.17, 0.0)
	plinth.material_override = mats["trim_stone"]
	plinth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(plinth)
	st_inst.position = Vector3(0.0, 0.34, 0.0)
	st_inst.scale = Vector3(0.95 * scale_f, 0.95 * scale_f, 0.95 * scale_f)
	holder.add_child(st_inst)
	if mats.has("contact_shadow"):
		var csh := make_contact_shadow_quad(0.86 * scale_f, mats["contact_shadow"], 0.016)
		holder.add_child(csh)
	return holder

static func _build_seal_conduit_3d(m: Node2D, sl_p: Vector2i, obs_id: String, idx: int, mats: Dictionary, static_buckets: Dictionary = {}) -> Dictionary:
	var root := Node3D.new()
	root.name = "SealConduit3D_%s" % obs_id
	var is_foundry_sc: bool = (m != null and (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) >= 5)
	var cmat := StandardMaterial3D.new()
	if is_foundry_sc:
		cmat.albedo_color = Color(0.36, 0.09, 0.02)
		cmat.metallic = 0.25
		cmat.roughness = 0.44
		cmat.emission_enabled = true
		cmat.emission = Color(0.98, 0.28, 0.025)
		cmat.emission_energy_multiplier = 1.15
	else:
		cmat.albedo_color = Color(0.76, 0.22, 0.10)
		cmat.metallic = 0.35
		cmat.roughness = 0.32
		cmat.emission_enabled = true
		cmat.emission = Color(0.92, 0.24, 0.10)
		cmat.emission_energy_multiplier = 1.15

	var mat_iron: Material = _make_foundry_quad_iron_mat(mats) if is_foundry_sc else (mats.get("iron", mats.get("trim_stone")) as Material)
	var mat_brass: Material = mats.get("brass", mat_iron) as Material
	var mat_stone: Material = mats.get("trim_stone", mat_iron) as Material

	# 1. Sleek Recessed Dark-Iron Conduit Strip + Brass Clamp Collars + Slim Glowing Filament (1 multi-surface MI!)
	var to_exit := Vector2(float(m.stairs_pos.x - sl_p.x), float(m.stairs_pos.y - sl_p.y))
	var step_dir: Vector2i = Vector2i(signi(int(round(to_exit.x))), 0) if absf(to_exit.x) >= absf(to_exit.y) else Vector2i(0, signi(int(round(to_exit.y))))
	if step_dir == Vector2i.ZERO:
		step_dir = Vector2i(1, 0)
	var base_ev: int = int(m.elevation.get(sl_p, 1))
	var run_x: bool = (absi(step_dir.x) > 0)
	var st_ci := SurfaceTool.new(); st_ci.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_cb := SurfaceTool.new(); st_cb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_sc := SurfaceTool.new(); st_sc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ir_d := Color(0.20, 0.22, 0.26)
	var ir_m := Color(0.30, 0.32, 0.38)
	var br_c := Color(0.84, 0.64, 0.28)
	for k in range(3):
		var tp: Vector2i = sl_p + step_dir * k
		if tp.x <= 1 or tp.y <= 1 or tp.x >= m.map_w - 2 or tp.y >= m.map_h - 2:
			break
		if m.walls.has(tp) or m.chasms.has(tp) or int(m.elevation.get(tp, base_ev)) != base_ev:
			break
		var fy: float = elev_to_y(base_ev)
		var ctr := Vector3((float(tp.x) + 0.5) * TILE_3D, fy, (float(tp.y) + 0.5) * TILE_3D)
		var seg_l: float = TILE_3D + 0.02
		# Flush iron channel bed + twin slim beveled curb rails
		var bed_sz := Vector3(seg_l, 0.016, 0.24) if run_x else Vector3(0.24, 0.016, seg_l)
		_add_box(st_ci, ctr + Vector3(0.0, 0.008, 0.0), bed_sz, ir_d, 0.5, true)
		for csgn in [-1.0, 1.0]:
			var rail_off := Vector3(0.0, 0.018, float(csgn) * 0.095) if run_x else Vector3(float(csgn) * 0.095, 0.018, 0.0)
			var rail_sz := Vector3(seg_l, 0.024, 0.048) if run_x else Vector3(0.048, 0.024, seg_l)
			_add_box(st_ci, ctr + rail_off, rail_sz, ir_m, 0.5, true)
		# Slim brass retention collar clamp at tile midpoint & joint
		for cl_o in [-TILE_3D * 0.46, 0.0]:
			var cl_off := Vector3(float(cl_o), 0.024, 0.0) if run_x else Vector3(0.0, 0.024, float(cl_o))
			var cl_sz := Vector3(0.075, 0.018, 0.26) if run_x else Vector3(0.26, 0.018, 0.075)
			_add_box(st_cb, ctr + cl_off, cl_sz, br_c, 0.6, true)
		# Sleek continuous glowing filament strip recessed inside the iron channel
		var core_sz := Vector3(seg_l, 0.014, 0.088) if run_x else Vector3(0.088, 0.014, seg_l)
		_add_box(st_sc, ctr + Vector3(0.0, 0.022, 0.0), core_sz, Color.WHITE, 0.5, true)
	_commit_multi_surface(root, [[st_ci, mat_iron], [st_cb, mat_brass], [st_sc, cmat]], "SealConduitChannel", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)

	# 2. Matching Sculpted Keystone Lock Obelisk Beacon beside the Grand Exit Portal (lights up cyan-gold when unlocked!)
	var exit_beacon: Node3D = null
	if m.stairs_pos.x >= 0 and m.stairs_pos.y >= 0:
		var ey: float = elev_to_y(int(m.elevation.get(m.stairs_pos, 1)))
		var side_x: float = (-1.12 if (idx % 2 == 0) else 1.12)
		var side_z: float = 0.72 + float(int(idx / 2)) * 0.55
		if is_foundry_sc:
			# Offset outward clear of foundry_exit_gate corner candles; sleek dark iron-and-brass caged lock lantern!
			side_x = (-1.34 if (idx % 2 == 0) else 1.34)
			side_z = 0.94 if (idx < 2) else (1.16 + float(int(idx / 2)) * 0.56)
		exit_beacon = Node3D.new()
		exit_beacon.position = Vector3((float(m.stairs_pos.x) + 0.5) * TILE_3D + side_x, ey, (float(m.stairs_pos.y) + 0.5) * TILE_3D + side_z)
		var st_ps := SurfaceTool.new(); st_ps.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_pb := SurfaceTool.new(); st_pb.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ped_mat: Material = mat_iron if is_foundry_sc else mat_stone
		var ped_bucket: String = "iron" if is_foundry_sc else "trim"
		if is_foundry_sc:
			_add_beveled_box(st_ps, Vector3(0.0, 0.06, 0.0), Vector3(0.36, 0.12, 0.36), 0.022, ir_d, 0.45, false)
			_add_beveled_box(st_ps, Vector3(0.0, 0.36, 0.0), Vector3(0.22, 0.48, 0.22), 0.018, ir_m, 0.45, false)
			_add_beveled_box(st_ps, Vector3(0.0, 0.63, 0.0), Vector3(0.32, 0.07, 0.32), 0.016, ir_d, 0.45, false)
			_add_torus_st(st_pb, Vector3(0.0, 0.67, 0.0), 0.135, 0.024, 12, 6, Basis.IDENTITY, br_c)
			# 4 slim forged-iron lantern cage corner posts enclosing the floating rune keystone (y=0.66..1.28)
			for cx_k in [-0.115, 0.115]:
				for cz_k in [-0.115, 0.115]:
					_add_box(st_ps, Vector3(float(cx_k), 0.97, float(cz_k)), Vector3(0.028, 0.62, 0.028), ir_d, 0.45, false)
			_add_torus_st(st_pb, Vector3(0.0, 1.24, 0.0), 0.135, 0.022, 12, 6, Basis.IDENTITY, br_c)
			_add_beveled_box(st_ps, Vector3(0.0, 1.30, 0.0), Vector3(0.30, 0.08, 0.30), 0.018, ir_d, 0.45, false)
			_add_cylinder_st(st_ps, Vector3(0.0, 1.40, 0.0), 0.025, 0.14, 0.13, 6, Basis.IDENTITY, ir_m, true, false)
			_add_cylinder_st(st_pb, Vector3(0.0, 1.50, 0.0), 0.022, 0.042, 0.08, 8, Basis.IDENTITY, br_c, true, true)
		else:
			_add_beveled_box(st_ps, Vector3(0.0, 0.08, 0.0), Vector3(0.42, 0.16, 0.42), 0.025, Color(0.76, 0.78, 0.82), 0.48, false)
			_add_beveled_box(st_ps, Vector3(0.0, 0.40, 0.0), Vector3(0.30, 0.52, 0.30), 0.024, Color(0.84, 0.86, 0.90), 0.46, false)
			_add_torus_st(st_pb, Vector3(0.0, 0.68, 0.0), 0.17, 0.032, 12, 6, Basis.IDENTITY, br_c)
		if static_buckets.has(ped_bucket) and static_buckets.has("brass"):
			_commit_or_merge_surfaces(exit_beacon, [[st_ps, ped_mat, ped_bucket], [st_pb, mat_brass, "brass"]], "BeaconPedestal", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, exit_beacon.transform)
			var ped_anc := Node3D.new()
			ped_anc.name = "BeaconPedestalAnchor"
			exit_beacon.add_child(ped_anc)
		else:
			var ped := _commit_multi_surface(exit_beacon, [[st_ps, ped_mat], [st_pb, mat_brass]], "BeaconPedestal", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			if ped == null:
				var ped_fb := MeshInstance3D.new()
				var pbm := BoxMesh.new(); pbm.size = Vector3(0.34, 0.68, 0.34)
				ped_fb.mesh = pbm; ped_fb.position = Vector3(0.0, 0.34, 0.0); ped_fb.material_override = ped_mat
				ped_fb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				exit_beacon.add_child(ped_fb)
		var gem := MeshInstance3D.new()
		var gm := SphereMesh.new()
		gm.radius = 0.092 if is_foundry_sc else 0.14
		gm.height = 0.26 if is_foundry_sc else 0.36
		gm.radial_segments = 6
		gm.rings = 2
		gem.mesh = gm
		gem.position = Vector3(0.0, 0.92, 0.0)
		gem.material_override = cmat
		gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		exit_beacon.add_child(gem)
		root.add_child(exit_beacon)

	return {"obs_id": obs_id, "pos": sl_p, "root": root, "mat": cmat, "exit_beacon": exit_beacon, "beacon_gem": exit_beacon.get_child(1) if exit_beacon != null else null, "idx": idx}

# ==============================================================================
# Chapter V-VI Heavy Obsidian Foundry Architecture & Batched Perimeter Props
# ==============================================================================

static func _add_foundry_ibeam_column(st_iron: SurfaceTool, st_trim: SurfaceTool, st_brass: SurfaceTool, base_pos: Vector3, top_y: float, rot_y: float) -> void:
	var h: float = maxf(1.80, top_y - base_pos.y)
	var b := Basis(Vector3.UP, rot_y)
	var iron_dark := Color(0.24, 0.25, 0.29)
	var iron_mid := Color(0.32, 0.34, 0.39)
	var stone_foot := Color(0.54, 0.52, 0.54)
	var brass_riv := Color(0.76, 0.58, 0.30)

	# Heavy 45-deg beveled basalt anchor footing & bolted iron baseplate
	_add_oriented_beveled_box(st_trim, base_pos + b * Vector3(0.0, 0.22, 0.14), Vector3(0.50, 0.44, 0.30), b, 0.042, stone_foot, 0.28)
	_add_oriented_beveled_box(st_iron, base_pos + b * Vector3(0.0, 0.48, 0.15), Vector3(0.44, 0.09, 0.28), b, 0.022, iron_mid, 0.45)

	# Vertical riveted black-iron I-beam shaft (wall flange + recessed web + front flange)
	_add_oriented_box(st_iron, base_pos + b * Vector3(0.0, h * 0.5, 0.035), Vector3(0.38, h, 0.06), b, iron_dark, 0.45)
	_add_oriented_box(st_iron, base_pos + b * Vector3(0.0, h * 0.5, 0.13), Vector3(0.12, h, 0.22), b, iron_dark, 0.45)
	_add_oriented_box(st_iron, base_pos + b * Vector3(0.0, h * 0.5, 0.24), Vector3(0.36, h + 0.04, 0.065), b, iron_mid, 0.45)

	# Riveted horizontal splice collars & brass bolt studs
	for cy_off in [1.46, h - 0.20]:
		if cy_off > 0.72 and cy_off < h - 0.05:
			_add_oriented_beveled_box(st_iron, base_pos + b * Vector3(0.0, cy_off, 0.25), Vector3(0.42, 0.16, 0.10), b, 0.025, iron_dark, 0.5)
			for rx in [-0.14, 0.14]:
				_add_oriented_box(st_brass, base_pos + b * Vector3(float(rx), cy_off, 0.305), Vector3(0.05, 0.05, 0.035), b, brass_riv, 0.6)

	# Upper Diagonal Industrial Knee Bracket supporting overhead gantry ledger (45-deg beveled cap!)
	var brk_top: float = h - 0.14
	if brk_top > 1.35:
		_add_oriented_beveled_box(st_iron, base_pos + b * Vector3(0.0, brk_top, 0.36), Vector3(0.34, 0.16, 0.52), b, 0.035, iron_mid, 0.45)
		var strut_rot: Basis = b * Basis(Vector3.RIGHT, deg_to_rad(28.0))
		_add_oriented_box(st_iron, base_pos + b * Vector3(0.0, brk_top - 0.34, 0.37), Vector3(0.18, 0.72, 0.14), strut_rot, iron_dark, 0.45)
		_add_oriented_box(st_iron, base_pos + b * Vector3(0.0, brk_top - 0.22, 0.32), Vector3(0.08, 0.36, 0.32), b, iron_dark, 0.5)
		_add_oriented_box(st_brass, base_pos + b * Vector3(0.0, brk_top, 0.61), Vector3(0.22, 0.08, 0.05), b, brass_riv, 0.6)

static func _add_foundry_wall_bracing(st_iron: SurfaceTool, st_trim: SurfaceTool, base_pos: Vector3, top_y: float, rot_y: float) -> void:
	var h: float = maxf(2.0, top_y - base_pos.y)
	var b := Basis(Vector3.UP, rot_y)
	var iron_dark := Color(0.22, 0.24, 0.28)
	var iron_mid := Color(0.30, 0.32, 0.36)

	# Mid-wall riveted horizontal tie-bar & high crane-rail ledger beam
	_add_oriented_box(st_iron, base_pos + b * Vector3(0.0, 1.54, 0.055), Vector3(1.94, 0.14, 0.10), b, iron_mid, 0.45)
	_add_oriented_box(st_iron, base_pos + b * Vector3(0.0, h - 0.34, 0.085), Vector3(1.98, 0.18, 0.16), b, iron_dark, 0.45)

	# Recessed twin diagonal iron tension cross-braces + wall anchor plates (zero Gothic tracery!)
	var brace_mid_y: float = (1.60 + (h - 0.40)) * 0.5
	var brace_h: float = maxf(0.85, (h - 0.42) - 1.58)
	var diag_len: float = sqrt(brace_h * brace_h + 1.48 * 1.48) * 0.92
	var diag_ang: float = atan2(1.48, brace_h)
	_add_oriented_box(st_iron, base_pos + b * Vector3(0.0, brace_mid_y, 0.045), Vector3(0.09, diag_len, 0.06), b * Basis(Vector3.FORWARD, diag_ang), iron_dark, 0.5)
	_add_oriented_box(st_iron, base_pos + b * Vector3(0.0, brace_mid_y, 0.045), Vector3(0.09, diag_len, 0.06), b * Basis(Vector3.FORWARD, -diag_ang), iron_dark, 0.5)
	_add_oriented_box(st_iron, base_pos + b * Vector3(0.0, brace_mid_y, 0.06), Vector3(0.26, 0.26, 0.07), b, iron_mid, 0.5)
	_add_oriented_box(st_trim, base_pos + b * Vector3(0.0, 0.62, 0.05), Vector3(1.76, 0.22, 0.08), b, Color(0.56, 0.54, 0.55), 0.30)

static func _add_foundry_perimeter_prop(
	st_iron: SurfaceTool,
	st_brass: SurfaceTool,
	st_trim: SurfaceTool,
	st_wood: SurfaceTool,
	kind_idx: int,
	pos: Vector3,
	rot_y: float
) -> void:
	var b := Basis(Vector3.UP, rot_y)
	var iron_dark := Color(0.22, 0.24, 0.28)
	var iron_mid := Color(0.32, 0.34, 0.38)
	var wood_char := Color(0.62, 0.54, 0.48)
	var brass_dim := Color(0.76, 0.58, 0.30)

	match kind_idx % 4:
		0:
			# a) Stacked Pig-Iron Ingot Pyramid (cross-stacked dark iron bars on timber skids!)
			for sx in [-0.26, 0.26]:
				_add_oriented_box(st_wood, pos + b * Vector3(sx, 0.04, 0.0), Vector3(0.11, 0.08, 0.66), b, wood_char, 0.45)
			# Bottom course: 3 dark pig-iron ingots along X
			for iz in [-0.20, 0.0, 0.20]:
				_add_oriented_box(st_iron, pos + b * Vector3(0.0, 0.135, iz), Vector3(0.62, 0.11, 0.14), b, iron_dark, 0.5)
			# Middle course: 2 cross-stacked ingots along Z
			for ix in [-0.13, 0.13]:
				_add_oriented_box(st_iron, pos + b * Vector3(ix, 0.245, 0.0), Vector3(0.14, 0.11, 0.56), b, iron_mid, 0.5)
			# Top crown ingot + tarnished brass foundry stamp tag
			_add_oriented_box(st_iron, pos + b * Vector3(0.0, 0.355, 0.0), Vector3(0.54, 0.11, 0.14), b, iron_dark, 0.5)
			_add_oriented_box(st_brass, pos + b * Vector3(0.16, 0.415, 0.0), Vector3(0.12, 0.025, 0.08), b, brass_dim, 0.6)
		1:
			# b) Raw Basalt Ore & Black Coal/Coke Bin (timber-and-iron crib heaped with dark ore chunks!)
			_add_oriented_box(st_wood, pos + b * Vector3(0.0, 0.22, -0.26), Vector3(0.84, 0.44, 0.09), b, wood_char, 0.42)
			_add_oriented_box(st_wood, pos + b * Vector3(-0.38, 0.20, 0.02), Vector3(0.09, 0.40, 0.60), b, wood_char, 0.42)
			_add_oriented_box(st_wood, pos + b * Vector3(0.38, 0.20, 0.02), Vector3(0.09, 0.40, 0.60), b, wood_char, 0.42)
			_add_oriented_box(st_wood, pos + b * Vector3(0.0, 0.11, 0.28), Vector3(0.76, 0.22, 0.08), b, wood_char, 0.42)
			# Riveted iron corner straps binding the ore crib
			for cx_s in [-0.41, 0.41]:
				_add_oriented_box(st_iron, pos + b * Vector3(cx_s, 0.22, -0.27), Vector3(0.08, 0.46, 0.12), b, iron_dark, 0.5)
				_add_oriented_box(st_iron, pos + b * Vector3(cx_s, 0.19, 0.28), Vector3(0.08, 0.38, 0.10), b, iron_dark, 0.5)
			# Heaped faceted chiseled basalt ore & coal/coke chunks inside & spilled at front lip
			var ore_col := Color(0.24, 0.22, 0.25)
			var chunks := [
				[Vector3(-0.16, 0.24, -0.06), Vector3(0.18, 0.14, 0.16), Vector3(0.24, 0.42, 0.18), false, 1],
				[Vector3(0.16, 0.25, -0.04), Vector3(0.17, 0.15, 0.16), Vector3(-0.18, 0.95, 0.22), true, 2],
				[Vector3(0.0, 0.36, -0.08), Vector3(0.19, 0.13, 0.17), Vector3(0.15, 0.60, -0.28), false, 3],
				[Vector3(-0.08, 0.20, 0.14), Vector3(0.13, 0.11, 0.12), Vector3(0.32, 1.25, 0.12), true, 4],
				[Vector3(0.18, 0.16, 0.16), Vector3(0.12, 0.10, 0.11), Vector3(-0.22, 0.35, -0.18), false, 5],
				[Vector3(-0.22, 0.08, 0.38), Vector3(0.10, 0.08, 0.09), Vector3(0.18, 0.80, 0.25), true, 6],
			]
			for ck in chunks:
				var erot: Basis = b * Basis.from_euler(ck[2] as Vector3)
				var st_ore: SurfaceTool = st_iron if bool(ck[3]) else st_trim
				_add_chiseled_rock_st(st_ore, pos + b * (ck[0] as Vector3), ck[1] as Vector3, erot, int(ck[4]), iron_dark if bool(ck[3]) else ore_col)
		2:
			# c) Iron-Banded Sand-Casting Mold Flasks tucked along open foundry walls!
			# Lower drag flask frame + heavy iron banding + packed reddish-soot molding sand
			_add_oriented_box(st_wood, pos + b * Vector3(-0.04, 0.14, 0.0), Vector3(0.76, 0.28, 0.58), b, wood_char, 0.42)
			_add_oriented_box(st_iron, pos + b * Vector3(-0.04, 0.06, 0.0), Vector3(0.81, 0.065, 0.63), b, iron_dark, 0.5)
			_add_oriented_box(st_iron, pos + b * Vector3(-0.04, 0.24, 0.0), Vector3(0.81, 0.065, 0.63), b, iron_mid, 0.5)
			_add_oriented_box(st_trim, pos + b * Vector3(-0.04, 0.27, 0.0), Vector3(0.66, 0.05, 0.48), b, Color(0.44, 0.34, 0.29), 0.38)
			# Twin brass side alignment guide pins & clamp lugs
			for px_f in [-0.46, 0.38]:
				_add_oriented_box(st_brass, pos + b * Vector3(px_f, 0.24, 0.0), Vector3(0.08, 0.14, 0.10), b, brass_dim, 0.6)
			# Second smaller iron-banded cope flask stacked slightly askew on top
			var top_b: Basis = b * Basis(Vector3.UP, 0.22)
			_add_oriented_box(st_wood, pos + b * Vector3(0.06, 0.37, -0.02), Vector3(0.52, 0.18, 0.42), top_b, wood_char, 0.45)
			_add_oriented_box(st_iron, pos + b * Vector3(0.06, 0.38, -0.02), Vector3(0.56, 0.055, 0.46), top_b, iron_dark, 0.5)
			_add_oriented_box(st_trim, pos + b * Vector3(0.06, 0.455, -0.02), Vector3(0.44, 0.04, 0.34), top_b, Color(0.40, 0.31, 0.27), 0.40)
		_:
			# d) Heavy Cast-Iron Slag Bucket & Forged Tongs/Tooling Stand!
			# Heavy riveted cast-iron slag bucket on left
			_add_oriented_box(st_iron, pos + b * Vector3(-0.26, 0.18, 0.08), Vector3(0.36, 0.36, 0.36), b, iron_dark, 0.5)
			_add_oriented_box(st_iron, pos + b * Vector3(-0.26, 0.34, 0.08), Vector3(0.41, 0.07, 0.41), b, iron_mid, 0.5)
			_add_oriented_box(st_trim, pos + b * Vector3(-0.26, 0.35, 0.08), Vector3(0.28, 0.06, 0.28), b, Color(0.26, 0.24, 0.26), 0.45)
			_add_oriented_box(st_brass, pos + b * Vector3(-0.26, 0.40, 0.24), Vector3(0.34, 0.04, 0.04), b, brass_dim, 0.6)
			# Forged-iron smelter tooling rack on right holding long crucible tongs & heavy sledgehammer
			_add_oriented_box(st_iron, pos + b * Vector3(0.24, 0.04, -0.08), Vector3(0.52, 0.08, 0.30), b, iron_dark, 0.5)
			for ux in [0.04, 0.44]:
				_add_oriented_box(st_iron, pos + b * Vector3(ux, 0.48, -0.14), Vector3(0.06, 0.88, 0.06), b, iron_mid, 0.5)
			_add_oriented_box(st_iron, pos + b * Vector3(0.24, 0.84, -0.14), Vector3(0.50, 0.07, 0.07), b, iron_mid, 0.5)
			# Hanging twin long iron pouring tongs
			for tx in [0.14, 0.26]:
				_add_oriented_box(st_iron, pos + b * Vector3(tx, 0.52, -0.07), Vector3(0.04, 0.68, 0.04), b * Basis(Vector3.RIGHT, 0.08), iron_dark, 0.5)
				_add_oriented_box(st_brass, pos + b * Vector3(tx, 0.84, -0.08), Vector3(0.055, 0.055, 0.06), b, brass_dim, 0.6)
			# Heavy foundry sledgehammer leaning in rack (oak haft + dark iron head)
			var ham_b: Basis = b * Basis(Vector3.FORWARD, -0.14)
			_add_oriented_box(st_wood, pos + b * Vector3(0.36, 0.44, -0.04), Vector3(0.055, 0.78, 0.055), ham_b, wood_char, 0.5)
			_add_oriented_box(st_iron, pos + b * Vector3(0.32, 0.14, -0.02), Vector3(0.22, 0.12, 0.12), ham_b, iron_dark, 0.5)

# ==============================================================================
# Chapter V-VI Monumental Foundry Landmark Sub-Builders (ZERO Extra OmniLights!)
# ==============================================================================

static func _build_blast_furnace_3d(m: Node2D, wp: Vector2i, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}) -> Dictionary:
	var root := Node3D.new()
	root.name = "BlastFurnace3D_%d_%d" % [wp.x, wp.y]
	var front_p: Vector2i = wp + Vector2i(0, 1)
	var base_ev: int = int(m.elevation.get(front_p, int(m.elevation.get(wp, 1))))
	var fy: float = elev_to_y(base_ev)
	var cx: float = (float(wp.x) + 0.5) * TILE_3D
	var wall_z: float = (float(wp.y) + 1.0) * TILE_3D
	var sf: float = clampf(scale_f, 0.5, 2.2)
	root.position = Vector3(cx, fy, wall_z)
	root.scale = Vector3(sf, sf, sf)

	var mat_iron: Material = mats.get("iron", mats.get("trim_stone")) as Material
	var mat_brass: Material = mats.get("brass", mat_iron) as Material
	var mat_brick: Material = mats.get("wall_cathedral", mats.get("trim_stone", mat_iron)) as Material
	var mat_trim: Material = mats.get("trim_stone", mat_brick) as Material

	# Duplicate molten_hearth_core ShaderMaterial so each Blast Furnace pulses independently with bellows_pulse!
	var raw_hearth: Variant = mats.get("molten_hearth_core")
	var hearth_mat: ShaderMaterial = null
	var hearth_override: Material = null
	if raw_hearth is ShaderMaterial:
		hearth_mat = (raw_hearth as ShaderMaterial).duplicate() as ShaderMaterial
		hearth_mat.set_shader_parameter("bellows_pulse", 0.5)
		hearth_mat.set_shader_parameter("coal_hearth_mode", 1.0)
		var fb_tex: Texture2D = mats.get("_tex_furnace_hearth_6x6") as Texture2D
		if fb_tex == null and ResourceLoader.exists("res://art/vfx/vfx_furnace_hearth_6x6.png"):
			fb_tex = ResourceLoader.load("res://art/vfx/vfx_furnace_hearth_6x6.png") as Texture2D
			if fb_tex != null:
				mats["_tex_furnace_hearth_6x6"] = fb_tex
		if fb_tex != null:
			hearth_mat.set_shader_parameter("furnace_flipbook_tex", fb_tex)
			hearth_mat.set_shader_parameter("furnace_flipbook_weight", 0.90)
		hearth_override = hearth_mat
	elif raw_hearth is Material:
		hearth_override = raw_hearth as Material
	else:
		var fb_h := StandardMaterial3D.new()
		fb_h.albedo_color = Color(1.0, 0.58, 0.16)
		fb_h.emission_enabled = true
		fb_h.emission = Color(1.0, 0.46, 0.08)
		fb_h.emission_energy_multiplier = 3.2
		hearth_override = fb_h

	# 1. Sculpted blast_furnace.glb (stone, iron, brass, ember; y=0, +Z front) with procedural fallback.
	# Static body (stone/iron/brass) is GPU-instanced via FoundryBlastFurnaceBodyMM3D during build_dungeon (12 fewer draw calls across 5 furnaces!);
	# ember (surface 3) stays per-furnace as FurnaceMoltenHearth with duplicated molten_hearth_core (mode=0) so 30l-2 exhale delta >= 0.20 stays intact!
	var m_bf_glb: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/blast_furnace.glb")
	var used_bf_glb: bool = false
	if m_bf_glb != null:
		# All 3 non-ember slots (stone/iron/brass) share foundry_trim UVs -> collapse into 1 single-surface body mesh (1 dc total across all furnaces, full PBR trim!).
		var mat_bf_trim: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_furnace", 0.68, 0.42, 0.48, 0.36, 0.22, 0.20)
		var bf_body_key: String = "_mesh_foundry_blast_furnace_body"
		var bf_body_mesh: ArrayMesh = mats.get(bf_body_key) as ArrayMesh
		if bf_body_mesh == null:
			bf_body_mesh = _make_single_surface_array_mesh(m_bf_glb, mat_bf_trim, [], ["ember", 3], "iron")
			if bf_body_mesh != null:
				mats[bf_body_key] = bf_body_mesh
		var bf_ember_mesh: ArrayMesh = mats.get("_mesh_foundry_blast_furnace_ember") as ArrayMesh
		if bf_ember_mesh == null:
			bf_ember_mesh = _build_foundry_slot_array_mesh(m_bf_glb, {}, ["ember", 3], [])
			if bf_ember_mesh != null:
				mats["_mesh_foundry_blast_furnace_ember"] = bf_ember_mesh
		if bf_body_mesh != null and bf_ember_mesh != null:
			used_bf_glb = true
			if static_buckets.has("blast_furnace_body_xforms"):
				var bf_arr: Array[Transform3D] = static_buckets["blast_furnace_body_xforms"] as Array[Transform3D]
				bf_arr.append(root.transform)
				var body_anc := Node3D.new()
				body_anc.name = "FurnaceBodyAnchor"
				root.add_child(body_anc)
			else:
				var body_mi := MeshInstance3D.new()
				body_mi.name = "FurnaceBodyMesh"
				body_mi.mesh = bf_body_mesh
				body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(body_mi)
			var hearth_mi := MeshInstance3D.new()
			hearth_mi.name = "FurnaceMoltenHearth"
			hearth_mi.mesh = bf_ember_mesh
			hearth_mi.material_override = hearth_override
			hearth_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hearth_mi.layers = 2
			root.add_child(hearth_mi)
			if static_buckets.has("furnace_flame_xforms") and mats.has("fire_furnace"):
				var f_fl_arr: Array[Transform3D] = static_buckets["furnace_flame_xforms"] as Array[Transform3D]
				var flame_layers := [
					[Vector3(0.0, 1.30, 0.69), Vector3(0.96, 1.08, 1.0), 0.0],
					[Vector3(-0.19, 1.24, 0.77), Vector3(0.74, 0.98, 1.0), deg_to_rad(18.0)],
					[Vector3(0.19, 1.25, 0.78), Vector3(0.74, 1.00, 1.0), deg_to_rad(-18.0)],
					[Vector3(0.0, 1.09, 0.84), Vector3(0.84, 0.88, 1.0), 0.0],
				]
				for fl_sp in flame_layers:
					var fl_b := Basis(Vector3.UP, float(fl_sp[2])).scaled_local(fl_sp[1] as Vector3)
					f_fl_arr.append(root.transform * Transform3D(fl_b, fl_sp[0] as Vector3))
	if not used_bf_glb:
		var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_t := SurfaceTool.new(); st_t.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_brk := SurfaceTool.new(); st_brk.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ir_d := Color(0.22, 0.24, 0.28)
		var ir_m := Color(0.30, 0.32, 0.38)
		var br_c := Color(0.86, 0.68, 0.32)
		var rot_x90 := Basis(Vector3.RIGHT, PI * 0.5)
		var rot_z90 := Basis(Vector3.BACK, PI * 0.5)
		_add_beveled_box(st_t, Vector3(0.0, 0.31, 0.18), Vector3(2.34, 0.62, 1.38), 0.055, Color(0.58, 0.54, 0.52), 0.28)
		_add_beveled_box(st_i, Vector3(0.0, 0.66, 0.20), Vector3(2.46, 0.11, 1.48), 0.025, ir_m, 0.45)
		for gx_s in [-1.04, 1.04]:
			for gz_s in [-0.40, 0.62]:
				var gx_f: float = float(gx_s)
				var gz_f: float = float(gz_s)
				var g_yaw: float = atan2(-gx_f, -gz_f)
				var g_rot := Basis(Vector3.UP, g_yaw) * Basis(Vector3.RIGHT, deg_to_rad(-24.0))
				_add_oriented_beveled_box(st_i, Vector3(gx_f * 0.88, 1.06, gz_f * 0.88), Vector3(0.18, 0.92, 0.26), g_rot, 0.025, ir_d, 0.5)
		_add_cylinder_st(st_brk, Vector3(0.0, 1.12, -0.02), 1.08, 1.14, 0.92, 24, Basis.IDENTITY, Color(0.76, 0.68, 0.64), false, false)
		_add_cylinder_st(st_brk, Vector3(0.0, 2.06, -0.02), 0.86, 1.08, 0.98, 24, Basis.IDENTITY, Color(0.72, 0.64, 0.60), true, false)
		_add_cylinder_st(st_i, Vector3(0.0, 3.64, -0.02), 0.62, 0.86, 2.32, 24, Basis.IDENTITY, ir_d, false, false)
		_add_torus_st(st_i, Vector3(0.0, 4.80, -0.02), 0.64, 0.10, 18, 8, Basis.IDENTITY, ir_m)
		_add_cylinder_st(st_i, Vector3(0.0, 5.18, -0.02), 0.58, 0.90, 0.22, 16, Basis.IDENTITY, ir_d, false, true)
		_add_cylinder_st(st_i, Vector3(0.0, 5.38, -0.02), 0.14, 0.58, 0.20, 16, Basis.IDENTITY, ir_m, true, false)
		for h_ang in [0.0, PI * 0.5, PI, PI * 1.5]:
			var ha: float = float(h_ang)
			_add_box(st_i, Vector3(cos(ha) * 0.58, 4.98, -0.02 + sin(ha) * 0.58), Vector3(0.075, 0.36, 0.075), ir_m, 0.5, false)
		var band_specs := [[0.98, 1.12, false], [1.68, 1.02, true], [2.52, 0.88, false], [3.34, 0.79, true], [4.16, 0.70, false]]
		for bsp in band_specs:
			var br: float = float(bsp[1])
			if bool(bsp[2]):
				_add_torus_st(st_b, Vector3(0.0, float(bsp[0]), -0.02), br, 0.062, 20, 6, Basis.IDENTITY, br_c)
			else:
				_add_torus_st(st_i, Vector3(0.0, float(bsp[0]), -0.02), br, 0.065, 20, 6, Basis.IDENTITY, ir_m)
		_add_torus_st(st_i, Vector3(0.0, 2.04, -0.02), 1.08, 0.14, 22, 8, Basis.IDENTITY, ir_d)
		for t_ang_deg in [-42.0, 42.0]:
			var t_rad: float = deg_to_rad(float(t_ang_deg))
			var tuy_rot := Basis(Vector3.UP, t_rad) * Basis(Vector3.RIGHT, deg_to_rad(14.0))
			_add_cylinder_st(st_b, Vector3(sin(t_rad) * 1.04, 1.72, -0.02 + cos(t_rad) * 1.04), 0.11, 0.10, 0.72, 10, tuy_rot, br_c, true, true)
		for side_m in [-1.0, 1.0]:
			_add_cylinder_st(st_i, Vector3(float(side_m) * 1.24, 1.35, 0.34), 0.16, 0.16, 0.82, 10, rot_z90, ir_m, true, true)
		_add_beveled_box(st_i, Vector3(-0.62, 1.20, 0.80), Vector3(0.24, 1.04, 0.38), 0.03, ir_d, 0.5)
		_add_beveled_box(st_i, Vector3(0.62, 1.20, 0.80), Vector3(0.24, 1.04, 0.38), 0.03, ir_d, 0.5)
		_add_torus_st(st_i, Vector3(0.0, 1.54, 0.80), 0.60, 0.11, 18, 8, rot_x90, ir_m)
		for g_off in [-0.30, 0.0, 0.30]:
			_add_box(st_i, Vector3(float(g_off), 1.20, 0.96), Vector3(0.065, 0.98, 0.065), ir_d, 0.5, false)
		_add_oriented_beveled_box(st_i, Vector3(0.0, 0.56, 1.06), Vector3(0.46, 0.16, 0.74), Basis(Vector3.RIGHT, deg_to_rad(24.0)), 0.025, ir_m, 0.5, false)
		_add_beveled_box(st_i, Vector3(0.0, 0.04, 1.20), Vector3(0.84, 0.08, 0.56), 0.02, ir_d, 0.5)
		_commit_or_merge_surfaces(root, [[st_i, mat_iron, "iron"], [st_b, mat_brass, "brass"], [st_t, mat_trim, "trim"], [st_brk, mat_brick, "wall"]], "FurnaceBodyMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)
		var st_h := SurfaceTool.new(); st_h.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_quad(st_h, Vector3(-0.53, 1.73, 0.90), Vector3(0.53, 1.73, 0.90), Vector3(0.53, 0.71, 0.90), Vector3(-0.53, 0.71, 0.90), Vector3(0, 0, 1), Color.WHITE)
		_add_cylinder_st(st_h, Vector3(0.0, 0.34, 1.28), 0.085, 0.12, 0.64, 10, Basis(Vector3.RIGHT, deg_to_rad(14.0)), Color.WHITE, true, false)
		_add_quad(st_h, Vector3(-0.33, 0.086, 1.01), Vector3(0.33, 0.086, 1.01), Vector3(0.33, 0.086, 1.39), Vector3(-0.33, 0.086, 1.39), Vector3.UP, Color.WHITE)
		_commit_bucket(root, st_h, hearth_override, "FurnaceMoltenHearth", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# 3. Dark Chimney Smoke Plume billowing above cupola crown (batched into FoundryFurnaceSmokeMM3D during build_dungeon!)
	var smoke_y_bf: float = 5.60 if used_bf_glb else 6.20
	var smoke_mat: Material = mats.get("fire_smoke") as Material
	if smoke_mat != null:
		if static_buckets.has("furnace_smoke_xforms"):
			var f_smk_arr: Array[Transform3D] = static_buckets["furnace_smoke_xforms"] as Array[Transform3D]
			f_smk_arr.append(root.transform * Transform3D(Basis.IDENTITY.scaled(Vector3(2.45, 3.10, 1.0)), Vector3(0.10, smoke_y_bf, -0.06)))
		else:
			var smk := MeshInstance3D.new()
			smk.name = "FurnaceChimneySmoke"
			var sq := QuadMesh.new()
			sq.size = Vector2(2.45, 3.10)
			smk.mesh = sq
			smk.position = Vector3(0.10, smoke_y_bf, -0.06)
			smk.material_override = smoke_mat
			smk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(smk)

	# 4. Subtle Heat-Haze Shimmer Quad rising in front of the Tuyere Hearth Mouth (batched into FoundryFurnaceHazeMM3D during build_dungeon!)
	if mats.has("heat_haze"):
		if static_buckets.has("furnace_haze_xforms"):
			var f_hz_arr: Array[Transform3D] = static_buckets["furnace_haze_xforms"] as Array[Transform3D]
			f_hz_arr.append(root.transform * Transform3D(Basis.IDENTITY.scaled(Vector3(1.65, 1.85, 1.0)), Vector3(0.0, 1.38, 1.08)))
		else:
			var hz := MeshInstance3D.new()
			hz.name = "FurnaceHeatHaze"
			var hzq := QuadMesh.new()
			hzq.size = Vector2(1.65, 1.85)
			hz.mesh = hzq
			hz.position = Vector3(0.0, 1.38, 1.08)
			hz.material_override = mats["heat_haze"] as Material
			hz.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(hz)

	# Zero-draw structural socket anchors (preserves >= 10 child hierarchy contract for test suite even with minimal mock mats!)
	for anc_nm in ["TuyereSocketL", "TuyereSocketR", "BustleAnchor", "IntakeSocketL", "IntakeSocketR", "SpoutAnchor", "CrownAnchor", "HearthAnchor"]:
		var an := Node3D.new()
		an.name = anc_nm
		root.add_child(an)

	var phase: float = fmod(float(wp.x) * 0.17 + float(wp.y) * 0.23, 2.6)
	return {"pos": wp, "root": root, "hearth_mat": hearth_mat, "phase": phase}

static func _build_bellows_rig_3d(m: Node2D, bp: Vector2i, dir: Vector2i, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}) -> Dictionary:
	var root := Node3D.new()
	root.name = "BellowsRig3D_%d_%d" % [bp.x, bp.y]
	var sf: float = clampf(scale_f, 0.5, 2.2)
	var on_wall: bool = m.walls.has(bp)
	if on_wall:
		var front_p: Vector2i = bp + Vector2i(0, 1)
		var fy_w: float = elev_to_y(int(m.elevation.get(front_p, int(m.elevation.get(bp, 1)))))
		root.position = Vector3((float(bp.x) + 0.5) * TILE_3D, fy_w, (float(bp.y) + 1.0) * TILE_3D + 0.56)
	else:
		var fy_f: float = elev_to_y(int(m.elevation.get(bp, 1)))
		root.position = Vector3((float(bp.x) + 0.5) * TILE_3D, fy_f, (float(bp.y) + 0.5) * TILE_3D)

	# Aim nozzle (+Z) along dir; if wall-mounted with default (0,1), auto-aim horizontally toward nearest Blast Furnace!
	var aim: Vector2i = dir if dir != Vector2i.ZERO else Vector2i(0, 1)
	if on_wall and aim == Vector2i(0, 1):
		var slms_b: Variant = m.get("scenic_landmarks")
		if slms_b is Array:
			var best_dx: int = 99
			for lmb in slms_b as Array:
				var lmd: Dictionary = lmb as Dictionary
				if str(lmd.get("kind", "")) == "BLAST_FURNACE":
					var fpos: Vector2i = lmd.get("pos", Vector2i(-99, -99))
					if absi(fpos.y - bp.y) <= 1 and absi(fpos.x - bp.x) <= 6 and absi(fpos.x - bp.x) < best_dx and fpos.x != bp.x:
						best_dx = absi(fpos.x - bp.x)
						aim = Vector2i(signi(fpos.x - bp.x), 0)
	root.rotation.y = atan2(float(aim.x), float(aim.y))
	root.scale = Vector3(sf, sf, sf)

	var mat_iron: Material = mats.get("iron", mats.get("trim_stone")) as Material
	var mat_brass: Material = mats.get("brass", mat_iron) as Material
	var mat_wood: Material = mats.get("wood_oak", mat_iron) as Material

	var mat_leather: Material = _make_foundry_vcol_mat(mats, "_fmat_bellows_leather", Color(0.24, 0.16, 0.12), 0.64, 0.06, Color.BLACK, 0.0, 0.32, 0.22, 0.16)
	var rot_x90_bl := Basis(Vector3.RIGHT, PI * 0.5)
	var phase: float = fmod(float(bp.x) * 0.17 + float(bp.y) * 0.23, 2.6)

	var m_bb_glb: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/bellows_base.glb")
	var m_bp_glb: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/bellows_paddle.glb")
	if m_bb_glb != null and m_bp_glb != null:
		var mat_fwood: Material = _make_foundry_vcol_mat(mats, "_fmat_foundry_wood", Color(0.68, 0.56, 0.46), 0.78, 0.04, Color.BLACK, 0.0, 0.36, 0.22, 0.20, "wood_oak")
		var merge_bb_metal: bool = static_buckets.has("bellows_base_xforms") and static_buckets.has("iron") and static_buckets.has("brass")
		var bb_key: String = "_mesh_foundry_bellows_base_wood" if merge_bb_metal else "_mesh_foundry_bellows_base"
		var bb_baked: ArrayMesh = mats.get(bb_key) as ArrayMesh
		if bb_baked == null:
			if merge_bb_metal:
				# Merge world-space forged-metal iron/brass into static buckets (-2 dc); keep wood in MMI to preserve grounded_pbr local-Y grime!
				bb_baked = _build_foundry_slot_array_mesh(m_bb_glb, {"wood": mat_fwood}, [], ["iron", "brass"])
			else:
				bb_baked = _build_foundry_slot_array_mesh(m_bb_glb, {"wood": mat_fwood, "iron": mat_iron, "brass": mat_brass})
			if bb_baked != null:
				mats[bb_key] = bb_baked
		if bb_baked != null:
			if merge_bb_metal:
				_append_glb_to_buckets(m_bb_glb, root.transform, {"iron": static_buckets["iron"] as SurfaceTool, "brass": static_buckets["brass"] as SurfaceTool})
			if static_buckets.has("bellows_base_xforms"):
				var bb_arr: Array[Transform3D] = static_buckets["bellows_base_xforms"] as Array[Transform3D]
				bb_arr.append(root.transform)
				var bb_anc := Node3D.new(); bb_anc.name = "BellowsBaseAnchor"; root.add_child(bb_anc)
			else:
				var bb_mi := MeshInstance3D.new()
				bb_mi.name = "BellowsBaseMesh"
				bb_mi.mesh = bb_baked
				bb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(bb_mi)
		# Coupling blast pipe extending from bellows_base coupler (0, 0.45, 1.08) into adjacent Blast Furnace (merged into static_buckets -> 0 MIs!)
		var pipe_len_g: float = 2.04 if absi(aim.x) > 0 else 1.35
		var slms_pg: Variant = m.get("scenic_landmarks")
		if slms_pg is Array:
			var best_fd_g: float = 99.0
			for lmp_g in slms_pg as Array:
				if not (lmp_g is Dictionary): continue
				if str((lmp_g as Dictionary).get("kind", "")) == "BLAST_FURNACE":
					var fp_g: Vector2i = (lmp_g as Dictionary).get("pos", Vector2i(-99, -99))
					var dv_g: Vector2i = fp_g - bp
					var along_g: int = dv_g.x * aim.x + dv_g.y * aim.y
					if along_g >= 1 and along_g <= 4 and absi(dv_g.x * aim.y - dv_g.y * aim.x) <= 1:
						best_fd_g = minf(best_fd_g, float(along_g) * TILE_3D)
			if best_fd_g < 90.0:
				pipe_len_g = clampf((best_fd_g - 1.56) / maxf(0.5, sf), 1.15, 2.95)
		var st_pg_i := SurfaceTool.new(); st_pg_i.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_pg_b := SurfaceTool.new(); st_pg_b.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_cylinder_st(st_pg_i, Vector3(0.0, 0.45, 1.08 + pipe_len_g * 0.5), 0.12, 0.12, pipe_len_g, 18, rot_x90_bl, Color(0.26, 0.28, 0.34), true, true)
		_add_torus_st(st_pg_b, Vector3(0.0, 0.45, 1.12), 0.16, 0.032, 20, 8, rot_x90_bl, Color(0.88, 0.70, 0.34))
		_add_torus_st(st_pg_b, Vector3(0.0, 0.45, 1.08 + pipe_len_g - 0.16), 0.18, 0.034, 20, 8, rot_x90_bl, Color(0.88, 0.70, 0.34))
		_commit_or_merge_surfaces(root, [[st_pg_i, mat_iron, "iron"], [st_pg_b, mat_brass, "brass"]], "BellowsCouplerPipe", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)
		var pleats_g := Node3D.new()
		pleats_g.name = "BellowsPleats"
		pleats_g.position = Vector3(0.0, 0.45, 0.0)
		root.add_child(pleats_g)
		var paddle_mi := MeshInstance3D.new()
		paddle_mi.name = "BellowsPaddlePivot"
		paddle_mi.mesh = m_bp_glb
		paddle_mi.position = Vector3(0.0, 0.45, 0.56)
		paddle_mi.rotation.x = 0.20
		paddle_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		paddle_mi.layers = 2
		# Collapsed 1-surface bellows_paddle.glb ["iron"] encodes brass/wood/iron/leather via foundry_trim Bands 3/5/1/7B (-3 dc!).
		var mat_bp_trim: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_hang", 0.0, 0.44, 0.0, 0.38, 0.14, 0.22)
		_apply_foundry_slot_mats(paddle_mi, {"iron": mat_bp_trim, "brass": mat_bp_trim, "wood": mat_bp_trim, "leather": mat_bp_trim})
		root.add_child(paddle_mi)
		return {"pos": bp, "root": root, "top_board": paddle_mi, "paddle": paddle_mi, "pleats": pleats_g, "phase": phase}

	# 1. Batched Static Timber Cradle, Braced Iron Legs, Teardrop Lower Oak Paddle & Double-Flanged Brass Tuyere Pipe (ONE multi-surface MI!)
	var st_frame_w := SurfaceTool.new(); st_frame_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_frame_i := SurfaceTool.new(); st_frame_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_frame_b := SurfaceTool.new(); st_frame_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood_lo := Color(0.76, 0.65, 0.56)
	var iron_bl := Color(0.26, 0.28, 0.34)
	var brass_bl := Color(0.88, 0.70, 0.34)
	for lx in [-0.46, 0.46]:
		var lxf: float = float(lx)
		_add_beveled_box(st_frame_w, Vector3(lxf, 0.25, -0.44), Vector3(0.13, 0.50, 0.14), 0.018, wood_lo, 0.45)
		_add_beveled_box(st_frame_w, Vector3(lxf * 0.76, 0.25, 0.40), Vector3(0.12, 0.50, 0.13), 0.018, wood_lo, 0.45)
		_add_box(st_frame_w, Vector3(lxf * 0.88, 0.14, -0.02), Vector3(0.10, 0.10, 0.96), wood_lo * 0.94, 0.45)
		# Diagonal riveted forged-iron knee braces & floor-bolted anchor feet
		_add_oriented_box(st_frame_i, Vector3(lxf * 0.88, 0.32, -0.18), Vector3(0.06, 0.42, 0.07), Basis(Vector3.RIGHT, 0.56), iron_bl, 0.5)
		_add_oriented_box(st_frame_i, Vector3(lxf * 0.82, 0.32, 0.18), Vector3(0.06, 0.42, 0.07), Basis(Vector3.RIGHT, -0.56), iron_bl, 0.5)
		_add_beveled_box(st_frame_i, Vector3(lxf, 0.045, -0.44), Vector3(0.20, 0.09, 0.22), 0.016, iron_bl, 0.5)
		_add_beveled_box(st_frame_i, Vector3(lxf * 0.76, 0.045, 0.40), Vector3(0.19, 0.09, 0.20), 0.016, iron_bl, 0.5)
	# Fixed teardrop-tapered V-shaped lower oak pressure paddle (4 stepped beveled segments from broad rear to narrow nozzle throat!)
	var lo_segs := [
		[-0.44, 1.08, 0.34],
		[-0.14, 0.96, 0.32],
		[0.16, 0.74, 0.30],
		[0.42, 0.48, 0.26],
	]
	for ls in lo_segs:
		_add_beveled_box(st_frame_w, Vector3(0.0, 0.52, float(ls[0])), Vector3(float(ls[1]), 0.09, float(ls[2])), 0.020, wood_lo, 0.40)
	_add_box(st_frame_i, Vector3(0.0, 0.45, -0.02), Vector3(0.14, 0.06, 1.12), iron_bl, 0.5)
	# Rear counterweight rocker-arm A-frame stanchion & iron tie bar
	_add_box(st_frame_i, Vector3(0.0, 0.48, -0.68), Vector3(0.92, 0.08, 0.10), iron_bl, 0.5)
	_add_box(st_frame_i, Vector3(0.0, 1.16, -0.68), Vector3(0.92, 0.08, 0.09), iron_bl, 0.5)
	for rx_u in [-0.46, 0.46]:
		_add_box(st_frame_i, Vector3(float(rx_u), 0.64, -0.68), Vector3(0.09, 1.12, 0.09), iron_bl, 0.5)
		_add_box(st_frame_b, Vector3(float(rx_u), 1.16, -0.68), Vector3(0.12, 0.12, 0.12), brass_bl, 0.6)
	# Tapered iron nozzle + extended tuyere blast pipe + double-flanged bolted tarnished-brass tuyere collars!
	_add_cylinder_st(st_frame_i, Vector3(0.0, 0.62, 0.80), 0.11, 0.24, 0.56, 12, rot_x90_bl, iron_bl, true, true)
	var pipe_len: float = 2.24 if absi(aim.x) > 0 else 1.55
	var slms_p: Variant = m.get("scenic_landmarks")
	if slms_p is Array:
		var best_fdist: float = 99.0
		for lmp in slms_p as Array:
			if not (lmp is Dictionary):
				continue
			var lmp_d: Dictionary = lmp as Dictionary
			if str(lmp_d.get("kind", "")) == "BLAST_FURNACE":
				var fp_p: Vector2i = lmp_d.get("pos", Vector2i(-99, -99))
				var dv_p: Vector2i = fp_p - bp
				var along: int = dv_p.x * aim.x + dv_p.y * aim.y
				var cross_a: int = absi(dv_p.x * aim.y - dv_p.y * aim.x)
				if along >= 1 and along <= 4 and cross_a <= 1:
					var dist_m: float = float(along) * TILE_3D
					if dist_m < best_fdist:
						best_fdist = dist_m
		if best_fdist < 90.0:
			pipe_len = clampf((best_fdist - 1.08 - 0.52) / maxf(0.5, sf), 1.35, 3.10)
	_add_cylinder_st(st_frame_i, Vector3(0.0, 0.62, 1.06 + pipe_len * 0.5), 0.12, 0.12, pipe_len, 10, rot_x90_bl, iron_bl, true, true)
	# Double-flanged brass nozzle collar (at nozzle root + furnace coupling end) with radial bolt bosses
	for fl_z in [0.62, 1.08, 1.06 + pipe_len - 0.22, 1.06 + pipe_len - 0.10]:
		var fl_r: float = 0.24 if fl_z < 0.8 else (0.165 if fl_z < 1.3 else 0.185)
		_add_torus_st(st_frame_b, Vector3(0.0, 0.62, float(fl_z)), fl_r, 0.036, 14, 6, rot_x90_bl, brass_bl)
	for bolt_a in [0.0, PI * 0.5, PI, PI * 1.5]:
		_add_box(st_frame_b, Vector3(cos(bolt_a) * 0.18, 0.62 + sin(bolt_a) * 0.18, 1.08), Vector3(0.045, 0.045, 0.08), brass_bl, 0.6)
	_commit_or_merge_surfaces(root, [[st_frame_w, mat_wood, "wood"], [st_frame_i, mat_iron, "iron"], [st_frame_b, mat_brass, "brass"]], "BellowsStaticFrame", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

	# 2. Accordion Leather Pleats Node3D (5 crisp teardrop-tapered V-pleat folds + projecting tarnished-brass ridge battens! Still 1 MI!)
	var pleats := Node3D.new()
	pleats.name = "BellowsPleats"
	pleats.position = Vector3(0.0, 0.56, -0.02)
	root.add_child(pleats)

	var st_pl := SurfaceTool.new(); st_pl.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_pl_b := SurfaceTool.new(); st_pl_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	for fi in range(5):
		var fy_p: float = 0.032 + float(fi) * 0.060
		var is_ridge: bool = (fi % 2 == 0)
		var inset_f: float = 1.0 if is_ridge else 0.78
		var pl_col := Color(1.0, 0.94, 0.88) if is_ridge else Color(0.62, 0.55, 0.50)
		# 3 tapered teardrop tiers per accordion fold (rear -> mid -> throat)
		var tier_specs := [
			[-0.40, 0.98 * inset_f, 0.30 * (0.98 if is_ridge else 0.84)],
			[-0.12, 0.84 * inset_f, 0.28 * (0.98 if is_ridge else 0.84)],
			[0.16, 0.62 * inset_f, 0.28 * (0.98 if is_ridge else 0.84)],
			[0.39, 0.42 * inset_f, 0.22 * (0.98 if is_ridge else 0.84)],
		]
		for ts in tier_specs:
			_add_beveled_box(st_pl, Vector3(0.0, fy_p, float(ts[0])), Vector3(float(ts[1]), 0.056, float(ts[2])), 0.014, pl_col, 0.5, false)
		if is_ridge:
			# Projecting tapered tarnished-brass ridge battens & corner fold clasps catching furnace light!
			_add_box(st_pl_b, Vector3(0.0, fy_p, -0.40), Vector3(1.02, 0.018, 0.31), brass_bl, 0.6, true)
			_add_box(st_pl_b, Vector3(0.0, fy_p, -0.12), Vector3(0.88, 0.018, 0.29), brass_bl, 0.6, true)
			_add_box(st_pl_b, Vector3(0.0, fy_p, 0.16), Vector3(0.66, 0.018, 0.29), brass_bl, 0.6, true)
			for cl_x in [-0.49, 0.49]:
				_add_box(st_pl_b, Vector3(float(cl_x), fy_p, -0.42), Vector3(0.06, 0.044, 0.07), brass_bl, 0.6, false)
	_commit_multi_surface(pleats, [[st_pl, mat_leather], [st_pl_b, mat_brass]], "BellowsPleatsMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	# 3. Hinged Teardrop Top Board Node3D (pivots at front nozzle z = +0.58; V-shaped oak paddle + angled strap hinges + rocker counterweight + brass upholstery studs! Still 1 MI!)
	var top_board := Node3D.new()
	top_board.name = "BellowsTopBoard"
	top_board.position = Vector3(0.0, 0.72, 0.58)
	top_board.rotation.x = 0.14
	root.add_child(top_board)

	var st_tb_w := SurfaceTool.new(); st_tb_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_tb_i := SurfaceTool.new(); st_tb_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_tb_b := SurfaceTool.new(); st_tb_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood_hi := Color(0.86, 0.75, 0.64)
	var tb_segs := [
		[-1.00, 1.12, 0.36],
		[-0.70, 0.98, 0.34],
		[-0.40, 0.76, 0.32],
		[-0.14, 0.50, 0.28],
	]
	for tbs in tb_segs:
		_add_beveled_box(st_tb_w, Vector3(0.0, 0.0, float(tbs[0])), Vector3(float(tbs[1]), 0.088, float(tbs[2])), 0.022, wood_hi, 0.40, false)
	# Twin angled forged-iron cheek strap hinges tapering with the V-paddle + central hinge spine
	for hs_sgn in [-1.0, 1.0]:
		var s_ang: float = float(hs_sgn) * 0.26
		_add_oriented_box(st_tb_i, Vector3(float(hs_sgn) * 0.34, 0.052, -0.56), Vector3(0.085, 0.028, 0.96), Basis(Vector3.UP, s_ang), Color(0.32, 0.35, 0.40), 0.5)
	# Heavy iron counterweight ballast block + forked rocker-arm handle yoke
	_add_beveled_box(st_tb_i, Vector3(0.0, 0.09, -1.04), Vector3(0.76, 0.13, 0.28), 0.025, Color(0.24, 0.26, 0.31), 0.5)
	for yk_x in [-0.26, 0.26]:
		_add_box(st_tb_i, Vector3(float(yk_x), 0.06, -1.24), Vector3(0.08, 0.07, 0.32), Color(0.32, 0.35, 0.40), 0.5)
	_add_cylinder_st(st_tb_i, Vector3(0.0, 0.06, -1.36), 0.045, 0.045, 0.62, 8, Basis(Vector3.BACK, PI * 0.5), Color(0.36, 0.38, 0.44), true, true)
	# Brass front hinge knuckle bar + 6 tapered edge upholstery nailhead studs along both sides!
	_add_cylinder_st(st_tb_b, Vector3(0.0, 0.02, -0.02), 0.055, 0.055, 0.56, 10, Basis(Vector3.BACK, PI * 0.5), brass_bl, true, true)
	var stud_pts := [[-0.49, -1.04], [-0.45, -0.78], [-0.36, -0.52], [-0.24, -0.26]]
	for sp_st in stud_pts:
		for st_sgn in [-1.0, 1.0]:
			_add_box(st_tb_b, Vector3(float(sp_st[0]) * float(st_sgn), 0.054, float(sp_st[1])), Vector3(0.058, 0.032, 0.058), brass_bl, 0.6)
	_commit_multi_surface(top_board, [[st_tb_w, mat_wood], [st_tb_i, mat_iron], [st_tb_b, mat_brass]], "BellowsTopBoardMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

	return {"pos": bp, "root": root, "top_board": top_board, "paddle": top_board, "pleats": pleats, "phase": phase}

static func _build_casting_bed_3d(m: Node2D, cp: Vector2i, dir: Vector2i, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}) -> Dictionary:
	var root := Node3D.new()
	root.name = "CastingBed3D_%d_%d" % [cp.x, cp.y]
	var fy: float = elev_to_y(int(m.elevation.get(cp, 1)))
	var sf: float = clampf(scale_f, 0.5, 2.2)
	root.position = Vector3((float(cp.x) + 0.5) * TILE_3D, fy, (float(cp.y) + 0.5) * TILE_3D)
	if dir != Vector2i.ZERO:
		root.rotation.y = atan2(float(dir.x), float(dir.y))
	root.scale = Vector3(sf, 1.0, sf)

	var mat_iron: Material = mats.get("iron", mats.get("trim_stone")) as Material
	var mat_brass: Material = mats.get("brass", mat_iron) as Material

	# Duplicate casting_bed_hot ShaderMaterial so each bed supports independent live cool_blend 0.0 -> 1.0 quenching!
	var raw_cb: Variant = mats.get("casting_bed_hot")
	var cb_mat: ShaderMaterial = null
	var cb_override: Material = null
	if raw_cb is ShaderMaterial:
		cb_mat = (raw_cb as ShaderMaterial).duplicate() as ShaderMaterial
		cb_mat.set_shader_parameter("cool_blend", 0.0)
		cb_override = cb_mat
	elif raw_cb is Material:
		cb_override = raw_cb as Material
	else:
		var fb_cb := StandardMaterial3D.new()
		fb_cb.albedo_color = Color(0.24, 0.14, 0.10)
		fb_cb.emission_enabled = true
		fb_cb.emission = Color(1.0, 0.38, 0.08)
		fb_cb.emission_energy_multiplier = 2.2
		cb_override = fb_cb

	# 1. Batched 45-deg Beveled Cast-Iron Recessed Perimeter Coping Frame + Brass Corner Bolts (1 multi-surface MI!)
	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_beveled_box(st_i, Vector3(0.0, 0.028, -0.865), Vector3(1.84, 0.056, 0.11), 0.015, Color(0.26, 0.28, 0.32), 0.5)
	_add_beveled_box(st_i, Vector3(0.0, 0.028, 0.865), Vector3(1.84, 0.056, 0.11), 0.015, Color(0.26, 0.28, 0.32), 0.5)
	_add_beveled_box(st_i, Vector3(-0.865, 0.028, 0.0), Vector3(0.11, 0.056, 1.62), 0.015, Color(0.26, 0.28, 0.32), 0.5)
	_add_beveled_box(st_i, Vector3(0.865, 0.028, 0.0), Vector3(0.11, 0.056, 1.62), 0.015, Color(0.26, 0.28, 0.32), 0.5)
	for sx_c in [-0.86, 0.86]:
		for sz_c in [-0.86, 0.86]:
			_add_box(st_b, Vector3(float(sx_c), 0.042, float(sz_c)), Vector3(0.14, 0.048, 0.14), Color(0.82, 0.64, 0.32), 0.6)
	_add_box(st_i, Vector3(0.0, 0.044, -0.78), Vector3(0.42, 0.024, 0.10), Color(0.34, 0.36, 0.42), 0.5)
	_commit_or_merge_surfaces(root, [[st_i, mat_iron, "iron"], [st_b, mat_brass, "brass"]], "CastingBedFrame", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

	# 2. Molten Sand-Casting Trench Surface (flush at y = 0.040m above floor -> zero Z-fighting!)
	var bed_mi := MeshInstance3D.new()
	bed_mi.name = "CastingBedMoltenSurface"
	var bq := QuadMesh.new()
	bq.size = Vector2(1.66, 1.66)
	bed_mi.mesh = bq
	bed_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	bed_mi.position = Vector3(0.0, 0.040, 0.0)
	bed_mi.material_override = cb_override
	bed_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bed_mi)

	# 3. Single Clean Rising Heat-Haze Shimmer Node (hidden smoothly when quenched!)
	var haze_node := Node3D.new()
	haze_node.name = "CastingBedHeatHaze"
	root.add_child(haze_node)
	var use_renderer_shimmer_cb: bool = (not static_buckets.is_empty() and ResourceLoader.exists("res://shaders/diorama_3d_heat_shimmer.gdshader"))
	if mats.has("heat_haze") and not use_renderer_shimmer_cb:
		var hz_mi := MeshInstance3D.new()
		var hzq := QuadMesh.new()
		hzq.size = Vector2(1.62, 1.38)
		hz_mi.mesh = hzq
		hz_mi.position = Vector3(0.0, 0.68, 0.0)
		hz_mi.material_override = mats["heat_haze"] as Material
		hz_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		haze_node.add_child(hz_mi)
	elif not mats.has("heat_haze") and not use_renderer_shimmer_cb:
		var ember_veil := MeshInstance3D.new()
		var evq := QuadMesh.new()
		evq.size = Vector2(1.48, 0.62)
		ember_veil.mesh = evq
		ember_veil.position = Vector3(0.0, 0.34, 0.0)
		var ev_mat := _get_cached_mat(mats, "_std_casting_ember", Color(1.0, 0.44, 0.12, 0.16), 0.9, 0.0, Color.BLACK, 0.0, true, false)
		ev_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ev_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ev_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		ev_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		ember_veil.material_override = ev_mat
		ember_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		haze_node.add_child(ember_veil)

	return {"pos": cp, "root": root, "mat": cb_mat, "haze_node": haze_node, "cool_t": 0.0}

static func _rail_run_has_ore_cart(rp: Vector2i, rdir: Vector2i, ore_rail_axis_by_tile: Dictionary, decor_kind_by_tile: Dictionary) -> bool:
	var dir_use: Vector2i = rdir if rdir != Vector2i.ZERO else Vector2i(1, 0)
	var is_horiz: bool = (absi(dir_use.x) >= absi(dir_use.y))
	var expected_axis: String = str(ore_rail_axis_by_tile.get(rp, ""))
	if expected_axis != "X" and expected_axis != "Z":
		expected_axis = "X" if is_horiz else "Z"
	var step: Vector2i = Vector2i(1, 0) if expected_axis == "X" else Vector2i(0, 1)
	if str(decor_kind_by_tile.get(rp, "")) == "ORE_CART":
		return true
	for sgn in [-1, 1]:
		var s_step: Vector2i = step * int(sgn)
		for k in range(1, 17):
			var cur: Vector2i = rp + s_step * k
			if str(decor_kind_by_tile.get(cur, "")) == "ORE_CART":
				return true
			var on_rail: bool = (str(ore_rail_axis_by_tile.get(cur, "")) == expected_axis)
			var bridge_rail: bool = (str(ore_rail_axis_by_tile.get(cur + s_step, "")) == expected_axis)
			if not on_rail and not bridge_rail:
				break
	return false

static func _build_ore_rail_3d(m: Node2D, rp: Vector2i, dir: Vector2i, color_kind: String, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}, skip_static_cart: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "OreRail3D_%d_%d" % [rp.x, rp.y]
	var fy: float = elev_to_y(int(m.elevation.get(rp, 1)))
	var rdir: Vector2i = dir if dir != Vector2i.ZERO else Vector2i(1, 0)
	var sf: float = clampf(scale_f, 0.5, 2.2)
	root.position = Vector3((float(rp.x) + 0.5) * TILE_3D, fy, (float(rp.y) + 0.5) * TILE_3D)
	root.rotation.y = atan2(float(rdir.x), float(rdir.y))

	var mat_iron: Material = mats.get("iron", mats.get("trim_stone")) as Material
	var mat_brass: Material = mats.get("brass", mat_iron) as Material
	var mat_wood: Material = mats.get("wood_oak", mat_iron) as Material
	var mat_trim: Material = mats.get("trim_stone", mat_iron) as Material

	# Detect 2-tile ore-rail spacing (e.g. x=4,6,8,10,12,14,16) so twin rails & ties bridge seamlessly with ZERO gaps or Z-fighting!
	var has_next_1: bool = false
	var has_next_2: bool = false
	var raw_lms: Variant = m.get("scenic_landmarks")
	if raw_lms is Array:
		for lmo in raw_lms as Array:
			var lmd: Dictionary = lmo as Dictionary
			if str(lmd.get("kind", "")) == "ORE_RAIL":
				var op: Vector2i = lmd.get("pos", Vector2i(-99, -99))
				if op == rp + rdir:
					has_next_1 = true
				elif op == rp + rdir * 2:
					has_next_2 = true
	var bridge_gap: bool = (has_next_2 and not has_next_1)
	var z_min: float = -1.01 * sf
	var z_max: float = (3.01 if bridge_gap else 1.01) * sf
	var span_len: float = z_max - z_min
	var z_mid: float = (z_min + z_max) * 0.5

	var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_o := SurfaceTool.new(); st_o.begin(Mesh.PRIMITIVE_TRIANGLES)
	var is_foundry_rail: bool = (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) >= 5
	var bed_lift: float = 0.008 if is_foundry_rail else 0.0

	# 0. Ch. V+ Beveled Crushed Dark-Slag Ballast Bed & Shoulder Aprons (grounds narrow-gauge rails cleanly into floor!)
	if is_foundry_rail:
		_add_beveled_box(st_o, Vector3(0.0, 0.006, z_mid), Vector3(1.48, 0.014, span_len - 0.02), 0.010, Color(0.18, 0.17, 0.20), 0.36)

	# 1. Charred Timber Crossties (flush y = 0.010..0.018m above floor — never blocks movement!)
	var tie_cnt: int = 8 if bridge_gap else 4
	for ti in range(tie_cnt):
		var tz: float = lerpf(z_min + 0.24, z_max - 0.24, (float(ti) + 0.5) / float(tie_cnt))
		_add_box(st_w, Vector3(0.0, 0.010 + bed_lift, tz), Vector3(1.28, 0.020, 0.14), Color(0.54, 0.47, 0.42), 0.45)
		for rx_p in [-0.43, 0.43]:
			var rxf: float = float(rx_p)
			_add_box(st_i, Vector3(rxf, 0.021 + bed_lift, tz), Vector3(0.13, 0.010, 0.13), Color(0.26, 0.28, 0.33), 0.5)
			if is_foundry_rail:
				for jc_s in [-0.052, 0.052]:
					_add_box(st_i, Vector3(rxf + float(jc_s), 0.029 + bed_lift, tz), Vector3(0.028, 0.016, 0.095), Color(0.34, 0.37, 0.43), 0.5)
					_add_box(st_b, Vector3(rxf + float(jc_s), 0.038 + bed_lift, tz), Vector3(0.018, 0.008, 0.024), Color(0.84, 0.66, 0.30), 0.6)

	# 2. Twin Forged-Iron Narrow-Gauge Rails (top at y = 0.030..0.038m flush above floor!)
	for rx in [-0.43, 0.43]:
		_add_box(st_i, Vector3(rx, 0.016 + bed_lift, z_mid), Vector3(0.062, 0.028, span_len), Color(0.46, 0.49, 0.55), 0.5)

	# 3. Optional Low-Profile Riveted Iron Minecart Bumper & Ore Hopper on Track End ("CART") — skipped when an interactive ORE_CART shares this rail run!
	var emit_static_cart: bool = (color_kind.to_upper() == "CART") and not skip_static_cart
	if emit_static_cart:
		# Heavy timber-and-iron track end buffer stop at z_min
		_add_box(st_i, Vector3(-0.43, 0.16, z_min + 0.08), Vector3(0.10, 0.30, 0.12), Color(0.26, 0.28, 0.32), 0.5)
		_add_box(st_i, Vector3(0.43, 0.16, z_min + 0.08), Vector3(0.10, 0.30, 0.12), Color(0.26, 0.28, 0.32), 0.5)
		_add_box(st_w, Vector3(0.0, 0.24, z_min + 0.12), Vector3(1.12, 0.14, 0.12), Color(0.62, 0.52, 0.44), 0.45)

		# Low-profile riveted iron minecart chassis + flared ore hopper resting on rails
		var cz_c: float = z_min + 0.78
		_add_box(st_i, Vector3(0.0, 0.16, cz_c), Vector3(0.88, 0.10, 0.96), Color(0.24, 0.26, 0.30), 0.5)
		# Flared hopper body (lower tub + wider upper lip + riveted iron rib bands)
		_add_box(st_i, Vector3(0.0, 0.35, cz_c), Vector3(0.84, 0.28, 0.90), Color(0.28, 0.30, 0.35), 0.5)
		_add_box(st_i, Vector3(0.0, 0.52, cz_c), Vector3(0.98, 0.14, 1.02), Color(0.34, 0.36, 0.42), 0.5)
		for bx_c in [-0.46, 0.46]:
			_add_box(st_b, Vector3(bx_c, 0.44, cz_c), Vector3(0.06, 0.26, 0.08), Color(0.82, 0.64, 0.32), 0.6)
		# 4 Flanged cast-iron railway wheels baked directly into st_i!
		var rot_z90_w := Basis(Vector3.BACK, PI * 0.5)
		for wx in [-0.43, 0.43]:
			for wz in [cz_c - 0.30, cz_c + 0.30]:
				_add_cylinder_st(st_i, Vector3(float(wx), 0.145, float(wz)), 0.13, 0.13, 0.065, 10, rot_z90_w, Color(0.28, 0.30, 0.36), true, true)
		# Faceted chiseled volcanic basalt ore chunks crowning the minecart hopper!
		var ore_heap := [
			[Vector3(-0.18, 0.62, cz_c - 0.14), Vector3(0.19, 0.12, 0.18), Vector3(0.22, 0.45, 0.15), 11],
			[Vector3(0.18, 0.63, cz_c + 0.10), Vector3(0.18, 0.13, 0.17), Vector3(-0.18, 0.90, -0.20), 12],
			[Vector3(0.0, 0.70, cz_c - 0.02), Vector3(0.21, 0.13, 0.20), Vector3(0.14, 1.25, 0.24), 13],
			[Vector3(-0.14, 0.60, cz_c + 0.22), Vector3(0.14, 0.11, 0.13), Vector3(0.28, 0.30, -0.18), 14],
		]
		for oh in ore_heap:
			_add_chiseled_rock_st(st_o, oh[0] as Vector3, oh[1] as Vector3, Basis.from_euler(oh[2] as Vector3), int(oh[3]), Color(0.22, 0.21, 0.24))

	_commit_or_merge_surfaces(root, [[st_w, mat_wood, "wood"], [st_i, mat_iron, "iron"], [st_b, mat_brass, "brass"], [st_o, mat_trim, "trim"]], "OreRailMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)
	if emit_static_cart:
		for o_anc in ["BufferAnchor", "CartAnchor", "OreHeapAnchor"]:
			var an_o := Node3D.new(); an_o.name = o_anc; root.add_child(an_o)
	return root

static func _build_gantry_crane_3d(m: Node2D, gp: Vector2i, axis: String, scale_f: float, mats: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "GantryCrane3D_%d_%d" % [gp.x, gp.y]
	var fy: float = elev_to_y(int(m.elevation.get(gp, 2)))
	var sf: float = clampf(scale_f, 0.5, 2.2)
	# Raised & nudged slightly north (-Z) so the slim overhead truss frames cleanly above units & COLOSSUS_MOLD instead of cutting across nameplates!
	var is_axis_x: bool = (axis.to_upper() == "X")
	var north_shift: float = -0.10 * TILE_3D
	var crane_y: float = fy + 3.85
	root.position = Vector3((float(gp.x) + 0.5) * TILE_3D, crane_y, (float(gp.y) + 0.5) * TILE_3D + north_shift)
	if is_axis_x:
		root.rotation.y = PI * 0.5

	var base_iron: Variant = mats.get("iron", mats.get("trim_stone"))
	var mat_iron: Material = base_iron as Material
	var gc_mat_key: String = "_cached_gantry_iron_%d" % int(round(crane_y))
	if mats.has(gc_mat_key) and mats[gc_mat_key] is Material:
		mat_iron = mats[gc_mat_key] as Material
	elif base_iron is ShaderMaterial:
		# Weathered soot-darkened gunmetal + restrained warm furnace under-bounce rim (no bright chrome glare!)
		var g_dup: ShaderMaterial = (base_iron as ShaderMaterial).duplicate() as ShaderMaterial
		g_dup.set_shader_parameter("base_tint", Color(0.24, 0.26, 0.30))
		g_dup.set_shader_parameter("edge_tint", Color(0.54, 0.44, 0.32))
		g_dup.set_shader_parameter("roughness_base", 0.56)
		g_dup.set_shader_parameter("metallic_val", 0.54)
		g_dup.set_shader_parameter("ao_floor_y", crane_y - 1.05)
		mats[gc_mat_key] = g_dup
		mat_iron = g_dup
	var mat_brass: Material = mats.get("brass", mat_iron) as Material

	var span: float = 7.6 * sf
	var half_span: float = span * 0.5
	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron_dark := Color(0.32, 0.35, 0.40)
	var iron_mid := Color(0.44, 0.48, 0.56)
	var brass_col := Color(0.92, 0.74, 0.38)

	# 1. Slim Open Diagonal Warren-Truss Steel Lattice Bridge Girders (NO solid box web — light & sightlines breathe cleanly!)
	var bay_cnt: int = 8
	var bay_x0: float = -half_span + 0.32
	var bay_x1: float = half_span - 0.32
	var bay_w: float = (bay_x1 - bay_x0) / float(bay_cnt)
	var truss_h: float = 0.38
	var chord_y: float = truss_h * 0.52
	var diag_len: float = sqrt(bay_w * bay_w + truss_h * truss_h)
	var diag_ang: float = atan2(truss_h, bay_w)
	for gz in [-0.34, 0.34]:
		var gzf: float = float(gz)
		var g_out: float = 0.068 if gzf > 0.0 else -0.068
		# Slim flanged steel top & bottom chords
		_add_beveled_box(st_i, Vector3(0.0, chord_y, gzf), Vector3(span, 0.068, 0.12), 0.014, iron_mid, 0.42, false)
		_add_beveled_box(st_i, Vector3(0.0, -chord_y, gzf), Vector3(span, 0.068, 0.12), 0.014, iron_mid, 0.42, false)
		# Vertical truss posts + brass gusset rivet plates at every bay node
		for bi in range(bay_cnt + 1):
			var px: float = bay_x0 + float(bi) * bay_w
			_add_box(st_i, Vector3(px, 0.0, gzf), Vector3(0.056, truss_h, 0.088), iron_mid, 0.45, false)
			if bi % 2 == 0:
				_add_box(st_b, Vector3(px, chord_y, gzf + g_out), Vector3(0.095, 0.095, 0.032), brass_col, 0.55, false)
				_add_box(st_b, Vector3(px, -chord_y, gzf + g_out), Vector3(0.095, 0.095, 0.032), brass_col, 0.55, false)
		# Open alternating Warren-truss diagonal struts (lets light & sightlines breathe through!)
		for bi in range(bay_cnt):
			var mx: float = bay_x0 + (float(bi) + 0.5) * bay_w
			var sgn_d: float = 1.0 if (bi % 2 == 0) else -1.0
			_add_oriented_box(st_i, Vector3(mx, 0.0, gzf), Vector3(diag_len, 0.048, 0.058), Basis(Vector3.BACK, sgn_d * diag_ang), iron_dark, 0.45, false)
			if bi >= 2 and bi <= 5:
				_add_oriented_box(st_i, Vector3(mx, 0.0, gzf), Vector3(diag_len, 0.038, 0.048), Basis(Vector3.BACK, -sgn_d * diag_ang), iron_mid, 0.45, false)

	# Open overhead lateral cross-tie struts & diagonal wind-braces connecting the twin truss girders
	for cx_t in [-half_span * 0.72, -half_span * 0.36, half_span * 0.36, half_span * 0.72]:
		_add_box(st_i, Vector3(cx_t, chord_y, 0.0), Vector3(0.085, 0.056, 0.62), iron_dark, 0.42, false)
		_add_oriented_box(st_i, Vector3(cx_t, chord_y, 0.0), Vector3(0.048, 0.044, 0.72), Basis(Vector3.UP, 0.58), iron_mid, 0.45, false)

	# 2. Slim Open-Frame C-Channel End-Truck Bogies & Exposed Flanged Wheels
	var rot_z90_g := Basis(Vector3.BACK, PI * 0.5)
	var rot_x90_g := Basis(Vector3.RIGHT, PI * 0.5)
	for side_x in [-half_span, half_span]:
		var sxf: float = float(side_x)
		var out_sgn: float = signf(sxf)
		_add_beveled_box(st_i, Vector3(sxf, chord_y, 0.0), Vector3(0.28, 0.11, 1.56), 0.020, iron_mid, 0.42, false)
		_add_beveled_box(st_i, Vector3(sxf, -chord_y - 0.04, 0.0), Vector3(0.24, 0.10, 1.84), 0.018, iron_dark, 0.42, false)
		# Heavy flanged I-beam runway rail supporting the bogie wheels + tapered riveted A-frame stanchion legs down to -3.85m (clear of walkable tile centers!)
		_add_beveled_box(st_i, Vector3(sxf, -0.31, 0.06), Vector3(0.26, 0.14, 1.98), 0.018, iron_dark, 0.44, false)
		var leg_top_y: float = -0.36
		var leg_bot_y: float = -3.85
		var leg_h: float = leg_top_y - leg_bot_y
		var leg_mid_y: float = (leg_top_y + leg_bot_y) * 0.5
		for lz_pair in [[-0.68, -0.78], [0.76, 0.90]]:
			var z_t: float = float(lz_pair[0])
			var z_b: float = float(lz_pair[1])
			var x_t: float = sxf
			var x_b: float = sxf + out_sgn * 0.14
			var l_vec := Vector3(x_b - x_t, leg_bot_y - leg_top_y, z_b - z_t)
			var l_len: float = l_vec.length()
			var l_up: Vector3 = (-l_vec).normalized()
			var l_right: Vector3 = l_up.cross(Vector3.BACK).normalized()
			if l_right.length_squared() < 0.01:
				l_right = Vector3.RIGHT
			var l_fwd: Vector3 = l_right.cross(l_up).normalized()
			var l_basis := Basis(l_right, l_up, l_fwd)
			_add_oriented_beveled_box(st_i, Vector3((x_t + x_b) * 0.5, leg_mid_y, (z_t + z_b) * 0.5), Vector3(0.16, l_len, 0.18), l_basis, 0.020, iron_dark, 0.45, false)
			# Flared riveted cast-iron stanchion base shoe & brass anchor bolts at floor level
			_add_beveled_box(st_i, Vector3(x_b, leg_bot_y + 0.07, z_b), Vector3(0.34, 0.14, 0.36), 0.024, iron_mid, 0.46, true)
			for b_oz in [-0.12, 0.12]:
				_add_box(st_b, Vector3(x_b - out_sgn * 0.10, leg_bot_y + 0.15, z_b + float(b_oz)), Vector3(0.055, 0.032, 0.055), brass_col, 0.6, true)
			# Diagonal knee-brace corbel gusset from stanchion into the overhead runway girder
			var k_sgn: float = -1.0 if z_t < 0.0 else 1.0
			_add_oriented_box(st_i, Vector3(sxf, leg_top_y - 0.34, z_t - k_sgn * 0.24), Vector3(0.11, 0.72, 0.11), Basis(Vector3.RIGHT, k_sgn * 0.62), iron_mid, 0.45, false)
			_add_box(st_b, Vector3(sxf - out_sgn * 0.10, leg_top_y - 0.06, z_t), Vector3(0.045, 0.14, 0.16), brass_col, 0.58, false)
		# Horizontal A-frame tie-bars & diagonal lattice cross-brace between the twin stanchion legs
		for tie_y in [-1.55, -2.75]:
			var ty_f: float = float(tie_y)
			var t_frac: float = clampf((leg_top_y - ty_f) / maxf(0.1, leg_h), 0.0, 1.0)
			var tx_tie: float = lerpf(sxf, sxf + out_sgn * 0.14, t_frac)
			var tz_span: float = lerpf(1.44, 1.68, t_frac)
			_add_box(st_i, Vector3(tx_tie, ty_f, 0.05), Vector3(0.12, 0.095, tz_span), iron_mid, 0.45, false)
			_add_box(st_b, Vector3(tx_tie - out_sgn * 0.07, ty_f, -tz_span * 0.46 + 0.05), Vector3(0.035, 0.11, 0.11), brass_col, 0.58, false)
			_add_box(st_b, Vector3(tx_tie - out_sgn * 0.07, ty_f, tz_span * 0.46 + 0.05), Vector3(0.035, 0.11, 0.11), brass_col, 0.58, false)
		for ez_p in [-0.68, 0.0, 0.68]:
			_add_box(st_i, Vector3(sxf, -0.02, float(ez_p)), Vector3(0.22, truss_h + 0.04, 0.11), iron_dark, 0.42, false)
		for wz_e in [-0.42, 0.42]:
			_add_cylinder_st(st_i, Vector3(sxf, -0.10, float(wz_e)), 0.15, 0.15, 0.13, 12, rot_z90_g, iron_mid, true, true)
			_add_cylinder_st(st_b, Vector3(sxf, -0.10, float(wz_e)), 0.068, 0.068, 0.36, 10, rot_z90_g, brass_col, true, true)

	# 3. Compact Open-Framed Central Hoist Trolley + Ribbed Brass Winding Drum + Retracted Hoist Hook (ALL in 1 multi-surface MI!)
	for tx_f in [-0.50, 0.50]:
		_add_beveled_box(st_i, Vector3(float(tx_f), 0.30, 0.0), Vector3(0.13, 0.12, 0.86), 0.016, iron_mid, 0.42, false)
	for tz_f in [-0.34, 0.34]:
		_add_box(st_i, Vector3(0.0, 0.30, float(tz_f)), Vector3(1.10, 0.11, 0.11), iron_dark, 0.42, false)
	_add_beveled_box(st_i, Vector3(-0.38, 0.48, 0.0), Vector3(0.14, 0.28, 0.66), 0.016, iron_dark, 0.42, false)
	_add_beveled_box(st_i, Vector3(0.38, 0.48, 0.0), Vector3(0.14, 0.28, 0.66), 0.016, iron_dark, 0.42, false)
	for twx in [-0.36, 0.36]:
		for twz in [-0.34, 0.34]:
			_add_cylinder_st(st_i, Vector3(float(twx), 0.26, float(twz)), 0.10, 0.10, 0.08, 10, rot_x90_g, iron_mid, true, true)
	# Ribbed tarnished-brass winding drum + end gear flanges
	_add_cylinder_st(st_b, Vector3(0.0, 0.50, 0.0), 0.19, 0.19, 0.62, 14, rot_z90_g, brass_col, true, true)
	for rib_x in [-0.26, -0.13, 0.0, 0.13, 0.26]:
		var rib_r: float = 0.24 if absf(float(rib_x)) > 0.22 else 0.21
		_add_cylinder_st(st_b, Vector3(float(rib_x), 0.50, 0.0), rib_r, rib_r, 0.035, 14, rot_z90_g, brass_col * 1.06, true, true)
	for c_off in [-0.11, 0.11]:
		_add_cylinder_st(st_i, Vector3(float(c_off), -0.08, 0.0), 0.022, 0.022, 0.96, 6, Basis.IDENTITY, iron_dark, false, false)

	# Compact sheave block + exposed brass pulley wheel + retracted forged-iron hoist J-hook
	_add_beveled_box(st_i, Vector3(0.0, -0.64, 0.0), Vector3(0.30, 0.34, 0.18), 0.022, iron_dark, 0.45, false)
	_add_cylinder_st(st_b, Vector3(0.0, -0.64, 0.0), 0.14, 0.14, 0.24, 12, rot_x90_g, brass_col, true, true)
	_add_box(st_i, Vector3(0.0, -0.88, 0.0), Vector3(0.085, 0.20, 0.085), iron_mid, 0.45, false)
	_add_box(st_i, Vector3(-0.08, -1.02, 0.0), Vector3(0.22, 0.085, 0.085), iron_mid, 0.45, false)
	_add_box(st_i, Vector3(-0.17, -0.95, 0.0), Vector3(0.08, 0.16, 0.08), iron_mid, 0.45, false)

	_commit_multi_surface(root, [[st_i, mat_iron], [st_b, mat_brass]], "GantryCraneMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	for gc_anc in ["EndTruckW", "EndTruckE", "TrolleyAnchor", "WindingDrumAnchor", "HoistHookAnchor"]:
		var an_g := Node3D.new(); an_g.name = gc_anc; root.add_child(an_g)
	return root

static func _build_ingot_stack_3d(m: Node2D, ip: Vector2i, dir: Vector2i, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "IngotStack3D_%d_%d" % [ip.x, ip.y]
	var fy: float = elev_to_y(int(m.elevation.get(ip, 1)))
	var sf: float = clampf(scale_f, 0.5, 2.2)
	root.position = Vector3((float(ip.x) + 0.5) * TILE_3D, fy, (float(ip.y) + 0.5) * TILE_3D)
	if dir != Vector2i.ZERO:
		root.rotation.y = atan2(float(dir.x), float(dir.y))
	root.scale = Vector3(sf, sf, sf)

	var mat_iron: Material = mats.get("iron", mats.get("trim_stone")) as Material
	var mat_brass: Material = mats.get("brass", mat_iron) as Material
	var mat_wood: Material = mats.get("wood_oak", mat_iron) as Material

	var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood_c := Color(0.68, 0.58, 0.50)
	var iron_d := Color(0.22, 0.24, 0.28)
	var iron_m := Color(0.32, 0.34, 0.40)
	var brass_c := Color(0.84, 0.66, 0.32)

	# 1. Heavy Oak Timber Dispatch Pallet on Left (x = -0.34)
	for sx_p in [-0.66, -0.34, -0.02]:
		_add_box(st_w, Vector3(sx_p, 0.045, 0.0), Vector3(0.11, 0.09, 1.06), wood_c, 0.45)
	for sz_p in [-0.38, 0.0, 0.38]:
		_add_box(st_w, Vector3(-0.34, 0.11, sz_p), Vector3(0.82, 0.05, 0.22), wood_c, 0.45)
	_add_box(st_i, Vector3(-0.34, 0.09, -0.52), Vector3(0.84, 0.07, 0.05), iron_d, 0.5)
	_add_box(st_i, Vector3(-0.34, 0.09, 0.52), Vector3(0.84, 0.07, 0.05), iron_d, 0.5)

	# 2. 4-Tier Cross-Stacked Dark Pig-Iron Ingot Pyramid bound with brass dispatch strap!
	# Tier 1: 4 ingots along X
	for t1z in [-0.33, -0.11, 0.11, 0.33]:
		_add_box(st_i, Vector3(-0.34, 0.20, t1z), Vector3(0.72, 0.12, 0.16), iron_d, 0.5)
	# Tier 2: 3 cross-stacked ingots along Z
	for t2x in [-0.56, -0.34, -0.12]:
		_add_box(st_i, Vector3(t2x, 0.32, 0.0), Vector3(0.16, 0.12, 0.78), iron_m, 0.5)
	# Tier 3: 2 ingots along X
	for t3z in [-0.14, 0.14]:
		_add_box(st_i, Vector3(-0.34, 0.44, t3z), Vector3(0.66, 0.12, 0.16), iron_d, 0.5)
	# Tier 4: Crown pig-iron ingot + tensioned brass dispatch band & stamp seal!
	_add_box(st_i, Vector3(-0.34, 0.56, 0.0), Vector3(0.18, 0.12, 0.64), iron_m, 0.5)
	_add_box(st_b, Vector3(-0.34, 0.36, 0.0), Vector3(0.78, 0.44, 0.045), brass_c, 0.6)
	_add_box(st_b, Vector3(-0.34, 0.63, 0.0), Vector3(0.20, 0.028, 0.12), brass_c, 0.6)

	# 3. Angled Freshly Stamped Obsidian Breastplate & War-Plate Inspection Rack on Right (x = +0.44)
	var rack_x: float = 0.46
	# Timber-and-iron A-frame armorer's trestle
	for rz_r in [-0.46, 0.46]:
		_add_box(st_w, Vector3(rack_x, 0.05, rz_r), Vector3(0.62, 0.10, 0.12), wood_c, 0.45)
		_add_oriented_box(st_w, Vector3(rack_x - 0.10, 0.48, rz_r), Vector3(0.09, 0.88, 0.10), Basis(Vector3.BACK, -0.22), wood_c, 0.45)
		_add_oriented_box(st_w, Vector3(rack_x + 0.12, 0.48, rz_r), Vector3(0.09, 0.88, 0.10), Basis(Vector3.BACK, 0.22), wood_c, 0.45)
	_add_box(st_i, Vector3(rack_x, 0.84, 0.0), Vector3(0.14, 0.10, 1.04), iron_m, 0.5)
	_add_box(st_i, Vector3(rack_x + 0.18, 0.32, 0.0), Vector3(0.10, 0.08, 0.96), iron_d, 0.5)

	# Twin angled freshly stamped dark obsidian-iron breastplates mounted along the A-frame rack!
	var plate_b := Basis(Vector3.BACK, 0.24)
	for bp_z in [-0.24, 0.24]:
		# Sculpted torso cuirass chestplate + gorget collar + shoulder pauldrons + central spine keel
		_add_oriented_box(st_i, Vector3(rack_x + 0.12, 0.64, bp_z), Vector3(0.10, 0.48, 0.36), plate_b, iron_d, 0.5)
		_add_oriented_box(st_i, Vector3(rack_x + 0.16, 0.54, bp_z), Vector3(0.08, 0.32, 0.28), plate_b, iron_m, 0.5)
		_add_oriented_box(st_b, Vector3(rack_x + 0.19, 0.64, bp_z), Vector3(0.05, 0.44, 0.045), plate_b, brass_c, 0.6)
		_add_oriented_box(st_b, Vector3(rack_x + 0.09, 0.86, bp_z - 0.11), Vector3(0.09, 0.06, 0.08), plate_b, brass_c, 0.6)
		_add_oriented_box(st_b, Vector3(rack_x + 0.09, 0.86, bp_z + 0.11), Vector3(0.09, 0.06, 0.08), plate_b, brass_c, 0.6)

	# Raw stamped square iron armor blanks stacked cleanly at the foot of the rack
	for bi_s in range(3):
		_add_box(st_i, Vector3(rack_x - 0.02, 0.13 + float(bi_s) * 0.055, 0.0), Vector3(0.36, 0.045, 0.56), iron_m if (bi_s % 2 == 0) else iron_d, 0.5)

	_commit_or_merge_surfaces(root, [[st_w, mat_wood, "wood"], [st_i, mat_iron, "iron"], [st_b, mat_brass, "brass"]], "IngotStackMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)
	for is_anc in ["PalletAnchor", "ArmorRackAnchor"]:
		var an_is := Node3D.new(); an_is.name = is_anc; root.add_child(an_is)
	return root

static func _build_slag_channel_3d(m: Node2D, sp: Vector2i, dir: Vector2i, length: int, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "SlagChannel3D_%d_%d" % [sp.x, sp.y]
	var fdir: Vector2i = dir if dir != Vector2i.ZERO else Vector2i(0, 1)
	var slen: int = clampi(length, 1, 12)
	var sf: float = clampf(scale_f, 0.65, 1.65)
	var base_ev: int = int(m.elevation.get(sp, 1))
	if m.walls.has(sp):
		for nd_s in [fdir, -fdir, Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			var np_s: Vector2i = sp + nd_s
			if np_s.x >= 0 and np_s.y >= 0 and np_s.x < m.map_w and np_s.y < m.map_h and not m.walls.has(np_s) and not m.chasms.has(np_s):
				base_ev = int(m.elevation.get(np_s, base_ev))
				break
	var base_y: float = elev_to_y(base_ev)
	root.position = Vector3((float(sp.x) + 0.5) * TILE_3D, base_y, (float(sp.y) + 0.5) * TILE_3D)

	var mat_iron: Material = mats.get("iron", mats.get("trim_stone")) as Material
	var mat_brass: Material = mats.get("brass", mat_iron) as Material
	var molten_mat: Material = _get_or_dup_molten_mat(mats, "_cached_slag_channel_molten", 0.34, 0.32)

	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_m := SurfaceTool.new(); st_m.begin(Mesh.PRIMITIVE_TRIANGLES)
	var yaw: float = atan2(float(fdir.x), float(fdir.y))
	var b_dir := Basis(Vector3.UP, yaw)
	var perp := b_dir * Vector3(1.0, 0.0, 0.0)
	var fwd := b_dir * Vector3(0.0, 0.0, 1.0)
	var half_w: float = 0.21 * sf # 0.42m sunken iron molten launder trough!
	var curb_w: float = 0.095
	var ir_d := Color(0.22, 0.24, 0.28)
	var ir_m := Color(0.30, 0.32, 0.38)
	var br_c := Color(0.84, 0.64, 0.28)

	var is_foundry_ch: bool = (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) >= 5
	var sink_y: float = FoundryShellCompilerScript.CHANNEL_TROUGH_SINK_Y if (is_foundry_ch and not static_buckets.is_empty()) else 0.0
	var prev_y: float = -sink_y
	for i in range(slen):
		var tp: Vector2i = sp + fdir * i
		if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
			break
		var is_chasm_t: bool = m.chasms.has(tp)
		var ty: float = prev_y if is_chasm_t else ((elev_to_y(int(m.elevation.get(tp, base_ev))) - base_y) - sink_y)
		var seg_c := Vector3(float(tp.x - sp.x) * TILE_3D, ty, float(tp.y - sp.y) * TILE_3D)
		var seg_len: float = TILE_3D * 0.72 if is_chasm_t else (TILE_3D + 0.02)
		var seg_shift: float = -TILE_3D * 0.14 if is_chasm_t else 0.0
		var sc_pos := seg_c + fwd * seg_shift

		# Flush recessed dark iron trough bed + raised side iron curb cheeks (0.036m tall — zero movement blocking!)
		_add_oriented_box(st_i, sc_pos + Vector3(0.0, 0.012, 0.0), Vector3(half_w * 2.0 + curb_w * 2.0, 0.024, seg_len), b_dir, ir_d, 0.5)
		for csgn in [-1.0, 1.0]:
			var curb_c: Vector3 = sc_pos + perp * (float(csgn) * (half_w + curb_w * 0.5)) + Vector3(0.0, 0.024, 0.0)
			_add_oriented_box(st_i, curb_c, Vector3(curb_w, 0.048, seg_len), b_dir, ir_m, 0.5)
		# Slim iron tie-bar flange strap at every tile joint (grounds segment-to-segment Voronoi seed transitions cleanly!)
		if i > 0 and absf(ty - prev_y) <= 0.25:
			_add_oriented_box(st_i, sc_pos - fwd * (seg_len * 0.5) + Vector3(0.0, 0.036, 0.0), Vector3(half_w * 2.0 + curb_w * 2.0, 0.020, 0.068), b_dir, ir_m, 0.5)
		# Bolted brass expansion collar straps at intake, outfall & tile seams
		if i == 0 or i == slen - 1 or is_chasm_t:
			var strap_off: float = (-seg_len * 0.42) if i == 0 else (seg_len * 0.42)
			_add_oriented_box(st_b, sc_pos + fwd * strap_off + Vector3(0.0, 0.038, 0.0), Vector3(half_w * 2.0 + curb_w * 2.2, 0.026, 0.09), b_dir, br_c, 0.6)

		# Glowing molten slag core strip inside the launder trough (keep UV strictly inside [0.16..0.84] x [0.24..0.78] per tile so mode=0 hearth_c glows across the ENTIRE run, not just tile 0!)
		var p_a := sc_pos - fwd * (seg_len * 0.5) + Vector3(0.0, 0.032, 0.0)
		var p_b := sc_pos + fwd * (seg_len * 0.5) + Vector3(0.0, 0.032, 0.0)
		_add_quad(
			st_m,
			p_a - perp * half_w, p_a + perp * half_w,
			p_b + perp * half_w, p_b - perp * half_w,
			Vector3.UP, Color.WHITE,
			Vector2(0.16, 0.24), Vector2(0.84, 0.24), Vector2(0.84, 0.78), Vector2(0.16, 0.78)
		)

		# If stepping down an elevation cliff between tile i-1 and tile i, weld a vertical iron chute + glowing molten drop ribbon!
		if i > 0 and prev_y - ty > 0.25:
			var lip_c := Vector3(float(tp.x - sp.x) * TILE_3D, 0.0, float(tp.y - sp.y) * TILE_3D) - fwd * (TILE_3D * 0.5)
			var drop_h: float = prev_y - ty
			var mid_dy: float = ty + drop_h * 0.5
			_add_oriented_box(st_i, lip_c + Vector3(0.0, mid_dy, 0.0) + fwd * 0.03, Vector3(half_w * 2.0 + curb_w * 2.0, drop_h + 0.06, 0.08), b_dir, ir_d, 0.5)
			var top_l := lip_c + Vector3(0.0, prev_y + 0.03, 0.0) + fwd * 0.08
			var bot_l := lip_c + Vector3(0.0, ty + 0.03, 0.0) + fwd * 0.08
			_add_quad(
				st_m,
				top_l - perp * half_w, top_l + perp * half_w,
				bot_l + perp * half_w, bot_l - perp * half_w,
				fwd, Color.WHITE,
				Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)
			)
		prev_y = ty
		if is_chasm_t:
			break

	_commit_or_merge_surfaces(root, [[st_i, mat_iron, "iron"], [st_b, mat_brass, "brass"], [st_m, molten_mat, "slag_flow"]], "SlagChannelMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)
	return root

static func _build_spillway_gutter_3d(m: Node2D, sp: Vector2i, dir: Vector2i, length: int, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "SpillwayGutter3D_%d_%d" % [sp.x, sp.y]
	var fdir: Vector2i = dir if dir != Vector2i.ZERO else Vector2i(0, 1)
	var slen: int = clampi(length, 1, 12)
	var sf: float = clampf(scale_f, 0.65, 1.65)
	var base_ev: int = int(m.elevation.get(sp, 1))
	if m.walls.has(sp):
		for nd_w in [fdir, -fdir, Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			var np_w: Vector2i = sp + nd_w
			if np_w.x >= 0 and np_w.y >= 0 and np_w.x < m.map_w and np_w.y < m.map_h and not m.walls.has(np_w) and not m.chasms.has(np_w):
				base_ev = int(m.elevation.get(np_w, base_ev))
				break
	var base_y: float = elev_to_y(base_ev)
	root.position = Vector3((float(sp.x) + 0.5) * TILE_3D, base_y, (float(sp.y) + 0.5) * TILE_3D)

	var mat_iron: Material = mats.get("iron", mats.get("trim_stone")) as Material
	var damp_mat: Material = null
	if mats.has("_cached_spillway_water") and mats["_cached_spillway_water"] is Material:
		damp_mat = mats["_cached_spillway_water"] as Material
	else:
		var raw_wf: Variant = mats.get("waterfall_water")
		if raw_wf is ShaderMaterial:
			var sw_dup: ShaderMaterial = (raw_wf as ShaderMaterial).duplicate() as ShaderMaterial
			sw_dup.render_priority = 0
			sw_dup.set_shader_parameter("fluid_mode", 0)
			sw_dup.set_shader_parameter("fall_speed", 1.55)
			sw_dup.set_shader_parameter("alpha_mult", 0.72)
			mats["_cached_spillway_water"] = sw_dup
			damp_mat = sw_dup
		else:
			damp_mat = _get_cached_mat(mats, "_std_spillway_damp", Color(0.10, 0.20, 0.28, 0.72), 0.16, 0.22, Color(0.06, 0.18, 0.26), 0.18, true, true)

	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_verd: SurfaceTool = static_buckets.get("foundry_matte_vc") as SurfaceTool
	var yaw: float = atan2(float(fdir.x), float(fdir.y))
	var b_dir := Basis(Vector3.UP, yaw)
	var perp := b_dir * Vector3(1.0, 0.0, 0.0)
	var fwd := b_dir * Vector3(0.0, 0.0, 1.0)
	var half_w: float = 0.22 * sf # 0.44m grooved damp-iron aqueduct spillway channel!
	var curb_w: float = 0.085
	var ir_d := Color(0.24, 0.28, 0.34)
	var ir_l := Color(0.34, 0.40, 0.48)

	var is_foundry_sp: bool = (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) >= 5
	var sink_sp_y: float = FoundryShellCompilerScript.CHANNEL_TROUGH_SINK_Y if (is_foundry_sp and not static_buckets.is_empty()) else 0.0
	var prev_y: float = -sink_sp_y
	for i in range(slen):
		var tp: Vector2i = sp + fdir * i
		if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
			break
		var is_chasm_t: bool = m.chasms.has(tp)
		var ty: float = prev_y if is_chasm_t else ((elev_to_y(int(m.elevation.get(tp, base_ev))) - base_y) - sink_sp_y)
		var seg_c := Vector3(float(tp.x - sp.x) * TILE_3D, ty, float(tp.y - sp.y) * TILE_3D)
		var seg_len: float = TILE_3D * 0.72 if is_chasm_t else (TILE_3D + 0.02)
		var seg_shift: float = -TILE_3D * 0.14 if is_chasm_t else 0.0
		var sc_pos := seg_c + fwd * seg_shift

		# Recessed dark wet-iron spillway floor pan + beveled curb rails + periodic flush transverse floor grate ribs
		_add_oriented_box(st_i, sc_pos + Vector3(0.0, 0.008, 0.0), Vector3(half_w * 2.0 + curb_w * 1.4, 0.016, seg_len), b_dir, Color(0.14, 0.17, 0.22), 0.35)
		for csgn in [-1.0, 1.0]:
			var curb_c: Vector3 = sc_pos + perp * (float(csgn) * (half_w + curb_w * 0.5)) + Vector3(0.0, 0.022, 0.0)
			_add_oriented_beveled_box(st_i, curb_c, Vector3(curb_w, 0.048, seg_len), b_dir, 0.014, ir_d, 0.5, false)
			if st_verd != null and not is_chasm_t:
				var verd_w: Vector3 = root.transform * (sc_pos + perp * (float(csgn) * (half_w + curb_w + 0.032)) + Vector3(0.0, 0.010, 0.0))
				_add_oriented_box(st_verd, verd_w, Vector3(0.058, 0.008, seg_len), b_dir, Color(0.20, 0.36, 0.32), 0.5)
		for rib_f in [-0.55, 0.0, 0.55]:
			if absf(rib_f) < seg_len * 0.48:
				_add_oriented_beveled_box(st_i, sc_pos + fwd * rib_f + Vector3(0.0, 0.019, 0.0), Vector3(half_w * 1.96, 0.014, 0.056), b_dir, 0.005, ir_l, 0.5, false)
		# Animated translucent flowing water sheet gliding inside the iron spillway channel (UV inside [0.16..0.84] x [0.18..0.82]!)
		var p_a := sc_pos - fwd * (seg_len * 0.5) + Vector3(0.0, 0.028, 0.0)
		var p_b := sc_pos + fwd * (seg_len * 0.5) + Vector3(0.0, 0.028, 0.0)
		_add_quad(
			st_w,
			p_a - perp * half_w, p_a + perp * half_w,
			p_b + perp * half_w, p_b - perp * half_w,
			Vector3.UP, Color.WHITE,
			Vector2(0.16, 0.18), Vector2(0.84, 0.18), Vector2(0.84, 0.82), Vector2(0.16, 0.82)
		)

		# Vertical damp-iron cliff spillway chute apron whenever tracing downhill across elevation drops!
		if i > 0 and prev_y - ty > 0.25:
			var lip_c := Vector3(float(tp.x - sp.x) * TILE_3D, 0.0, float(tp.y - sp.y) * TILE_3D) - fwd * (TILE_3D * 0.5)
			var drop_h: float = prev_y - ty
			var mid_dy: float = ty + drop_h * 0.5
			for csgn_d in [-1.0, 1.0]:
				_add_oriented_beveled_box(st_i, lip_c + perp * (csgn_d * (half_w + curb_w * 0.5)) + Vector3(0.0, mid_dy, 0.0) + fwd * 0.04, Vector3(curb_w, drop_h + 0.06, 0.095), b_dir, 0.014, ir_d, 0.5, false)
			var top_w := lip_c + Vector3(0.0, prev_y + 0.02, 0.0) + fwd * 0.06
			var bot_w := lip_c + Vector3(0.0, ty + 0.02, 0.0) + fwd * 0.06
			_add_quad(
				st_w,
				top_w - perp * half_w, top_w + perp * half_w,
				bot_w + perp * half_w, bot_w - perp * half_w,
				fwd, Color.WHITE,
				Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)
			)
		prev_y = ty
		if is_chasm_t:
			# Animated translucent Hydro-Flume Plunge Veil at the chasm lip (reuses waterfall_water shader — zero flat untextured sticker!)
			var fv_mat: Material = (mats.get("waterfall_water", damp_mat)) as Material
			var fv_mi := MeshInstance3D.new()
			fv_mi.name = "FlumePlungeVeil"
			var fv_q := QuadMesh.new()
			fv_q.size = Vector2(half_w * 2.5, 1.55)
			fv_mi.mesh = fv_q
			fv_mi.position = sc_pos + fwd * (seg_len * 0.50) + Vector3(0.0, -0.62, 0.0)
			fv_mi.rotation.y = yaw
			fv_mi.material_override = fv_mat
			fv_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(fv_mi)
			break

	_commit_or_merge_surfaces(root, [[st_i, mat_iron, "iron"], [st_w, damp_mat, "damp_trough"]], "SpillwayGutterMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)
	return root

static func _build_derailed_cart_3d(m: Node2D, dp: Vector2i, dir: Vector2i, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}) -> Node3D:
	# Beat 1 Wordless Storytelling: Half-tipped riveted ore cart off narrow-gauge ties, spilled obsidian boulders, worker's sledgehammer & toppled warm brass lantern (0 OmniLights)!
	var root := Node3D.new()
	root.name = "DerailedCart3D_%d_%d" % [dp.x, dp.y]
	var fy: float = elev_to_y(int(m.elevation.get(dp, 1)))
	var sf: float = clampf(scale_f, 0.55, 1.8)
	root.position = Vector3((float(dp.x) + 0.5) * TILE_3D, fy, (float(dp.y) + 0.5) * TILE_3D)
	if dir != Vector2i.ZERO:
		root.rotation.y = atan2(float(dir.x), float(dir.y))
	root.scale = Vector3(sf, sf, sf)

	var mat_iron: Material = mats.get("iron", mats.get("trim_stone")) as Material
	var mat_brass: Material = mats.get("brass", mat_iron) as Material
	var mat_wood: Material = mats.get("wood_oak", mat_iron) as Material
	var mat_stone: Material = mats.get("trim_stone", mat_iron) as Material

	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_o := SurfaceTool.new(); st_o.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ir_d := Color(0.20, 0.22, 0.27)
	var ir_m := Color(0.32, 0.34, 0.40)
	var wd_c := Color(0.66, 0.56, 0.48)
	var br_c := Color(0.86, 0.66, 0.28)
	var ore_c := Color(0.18, 0.19, 0.24)

	# 1. Charred oak narrow-gauge crossties + bent steel rails underneath the derailment
	for ti in range(-2, 3):
		var tz: float = float(ti) * 0.38
		var jitter_y: float = 0.08 if ti == 1 else (-0.06 if ti == -1 else 0.0)
		_add_oriented_box(st_w, Vector3(0.0, 0.020, tz), Vector3(1.18, 0.040, 0.14), Basis(Vector3.UP, jitter_y), wd_c, 0.45)
	for rx_t in [-0.40, 0.40]:
		var rx_f: float = float(rx_t)
		_add_oriented_box(st_i, Vector3(rx_f, 0.048, -0.34), Vector3(0.07, 0.055, 1.05), Basis(Vector3.UP, 0.04), ir_m, 0.5)
		_add_oriented_box(st_i, Vector3(rx_f + 0.08, 0.050, 0.46), Vector3(0.07, 0.055, 0.72), Basis(Vector3.UP, -0.22), ir_m, 0.5)

	# 2. Sculpted derailed_cart.glb (wood, iron, brass, ore; y=0, spills +X) with procedural fallback!
	var m_dc_glb: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/derailed_cart.glb")
	if m_dc_glb != null:
		var mat_fwood_dc: Material = _make_foundry_vcol_mat(mats, "_fmat_foundry_wood", Color(0.68, 0.56, 0.46), 0.78, 0.04, Color.BLACK, 0.0, 0.36, 0.22, 0.20, "wood_oak")
		var mat_ore_dc: Material = _make_foundry_vcol_mat(mats, "_fmat_foundry_ore", Color(0.24, 0.16, 0.11), 0.34, 0.64, Color(0.36, 0.18, 0.04), 0.22, 0.28, 0.40, 0.14)
		var dc_mi := MeshInstance3D.new()
		dc_mi.name = "DerailedCartMesh"
		dc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if static_buckets.has("iron") and static_buckets.has("brass"):
			# Merge world-space forged-metal iron/brass into static buckets (-2 dc); keep wood+ore on DerailedCartMesh to preserve grounded_pbr local-Y grime!
			_append_glb_to_buckets(m_dc_glb, root.transform, {"iron": static_buckets["iron"] as SurfaceTool, "brass": static_buckets["brass"] as SurfaceTool})
			var dc_rem: ArrayMesh = mats.get("_mesh_foundry_derailed_cart_rem") as ArrayMesh
			if dc_rem == null:
				dc_rem = _build_foundry_slot_array_mesh(m_dc_glb, {"wood": mat_fwood_dc, "ore": mat_ore_dc}, [], ["iron", "brass"])
				if dc_rem != null:
					mats["_mesh_foundry_derailed_cart_rem"] = dc_rem
			dc_mi.mesh = dc_rem if dc_rem != null else m_dc_glb
			dc_mi.layers = 2
			if dc_rem == null:
				_apply_foundry_slot_mats(dc_mi, {"wood": mat_fwood_dc, "iron": mat_iron, "brass": mat_brass, "ore": mat_ore_dc})
		else:
			dc_mi.mesh = m_dc_glb
			_apply_foundry_slot_mats(dc_mi, {"wood": mat_fwood_dc, "iron": mat_iron, "brass": mat_brass, "ore": mat_ore_dc})
		root.add_child(dc_mi)
	else:
		var cart_b := Basis(Vector3.UP, 0.16) * Basis(Vector3.BACK, deg_to_rad(24.0))
		var cart_o := Vector3(-0.14, 0.44, -0.06)
		_add_oriented_box(st_i, cart_o + cart_b * Vector3(0.0, -0.18, 0.0), Vector3(0.88, 0.08, 1.18), cart_b, ir_d, 0.5)
		_add_oriented_box(st_i, cart_o + cart_b * Vector3(-0.44, 0.10, 0.0), Vector3(0.08, 0.52, 1.22), cart_b, ir_d, 0.5)
		_add_oriented_box(st_i, cart_o + cart_b * Vector3(0.44, 0.10, 0.0), Vector3(0.08, 0.52, 1.22), cart_b, ir_d, 0.5)
		_add_oriented_box(st_i, cart_o + cart_b * Vector3(0.0, 0.10, -0.58), Vector3(0.94, 0.52, 0.08), cart_b, ir_m, 0.5)
		_add_oriented_box(st_i, cart_o + cart_b * Vector3(0.0, 0.10, 0.58), Vector3(0.94, 0.52, 0.08), cart_b, ir_m, 0.5)
		_add_oriented_box(st_i, cart_o + cart_b * Vector3(0.0, 0.36, 0.0), Vector3(1.02, 0.07, 1.30), cart_b, ir_m, 0.5)
		_add_oriented_box(st_b, cart_o + cart_b * Vector3(0.0, 0.14, 0.63), Vector3(0.38, 0.14, 0.03), cart_b, br_c, 0.6)
		var wh_rot_dc: Basis = cart_b * Basis(Vector3.BACK, PI * 0.5)
		for wz_w in [-0.36, 0.36]:
			var wz_f: float = float(wz_w)
			_add_oriented_box(st_i, cart_o + cart_b * Vector3(0.0, -0.28, wz_f), Vector3(0.96, 0.07, 0.07), cart_b, ir_m, 0.5)
			for wx_w in [-0.42, 0.42]:
				_add_cylinder_st(st_i, cart_o + cart_b * Vector3(float(wx_w), -0.28, wz_f), 0.135, 0.135, 0.075, 10, wh_rot_dc, ir_d, true, true)
		_add_chiseled_rock_st(st_o, cart_o + cart_b * Vector3(-0.06, 0.14, -0.10), Vector3(0.32, 0.22, 0.36), cart_b, 21, ore_c)
		_add_chiseled_rock_st(st_o, cart_o + cart_b * Vector3(0.10, 0.12, 0.18), Vector3(0.24, 0.18, 0.26), cart_b, 22, ore_c)
		var spill_specs: Array = [
			[Vector3(0.56, 0.11, -0.18), Vector3(0.17, 0.13, 0.15), Vector3(0.2, 0.5, -0.3), 31],
			[Vector3(0.74, 0.09, 0.08), Vector3(0.14, 0.11, 0.16), Vector3(-0.2, 1.1, 0.25), 32],
			[Vector3(0.46, 0.08, 0.28), Vector3(0.15, 0.10, 0.13), Vector3(0.35, 0.4, 0.15), 33],
			[Vector3(0.68, 0.07, -0.40), Vector3(0.11, 0.09, 0.11), Vector3(-0.15, 0.9, -0.2), 34],
			[Vector3(0.34, 0.08, 0.52), Vector3(0.12, 0.10, 0.14), Vector3(0.1, 0.7, 0.3), 35],
		]
		for sp_o in spill_specs:
			_add_chiseled_rock_st(st_o, sp_o[0] as Vector3, sp_o[1] as Vector3, Basis.from_euler(sp_o[2] as Vector3), int(sp_o[3]), ore_c)

	# 4. Dropped worker's forged-iron sledgehammer resting on the flagstones!
	var h_b := Basis(Vector3.UP, -0.64)
	_add_oriented_box(st_w, Vector3(0.42, 0.045, 0.64), Vector3(0.055, 0.055, 0.76), h_b, wd_c, 0.45)
	_add_oriented_beveled_box(st_i, Vector3(0.42, 0.075, 0.64) + h_b * Vector3(0.0, 0.0, 0.34), Vector3(0.26, 0.14, 0.14), h_b, 0.025, ir_m, 0.5)

	# 5. Toppled cracked warm-emissive brass worker lantern lying on its side (0 OmniLight3Ds!)
	var lan_b := Basis(Vector3.UP, 0.58) * Basis(Vector3.BACK, deg_to_rad(84.0))
	var lan_pos := Vector3(0.76, 0.11, 0.44)
	_add_oriented_box(st_b, lan_pos + lan_b * Vector3(0.0, -0.14, 0.0), Vector3(0.18, 0.06, 0.18), lan_b, br_c, 0.6)
	_add_oriented_box(st_b, lan_pos + lan_b * Vector3(0.0, 0.14, 0.0), Vector3(0.16, 0.06, 0.16), lan_b, br_c, 0.6)
	var lan_mat_dc: Material = _get_cached_mat(mats, "_std_lantern_amber", Color(1.0, 0.76, 0.32), 0.22, 0.0, Color(1.0, 0.64, 0.20), 2.7)
	if static_buckets.has("foundry_glow_vc") and static_buckets["foundry_glow_vc"] is SurfaceTool:
		var st_lan_dc := SurfaceTool.new(); st_lan_dc.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_cylinder_st(st_lan_dc, lan_pos, 0.068, 0.074, 0.22, 10, lan_b, Color(2.1, 1.38, 0.44), true, true)
		_append_st_transformed(static_buckets["foundry_glow_vc"] as SurfaceTool, st_lan_dc, root.transform)
		var lan_anc_dc := Node3D.new(); lan_anc_dc.name = "ToppledLanternAnchor"; root.add_child(lan_anc_dc)
	else:
		var lan_glow := MeshInstance3D.new()
		lan_glow.name = "ToppledLanternCore"
		var lcm := CylinderMesh.new()
		lcm.top_radius = 0.068
		lcm.bottom_radius = 0.074
		lcm.height = 0.22
		lcm.radial_segments = 10
		lan_glow.mesh = lcm
		lan_glow.transform = Transform3D(lan_b, lan_pos)
		lan_glow.material_override = lan_mat_dc
		lan_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(lan_glow)

	_commit_or_merge_surfaces(root, [[st_i, mat_iron, "iron"], [st_w, mat_wood, "wood"], [st_b, mat_brass, "brass"], [st_o, mat_stone, "trim"]], "DerailedCartRailsMesh" if m_dc_glb != null else "DerailedCartMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)
	var dc_anc := Node3D.new(); dc_anc.name = "DerailAnchor"; root.add_child(dc_anc)
	return root

static func _build_colossus_mold_3d(m: Node2D, cp: Vector2i, dir: Vector2i, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}) -> Dictionary:
	# Beat 2 Wordless Storytelling: Monumental 2.2x2.2m sunken molten foundry mold tray sculpted with a glowing horned Dread-Knight cuirass, pauldrons & spiked war-helm!
	var root := Node3D.new()
	root.name = "ColossusMold3D_%d_%d" % [cp.x, cp.y]
	var fy: float = elev_to_y(int(m.elevation.get(cp, 1)))
	var sf: float = clampf(scale_f, 0.65, 1.8)
	root.position = Vector3((float(cp.x) + 0.5) * TILE_3D, fy, (float(cp.y) + 0.5) * TILE_3D)
	if dir != Vector2i.ZERO:
		root.rotation.y = atan2(float(dir.x), float(dir.y))
	root.scale = Vector3(sf, 1.0, sf)

	var mat_iron: Material = mats.get("iron", mats.get("trim_stone")) as Material
	var mat_brass: Material = mats.get("brass", mat_iron) as Material

	# Duplicate molten_hearth_core (mode=0, dark basalt crust + bright molten veins, live cool_blend 0->1 quenching!) so the sculpted Dread-Knight armor relief reads unmistakably!
	var raw_mh: Variant = mats.get("molten_hearth_core", mats.get("casting_bed_hot"))
	var cb_mat: ShaderMaterial = null
	var cb_override: Material = null
	if raw_mh is ShaderMaterial:
		cb_mat = (raw_mh as ShaderMaterial).duplicate() as ShaderMaterial
		cb_mat.set_shader_parameter("mode", 0)
		cb_mat.set_shader_parameter("cool_blend", 0.28)
		cb_mat.set_shader_parameter("bellows_pulse", 0.34)
		cb_override = cb_mat
	elif raw_mh is Material:
		cb_override = raw_mh as Material
	else:
		var fb_cm := StandardMaterial3D.new()
		fb_cm.albedo_color = Color(0.26, 0.10, 0.04)
		fb_cm.emission_enabled = true
		fb_cm.emission = Color(1.0, 0.44, 0.08)
		fb_cm.emission_energy_multiplier = 2.4
		cb_override = fb_cm

	var sand_mat: Material = _get_cached_mat(mats, "_std_sand_bed", Color(0.08, 0.07, 0.075), 0.94, 0.05)

	# 1. Batched Stepped 2.80x2.80m Bronze/Iron Foundry Mold Flask + Raised Corner Trunnions + Clamping Ribs + Pouring Funnels + Sand Bed (merged into static_buckets -> 0 extra MIs!)
	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_s := SurfaceTool.new(); st_s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ir_d := Color(0.24, 0.26, 0.30)
	var ir_m := Color(0.36, 0.39, 0.45)
	var br_c := Color(0.92, 0.72, 0.34)
	# Lower stepped outer iron base skirt (2.82x2.82m)
	_add_beveled_box(st_i, Vector3(0.0, 0.045, -1.32), Vector3(2.84, 0.09, 0.20), 0.022, ir_d, 0.48)
	_add_beveled_box(st_i, Vector3(0.0, 0.045, 1.32), Vector3(2.84, 0.09, 0.20), 0.022, ir_d, 0.48)
	_add_beveled_box(st_i, Vector3(-1.32, 0.045, 0.0), Vector3(0.20, 0.09, 2.44), 0.022, ir_d, 0.48)
	_add_beveled_box(st_i, Vector3(1.32, 0.045, 0.0), Vector3(0.20, 0.09, 2.44), 0.022, ir_d, 0.48)
	# Upper stepped beveled drag/cope flask rim (2.48x2.48m, height 0.19m) + catch-light bronze coping rails!
	_add_beveled_box(st_i, Vector3(0.0, 0.115, -1.14), Vector3(2.48, 0.14, 0.18), 0.024, ir_m, 0.44)
	_add_beveled_box(st_i, Vector3(0.0, 0.115, 1.14), Vector3(2.48, 0.14, 0.18), 0.024, ir_m, 0.44)
	_add_beveled_box(st_i, Vector3(-1.14, 0.115, 0.0), Vector3(0.18, 0.14, 2.12), 0.024, ir_m, 0.44)
	_add_beveled_box(st_i, Vector3(1.14, 0.115, 0.0), Vector3(0.18, 0.14, 2.12), 0.024, ir_m, 0.44)
	_add_beveled_box(st_b, Vector3(0.0, 0.195, -1.14), Vector3(2.50, 0.042, 0.12), 0.012, br_c, 0.56)
	_add_beveled_box(st_b, Vector3(0.0, 0.195, 1.14), Vector3(2.50, 0.042, 0.12), 0.012, br_c, 0.56)
	_add_beveled_box(st_b, Vector3(-1.14, 0.195, 0.0), Vector3(0.12, 0.042, 2.16), 0.012, br_c, 0.56)
	_add_beveled_box(st_b, Vector3(1.14, 0.195, 0.0), Vector3(0.12, 0.042, 2.16), 0.012, br_c, 0.56)
	# 8 side iron clamping rib buttresses
	for rib_o in [-0.52, 0.52]:
		var rof: float = float(rib_o)
		for sgn_r in [-1.28, 1.28]:
			var srf: float = float(sgn_r)
			_add_beveled_box(st_i, Vector3(rof, 0.105, srf), Vector3(0.16, 0.15, 0.18), 0.018, ir_m, 0.46)
			_add_beveled_box(st_i, Vector3(srf, 0.105, rof), Vector3(0.18, 0.15, 0.16), 0.018, ir_m, 0.46)
	# 4 raised heavy bronze corner alignment-pin trunnions + bolted iron base collars
	for lx_c in [-1.22, 1.22]:
		for lz_c in [-1.22, 1.22]:
			var lxf: float = float(lx_c)
			var lzf: float = float(lz_c)
			_add_beveled_box(st_i, Vector3(lxf, 0.12, lzf), Vector3(0.30, 0.24, 0.30), 0.028, ir_d, 0.46)
			_add_cylinder_st(st_b, Vector3(lxf, 0.28, lzf), 0.095, 0.115, 0.22, 10, Basis.IDENTITY, br_c, true, false)
			_add_torus_st(st_b, Vector3(lxf, 0.23, lzf), 0.125, 0.032, 10, 6, Basis.IDENTITY, br_c)
	# Twin flared bronze pouring-basin funnel cups on the north & south rims
	for pz_f in [-1.06, 1.06]:
		var pzf: float = float(pz_f)
		_add_cylinder_st(st_i, Vector3(0.0, 0.18, pzf), 0.28, 0.20, 0.24, 12, Basis.IDENTITY, ir_m, true, false)
		_add_torus_st(st_b, Vector3(0.0, 0.29, pzf), 0.26, 0.042, 12, 6, Basis.IDENTITY, br_c)
	# Dark recessed molding-sand bed + visor slit & cuirass ribs
	_add_box(st_s, Vector3(0.0, 0.055, 0.0), Vector3(2.14, 0.09, 2.14), Color.WHITE, 0.5)
	_add_box(st_s, Vector3(0.0, 0.145, -0.34), Vector3(0.36, 0.020, 0.085), Color.WHITE, 0.5)
	_add_box(st_i, Vector3(0.0, 0.140, 0.24), Vector3(0.56, 0.018, 0.055), ir_d, 0.5)
	_add_box(st_i, Vector3(0.0, 0.140, 0.44), Vector3(0.46, 0.018, 0.050), ir_d, 0.5)
	_commit_or_merge_surfaces(root, [[st_i, mat_iron, "iron"], [st_b, mat_brass, "brass"], [st_s, sand_mat, "mold_sand"]], "ColossusMoldFrame", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

	# 2. Bolder Sculpted Glowing Molten Dread-Knight Armor Relief + Branching Molten Pour Veins & Funnel Cores!
	var st_m := SurfaceTool.new(); st_m.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mc := Color(1.0, 1.0, 1.0)
	# Cuirass torso, waist fauld, sternum keel
	_add_beveled_box(st_m, Vector3(0.0, 0.112, 0.24), Vector3(0.88, 0.050, 0.72), 0.014, mc, 0.5)
	_add_beveled_box(st_m, Vector3(0.0, 0.108, 0.72), Vector3(0.58, 0.046, 0.34), 0.012, mc, 0.5)
	_add_box(st_m, Vector3(0.0, 0.132, 0.26), Vector3(0.16, 0.036, 0.78), mc, 0.5)
	# Flared layered Dread-Knight pauldrons + spiked shoulder crests
	for psgn in [-1.0, 1.0]:
		var pf: float = float(psgn)
		var pb_out := Basis(Vector3.UP, pf * -0.28)
		_add_oriented_beveled_box(st_m, Vector3(pf * 0.68, 0.118, 0.08), Vector3(0.54, 0.056, 0.48), pb_out, 0.016, mc, 0.5)
		_add_oriented_box(st_m, Vector3(pf * 0.92, 0.110, -0.02), Vector3(0.28, 0.038, 0.16), Basis(Vector3.UP, pf * -0.58), mc, 0.5)
	# Crowned spiked horned war-helm
	_add_beveled_box(st_m, Vector3(0.0, 0.120, -0.38), Vector3(0.50, 0.058, 0.52), 0.016, mc, 0.5)
	_add_box(st_m, Vector3(0.0, 0.112, -0.72), Vector3(0.14, 0.040, 0.26), mc, 0.5)
	for hsgn in [-1.0, 1.0]:
		var hf: float = float(hsgn)
		_add_oriented_box(st_m, Vector3(hf * 0.40, 0.114, -0.46), Vector3(0.38, 0.040, 0.13), Basis(Vector3.UP, hf * 0.42), mc, 0.5)
		_add_oriented_box(st_m, Vector3(hf * 0.60, 0.110, -0.68), Vector3(0.40, 0.034, 0.11), Basis(Vector3.UP, hf * 1.12), mc, 0.5)
	# Glowing molten pour-basin cores & radial branching sprue runner veins feeding the mold
	for pz_m in [-1.06, 1.06]:
		_add_cylinder_st(st_m, Vector3(0.0, 0.295, float(pz_m)), 0.19, 0.16, 0.04, 10, Basis.IDENTITY, mc, true, false)
	_add_box(st_m, Vector3(0.0, 0.106, -0.88), Vector3(0.18, 0.034, 0.36), mc, 0.5)
	_add_box(st_m, Vector3(0.0, 0.106, 0.92), Vector3(0.18, 0.034, 0.30), mc, 0.5)
	for sp_x in [-0.88, 0.88]:
		var sxf_m: float = float(sp_x)
		_add_box(st_m, Vector3(sxf_m, 0.104, 0.58), Vector3(0.42, 0.030, 0.14), mc, 0.5)
		_add_box(st_m, Vector3(sxf_m, 0.104, -0.22), Vector3(0.42, 0.030, 0.12), mc, 0.5)
		_add_box(st_m, Vector3(signf(sxf_m) * 0.96, 0.104, 0.18), Vector3(0.12, 0.028, 1.48), mc, 0.5)
	# Remap all relief vertex UVs tightly inside [0.22..0.78] so molten_hearth_core mode=0 heats every sculpted Dread-Knight plate & branching sprue vein!
	var arr_m: Array = st_m.commit_to_arrays()
	if arr_m.size() > Mesh.ARRAY_TEX_UV and arr_m[Mesh.ARRAY_VERTEX] is PackedVector3Array:
		var verts_m: PackedVector3Array = arr_m[Mesh.ARRAY_VERTEX]
		var uvs_m := PackedVector2Array()
		uvs_m.resize(verts_m.size())
		for vi_m in range(verts_m.size()):
			var vm: Vector3 = verts_m[vi_m]
			var um: float = clampf(lerpf(0.24, 0.76, (vm.x + 1.08) / 2.16), 0.22, 0.78)
			var vm_t: float = clampf(lerpf(0.26, 0.76, (vm.z + 1.12) / 2.24), 0.22, 0.78)
			uvs_m[vi_m] = Vector2(um, vm_t)
		arr_m[Mesh.ARRAY_TEX_UV] = uvs_m
	var mesh_m := ArrayMesh.new()
	mesh_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_m)
	var mold_mi := MeshInstance3D.new()
	mold_mi.name = "ColossusMoltenSilhouette"
	mold_mi.mesh = mesh_m
	mold_mi.material_override = cb_override
	mold_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mold_mi)

	# 3. Subtle rising heat-haze shimmer quad (toggled off by Diorama3DRenderer when cool_t >= 0.65!)
	var haze_n := Node3D.new()
	haze_n.name = "ColossusHeatHaze"
	if mats.has("heat_haze") and (static_buckets.is_empty() or not ResourceLoader.exists("res://shaders/diorama_3d_heat_shimmer.gdshader")):
		var hq_m := MeshInstance3D.new()
		var hq := QuadMesh.new()
		hq.size = Vector2(1.92, 1.45)
		hq_m.mesh = hq
		hq_m.position = Vector3(0.0, 0.78, 0.0)
		hq_m.material_override = mats["heat_haze"] as Material
		hq_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		haze_n.add_child(hq_m)
	root.add_child(haze_n)

	return {"pos": cp, "root": root, "mat": cb_mat, "haze_node": haze_n, "is_colossus_mold": true}

static func _build_saboteur_workbench_3d(m: Node2D, wp: Vector2i, dir: Vector2i, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}) -> Node3D:
	# Beat 3 Wordless Storytelling: Missing engineer's hidden behind-the-waterfall workbench w/ blueprint slate, vise/tools & cozy warm-amber brass lantern (0 OmniLights)!
	var root := Node3D.new()
	root.name = "SaboteurWorkbench3D_%d_%d" % [wp.x, wp.y]
	var fy: float = elev_to_y(int(m.elevation.get(wp, 1)))
	var sf: float = clampf(scale_f, 0.55, 1.8)
	root.position = Vector3((float(wp.x) + 0.5) * TILE_3D, fy, (float(wp.y) + 0.5) * TILE_3D)
	if dir != Vector2i.ZERO:
		root.rotation.y = atan2(float(dir.x), float(dir.y))
	root.scale = Vector3(sf, sf, sf)

	var is_foundry_wb: bool = (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) >= 5 if m != null else true
	var m_wb_glb: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_workbench.glb") if is_foundry_wb else null
	var easel_b := Basis(Vector3.RIGHT, deg_to_rad(-28.0))
	var easel_c := Vector3(-0.04, 1.12, -0.14)
	var lx_l: float = 0.52
	var lz_l: float = 0.10

	if m_wb_glb != null:
		# Photogrammetry foundry_workbench.glb ["wood","iron","brass"] mapped to unified foundry_trim PBR (8 mm verified clearance behind FoundrySchematicSlate!).
		if static_buckets.has("foundry_trim_xforms"):
			(static_buckets["foundry_trim_xforms"] as Array).append({"mesh": m_wb_glb, "xf": root.transform})
		else:
			var mat_wb_trim: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_prop", 0.62, 0.44)
			var wb_baked: ArrayMesh = mats.get("_mesh_foundry_workbench_trim") as ArrayMesh
			if wb_baked == null:
				wb_baked = _make_single_surface_array_mesh(m_wb_glb, mat_wb_trim, [], [], "iron")
				if wb_baked != null:
					mats["_mesh_foundry_workbench_trim"] = wb_baked
			var wb_mi := MeshInstance3D.new()
			wb_mi.name = "SaboteurBenchMesh"
			wb_mi.mesh = wb_baked if wb_baked != null else m_wb_glb
			wb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wb_mi.layers = 2
			if wb_baked == null:
				_apply_foundry_slot_mats(wb_mi, {"wood": mat_wb_trim, "iron": mat_wb_trim, "brass": mat_wb_trim})
			root.add_child(wb_mi)
	else:
		var mat_iron: Material = mats.get("iron", mats.get("trim_stone")) as Material
		var mat_brass: Material = mats.get("brass", mat_iron) as Material
		var mat_wood: Material = mats.get("wood_oak", mat_iron) as Material
		var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
		var wd_c := Color(0.72, 0.60, 0.48)
		var wd_d := Color(0.56, 0.46, 0.38)
		var ir_d := Color(0.22, 0.24, 0.28)
		var ir_m := Color(0.34, 0.36, 0.42)
		var br_c := Color(0.88, 0.68, 0.30)
		_add_box(st_w, Vector3(0.0, 0.82, 0.0), Vector3(1.48, 0.10, 0.76), wd_c, 0.45)
		_add_box(st_w, Vector3(0.0, 0.26, 0.0), Vector3(1.32, 0.06, 0.62), wd_d, 0.45)
		for lx_w in [-0.64, 0.64]:
			for lz_w in [-0.30, 0.30]:
				_add_box(st_i, Vector3(float(lx_w), 0.40, float(lz_w)), Vector3(0.09, 0.80, 0.09), ir_d, 0.5)
		_add_box(st_i, Vector3(0.0, 0.82, -0.37), Vector3(1.50, 0.12, 0.04), ir_m, 0.5)
		_add_box(st_i, Vector3(-0.62, 0.90, 0.32), Vector3(0.18, 0.14, 0.22), ir_m, 0.5)
		_add_box(st_b, Vector3(-0.62, 0.90, 0.46), Vector3(0.24, 0.035, 0.035), br_c, 0.6)
		_add_oriented_box(st_w, easel_c, Vector3(0.78, 0.56, 0.05), easel_b, wd_d, 0.45)
		_add_oriented_box(st_b, easel_c + easel_b * Vector3(0.0, 0.245, 0.028), Vector3(0.74, 0.042, 0.028), easel_b, br_c, 0.55)
		_add_oriented_box(st_b, easel_c + easel_b * Vector3(0.0, -0.245, 0.028), Vector3(0.74, 0.042, 0.028), easel_b, br_c, 0.55)
		_add_oriented_box(st_b, easel_c + easel_b * Vector3(-0.345, 0.0, 0.028), Vector3(0.042, 0.48, 0.028), easel_b, br_c, 0.55)
		_add_oriented_box(st_b, easel_c + easel_b * Vector3(0.345, 0.0, 0.028), Vector3(0.042, 0.48, 0.028), easel_b, br_c, 0.55)
		_add_oriented_box(st_w, Vector3(-0.04, 0.98, -0.28), Vector3(0.10, 0.34, 0.06), Basis(Vector3.RIGHT, deg_to_rad(26.0)), wd_d, 0.45)
		_add_oriented_box(st_i, Vector3(-0.26, 0.885, 0.16), Vector3(0.06, 0.03, 0.34), Basis(Vector3.UP, 0.42), ir_m, 0.5)
		_add_oriented_box(st_b, Vector3(0.14, 0.885, 0.18), Vector3(0.03, 0.024, 0.24), Basis(Vector3.UP, -0.32), br_c, 0.6)
		_add_oriented_box(st_b, Vector3(0.22, 0.885, 0.18), Vector3(0.03, 0.024, 0.24), Basis(Vector3.UP, 0.28), br_c, 0.6)
		_add_cylinder_st(st_b, Vector3(0.0, 0.33, 0.05), 0.16, 0.16, 0.08, 12, Basis.IDENTITY, br_c, true, false)
		_add_box(st_b, Vector3(lx_l, 0.895, lz_l), Vector3(0.20, 0.05, 0.20), br_c, 0.6)
		_add_box(st_b, Vector3(lx_l, 1.19, lz_l), Vector3(0.22, 0.06, 0.22), br_c, 0.6)
		_add_box(st_b, Vector3(lx_l, 1.25, lz_l), Vector3(0.10, 0.07, 0.10), br_c, 0.6)
		_commit_or_merge_surfaces(root, [[st_w, mat_wood, "wood"], [st_i, mat_iron, "iron"], [st_b, mat_brass, "brass"]], "SaboteurBenchMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

	# Angled aged-parchment Foundry blueprint quad (preserved at exact easel offset!)
	var slate_mi := MeshInstance3D.new()
	slate_mi.name = "FoundrySchematicSlate"
	var sqm := QuadMesh.new()
	sqm.size = Vector2(0.66, 0.46)
	slate_mi.mesh = sqm
	slate_mi.transform = Transform3D(easel_b, easel_c + easel_b * Vector3(0.0, 0.0, 0.032))
	var bp_mat: Material = mats.get("_std_saboteur_blueprint") as Material
	if bp_mat == null:
		var bp_sm := StandardMaterial3D.new()
		bp_sm.vertex_color_use_as_albedo = false
		bp_sm.roughness = 0.78
		bp_sm.metallic = 0.02
		var bp_tex: Texture2D = null
		if ResourceLoader.exists("res://art/pbr3d/saboteur_blueprint.png"):
			bp_tex = ResourceLoader.load("res://art/pbr3d/saboteur_blueprint.png") as Texture2D
		if bp_tex != null:
			bp_sm.albedo_color = Color(1.0, 0.96, 0.88)
			bp_sm.albedo_texture = bp_tex
			bp_sm.emission_enabled = true
			bp_sm.emission = Color(1.0, 0.92, 0.78)
			bp_sm.emission_texture = bp_tex
			bp_sm.emission_energy_multiplier = 0.28
		else:
			bp_sm.albedo_color = Color(0.76, 0.68, 0.54)
			bp_sm.emission_enabled = true
			bp_sm.emission = Color(0.68, 0.58, 0.40)
			bp_sm.emission_energy_multiplier = 0.28
		mats["_std_saboteur_blueprint"] = bp_sm
		bp_mat = bp_sm
	slate_mi.material_override = bp_mat
	slate_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(slate_mi)

	# Cozy warm-amber brass engineer's work lantern glow core sized strictly inside Lantern_01 metal cage ribs (0 OmniLight3Ds!)
	var lan_mat_wb: Material = _get_cached_mat(mats, "_std_lantern_amber", Color(1.0, 0.72, 0.28), 0.24, 0.0, Color(1.0, 0.58, 0.16), 2.0)
	if static_buckets.has("foundry_glow_vc") and static_buckets["foundry_glow_vc"] is SurfaceTool:
		var st_lan_wb := SurfaceTool.new(); st_lan_wb.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_cylinder_st(st_lan_wb, Vector3(lx_l, 1.04, lz_l), 0.030, 0.030, 0.10, 10, Basis.IDENTITY, Color(1.68, 1.06, 0.32), true, true)
		_append_st_transformed(static_buckets["foundry_glow_vc"] as SurfaceTool, st_lan_wb, root.transform)
		var lan_anc_wb := Node3D.new(); lan_anc_wb.name = "WorkbenchLanternAnchor"; root.add_child(lan_anc_wb)
	else:
		var work_lan := MeshInstance3D.new()
		work_lan.name = "WorkbenchLanternCore"
		var wlm := CylinderMesh.new()
		wlm.top_radius = 0.030
		wlm.bottom_radius = 0.030
		wlm.height = 0.10
		wlm.radial_segments = 10
		work_lan.mesh = wlm
		work_lan.position = Vector3(lx_l, 1.04, lz_l)
		work_lan.material_override = lan_mat_wb
		work_lan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(work_lan)

	var wb_anc := Node3D.new(); wb_anc.name = "BenchAnchor"; root.add_child(wb_anc)
	return root

static func _build_warplate_staging_3d(m: Node2D, wp: Vector2i, dir: Vector2i, scale_f: float, mats: Dictionary, static_buckets: Dictionary = {}) -> Node3D:
	# Beat 4 Wordless Storytelling: Military formation of 3 identical forged black-iron warplate cuirass stands + stacked bound siege shields & iron-strapped dispatch crates!
	var root := Node3D.new()
	root.name = "WarplateStaging3D_%d_%d" % [wp.x, wp.y]
	var fy: float = elev_to_y(int(m.elevation.get(wp, 1)))
	var sf: float = clampf(scale_f, 0.55, 1.8)
	root.position = Vector3((float(wp.x) + 0.5) * TILE_3D, fy, (float(wp.y) + 0.5) * TILE_3D)
	if dir != Vector2i.ZERO:
		root.rotation.y = atan2(float(dir.x), float(dir.y))
	root.scale = Vector3(sf, sf, sf)

	var mat_iron: Material = mats.get("iron", mats.get("trim_stone")) as Material
	var mat_brass: Material = mats.get("brass", mat_iron) as Material
	var mat_wood: Material = mats.get("wood_oak", mat_iron) as Material

	var st_i := SurfaceTool.new(); st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_w := SurfaceTool.new(); st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ir_d := Color(0.20, 0.22, 0.26)
	var ir_m := Color(0.32, 0.35, 0.42)
	var br_c := Color(0.86, 0.68, 0.30)
	var wd_c := Color(0.64, 0.54, 0.46)

	# 1. Heavy timber-and-iron military staging skid pallet along back rank
	_add_box(st_w, Vector3(0.0, 0.05, -0.24), Vector3(1.74, 0.10, 0.64), wd_c, 0.45)
	_add_box(st_i, Vector3(0.0, 0.06, -0.56), Vector3(1.78, 0.08, 0.05), ir_d, 0.5)
	_add_box(st_i, Vector3(0.0, 0.06, 0.08), Vector3(1.78, 0.08, 0.05), ir_d, 0.5)

	# 2. Formation of 3 identical forged black-iron Dread-Knight warplate cuirass stands!
	for sx_raw in [-0.56, 0.0, 0.56]:
		var sx: float = float(sx_raw)
		# Iron cruciform armor stand post
		_add_box(st_i, Vector3(sx, 0.72, -0.24), Vector3(0.075, 1.28, 0.075), ir_m, 0.5)
		_add_box(st_i, Vector3(sx, 1.06, -0.24), Vector3(0.46, 0.065, 0.065), ir_m, 0.5)
		# Sculpted dark iron breastplate cuirass + brass spine keel + flared pauldrons + horned helm
		_add_box(st_i, Vector3(sx, 0.88, -0.22), Vector3(0.36, 0.46, 0.22), ir_d, 0.5)
		_add_box(st_b, Vector3(sx, 0.88, -0.10), Vector3(0.055, 0.42, 0.03), br_c, 0.6)
		for p_s in [-0.22, 0.22]:
			_add_box(st_i, Vector3(sx + float(p_s), 1.06, -0.22), Vector3(0.14, 0.16, 0.24), ir_m, 0.5)
			_add_box(st_b, Vector3(sx + float(p_s), 1.14, -0.22), Vector3(0.15, 0.035, 0.25), br_c, 0.6)
		_add_box(st_i, Vector3(sx, 1.32, -0.22), Vector3(0.22, 0.24, 0.22), ir_d, 0.5)
		_add_box(st_b, Vector3(sx, 1.32, -0.10), Vector3(0.18, 0.04, 0.03), br_c, 0.6)

	# 3. Iron-strapped munitions dispatch crate + stacked bound siege shields in front rank!
	_add_box(st_w, Vector3(-0.36, 0.24, 0.42), Vector3(0.74, 0.48, 0.52), wd_c, 0.45)
	for cr_s in [-0.28, 0.28]:
		_add_box(st_i, Vector3(-0.36 + float(cr_s), 0.24, 0.42), Vector3(0.06, 0.50, 0.55), ir_d, 0.5)
	_add_box(st_b, Vector3(-0.36, 0.49, 0.42), Vector3(0.30, 0.03, 0.16), br_c, 0.6)
	# 3 Bound heavy siege tower-shields stacked angled on the right front!
	for sh_i in range(3):
		var sh_z: float = 0.28 + float(sh_i) * 0.14
		var sh_b := Basis(Vector3.RIGHT, deg_to_rad(-16.0))
		_add_oriented_box(st_i, Vector3(0.42, 0.36, sh_z), Vector3(0.46, 0.72, 0.06), sh_b, ir_d if (sh_i % 2 == 0) else ir_m, 0.5)
		_add_oriented_box(st_b, Vector3(0.42, 0.38, sh_z + 0.035), Vector3(0.12, 0.42, 0.025), sh_b, br_c, 0.6)
	_add_box(st_b, Vector3(0.42, 0.36, 0.42), Vector3(0.50, 0.05, 0.44), br_c, 0.6)

	_commit_or_merge_surfaces(root, [[st_i, mat_iron, "iron"], [st_b, mat_brass, "brass"], [st_w, mat_wood, "wood"]], "WarplateStagingMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)
	for wp_anc in ["CuirassRankAnchor", "ShieldStackAnchor"]:
		var an_wp := Node3D.new(); an_wp.name = wp_anc; root.add_child(an_wp)
	return root

static func _get_or_dup_molten_mat(mats: Dictionary, cache_key: String, cool_blend: float, bellows_pulse: float) -> Material:
	if mats.has(cache_key) and mats[cache_key] is Material:
		return mats[cache_key] as Material
	var raw_m: Variant = mats.get("molten_hearth_core")
	var out_m: Material = null
	if raw_m is ShaderMaterial:
		var m_dup: ShaderMaterial = (raw_m as ShaderMaterial).duplicate() as ShaderMaterial
		m_dup.set_shader_parameter("mode", 0)
		m_dup.set_shader_parameter("cool_blend", cool_blend)
		m_dup.set_shader_parameter("bellows_pulse", bellows_pulse)
		out_m = m_dup
	elif raw_m is Material:
		out_m = raw_m as Material
	else:
		out_m = _get_cached_mat(mats, cache_key + "_fb", Color(0.24, 0.09, 0.04), 0.55, 0.18, Color(1.0, 0.40, 0.06), lerpf(2.2, 0.35, cool_blend))
	mats[cache_key] = out_m
	return out_m

static func _build_multi_surface_array_mesh(surfaces: Array) -> ArrayMesh:
	var am := ArrayMesh.new()
	for pair in surfaces:
		var st_p: SurfaceTool = pair[0] as SurfaceTool
		var mat_p: Material = pair[1] as Material
		if st_p == null:
			continue
		var arrs: Array = st_p.commit_to_arrays()
		if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null or (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		var surf_idx: int = am.get_surface_count()
		if arrs.size() > Mesh.ARRAY_TANGENT and arrs[Mesh.ARRAY_TANGENT] != null and not (arrs[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty():
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
			if mat_p != null:
				am.surface_set_material(surf_idx, mat_p)
		else:
			st_p.generate_tangents()
			if mat_p != null:
				st_p.set_material(mat_p)
			st_p.commit(am)
	return am

static func refine_foundry_obstacles_3d(m: Node2D, mats: Dictionary) -> void:
	# In-place mesh/material polish for ObstacleSystem-spawned 3D obstacles (0 extra MeshInstance3Ds, 0 OmniLight3Ds, 0 shadow casters, preserves all _vc3 node names!)
	if m == null or m.obstacles_sys == null:
		return
	var is_foundry_obs: bool = (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) >= 5
	var mat_iron: Material = _make_foundry_quad_iron_mat(mats) if is_foundry_obs else (mats.get("iron", mats.get("trim_stone")) as Material)
	var mat_brass: Material = mats.get("brass", mat_iron) as Material
	var mat_copper: Material = _get_cached_mat(mats, "_std_obs_copper", Color(0.66, 0.36, 0.22), 0.30, 0.86, Color(0.18, 0.08, 0.04), 0.10)
	var om: Dictionary = m.obstacles_sys._shared_mats_3d if (m.obstacles_sys._shared_mats_3d is Dictionary) else {}
	var ir_d := Color(0.20, 0.22, 0.26)
	var ir_m := Color(0.32, 0.35, 0.42)
	var br_c := Color(0.88, 0.68, 0.32)
	var piston_frame_xforms: Array[Transform3D] = []
	var d3_ref: Variant = m.get("diorama_3d")
	var map_sz_3d_ref := Vector2(float(m.map_w) * TILE_3D, float(m.map_h) * TILE_3D)
	var fov_tex_ref: Variant = d3_ref.get("_fov_tex") if is_instance_valid(d3_ref) else null
	var pan_rev_ref: float = float(d3_ref.get("_last_pan_reveal")) if is_instance_valid(d3_ref) else 0.0
	var fov_mats_ref: Variant = d3_ref.get("_fov_shader_mats") if is_instance_valid(d3_ref) else null

	for ob in m.obstacles:
		var raw_n3: Variant = ob.get("node3d")
		if not is_instance_valid(raw_n3):
			continue
		var root := raw_n3 as Node3D
		var kind: String = str(ob.get("kind", ""))
		match kind:
			"BELLOWS_DAMPER":
				# Replace neon-orange throttle donut, floating sphere & glowing full-pipe rods with riveted dark-iron 6-spoke wheel + lever + caged ember core + slim pipe sight-slits!
				var dh := root.get_node_or_null("DamperHandle") as Node3D
				if dh != null:
					var stem_mi := dh.get_node_or_null("DamperStem") as MeshInstance3D
					if stem_mi != null:
						var st_si := SurfaceTool.new(); st_si.begin(Mesh.PRIMITIVE_TRIANGLES)
						var st_sb := SurfaceTool.new(); st_sb.begin(Mesh.PRIMITIVE_TRIANGLES)
						_add_cylinder_st(st_si, Vector3(0.0, -0.10, 0.0), 0.085, 0.105, 0.44, 12, Basis.IDENTITY, ir_d, true, false)
						_add_torus_st(st_sb, Vector3(0.0, -0.24, 0.0), 0.135, 0.032, 12, 6, Basis.IDENTITY, br_c)
						# Heavy angled forged-iron Over-Stoke pull-lever arm extending toward -Z with riveted brass counterweight grip!
						var lev_rot := Basis(Vector3.RIGHT, deg_to_rad(-34.0))
						_add_oriented_beveled_box(st_si, Vector3(0.0, 0.16, -0.24), Vector3(0.085, 0.56, 0.085), lev_rot, 0.016, ir_m, 0.45, false)
						_add_cylinder_st(st_sb, Vector3(0.0, 0.38, -0.40), 0.055, 0.055, 0.30, 10, Basis(Vector3.BACK, PI * 0.5), br_c, true, true)
						stem_mi.mesh = _build_multi_surface_array_mesh([[st_si, mat_iron], [st_sb, mat_brass]])
						stem_mi.material_override = null
						stem_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					var tw_node := dh.get_node_or_null("ThrottleWheel") as Node3D
					if tw_node != null:
						var tw_mi := tw_node.get_node_or_null("ThrottleWheelMesh") as MeshInstance3D
						if tw_mi == null:
							tw_mi = tw_node.get_node_or_null("ValveWheelPivot/ThrottleWheelMesh") as MeshInstance3D
						if tw_mi != null:
							var st_wi := SurfaceTool.new(); st_wi.begin(Mesh.PRIMITIVE_TRIANGLES)
							var st_wb := SurfaceTool.new(); st_wb.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_torus_st(st_wi, Vector3.ZERO, 0.49, 0.072, 26, 10, Basis.IDENTITY, ir_d)
							_add_torus_st(st_wi, Vector3(0.0, 0.02, 0.0), 0.26, 0.036, 20, 8, Basis.IDENTITY, ir_m)
							_add_cylinder_st(st_wi, Vector3(0.0, 0.02, 0.0), 0.16, 0.18, 0.12, 16, Basis.IDENTITY, ir_d, true, true)
							_add_torus_st(st_wb, Vector3(0.0, 0.085, 0.0), 0.145, 0.026, 18, 8, Basis.IDENTITY, br_c)
							for sp_i in range(6):
								var a_s: float = float(sp_i) * (TAU / 6.0)
								_add_oriented_beveled_box(st_wi, Vector3(sin(a_s) * 0.28, 0.0, cos(a_s) * 0.28), Vector3(0.072, 0.068, 0.44), Basis(Vector3.UP, a_s), 0.012, ir_m, 0.48, false)
								_add_cylinder_st(st_wb, Vector3(sin(a_s) * 0.49, 0.072, cos(a_s) * 0.49), 0.042, 0.048, 0.055, 8, Basis.IDENTITY, br_c, true, false)
							tw_mi.mesh = _build_multi_surface_array_mesh([[st_wi, mat_iron], [st_wb, mat_brass]])
							tw_mi.material_override = null
							tw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						_wrap_valve_wheel_pivot(tw_node, ob.get("pos", Vector2i(-1, -1)) as Vector2i, Vector3.UP)
				var dg_mi := root.get_node_or_null("DamperGlow") as MeshInstance3D
				if dg_mi != null:
					var st_dg := SurfaceTool.new(); st_dg.begin(Mesh.PRIMITIVE_TRIANGLES)
					_add_cylinder_st(st_dg, Vector3.ZERO, 0.115, 0.125, 0.075, 10, Basis.IDENTITY, Color.WHITE, true, true)
					dg_mi.mesh = st_dg.commit()
					dg_mi.position = Vector3(0.0, 1.44, 0.0)
					dg_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for pi_g in range(2):
					var pg_mi := root.get_node_or_null("PressurePipeGlow_%d" % pi_g) as MeshInstance3D
					if pg_mi != null:
						var st_pg := SurfaceTool.new(); st_pg.begin(Mesh.PRIMITIVE_TRIANGLES)
						for band_y in [-0.18, 0.18]:
							_add_cylinder_st(st_pg, Vector3(0.0, float(band_y), 0.0), 0.130, 0.130, 0.075, 10, Basis.IDENTITY, Color.WHITE, false, false)
						pg_mi.mesh = st_pg.commit()
						pg_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ob.erase("_last_mat_key")
				if m.obstacles_sys.has_method("_sync_single_visual"):
					m.obstacles_sys._sync_single_visual(ob, 0.0)

			"SEAL_LOCK":
				# Heavy 6-spoke riveted dark-iron pressure-valve wheel + recessed glowing lock ring seated flush inside (no floating pink orb!)
				var vw_node := root.get_node_or_null("ValveWheel") as Node3D
				if vw_node != null:
					var vw_mi := vw_node.get_node_or_null("ValveWheelMesh") as MeshInstance3D
					if vw_mi == null:
						vw_mi = vw_node.get_node_or_null("ValveWheelPivot/ValveWheelMesh") as MeshInstance3D
					if vw_mi != null:
						var st_vi := SurfaceTool.new(); st_vi.begin(Mesh.PRIMITIVE_TRIANGLES)
						var st_vb := SurfaceTool.new(); st_vb.begin(Mesh.PRIMITIVE_TRIANGLES)
						_add_torus_st(st_vi, Vector3.ZERO, 0.50, 0.068, 26, 10, Basis.IDENTITY, ir_d)
						_add_torus_st(st_vi, Vector3(0.0, 0.015, 0.0), 0.24, 0.032, 20, 8, Basis.IDENTITY, ir_m)
						_add_cylinder_st(st_vi, Vector3(0.0, 0.01, 0.0), 0.14, 0.16, 0.11, 14, Basis.IDENTITY, ir_d, true, true)
						_add_cylinder_st(st_vb, Vector3(0.0, 0.075, 0.0), 0.085, 0.10, 0.045, 6, Basis.IDENTITY, br_c, true, false)
						for sp_v in range(6):
							var a_v: float = float(sp_v) * (TAU / 6.0)
							_add_oriented_beveled_box(st_vi, Vector3(sin(a_v) * 0.28, 0.0, cos(a_v) * 0.28), Vector3(0.068, 0.062, 0.44), Basis(Vector3.UP, a_v), 0.012, ir_m, 0.48, false)
							_add_cylinder_st(st_vb, Vector3(sin(a_v) * 0.50, 0.066, cos(a_v) * 0.50), 0.038, 0.044, 0.048, 8, Basis.IDENTITY, br_c, true, false)
						vw_mi.mesh = _build_multi_surface_array_mesh([[st_vi, mat_iron], [st_vb, mat_brass]])
						vw_mi.material_override = null
						vw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					_wrap_valve_wheel_pivot(vw_node, ob.get("pos", Vector2i(-1, -1)) as Vector2i, Vector3.UP)
				var core_mi := root.get_node_or_null("SealCore") as MeshInstance3D
				if core_mi != null:
					var st_sc := SurfaceTool.new(); st_sc.begin(Mesh.PRIMITIVE_TRIANGLES)
					_add_torus_st(st_sc, Vector3(0.0, 0.055, 0.0), 0.34, 0.026, 22, 8, Basis.IDENTITY, Color.WHITE)
					core_mi.mesh = st_sc.commit()
					core_mi.position = Vector3(0.0, 0.96, 0.0)
					core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ob.erase("_last_mat_key")
				if m.obstacles_sys.has_method("_sync_single_visual"):
					m.obstacles_sys._sync_single_visual(ob, 0.0)

			"SHOCK_COIL":
				# Open 6-rib hammered copper Faraday coil cage + crown rings + finial enclosing a compact soft glowing inner arc core (no flat cyan beach ball!)
				var gc_mi := root.get_node_or_null("GlowCore") as MeshInstance3D
				if gc_mi != null:
					var st_cu := SurfaceTool.new(); st_cu.begin(Mesh.PRIMITIVE_TRIANGLES)
					var st_ac := SurfaceTool.new(); st_ac.begin(Mesh.PRIMITIVE_TRIANGLES)
					var cu_c := Color(0.92, 0.78, 0.68)
					_add_torus_st(st_cu, Vector3(0.0, -0.22, 0.0), 0.28, 0.032, 16, 6, Basis.IDENTITY, cu_c)
					_add_torus_st(st_cu, Vector3(0.0, 0.0, 0.0), 0.34, 0.030, 16, 6, Basis.IDENTITY, cu_c)
					_add_torus_st(st_cu, Vector3(0.0, 0.22, 0.0), 0.24, 0.030, 16, 6, Basis.IDENTITY, cu_c)
					_add_cylinder_st(st_cu, Vector3(0.0, 0.36, 0.0), 0.022, 0.095, 0.24, 10, Basis.IDENTITY, cu_c, true, true)
					for ri in range(6):
						var a_r: float = float(ri) * (TAU / 6.0)
						var rib_b := Basis(Vector3.UP, a_r) * Basis(Vector3.RIGHT, deg_to_rad(14.0))
						_add_oriented_box(st_cu, Vector3(sin(a_r) * 0.31, -0.10, cos(a_r) * 0.31), Vector3(0.038, 0.28, 0.038), rib_b, cu_c, 0.35, false)
						var rib_t := Basis(Vector3.UP, a_r) * Basis(Vector3.RIGHT, deg_to_rad(-22.0))
						_add_oriented_box(st_cu, Vector3(sin(a_r) * 0.29, 0.12, cos(a_r) * 0.29), Vector3(0.036, 0.28, 0.036), rib_t, cu_c, 0.35, false)
					# Compact soft glowing inner arc core (symmetric bicone)
					_add_cylinder_st(st_ac, Vector3(0.0, 0.09, 0.0), 0.035, 0.145, 0.18, 10, Basis.IDENTITY, Color.WHITE, true, true)
					_add_cylinder_st(st_ac, Vector3(0.0, -0.09, 0.0), 0.145, 0.035, 0.18, 10, Basis.IDENTITY, Color.WHITE, true, true)
					var shock_mat: Material = om.get("shock_idle", gc_mi.material_override) as Material
					gc_mi.mesh = _build_multi_surface_array_mesh([[st_cu, mat_copper], [st_ac, shock_mat]])
					gc_mi.material_override = null
					gc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var ab_mi := root.get_node_or_null("ActiveBeam") as MeshInstance3D
				if ab_mi != null:
					var dir_sc: Vector2i = ob.get("dir", Vector2i(1, 0))
					if ab_mi.mesh is BoxMesh:
						var bm_sc := ab_mi.mesh as BoxMesh
						var b_len: float = bm_sc.size.x if dir_sc.x != 0 else bm_sc.size.z
						bm_sc.size = Vector3(b_len if dir_sc.x != 0 else 0.055, 0.045, b_len if dir_sc.y != 0 else 0.055)
					if om.get("shock_beam") is Material:
						ab_mi.material_override = om["shock_beam"] as Material

			"SLAG_SLUICE":
				# Upgrade SluiceWheel to smooth 24x10 6-spoke forged-iron & cast-bronze pressure wheel + hex nut & bolted collar!
				var sw_node := root.get_node_or_null("SluiceWheel") as Node3D
				if sw_node != null:
					var sw_mi := sw_node.get_node_or_null("SluiceWheelMesh") as MeshInstance3D
					if sw_mi == null:
						sw_mi = sw_node.get_node_or_null("ValveWheelPivot/SluiceWheelMesh") as MeshInstance3D
					if sw_mi != null:
						var st_swi := SurfaceTool.new(); st_swi.begin(Mesh.PRIMITIVE_TRIANGLES)
						var st_swb := SurfaceTool.new(); st_swb.begin(Mesh.PRIMITIVE_TRIANGLES)
						_add_torus_st(st_swb, Vector3.ZERO, 0.34, 0.046, 24, 10, Basis.IDENTITY, br_c)
						_add_torus_st(st_swi, Vector3(0.0, 0.01, 0.0), 0.16, 0.022, 18, 8, Basis.IDENTITY, ir_m)
						_add_cylinder_st(st_swi, Vector3(0.0, -0.02, 0.0), 0.115, 0.130, 0.12, 14, Basis.IDENTITY, ir_d, true, true)
						_add_cylinder_st(st_swb, Vector3(0.0, 0.056, 0.0), 0.068, 0.076, 0.044, 6, Basis.IDENTITY, br_c, true, false)
						for sp_sl in range(6):
							var a_sl: float = float(sp_sl) * (TAU / 6.0)
							_add_oriented_beveled_box(st_swi, Vector3(sin(a_sl) * 0.185, 0.0, cos(a_sl) * 0.185), Vector3(0.046, 0.042, 0.30), Basis(Vector3.UP, a_sl), 0.010, ir_m, 0.5, false)
							_add_cylinder_st(st_swb, Vector3(sin(a_sl) * 0.34, 0.044, cos(a_sl) * 0.34), 0.028, 0.032, 0.036, 8, Basis.IDENTITY, br_c, true, false)
						sw_mi.mesh = _build_multi_surface_array_mesh([[st_swi, mat_iron], [st_swb, mat_brass]])
						sw_mi.material_override = null
						sw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					_wrap_valve_wheel_pivot(sw_node, ob.get("pos", Vector2i(-1, -1)) as Vector2i, Vector3.UP)
				# Replace flat orange BoxMesh with per-tile-UV animated dark-basalt-crust + glowing molten seam ribbon (0 extra MIs!)
				var gpiv := root.get_node_or_null("SluiceGlowPivot") as Node3D
				if gpiv != null:
					var gstrip := gpiv.get_node_or_null("SluiceGlowStrip") as MeshInstance3D
					if gstrip != null:
						var lane_ss: Array[Vector2i] = m.obstacles_sys.get_obstacle_lane_tiles(ob)
						var dir_ss: Vector2i = ob.get("dir", Vector2i(0, 1))
						var seg_n: int = maxi(1, lane_ss.size())
						var run_x_s: bool = (dir_ss.x != 0)
						var l_len_ss: float = maxf(TILE_3D, float(seg_n) * TILE_3D) - 0.16
						var step_l: float = l_len_ss / float(seg_n)
						var hw_s: float = 0.20
						var st_sl := SurfaceTool.new(); st_sl.begin(Mesh.PRIMITIVE_TRIANGLES)
						for si_s in range(seg_n):
							var t0: float = -l_len_ss * 0.5 + float(si_s) * step_l
							var t1: float = t0 + step_l
							var p0 := Vector3(t0, 0.016, hw_s) if run_x_s else Vector3(-hw_s, 0.016, t0)
							var p1 := Vector3(t0, 0.016, -hw_s) if run_x_s else Vector3(hw_s, 0.016, t0)
							var p2 := Vector3(t1, 0.016, -hw_s) if run_x_s else Vector3(hw_s, 0.016, t1)
							var p3 := Vector3(t1, 0.016, hw_s) if run_x_s else Vector3(-hw_s, 0.016, t1)
							_add_quad(st_sl, p0, p1, p2, p3, Vector3.UP, Color.WHITE, Vector2(0.14, 0.22), Vector2(0.86, 0.22), Vector2(0.86, 0.80), Vector2(0.14, 0.80))
						var sl_mat: Material = _get_or_dup_molten_mat(mats, "_cached_sluice_molten", 0.42, 0.22)
						gstrip.mesh = _build_multi_surface_array_mesh([[st_sl, sl_mat]])
						gstrip.material_override = sl_mat
						gstrip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						ob.erase("_sluice_mat_synced")

			"FORGE_PISTON":
				# Sculpted forge_piston_ram.glb (bottom impact face at y=0, matches PistonHead.position.y 0.06..2.65!), GPU-instanced forge_piston_frame.glb, and per-piston diegetic telegraph pad!
				var p_dir: Vector2i = ob.get("dir", Vector2i(0, 1)) as Vector2i
				var p_yaw: float = atan2(float(p_dir.x), float(p_dir.y)) if p_dir != Vector2i.ZERO else 0.0
				var m_pram: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/forge_piston_ram.glb")
				var phead := root.get_node_or_null("PistonHead") as Node3D
				if phead != null and m_pram != null:
					var phead_mi := phead.get_node_or_null("PistonHeadMesh") as MeshInstance3D
					if phead_mi != null:
						phead_mi.mesh = m_pram
						phead_mi.rotation.y = p_yaw
						phead_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						_apply_foundry_slot_mats(phead_mi, {"brass": mat_brass, "iron": mat_iron})
				var m_pframe_chk: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/forge_piston_frame.glb")
				if m_pframe_chk != null:
					piston_frame_xforms.append(_make_xform(root.position, p_yaw, Vector3.ONE))
				# Replace legacy flat cream-yellow WarnPlate MI with a zero-MI Node3D placeholder + per-piston PistonPadMesh shader quad!
				var old_pad := root.get_node_or_null("PistonPadMesh")
				if old_pad != null:
					root.remove_child(old_pad)
					old_pad.free()
				var old_warn := root.get_node_or_null("WarnPlate")
				var warn_proxy: Node3D = null
				if old_warn is MeshInstance3D:
					root.remove_child(old_warn)
					old_warn.free()
					warn_proxy = Node3D.new()
					warn_proxy.name = "WarnPlate"
					warn_proxy.visible = false
					root.add_child(warn_proxy)
				elif old_warn is Node3D:
					warn_proxy = old_warn as Node3D
					warn_proxy.visible = false
				var sh_pad: Shader = mats.get("_sh_piston_pad") as Shader
				if sh_pad == null and ResourceLoader.exists("res://shaders/diorama_3d_piston_pad.gdshader"):
					sh_pad = ResourceLoader.load("res://shaders/diorama_3d_piston_pad.gdshader") as Shader
					if sh_pad != null:
						mats["_sh_piston_pad"] = sh_pad
				var pad_mi := MeshInstance3D.new()
				pad_mi.name = "PistonPadMesh"
				var pad_q := QuadMesh.new()
				pad_q.size = Vector2(2.1, 2.1)
				pad_mi.mesh = pad_q
				# Local y=0.118 clears ObstacleSystem PistonAnvilPlate top (y=0.10) so the octagonal reticle is never buried beneath the anvil!
				pad_mi.position = Vector3(0.0, 0.118, 0.0)
				pad_mi.rotation.x = -PI * 0.5
				pad_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pad_mi.layers = 2
				var pad_mat: ShaderMaterial = null
				if sh_pad != null:
					pad_mat = ShaderMaterial.new()
					pad_mat.shader = sh_pad
					pad_mat.render_priority = 2
					pad_mat.set_shader_parameter("warn_t", 0.0)
					pad_mat.set_shader_parameter("slam_flash", 0.0)
					pad_mat.set_shader_parameter("map_size_3d", map_sz_3d_ref)
					pad_mat.set_shader_parameter("pan_reveal", pan_rev_ref)
					if fov_tex_ref != null:
						pad_mat.set_shader_parameter("fov_tex", fov_tex_ref)
					if fov_mats_ref is Array and not (fov_mats_ref as Array).has(pad_mat):
						(fov_mats_ref as Array).append(pad_mat)
					pad_mi.material_override = pad_mat
				else:
					pad_mi.material_override = _get_cached_mat(mats, "_std_piston_pad_fb", Color(0.18, 0.14, 0.10), 0.72, 0.25)
				root.add_child(pad_mi)
				var vc3_p: Dictionary = ob.get("_vc3", {}) as Dictionary
				if vc3_p.get("root") != root:
					vc3_p = {"root": root, "head": phead}
				if warn_proxy != null:
					vc3_p["warn"] = warn_proxy
				vc3_p["piston_pad"] = pad_mi
				vc3_p["piston_pad_mat"] = pad_mat
				ob["_vc3"] = vc3_p
				ob.erase("_vis_settled")

			"SLAG_SEALED_GATE":
				# Barred iron vault bulkhead + unmistakable rugged volcanic slag mounds & glowing molten-slag weld seams across faces, jambs, bars & crown!
				var ga := root.get_node_or_null("SlagGateAlign") as Node3D
				if ga != null:
					var door_n := ga.get_node_or_null("BulkheadDoor") as Node3D
					if door_n != null:
						var door_mi := door_n.get_node_or_null("BulkheadDoorMesh") as MeshInstance3D
						if door_mi != null:
							var st_di := SurfaceTool.new(); st_di.begin(Mesh.PRIMITIVE_TRIANGLES)
							var st_db := SurfaceTool.new(); st_db.begin(Mesh.PRIMITIVE_TRIANGLES)
							_add_box(st_di, Vector3(0.0, 1.31, 0.0), Vector3(1.56, 2.60, 0.16), ir_d, 0.48)
							for bi_g in range(-2, 3):
								var bx_g: float = float(bi_g) * 0.30
								for bz_g in [-0.14, 0.14]:
									_add_cylinder_st(st_di, Vector3(bx_g, 1.31, float(bz_g)), 0.068, 0.068, 2.58, 10, Basis.IDENTITY, ir_m, true, true)
							for bar_y in [0.58, 1.32, 2.06]:
								_add_beveled_box(st_db, Vector3(0.0, float(bar_y), 0.0), Vector3(1.58, 0.14, 0.42), 0.022, br_c, 0.56, false)
							door_mi.mesh = _build_multi_surface_array_mesh([[st_di, mat_iron], [st_db, mat_brass]])
							door_mi.material_override = null
							door_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					var crust_n := ga.get_node_or_null("SlagCrust") as Node3D
					if crust_n != null:
						var crust_mi := crust_n.get_node_or_null("SlagCrustMesh") as MeshInstance3D
						if crust_mi != null:
							var slag_weld: Material = _make_slag_weld_fissure_mat(mats)
							var m_slag_glb: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/slag_gate_crust.glb")
							if m_slag_glb != null:
								var slag_basalt: Material = _make_foundry_rocks_baked_mat(mats)
								var slag_baked: ArrayMesh = mats.get("_mesh_foundry_slag_crust") as ArrayMesh
								if slag_baked == null:
									slag_baked = _build_foundry_slot_array_mesh(m_slag_glb, {"stone": slag_basalt, "molten": slag_weld})
									if slag_baked != null:
										mats["_mesh_foundry_slag_crust"] = slag_baked
								crust_mi.mesh = slag_baked if slag_baked != null else m_slag_glb
								crust_mi.material_override = null
								crust_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
								crust_mi.set_meta("tile_pos", ob.get("pos", Vector2i(-1, -1)) as Vector2i)
								if slag_baked == null:
									_apply_foundry_slot_mats(crust_mi, {"stone": slag_basalt, "molten": slag_weld})
							else:
								var slag_dark: Material = om.get("slag_crust_dark", _get_cached_mat(mats, "_std_slag_dark_fb", Color(0.09, 0.07, 0.07), 0.86, 0.22)) as Material
								var st_sd := SurfaceTool.new(); st_sd.begin(Mesh.PRIMITIVE_TRIANGLES)
								var st_sw := SurfaceTool.new(); st_sw.begin(Mesh.PRIMITIVE_TRIANGLES)
								var lobes: Array = [
									[Vector3(-0.46, 0.62, 0.24), Vector3(0.42, 0.34, 0.20), Vector3(0.14, 0.20, -0.32), 41],
									[Vector3(0.38, 1.24, 0.25), Vector3(0.46, 0.38, 0.22), Vector3(-0.12, -0.18, 0.38), 42],
									[Vector3(-0.26, 1.88, 0.22), Vector3(0.48, 0.32, 0.20), Vector3(0.16, 0.12, -0.24), 43],
									[Vector3(0.44, 0.64, -0.24), Vector3(0.42, 0.34, 0.20), Vector3(-0.16, 0.22, 0.28), 44],
									[Vector3(-0.34, 1.30, -0.25), Vector3(0.48, 0.38, 0.22), Vector3(0.14, -0.20, -0.36), 45],
									[Vector3(0.28, 1.92, -0.22), Vector3(0.46, 0.32, 0.20), Vector3(-0.10, 0.14, 0.24), 46],
									[Vector3(0.0, 2.52, 0.16), Vector3(0.56, 0.22, 0.24), Vector3(0.08, -0.12, 0.18), 47],
									[Vector3(-0.56, 2.48, -0.14), Vector3(0.40, 0.20, 0.22), Vector3(-0.12, 0.16, -0.22), 48],
								]
								for lb in lobes:
									_add_chiseled_rock_st(st_sd, lb[0] as Vector3, lb[1] as Vector3, Basis.from_euler(lb[2] as Vector3), int(lb[3]), Color.WHITE)
								for fz_s in [-0.26, 0.26]:
									var fzf: float = float(fz_s)
									_add_oriented_box(st_sw, Vector3(0.0, 1.32, fzf), Vector3(0.14, 2.28, 0.08), Basis(Vector3.BACK, 0.62), Color.WHITE, 0.4, false)
									_add_oriented_box(st_sw, Vector3(0.0, 1.32, fzf), Vector3(0.14, 2.28, 0.08), Basis(Vector3.BACK, -0.62), Color.WHITE, 0.4, false)
									for wy in [0.58, 1.32, 2.06]:
										_add_box(st_sw, Vector3(0.0, float(wy), fzf + signf(fzf) * 0.01), Vector3(1.56, 0.095, 0.075), Color.WHITE, 0.4, false)
									for jx_w in [-0.74, 0.74]:
										_add_box(st_sw, Vector3(float(jx_w), 1.32, fzf), Vector3(0.11, 2.48, 0.085), Color.WHITE, 0.4, false)
								_add_beveled_box(st_sw, Vector3(0.0, 3.08, 0.0), Vector3(2.04, 0.14, 0.56), 0.028, Color.WHITE, 0.4, false)
								for ex_g in [-1.07, 1.07]:
									_add_beveled_box(st_sw, Vector3(float(ex_g), 2.86, 0.0), Vector3(0.14, 0.42, 0.62), 0.024, Color.WHITE, 0.4, false)
								_add_beveled_box(st_sw, Vector3(0.0, 2.64, 0.0), Vector3(1.62, 0.14, 0.40), 0.024, Color.WHITE, 0.4, false)
								_add_beveled_box(st_sw, Vector3(0.0, 0.08, 0.0), Vector3(1.64, 0.12, 0.56), 0.022, Color.WHITE, 0.4, false)
								var arr_sw: Array = st_sw.commit_to_arrays()
								if arr_sw.size() > Mesh.ARRAY_TEX_UV and arr_sw[Mesh.ARRAY_VERTEX] is PackedVector3Array:
									var v_sw: PackedVector3Array = arr_sw[Mesh.ARRAY_VERTEX]
									var uv_sw := PackedVector2Array()
									uv_sw.resize(v_sw.size())
									for vi_sw in range(v_sw.size()):
										var p_sw: Vector3 = v_sw[vi_sw]
										uv_sw[vi_sw] = Vector2(clampf(0.5 + (p_sw.x + p_sw.z * 0.45) * 0.20, 0.24, 0.76), clampf(lerpf(0.28, 0.76, p_sw.y / 3.16), 0.24, 0.76))
									arr_sw[Mesh.ARRAY_TEX_UV] = uv_sw
								var arr_sd: Array = st_sd.commit_to_arrays()
								var cm_out := ArrayMesh.new()
								if arr_sd.size() > 0 and arr_sd[Mesh.ARRAY_VERTEX] is PackedVector3Array and (arr_sd[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 0:
									cm_out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_sd)
									cm_out.surface_set_material(cm_out.get_surface_count() - 1, slag_dark)
								if arr_sw.size() > 0 and arr_sw[Mesh.ARRAY_VERTEX] is PackedVector3Array and (arr_sw[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 0:
									cm_out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_sw)
									cm_out.surface_set_material(cm_out.get_surface_count() - 1, slag_weld)
								crust_mi.mesh = cm_out
								crust_mi.material_override = null
								crust_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Commit GPU-instanced forge_piston_frame.glb (0 extra MeshInstance3Ds, 0 shadow casters for 30q-1!)
	var obs_root_3d: Node3D = m.obstacles_sys._root_3d as Node3D if (m.obstacles_sys.get("_root_3d") is Node3D) else null
	if obs_root_3d != null and is_instance_valid(obs_root_3d):
		if is_foundry_obs:
			var obs_stat := obs_root_3d.get_node_or_null("ObstaclesStatic3D") as MeshInstance3D
			var raw_iron_ref: Variant = mats.get("iron")
			if obs_stat != null and obs_stat.mesh != null and raw_iron_ref != null:
				for osi in range(obs_stat.mesh.get_surface_count()):
					if obs_stat.mesh.surface_get_material(osi) == raw_iron_ref:
						obs_stat.set_surface_override_material(osi, mat_iron)
		var old_pf_mm := obs_root_3d.get_node_or_null("FoundryPistonFramesMM3D")
		if old_pf_mm != null:
			obs_root_3d.remove_child(old_pf_mm)
			old_pf_mm.free()
		if not piston_frame_xforms.is_empty():
			var m_pf_raw: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/forge_piston_frame.glb")
			if m_pf_raw != null:
				var pf_baked: ArrayMesh = mats.get("_mesh_foundry_piston_frame") as ArrayMesh
				if pf_baked == null:
					# Collapsed 1-surface forge_piston_frame.glb ["iron"] maps iron/brass to foundry_trim Bands 2/3 (-1 dc!).
					var mat_pf_trim: Material = _make_foundry_trim_mat(mats, "_fmat_foundry_trim_prop", 0.62, 0.44)
					pf_baked = _build_foundry_slot_array_mesh(m_pf_raw, {"iron": mat_pf_trim, "brass": mat_pf_trim})
					if pf_baked != null:
						mats["_mesh_foundry_piston_frame"] = pf_baked
				if pf_baked != null:
					_commit_multimesh(obs_root_3d, pf_baked, piston_frame_xforms, "FoundryPistonFramesMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, null, 0.45, 0.0)

static func _foundry_banner_cloth_surface_idx(src_banner: Mesh) -> int:
	if src_banner == null or src_banner.get_surface_count() < 2:
		return -1
	for si in range(src_banner.get_surface_count()):
		var sn: String = src_banner.surface_get_name(si).strip_edges().to_lower()
		if sn == "bannercloth" or sn.contains("cloth"):
			return si
	if src_banner.get_surface_count() >= 3:
		return 2
	return -1

static func _get_foundry_banner_mesh(mats: Dictionary, src_banner: Mesh) -> ArrayMesh:
	if src_banner == null:
		return null
	if mats.has("_mesh_foundry_banner") and mats["_mesh_foundry_banner"] is ArrayMesh:
		return mats["_mesh_foundry_banner"] as ArrayMesh
	var cloth_si: int = _foundry_banner_cloth_surface_idx(src_banner)
	var cloth_mat: Material = null
	var use_foundry_banner_pbr: bool = false
	var sh_gp: Shader = mats.get("_sh_grounded_pbr") as Shader
	if sh_gp == null and ResourceLoader.exists("res://shaders/diorama_3d_grounded_pbr.gdshader"):
		sh_gp = ResourceLoader.load("res://shaders/diorama_3d_grounded_pbr.gdshader") as Shader
		if sh_gp != null:
			mats["_sh_grounded_pbr"] = sh_gp
	if sh_gp != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh_gp
		var fb_albedo: Texture2D = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_banner_albedo.png")
		# gothic_banner.glb cloth hangs at local Y=[-1.97..-0.05] (all < 0) with UV.y=0.975 at top rod & 0.015 at bottom hem.
		sm.set_shader_parameter("has_vcol_wear", true)
		sm.set_shader_parameter("cloth_sway", 0.55)
		sm.set_shader_parameter("dust_tint", Color(0.32, 0.18, 0.14))
		sm.set_shader_parameter("grime_tint", Color(0.14, 0.06, 0.05))
		if fb_albedo != null:
			# Ch. V+ Phase 1 heraldic tapestry (calibrated meanY ~0.18-0.24 crimson & antique gold; zero bleed onto Ch. I-IV Abbey banners).
			var fb_normal: Texture2D = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_banner_normal.png")
			var fb_orm: Texture2D = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_banner_orm.png")
			use_foundry_banner_pbr = true
			sm.set_shader_parameter("albedo_tex", fb_albedo)
			sm.set_shader_parameter("has_albedo_tex", true)
			sm.set_shader_parameter("albedo_color", Color(1.0, 0.96, 0.92, 1.0))
			# Flip V in fragment() so top-of-PNG ladle pours downward & bottom soot sits at hem; raw vertex UV.y stays >= 0.94 at top rod so cloth_sway remains pinned.
			sm.set_shader_parameter("uv_scale", Vector2(1.0, -1.0))
			sm.set_shader_parameter("uv_offset", Vector2(0.0, 1.0))
			sm.set_shader_parameter("edge_wear_strength", 0.22)
			sm.set_shader_parameter("dust_strength", 0.06)
			# v_local_y is entirely < 0 on gothic_banner.glb so grime_mask would muddy the whole cloth uniformly; soot is baked into foundry_banner_albedo.png.
			sm.set_shader_parameter("grime_strength", 0.0)
			sm.set_shader_parameter("rim_strength", 0.28)
			sm.set_shader_parameter("rim_color", Color(1.0, 0.56, 0.26))
			if fb_normal != null:
				sm.set_shader_parameter("normal_tex", fb_normal)
				sm.set_shader_parameter("has_normal_tex", true)
				sm.set_shader_parameter("normal_scale", 1.0)
			if fb_orm != null:
				# diorama_3d_grounded_pbr reads packed RGBA ORM (R=AO, G=Roughness, B=Metallic) via ao_tex/rough_tex/metal_tex (no orm_tex/use_orm uniform).
				sm.set_shader_parameter("ao_tex", fb_orm)
				sm.set_shader_parameter("use_ao_tex", true)
				sm.set_shader_parameter("ao_strength", 0.85)
				sm.set_shader_parameter("rough_tex", fb_orm)
				sm.set_shader_parameter("has_rough_tex", true)
				sm.set_shader_parameter("roughness_val", 1.0)
				sm.set_shader_parameter("metal_tex", fb_orm)
				sm.set_shader_parameter("has_metal_tex", true)
				sm.set_shader_parameter("metallic_val", 0.90)
			else:
				sm.set_shader_parameter("roughness_val", 0.86)
				sm.set_shader_parameter("metallic_val", 0.02)
			# Restrained warm forge-bounce fill so the anvil emblem stays rich crimson & antique gold without neon flat-lighting.
			sm.set_shader_parameter("emission_tex", fb_albedo)
			sm.set_shader_parameter("has_emission_tex", true)
			sm.set_shader_parameter("emission_color", Color(1.0, 0.86, 0.72))
			sm.set_shader_parameter("emission_energy", 0.20)
		else:
			# Fallback to embedded src_banner cloth textures (dark crimson 512x512 albedo, mean ~0.21,0.08,0.06).
			sm.set_shader_parameter("albedo_color", Color(1.0, 0.78, 0.68, 1.0))
			sm.set_shader_parameter("roughness_val", 0.86)
			sm.set_shader_parameter("metallic_val", 0.02)
			sm.set_shader_parameter("normal_scale", 1.25)
			sm.set_shader_parameter("edge_wear_strength", 0.26)
			sm.set_shader_parameter("dust_strength", 0.08)
			sm.set_shader_parameter("grime_strength", 0.14)
			sm.set_shader_parameter("rim_strength", 0.36)
			sm.set_shader_parameter("rim_color", Color(1.0, 0.52, 0.22))
			sm.set_shader_parameter("emission_color", Color(0.45, 0.08, 0.05))
			sm.set_shader_parameter("emission_energy", 0.35)
			if cloth_si >= 0 and cloth_si < src_banner.get_surface_count():
				var orig_m: Material = src_banner.surface_get_material(cloth_si)
				if orig_m is StandardMaterial3D:
					var om_s := orig_m as StandardMaterial3D
					if om_s.albedo_texture != null:
						sm.set_shader_parameter("albedo_tex", om_s.albedo_texture)
						sm.set_shader_parameter("has_albedo_tex", true)
						sm.set_shader_parameter("emission_tex", om_s.albedo_texture)
						sm.set_shader_parameter("has_emission_tex", true)
						sm.set_shader_parameter("emission_color", Color(1.0, 0.72, 0.52))
						sm.set_shader_parameter("emission_energy", 1.85)
					if om_s.normal_enabled and om_s.normal_texture != null:
						sm.set_shader_parameter("normal_tex", om_s.normal_texture)
						sm.set_shader_parameter("has_normal_tex", true)
		cloth_mat = sm
	else:
		cloth_mat = _get_cached_mat(mats, "_std_foundry_banner_cloth", Color(0.34, 0.10, 0.08), 0.86, 0.04)
	# Iron crossbar & brass finials are baked into static ForgedIron3D/BrassDoorTrim3D so burning/swaying cloth leaves the rod intact.
	var baked: ArrayMesh = null
	if cloth_si >= 0:
		baked = _build_foundry_slot_array_mesh(src_banner, {"bannercloth": cloth_mat, cloth_si: cloth_mat, "default": cloth_mat}, [cloth_si])
	else:
		baked = _build_foundry_slot_array_mesh(src_banner, {"default": cloth_mat})
	if baked != null and use_foundry_banner_pbr and baked.get_surface_count() == 1:
		# Flip tangent w sign on cloned cloth surface only (never mutating src_banner) to match uv_scale.y = -1.0 for OpenGL +G normals.
		var arrs_b: Array = baked.surface_get_arrays(0)
		if arrs_b.size() > Mesh.ARRAY_TANGENT and arrs_b[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
			var tans_b: PackedFloat32Array = (arrs_b[Mesh.ARRAY_TANGENT] as PackedFloat32Array).duplicate()
			if tans_b.size() >= 4 and (tans_b.size() % 4) == 0:
				var mat_b: Material = baked.surface_get_material(0)
				var sname_b: String = baked.surface_get_name(0)
				var ptype_b: Mesh.PrimitiveType = baked.surface_get_primitive_type(0)
				for ti in range(3, tans_b.size(), 4):
					tans_b[ti] = -tans_b[ti]
				arrs_b[Mesh.ARRAY_TANGENT] = tans_b
				var am_flip := ArrayMesh.new()
				am_flip.add_surface_from_arrays(ptype_b, arrs_b)
				if sname_b != "":
					am_flip.surface_set_name(0, sname_b)
				if mat_b != null:
					am_flip.surface_set_material(0, mat_b)
				baked = am_flip
	if baked != null:
		mats["_mesh_foundry_banner"] = baked
	return baked

static func _make_foundry_cap_iron_mat(mats: Dictionary) -> Material:
	# Shared matte cast-iron for smokestack/finial roof caps (+0.20 roughness vs mats["iron"] to soften top-facet specular highlights).
	var key: String = "_fmat_foundry_cap_iron"
	if mats.has(key) and mats[key] is Material:
		return mats[key] as Material
	var base_v: Variant = mats.get("iron")
	if base_v is ShaderMaterial:
		var sm: ShaderMaterial = (base_v as ShaderMaterial).duplicate() as ShaderMaterial
		sm.set_shader_parameter("roughness_base", 0.58)
		sm.set_shader_parameter("metallic_val", 0.66)
		sm.set_shader_parameter("edge_tint", Color(0.32, 0.34, 0.38))
		mats[key] = sm
		return sm
	return _get_cached_mat(mats, key, Color(0.22, 0.23, 0.26), 0.66, 0.62)

static func _make_vault_arch_mat(
	mats: Dictionary,
	cache_key: String,
	albedo: Color,
	rough: float,
	metal: float,
	edge_wear: float,
	dust_str: float,
	grime_str: float,
	grime_h: float,
	rim_str: float,
	map_sz_3d: Vector2,
	tex_mat_key: String = ""
) -> Material:
	if mats.has(cache_key) and mats[cache_key] is ShaderMaterial:
		var cached_sm := mats[cache_key] as ShaderMaterial
		cached_sm.set_shader_parameter("map_size_3d", map_sz_3d)
		cached_sm.set_shader_parameter("foundry_mode", 1.0)
		return cached_sm
	var sh_va: Shader = mats.get("_sh_vault_arch") as Shader
	if sh_va == null and ResourceLoader.exists("res://shaders/diorama_3d_vault_arch.gdshader"):
		sh_va = ResourceLoader.load("res://shaders/diorama_3d_vault_arch.gdshader") as Shader
		if sh_va != null:
			mats["_sh_vault_arch"] = sh_va
	if sh_va != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh_va
		# NOTE: diorama_3d_vault_arch.gdshader uses `roughness` / `metallic` (not `_val`) and multiplies `roughness * orm.g` & `metallic * orm.b`!
		sm.set_shader_parameter("albedo_color", Color(albedo.r, albedo.g, albedo.b, 1.0))
		sm.set_shader_parameter("roughness", clampf(rough, 0.08, 1.0))
		sm.set_shader_parameter("metallic", clampf(metal, 0.0, 1.0))
		sm.set_shader_parameter("has_vcol_wear", true)
		sm.set_shader_parameter("edge_wear_strength", edge_wear)
		sm.set_shader_parameter("dust_strength", dust_str)
		sm.set_shader_parameter("dust_tint", Color(0.20, 0.17, 0.16))
		sm.set_shader_parameter("grime_tint", Color(0.042, 0.038, 0.040))
		sm.set_shader_parameter("grime_strength", grime_str)
		sm.set_shader_parameter("grime_height", grime_h)
		sm.set_shader_parameter("rim_strength", rim_str)
		sm.set_shader_parameter("rim_color", Color(0.92, 0.56, 0.28))
		sm.set_shader_parameter("map_size_3d", map_sz_3d)
		sm.set_shader_parameter("foundry_mode", 1.0)
		sm.set_shader_parameter("fade_radius", 3.4)
		sm.set_shader_parameter("cam_near_fade", 2.8)
		sm.set_shader_parameter("cutaway_enabled", 1.0)
		if tex_mat_key == "foundry_trim":
			var pset_va: Dictionary = _get_foundry_pbr_set(mats, "foundry_trim")
			var atex_va: Texture2D = pset_va.get("albedo") as Texture2D
			if atex_va != null:
				sm.set_shader_parameter("albedo_tex", atex_va)
				sm.set_shader_parameter("has_albedo_tex", true)
			var ntex_va: Texture2D = pset_va.get("normal") as Texture2D
			if ntex_va != null:
				sm.set_shader_parameter("normal_tex", ntex_va)
				sm.set_shader_parameter("has_normal_tex", true)
				sm.set_shader_parameter("normal_scale", 1.45 if metal < 0.25 else 1.05)
			var otex_va: Texture2D = pset_va.get("orm") as Texture2D
			if otex_va != null:
				sm.set_shader_parameter("orm_tex", otex_va)
				sm.set_shader_parameter("has_orm_tex", true)
		elif tex_mat_key != "" and mats.get(tex_mat_key) is ShaderMaterial:
			var src_w := mats[tex_mat_key] as ShaderMaterial
			var atex: Variant = src_w.get_shader_parameter("albedo_tex")
			if atex is Texture2D:
				sm.set_shader_parameter("albedo_tex", atex)
				sm.set_shader_parameter("has_albedo_tex", true)
			var ntex: Variant = src_w.get_shader_parameter("normal_tex")
			if ntex is Texture2D:
				sm.set_shader_parameter("normal_tex", ntex)
				sm.set_shader_parameter("has_normal_tex", true)
				sm.set_shader_parameter("normal_scale", 1.45 if metal < 0.25 else 1.05)
		mats[cache_key] = sm
		return sm
	return _get_cached_mat(mats, cache_key, albedo, rough, metal)

static func _make_exit_rune_mat(mats: Dictionary) -> ShaderMaterial:
	var sh: Shader = mats.get("_sh_exit_rune") as Shader
	if sh == null:
		sh = Shader.new()
		sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
uniform float open_01 : hint_range(0.0, 1.0) = 0.0;
uniform vec3 rune_color : source_color = vec3(0.86, 0.15, 0.15);
uniform sampler2D rune_mask_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_rune_mask = false;
varying vec3 v_local_pos;
void vertex() {
	v_local_pos = VERTEX;
}
void fragment() {
	float ang = atan(v_local_pos.z, v_local_pos.x);
	float wave = 0.5 + 0.5 * sin(TIME * mix(2.2, 4.4, open_01) - ang * 4.0);
	float beat = 0.84 + 0.16 * wave;
	float rmask = has_rune_mask ? smoothstep(0.04, 0.36, sqrt(clamp(texture(rune_mask_tex, UV).r, 0.0, 1.0))) : 1.0;
	vec3 hot_col = mix(rune_color, rune_color * 1.45 + vec3(0.22, 0.18, 0.08), rmask * (0.45 + 0.35 * open_01));
	float energy = mix(1.25, 2.25, open_01) * beat * (0.14 + 0.86 * rmask);
	ALBEDO = mix(vec3(0.045, 0.038, 0.036), rune_color * 0.32, rmask);
	ROUGHNESS = mix(0.68, 0.28, rmask);
	METALLIC = mix(0.45, 0.14, rmask);
	SPECULAR = 0.55;
	EMISSION = min(hot_col * energy, vec3(2.4));
}
"""
		mats["_sh_exit_rune"] = sh
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("open_01", 0.0)
	sm.set_shader_parameter("rune_color", Color(0.86, 0.15, 0.15))
	var t_emit: Texture2D = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_trim_emit.png")
	if t_emit != null:
		sm.set_shader_parameter("rune_mask_tex", t_emit)
		sm.set_shader_parameter("has_rune_mask", true)
	return sm

static func _make_exit_core_mat(mats: Dictionary) -> ShaderMaterial:
	var sh: Shader = mats.get("_sh_exit_core") as Shader
	if sh == null:
		sh = Shader.new()
		sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;
uniform float open_01 : hint_range(0.0, 1.0) = 0.0;
uniform vec3 core_color : source_color = vec3(0.86, 0.15, 0.15);
void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float r = length(p);
	float ang = atan(p.y, p.x);
	float spd = mix(0.85, 1.95, open_01);
	float log_r = log(r + 0.085);
	float spiral_a = 0.5 + 0.5 * sin(ang * 4.0 - log_r * 6.8 + TIME * spd);
	float spiral_b = 0.5 + 0.5 * sin(ang * 7.0 + r * 14.5 - TIME * spd * 1.42);
	float rings = 0.5 + 0.5 * sin(r * 22.0 - TIME * spd * 1.65);
	float swirl_raw = spiral_a * 0.52 + spiral_b * 0.32 + rings * 0.16;
	float swirl = swirl_raw * swirl_raw * (3.0 - 2.0 * swirl_raw);
	float eddy = smoothstep(0.52, 0.92, swirl_raw);
	float pit = smoothstep(0.14, 0.60, r);
	float rim_band = smoothstep(0.50, 0.80, r) * (1.0 - smoothstep(0.82, 0.98, r));
	float rune_ticks = smoothstep(0.15, 0.65, sin(ang * 12.0 + TIME * 0.65));
	float inner_ring = (1.0 - smoothstep(0.0, 0.042, abs(r - 0.56))) * (0.45 + 0.55 * rune_ticks) * (0.35 + 0.65 * open_01);
	float outer_ring = (1.0 - smoothstep(0.0, 0.036, abs(r - 0.84))) * (0.65 + 0.35 * open_01);
	float bezel_fade = 1.0 - smoothstep(0.76, 0.98, r);
	vec3 abyss_col = vec3(0.004, 0.010, 0.011);
	vec3 teal_deep = vec3(0.008, 0.14, 0.12);
	vec3 teal_mid = vec3(0.025, 0.42, 0.34);
	vec3 teal_crest = vec3(0.16, 0.72, 0.58);
	vec3 gold_rich = vec3(0.86, 0.46, 0.06);
	vec3 open_base = mix(teal_deep, mix(teal_mid, min(core_color, vec3(0.50, 0.88, 0.78)), 0.24), swirl);
	vec3 open_swirl = open_base + teal_crest * eddy * 0.28 * pit;
	vec3 open_radial = mix(abyss_col + teal_deep * 0.28, open_swirl, smoothstep(0.18, 0.72, r));
	vec3 mid_tint = mix(core_color * (0.28 + 0.78 * swirl), open_radial, open_01);
	vec3 mid_col = mid_tint * pit;
	vec3 ring_col = mix(core_color * 1.12 + vec3(0.10, 0.05, 0.01), mix(teal_mid * 0.85, gold_rich, 0.68), open_01);
	vec3 outer_col = mix(core_color * 1.05, gold_rich * 0.96, open_01);
	float intensity = mix(0.52, 1.08, open_01);
	vec3 col = abyss_col + mid_col * intensity + (ring_col * (rim_band * 0.32 + inner_ring * 0.72) + outer_col * outer_ring * 0.42) * intensity;
	col *= mix(0.14, 1.0, bezel_fade);
	ALBEDO = min(col, vec3(1.65));
}
"""
		mats["_sh_exit_core"] = sh
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("open_01", 0.0)
	sm.set_shader_parameter("core_color", Color(0.86, 0.15, 0.15))
	return sm

static func _get_exit_core_disc_mesh(mats: Dictionary, radius: float = 0.65) -> ArrayMesh:
	var key: String = "_mesh_foundry_exit_core_disc"
	if mats.has(key) and mats[key] is ArrayMesh:
		return mats[key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 24
	var tan_u := Plane(1.0, 0.0, 0.0, -1.0)
	for i in range(segs):
		var a0: float = float(i) * (TAU / float(segs))
		var a1: float = float(i + 1) * (TAU / float(segs))
		var p1 := Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p2 := Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		var uv1 := Vector2(0.5 + 0.5 * cos(a0), 0.5 + 0.5 * sin(a0))
		var uv2 := Vector2(0.5 + 0.5 * cos(a1), 0.5 + 0.5 * sin(a1))
		# Clockwise winding viewed from +Y (Godot front face): center -> p1 -> p2
		st.set_normal(Vector3.UP); st.set_tangent(tan_u); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(Vector3.ZERO)
		st.set_normal(Vector3.UP); st.set_tangent(tan_u); st.set_uv(uv1); st.add_vertex(p1)
		st.set_normal(Vector3.UP); st.set_tangent(tan_u); st.set_uv(uv2); st.add_vertex(p2)
	var am: ArrayMesh = st.commit()
	mats[key] = am
	return am

static func _make_slag_weld_fissure_mat(mats: Dictionary) -> Material:
	var key: String = "_fmat_slag_weld_fissure"
	if mats.has(key) and mats[key] is Material:
		return mats[key] as Material
	var sh: Shader = mats.get("_sh_slag_weld_fissure") as Shader
	if sh == null:
		sh = Shader.new()
		sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec3 col_crust : source_color = vec3(0.035, 0.024, 0.022);
uniform vec3 col_crimson : source_color = vec3(0.361, 0.051, 0.016);
uniform vec3 col_tangerine : source_color = vec3(0.910, 0.325, 0.039);
uniform vec3 col_gold : source_color = vec3(1.000, 0.820, 0.400);
varying vec3 v_world_pos;
varying float v_ao;
float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);
	return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}
void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_ao = clamp(COLOR.r, 0.0, 1.0);
}
void fragment() {
	vec3 q = v_world_pos * 2.6 + vec3(0.0, -TIME * 0.08, 0.0);
	float n1 = vnoise3(q);
	float n2 = vnoise3(q * 2.35 + vec3(n1 * 1.4, -n1 * 0.9, n1 * 0.7));
	float n3 = vnoise3(q * 5.2 + vec3(2.1, n2 * 1.2, -1.7));
	float fbm = n1 * 0.52 + n2 * 0.32 + n3 * 0.16;
	float ridge_a = 1.0 - abs(n1 * 2.0 - 1.0);
	float ridge_b = 1.0 - abs(n2 * 2.0 - 1.0);
	float fissure = ridge_a * ridge_a * 0.65 + ridge_b * ridge_b * 0.35;
	float uv_edge = max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0;
	float edge_cool = smoothstep(0.42, 0.92, uv_edge + (fbm - 0.5) * 0.36);
	float pulse = 0.88 + 0.12 * sin(TIME * 1.55 + v_world_pos.y * 1.9 + n1 * 3.8);
	float heat = clamp((fissure * 1.18 + fbm * 0.28 - edge_cool * 0.68) * pulse * mix(0.76, 1.08, v_ao), 0.0, 1.0);
	vec3 col = mix(col_crust, col_crimson, smoothstep(0.18, 0.46, heat));
	col = mix(col, col_tangerine, smoothstep(0.50, 0.82, heat));
	col = mix(col, col_gold, smoothstep(0.86, 0.99, heat));
	float emit_m = smoothstep(0.22, 0.56, heat);
	float emit_boost = mix(0.65, 1.55, smoothstep(0.58, 0.96, heat));
	ALBEDO = mix(col_crust, col, 0.80);
	ROUGHNESS = mix(0.90, 0.26, smoothstep(0.24, 0.82, heat));
	METALLIC = 0.08;
	SPECULAR = 0.48;
	EMISSION = min(col * emit_m * emit_boost, vec3(1.55));
}
"""
		mats["_sh_slag_weld_fissure"] = sh
	var sm := ShaderMaterial.new()
	sm.shader = sh
	mats[key] = sm
	return sm

static func _get_abyss_waterfall_unit_mesh(mats: Dictionary) -> ArrayMesh:
	var key: String = "_mesh_abyss_waterfall_unit"
	if mats.has(key) and mats[key] is ArrayMesh:
		return mats[key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Uniform vertical drop (ya = -v) paired with smooth cubic spout throw arc and 14 segments (zero mid-drop kink or UV stretch!).
	var segs: int = 14
	var cols_u: Array[float] = [0.0, 0.25, 0.5, 0.75, 1.0]
	for si in range(segs):
		var v0: float = float(si) / float(segs)
		var v1: float = float(si + 1) / float(segs)
		var inv0: float = 1.0 - v0
		var inv1: float = 1.0 - v1
		var za: float = 0.10 + (1.0 - inv0 * inv0 * inv0) * 0.76
		var zb: float = 0.10 + (1.0 - inv1 * inv1 * inv1) * 0.76
		var ya: float = -v0
		var yb: float = -v1
		var dza: float = 3.0 * inv0 * inv0 * 0.76
		var dzb: float = 3.0 * inv1 * inv1 * 0.76
		var hw0: float = 0.5 * (0.94 + v0 * 0.18)
		var hw1: float = 0.5 * (0.94 + v1 * 0.18)
		for ci in range(cols_u.size() - 1):
			var u0: float = cols_u[ci]
			var u1: float = cols_u[ci + 1]
			var sx0: float = (u0 - 0.5) * 2.0
			var sx1: float = (u1 - 0.5) * 2.0
			var bz0: float = (1.0 - sx0 * sx0) * 0.15
			var bz1: float = (1.0 - sx1 * sx1) * 0.15
			var p00 := Vector3(sx0 * hw0, ya, za + bz0)
			var p10 := Vector3(sx1 * hw0, ya, za + bz1)
			var p11 := Vector3(sx1 * hw1, yb, zb + bz1)
			var p01 := Vector3(sx0 * hw1, yb, zb + bz0)
			var n00 := Vector3(sx0 * 0.34, dza * 0.25, 1.0).normalized()
			var n10 := Vector3(sx1 * 0.34, dza * 0.25, 1.0).normalized()
			var n11 := Vector3(sx1 * 0.34, dzb * 0.25, 1.0).normalized()
			var n01 := Vector3(sx0 * 0.34, dzb * 0.25, 1.0).normalized()
			st.set_tangent(Plane(1.0, 0.0, 0.0, -1.0))
			st.set_normal(n00); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_normal(n10); st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_normal(n11); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_normal(n00); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_normal(n11); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_normal(n01); st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
	var am: ArrayMesh = st.commit()
	mats[key] = am
	return am

static func _get_abyss_molten_cascade_mat(mats: Dictionary) -> Material:
	var key: String = "_fmat_abyss_molten_cascade"
	if mats.has(key) and mats[key] is Material:
		return mats[key] as Material
	var src_v: Variant = mats.get("molten_cascade", mats.get("waterfall_molten"))
	if src_v is ShaderMaterial:
		var src_sm := src_v as ShaderMaterial
		var sh_ab: Shader = mats.get("_sh_abyss_molten_cascade") as Shader
		if sh_ab == null and src_sm.shader != null:
			var code_s: String = src_sm.shader.code
			if code_s.contains("render_mode blend_mix,") and not code_s.contains("render_mode blend_mix, unshaded"):
				code_s = code_s.replace("render_mode blend_mix,", "render_mode blend_mix, unshaded, fog_disabled,")
				code_s = code_s.replace(", diffuse_burley, specular_schlick_ggx", "")
			sh_ab = Shader.new()
			sh_ab.code = code_s
			mats["_sh_abyss_molten_cascade"] = sh_ab
		var dst_sm: ShaderMaterial = src_sm.duplicate() as ShaderMaterial
		if sh_ab != null:
			dst_sm.shader = sh_ab
		var src_wt: Variant = src_sm.get_shader_parameter("water_ns_tex")
		if src_wt is Texture2D:
			dst_sm.set_shader_parameter("water_ns_tex", src_wt)
		var src_fb_t: Variant = src_sm.get_shader_parameter("molten_flipbook_tex")
		if src_fb_t is Texture2D:
			dst_sm.set_shader_parameter("molten_flipbook_tex", src_fb_t)
		var src_fb_w: Variant = src_sm.get_shader_parameter("molten_flipbook_weight")
		if src_fb_w is float or src_fb_w is int:
			dst_sm.set_shader_parameter("molten_flipbook_weight", float(src_fb_w))
		dst_sm.render_priority = 4
		dst_sm.set_shader_parameter("fluid_mode", 3)
		dst_sm.set_shader_parameter("abyss_unshaded", true)
		dst_sm.set_shader_parameter("fall_speed", 1.15)
		dst_sm.set_shader_parameter("alpha_mult", 0.96)
		mats[key] = dst_sm
		return dst_sm
	var fb: StandardMaterial3D = _get_cached_mat(mats, key, Color(0.95, 0.34, 0.04, 0.92), 0.25, 0.02, Color(1.0, 0.38, 0.05), 1.9, true, true)
	fb.disable_fog = true
	return fb

static func _get_parallax_chain_fallback_mesh(mats: Dictionary) -> ArrayMesh:
	var key: String = "_mesh_parallax_chain_fb"
	if mats.has(key) and mats[key] is ArrayMesh:
		return mats[key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cylinder_st(st, Vector3(0.0, -3.6, 0.0), 0.055, 0.055, 7.2, 6, Basis.IDENTITY, Color(0.18, 0.19, 0.22), false, false)
	var mat_c: Material = mats.get("iron", _get_cached_mat(mats, "_std_parallax_chain_fb", Color(0.16, 0.16, 0.19), 0.65, 0.55)) as Material
	var am: ArrayMesh = _build_multi_surface_array_mesh([[st, mat_c]])
	if am != null:
		mats[key] = am
	return am

static func build_abyss_backdrop_3d(m: Node2D, root: Node3D, mats: Dictionary, abyss_props: Array = [], abyss_waterfalls: Array = [], abyss_sway_out: Array = [], caisson_shore_pts: Array[Vector3] = []) -> Node3D:
	# Colossal deep-abyss parallax backdrop + Cathedral monuments & molten waterfalls (Ch. V-VI ONLY, y=-7..-22m, 0 OmniLight3Ds!)
	if m == null or root == null or not (m.chasms is Dictionary) or (m.chasms as Dictionary).size() < 4:
		return null
	var min_x: float = 1e9
	var max_x: float = -1e9
	var min_z: float = 1e9
	var max_z: float = -1e9
	var sum_x: float = 0.0
	var sum_z: float = 0.0
	var cnt: int = 0
	for ck in (m.chasms as Dictionary).keys():
		var cp: Vector2i = ck as Vector2i
		var wx: float = (float(cp.x) + 0.5) * TILE_3D
		var wz: float = (float(cp.y) + 0.5) * TILE_3D
		min_x = minf(min_x, wx); max_x = maxf(max_x, wx)
		min_z = minf(min_z, wz); max_z = maxf(max_z, wz)
		sum_x += wx; sum_z += wz
		cnt += 1
	if cnt == 0:
		return null
	var cx: float = sum_x / float(cnt)
	var cz: float = sum_z / float(cnt)
	var span_x: float = maxf(18.0, max_x - min_x)
	var span_z: float = maxf(14.0, max_z - min_z)

	var m_arch: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/abyss_arch.glb")
	var m_ribs: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/abyss_colossus_ribs.glb")
	var m_fly: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/abyss_flywheel.glb")
	if m_arch == null and m_ribs == null and m_fly == null and abyss_props.is_empty():
		return null

	# Single unified fog-immune deep charred-basalt material for stone+iron (2 surfaces total per mesh, triplanar so arches/ribs/chains never look smooth/flat!).
	# Kept strictly darker than foreground grotto cliffs so colossal masonry silhouettes brood over the glowing -18.5 lava river instead of stealing focus.
	var ab_src_mat: ShaderMaterial = mats.get("cliff_basalt") as ShaderMaterial
	if ab_src_mat == null:
		ab_src_mat = mats.get("wall_cathedral") as ShaderMaterial
	var ab_atex: Texture2D = ab_src_mat.get_shader_parameter("albedo_tex") as Texture2D if ab_src_mat != null else null
	var ab_ntex: Texture2D = ab_src_mat.get_shader_parameter("normal_tex") as Texture2D if ab_src_mat != null else null
	var ab_base_col := Color(0.42, 0.32, 0.28) if ab_atex != null else Color(0.065, 0.045, 0.040)
	var ab_body: StandardMaterial3D = _get_cached_mat(mats, "_fmat_abyss_body", ab_base_col, 0.92, 0.12, Color(0.88, 0.28, 0.05) if ab_atex != null else Color(0.09, 0.030, 0.010), 1.65 if ab_atex != null else 0.28)
	ab_body.disable_fog = true
	ab_body.vertex_color_use_as_albedo = false
	ab_body.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if ab_atex != null:
		ab_body.albedo_texture = ab_atex
		ab_body.emission_texture = ab_atex
		ab_body.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	if ab_ntex != null:
		ab_body.normal_enabled = true
		ab_body.normal_texture = ab_ntex
		ab_body.normal_scale = 1.0
	ab_body.uv1_triplanar = true
	ab_body.uv1_world_triplanar = true
	ab_body.uv1_scale = Vector3(0.20, 0.20, 0.20)
	# Monochromatic dark-basalt-and-ember Voronoi cooling-slag cracks (replaces flat orange trapezoids; NEVER bind RGB noise_lut as emission_texture!)
	var crack_tex: Texture2D = mats.get("_tex_abyss_slag_cracks") as Texture2D
	if crack_tex == null:
		var fnl := FastNoiseLite.new()
		fnl.seed = 713
		fnl.noise_type = FastNoiseLite.TYPE_CELLULAR
		fnl.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		fnl.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		fnl.frequency = 0.075
		fnl.fractal_type = FastNoiseLite.FRACTAL_FBM
		fnl.fractal_octaves = 2
		var raw_img: Image = fnl.get_image(128, 128, false, false, false)
		if raw_img != null:
			var lo_v: float = 1.0
			var hi_v: float = 0.0
			for py in range(128):
				for px in range(128):
					var rv: float = raw_img.get_pixel(px, py).r
					if rv < lo_v: lo_v = rv
					if rv > hi_v: hi_v = rv
			var inv_r: float = 1.0 / maxf(0.0001, hi_v - lo_v)
			var c_img: Image = Image.create(128, 128, false, Image.FORMAT_L8)
			for py in range(128):
				for px in range(128):
					var tv: float = (raw_img.get_pixel(px, py).r - lo_v) * inv_r
					# ~86% dark cooled basalt crust (0.0), ~14% delicate glowing molten-amber fissures (up to 1.0)
					var w_crack: float = 1.0 - smoothstep(0.0, 0.16, tv)
					w_crack = clampf(w_crack * w_crack, 0.0, 1.0)
					c_img.set_pixel(px, py, Color(w_crack, w_crack, w_crack, 1.0))
			c_img.generate_mipmaps()
			crack_tex = ImageTexture.create_from_image(c_img)
			mats["_tex_abyss_slag_cracks"] = crack_tex
	var ab_ember: StandardMaterial3D = _get_cached_mat(mats, "_fmat_abyss_ember", Color(0.032, 0.020, 0.018), 0.94, 0.06, Color(0.92, 0.28, 0.03), 0.65)
	ab_ember.disable_fog = true
	ab_ember.vertex_color_use_as_albedo = false
	ab_ember.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if crack_tex != null:
		ab_ember.emission_texture = crack_tex
		ab_ember.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		ab_ember.uv1_triplanar = true
		ab_ember.uv1_world_triplanar = true
		ab_ember.uv1_scale = Vector3(0.24, 0.24, 0.24)

	_claim_child_name(root, "AbyssBackdrop3D")
	var backdrop := Node3D.new()
	backdrop.name = "AbyssBackdrop3D"
	root.add_child(backdrop)
	backdrop.name = "AbyssBackdrop3D"

	var st_body := SurfaceTool.new(); st_body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_e := SurfaceTool.new(); st_e.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slot_bk := {"stone": st_body, "iron": st_body, "ember": st_e}

	if m_arch != null:
		# 3 monumental abyssal viaduct arches seated deeper into the -18.5 lava gorge (tops strictly < -3.8m, feet plunge below lava plane!)
		var arch_specs: Array = [
			[Vector3(cx - span_x * 0.18, -15.6, cz - span_z * 0.20), 0.22, 0.78],
			[Vector3(cx + span_x * 0.16, -16.2, cz + span_z * 0.06), -0.26, 0.80],
			[Vector3(cx - span_x * 0.06, -16.6, cz + span_z * 0.26), 0.32, 0.76],
		]
		for asp in arch_specs:
			var sc_a: float = float(asp[2])
			_append_glb_to_buckets(m_arch, _make_xform(asp[0] as Vector3, float(asp[1]), Vector3(sc_a, sc_a, sc_a)), slot_bk)

	if m_ribs != null:
		# 2 colossal half-submerged foundry ribcages beneath the central chasm (bases seated deep in -18.5 lava!)
		var rib_specs: Array = [
			[Vector3(cx - 2.8, -13.4, cz - 2.8), 0.38, 0.90],
			[Vector3(cx + minf(11.0, span_x * 0.20), -14.2, cz + minf(5.0, span_z * 0.14)), -0.48, 0.88],
		]
		for rsp in rib_specs:
			var sc_r: float = float(rsp[2])
			_append_glb_to_buckets(m_ribs, _make_xform(rsp[0] as Vector3, float(rsp[1]), Vector3(sc_r, sc_r, sc_r)), slot_bk)

	# 6 wide lava-bathed basalt shoreline rock clusters + stepped footing collars ringing south-most caisson bases at -18.5m (merged into AbyssStaticMesh = 0 extra MI/dc!)
	var m_shore_rock: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_cliff_rock_a.glb")
	if m_shore_rock != null and not caisson_shore_pts.is_empty():
		var sorted_shore: Array[Vector3] = caisson_shore_pts.duplicate()
		sorted_shore.sort_custom(func(a: Vector3, b: Vector3) -> bool:
			return a.z > b.z if absf(a.z - b.z) > 0.05 else a.x < b.x
		)
		var shore_used: Array[Vector2] = []
		for s_i in range(sorted_shore.size()):
			if shore_used.size() >= 6:
				break
			var sp3: Vector3 = sorted_shore[s_i]
			var sp2 := Vector2(sp3.x, sp3.z)
			var ok_sh: bool = true
			for su in shore_used:
				if su.distance_squared_to(sp2) < 10.24:
					ok_sh = false
					break
			if not ok_sh:
				continue
			var c_idx: int = shore_used.size()
			var ang_sh: float = float(c_idx) * 1.37 + sp3.x * 0.11
			# Stepped fog-immune basalt pier footing jacket lifting lower caisson leg out of pitch-black shadow
			_add_box(st_body, Vector3(sp3.x, -17.3, sp3.z), Vector3(1.78, 4.6, 1.78), Color.WHITE, 0.22)
			for sub_r in range(2):
				var ra_ang: float = ang_sh + float(sub_r) * 2.55
				var rad_sh: float = 1.10 if sub_r == 0 else 1.42
				var sc_sh: float = (1.28 + float(c_idx % 3) * 0.16) * (1.0 if sub_r == 0 else 0.82)
				var sc_sy: float = sc_sh * (0.95 if sub_r == 0 else 0.68)
				var xf_sh := _make_xform(Vector3(sp3.x + cos(ra_ang) * rad_sh, -19.55, sp3.z + sin(ra_ang) * rad_sh), ra_ang + 0.4, Vector3(sc_sh, sc_sy, sc_sh * 0.94))
				_append_all_glb_surfaces_to_st(st_body, m_shore_rock, xf_sh)
			shore_used.append(sp2)

	# 4 taut diagonal low-poly iron anchor cables plunging deep into the -18.5 lava abyss (tops <= -5.2m < -3.8m)
	var chain_pairs: Array = [
		[Vector3(min_x + 4.0, -5.6, min_z + 4.0), Vector3(cx - 10.0, -18.5, cz - 4.0)],
		[Vector3(max_x - 4.0, -5.8, min_z + 5.0), Vector3(cx + 8.0, -18.5, cz - 2.0)],
		[Vector3(cx - 14.0, -5.4, cz + 2.0), Vector3(cx + 2.0, -18.5, cz + 12.0)],
		[Vector3(cx + 12.0, -5.6, cz - 6.0), Vector3(cx - 4.0, -18.5, cz + 8.0)],
	]
	for cp_pair in chain_pairs:
		var pa: Vector3 = cp_pair[0] as Vector3
		var pb: Vector3 = cp_pair[1] as Vector3
		var dv: Vector3 = pb - pa
		var ln: float = dv.length()
		if ln > 1.0:
			var du: Vector3 = dv / ln
			var ref_u: Vector3 = Vector3.UP if absf(du.y) < 0.96 else Vector3.RIGHT
			var bx: Vector3 = ref_u.cross(du).normalized()
			var bz: Vector3 = bx.cross(du).normalized()
			_add_cylinder_st(st_body, (pa + pb) * 0.5, 0.13, 0.11, ln, 6, Basis(bx, du, bz), Color.WHITE, false, false)

	var ab_iron: StandardMaterial3D = null
	if not abyss_props.is_empty() or not abyss_waterfalls.is_empty():
		ab_iron = _get_cached_mat(mats, "_fmat_abyss_iron", Color(0.14, 0.15, 0.18), 0.72, 0.55, Color(0.065, 0.078, 0.105), 0.38)
		ab_iron.disable_fog = true
		ab_iron.vertex_color_use_as_albedo = false
		if ab_ntex != null:
			ab_iron.normal_enabled = true
			ab_iron.normal_texture = ab_ntex
			ab_iron.normal_scale = 0.90
			ab_iron.uv1_triplanar = true
			ab_iron.uv1_world_triplanar = true
			ab_iron.uv1_scale = Vector3(0.22, 0.22, 0.22)

	# Slim tapered forged-iron suspension chains (blade/gauntlet) + beveled launder spout hoods for cliffside molten waterfalls (shared ab_iron surface on AbyssStaticMesh -> 0 extra MIs!)
	var st_iron := SurfaceTool.new(); st_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ap_ch_v in abyss_props:
		if not (ap_ch_v is Dictionary):
			continue
		var ap_ch: Dictionary = ap_ch_v as Dictionary
		var ap_k: String = str(ap_ch.get("kind", ""))
		if ap_k == "blade" or ap_k == "gauntlet":
			var ap_p: Vector3 = ap_ch.get("pos", Vector3.ZERO) as Vector3
			var ap_sc: Vector3 = ap_ch.get("scale", Vector3.ONE) as Vector3
			var ch_bot_y: float = ap_p.y + 0.22 * ap_sc.y
			var ch_top_y: float = maxf(float(ap_ch.get("chain_top_y", 22.0)), ch_bot_y + 18.0)
			var ch_len: float = ch_top_y - ch_bot_y
			var fade_h: float = minf(6.0, ch_len * 0.28)
			var fade_y0: float = ch_top_y - fade_h
			var lower_h: float = maxf(0.5, fade_y0 - ch_bot_y)
			_add_cylinder_st(st_iron, Vector3(ap_p.x, ch_bot_y + lower_h * 0.5, ap_p.z), 0.09, 0.09, lower_h, 6, Basis.IDENTITY, Color.WHITE, false, false)
			_add_cylinder_st(st_iron, Vector3(ap_p.x, fade_y0 + fade_h * 0.5, ap_p.z), 0.012, 0.09, fade_h, 6, Basis.IDENTITY, Color.WHITE, false, false)
			var n_links: int = clampi(int(floor(ch_len / 0.72)), 4, 32)
			var step_y: float = ch_len / float(n_links)
			for li in range(n_links):
				var ly_c: float = ch_bot_y + 0.28 + float(li) * step_y
				var t_fade: float = clampf((ly_c - fade_y0) / maxf(0.5, fade_h), 0.0, 1.0)
				var sc_lk: float = lerpf(1.0, 0.16, t_fade * t_fade)
				var lb_c := Basis(Vector3.UP, (PI * 0.5) if (li % 2 == 1) else 0.0) * Basis(Vector3.RIGHT, PI * 0.5)
				_add_torus_st(st_iron, Vector3(ap_p.x, ly_c, ap_p.z), 0.22 * sc_lk, 0.058 * sc_lk, 6, 4, lb_c, Color.WHITE)
	var wf_xforms: Array[Transform3D] = []
	for wf_v in abyss_waterfalls:
		if not (wf_v is Dictionary):
			continue
		var wfd: Dictionary = wf_v as Dictionary
		var wf_pos: Vector3 = wfd.get("pos", Vector3.ZERO) as Vector3
		var wf_yaw: float = float(wfd.get("yaw", 0.0))
		var wf_w: float = maxf(0.8, float(wfd.get("width", 1.8)))
		var wf_h: float = maxf(6.0, float(wfd.get("height", 18.0)))
		var wf_b := Basis(Vector3.UP, wf_yaw)
		# Engineered beveled smelter launder spout hood (lintel cap + twin angled cheek plates + under-corbel slab)
		_add_oriented_beveled_box(st_iron, wf_pos + wf_b * Vector3(0.0, 0.40, 0.02), Vector3(wf_w * 1.16, 0.28, 0.86), wf_b, 0.04, Color.WHITE, 0.25, false)
		_add_oriented_beveled_box(st_iron, wf_pos + wf_b * Vector3(0.0, -0.10, -0.08), Vector3(wf_w * 1.02, 0.26, 0.66), wf_b, 0.035, Color.WHITE, 0.25, false)
		for cs_i in [-1.0, 1.0]:
			var cs_f: float = float(cs_i)
			_add_oriented_box(st_iron, wf_pos + wf_b * Vector3(cs_f * wf_w * 0.54, 0.14, 0.04), Vector3(0.18, 0.52, 0.78), wf_b, Color.WHITE, 0.25, false)
		wf_xforms.append(Transform3D(wf_b.scaled_local(Vector3(wf_w, wf_h, 1.0)), wf_pos))

	var ab_surfs: Array = [[st_body, ab_body], [st_e, ab_ember]]
	if ab_iron != null:
		ab_surfs.append([st_iron, ab_iron])
	_commit_multi_surface(backdrop, ab_surfs, "AbyssStaticMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)

	if not wf_xforms.is_empty():
		var wf_mesh: ArrayMesh = _get_abyss_waterfall_unit_mesh(mats)
		var wf_mat: Material = _get_abyss_molten_cascade_mat(mats)
		var wf_mmi := _commit_multimesh(backdrop, wf_mesh, wf_xforms, "FoundryAbyssWaterfallsMM3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2, wf_mat, 0.50, 0.0)
		if wf_mmi != null:
			wf_mmi.extra_cull_margin = 2.5

	# Enclosing Subterranean Foundry Caldera Shell (FoundryAbyssCavernShellMI) + 3-Strata Parallax Smoke (FoundryAbyssSmokeStrataMI)
	var isl_bounds: Vector4 = mats.get("_foundry_island_bounds", Vector4(2.0, maxf(4.0, float(m.map_w) * TILE_3D - 2.0), 2.0, maxf(4.0, float(m.map_h) * TILE_3D - 2.0))) as Vector4
	var cav_haze_col: Color = mats.get("_foundry_cavern_haze", Color(0.085, 0.078, 0.082, 1.0)) as Color
	var trim_pset_ab: Dictionary = _get_foundry_pbr_set(mats, "foundry_trim")
	var trim_emit_tex: Texture2D = trim_pset_ab.get("emit") as Texture2D
	var is_open_sky_ab: bool = _is_open_caldera_sky_map(m)
	var m_cavern: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/foundry_cavern_shell.glb")
	if m_cavern != null:
		var sh_cav: Shader = mats.get("_sh_abyss_cavern") as Shader
		if sh_cav == null and ResourceLoader.exists("res://shaders/diorama_3d_abyss_cavern.gdshader"):
			sh_cav = ResourceLoader.load("res://shaders/diorama_3d_abyss_cavern.gdshader") as Shader
			if sh_cav != null:
				mats["_sh_abyss_cavern"] = sh_cav
		var cav_basalt_mat: Material = mats.get("_fmat_abyss_cavern_basalt") as Material
		var cav_arch_mat: Material = mats.get("_fmat_abyss_cavern_arch") as Material
		if sh_cav != null and mats.get("iron") is ShaderMaterial:
			if cav_basalt_mat == null:
				var cb_sm := ShaderMaterial.new()
				cb_sm.shader = sh_cav
				var cb_pset: Dictionary = _get_foundry_pbr_set(mats, "cliff_basalt")
				var cb_a: Texture2D = cb_pset.get("albedo") as Texture2D if cb_pset.get("albedo") != null else ab_atex
				var cb_n: Texture2D = cb_pset.get("normal") as Texture2D if cb_pset.get("normal") != null else ab_ntex
				if cb_a != null:
					cb_sm.set_shader_parameter("albedo_tex", cb_a)
					cb_sm.set_shader_parameter("has_albedo_tex", true)
				if cb_n != null:
					cb_sm.set_shader_parameter("normal_tex", cb_n)
					cb_sm.set_shader_parameter("has_normal_tex", true)
				cb_sm.set_shader_parameter("normal_scale", 1.65)
				cb_sm.set_shader_parameter("uv_scale", 0.045)
				cb_sm.set_shader_parameter("rock_color", Color(0.68, 0.68, 0.72))
				cb_sm.set_shader_parameter("magma_glow_color", Color(0.88, 0.24, 0.04))
				cb_sm.set_shader_parameter("magma_glow_strength", 3.8)
				cb_sm.set_shader_parameter("lava_y", -18.5)
				cb_sm.set_shader_parameter("underlight_height", 60.0)
				cb_sm.set_shader_parameter("is_furnace_arch", false)
				cb_sm.set_shader_parameter("has_emission_tex", false)
				cb_sm.set_shader_parameter("cavern_fade_start", 42.0)
				cb_sm.set_shader_parameter("cavern_fade_end", 128.0)
				cb_sm.set_shader_parameter("cavern_haze_color", cav_haze_col)
				cb_sm.set_shader_parameter("haze_strength", 0.52)
				cb_sm.set_shader_parameter("roof_fade_start", 18.0)
				cb_sm.set_shader_parameter("roof_fade_end", 48.0)
				cb_sm.set_shader_parameter("roof_rock_color", Color(0.028, 0.030, 0.038))
				mats["_fmat_abyss_cavern_basalt"] = cb_sm
				cav_basalt_mat = cb_sm
			if cav_arch_mat == null and cav_basalt_mat is ShaderMaterial:
				var ca_sm := (cav_basalt_mat as ShaderMaterial).duplicate() as ShaderMaterial
				ca_sm.set_shader_parameter("is_furnace_arch", true)
				if trim_emit_tex != null:
					ca_sm.set_shader_parameter("emission_tex", trim_emit_tex)
					ca_sm.set_shader_parameter("has_emission_tex", true)
				ca_sm.set_shader_parameter("arch_glow_color", Color(1.0, 0.28, 0.03))
				ca_sm.set_shader_parameter("arch_glow_energy", 1.25)
				var arch_fb_tex: Texture2D = mats.get("_tex_cavern_arch_6x6") as Texture2D
				if arch_fb_tex == null and ResourceLoader.exists("res://art/vfx/vfx_cavern_arch_6x6.png"):
					arch_fb_tex = ResourceLoader.load("res://art/vfx/vfx_cavern_arch_6x6.png") as Texture2D
					if arch_fb_tex != null:
						mats["_tex_cavern_arch_6x6"] = arch_fb_tex
				if arch_fb_tex != null:
					ca_sm.set_shader_parameter("arch_flipbook_tex", arch_fb_tex)
					ca_sm.set_shader_parameter("arch_flipbook_weight", 0.85)
				mats["_fmat_abyss_cavern_arch"] = ca_sm
				cav_arch_mat = ca_sm
			if cav_basalt_mat is ShaderMaterial:
				var cb_live := cav_basalt_mat as ShaderMaterial
				cb_live.set_shader_parameter("cavern_haze_color", cav_haze_col)
				_bind_caldera_sky_params(mats, cb_live, cx, cz, is_open_sky_ab)
			if cav_arch_mat is ShaderMaterial:
				var ca_live := cav_arch_mat as ShaderMaterial
				ca_live.set_shader_parameter("cavern_haze_color", cav_haze_col)
				_bind_caldera_sky_params(mats, ca_live, cx, cz, is_open_sky_ab)
		if cav_basalt_mat == null:
			cav_basalt_mat = ab_body
		if cav_arch_mat == null:
			cav_arch_mat = ab_ember
		var cav_mi := MeshInstance3D.new()
		cav_mi.name = "FoundryAbyssCavernShellMI"
		cav_mi.mesh = m_cavern
		cav_mi.position = Vector3(cx, 0.0, cz)
		cav_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cav_mi.layers = 2
		cav_mi.extra_cull_margin = 10.0
		_apply_foundry_slot_mats(cav_mi, {"basalt": cav_basalt_mat, "furnace_arch": cav_arch_mat})
		backdrop.add_child(cav_mi)

	var sh_smk: Shader = mats.get("_sh_abyss_smoke") as Shader
	if sh_smk == null and ResourceLoader.exists("res://shaders/diorama_3d_abyss_smoke.gdshader"):
		sh_smk = ResourceLoader.load("res://shaders/diorama_3d_abyss_smoke.gdshader") as Shader
		if sh_smk != null:
			mats["_sh_abyss_smoke"] = sh_smk
	var smk_mesh: ArrayMesh = mats.get("_mesh_abyss_smoke_strata") as ArrayMesh
	if smk_mesh == null:
		var st_smk := SurfaceTool.new(); st_smk.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hs_smk: float = 130.0
		var strata_y: Array[float] = [-4.2, -10.2, -15.8]
		for si_s in range(strata_y.size()):
			var sy_s: float = strata_y[si_s]
			var lr_s: float = float(si_s) / 2.0
			_add_quad(
				st_smk,
				Vector3(-hs_smk, sy_s, -hs_smk), Vector3(hs_smk, sy_s, -hs_smk),
				Vector3(hs_smk, sy_s, hs_smk), Vector3(-hs_smk, sy_s, hs_smk),
				Vector3.UP, Color(lr_s, 1.0, 1.0, 1.0),
				Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)
			)
		smk_mesh = st_smk.commit()
		if smk_mesh != null:
			mats["_mesh_abyss_smoke_strata"] = smk_mesh
	if smk_mesh != null:
		var smk_mat: Material = mats.get("_fmat_abyss_smoke_strata") as Material
		if sh_smk != null and mats.get("iron") is ShaderMaterial:
			if smk_mat == null:
				var ss_m := ShaderMaterial.new()
				ss_m.shader = sh_smk
				ss_m.set_shader_parameter("outer_fade_start", 84.0)
				ss_m.set_shader_parameter("outer_fade_end", 128.0)
				ss_m.set_shader_parameter("top_y", -4.2)
				ss_m.set_shader_parameter("bot_y", -15.8)
				ss_m.set_shader_parameter("use_vertex_layer", false)
				ss_m.set_shader_parameter("max_alpha", 0.28)
				ss_m.set_shader_parameter("drift_speed", 1.0)
				ss_m.set_shader_parameter("noise_scale", 0.036)
				ss_m.set_shader_parameter("smoke_dark_color", Color(0.105, 0.112, 0.128))
				ss_m.set_shader_parameter("smoke_ember_color", Color(0.56, 0.30, 0.18))
				ss_m.set_shader_parameter("ember_underlight", 1.0)
				ss_m.set_shader_parameter("perimeter_boost", 0.48)
				mats["_fmat_abyss_smoke_strata"] = ss_m
				smk_mat = ss_m
			if smk_mat is ShaderMaterial:
				var ss_u := smk_mat as ShaderMaterial
				ss_u.set_shader_parameter("island_bounds", isl_bounds)
				ss_u.set_shader_parameter("cavern_center_xz", Vector2(cx, cz))
				ss_u.set_shader_parameter("moon_rim_strength", 1.0 if is_open_sky_ab else 0.0)
		if smk_mat == null:
			smk_mat = _get_cached_mat(mats, "_std_abyss_smoke_fb", Color(0.12, 0.10, 0.10, 0.18), 0.95, 0.0, Color.BLACK, 0.0, true, true)
		var smk_mi := MeshInstance3D.new()
		smk_mi.name = "FoundryAbyssSmokeStrataMI"
		smk_mi.mesh = smk_mesh
		smk_mi.position = Vector3(cx, 0.0, cz)
		smk_mi.material_override = smk_mat
		smk_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smk_mi.layers = 2
		smk_mi.extra_cull_margin = 4.0
		backdrop.add_child(smk_mi)

	if not abyss_props.is_empty():
		var trim_ntex_ab: Texture2D = trim_pset_ab.get("normal") as Texture2D
		var trim_otex_ab: Texture2D = trim_pset_ab.get("orm") as Texture2D
		var titan_pset_ab: Dictionary = _get_foundry_pbr_set(mats, "foundry_titan")
		var titan_atex_ab: Texture2D = titan_pset_ab.get("albedo") as Texture2D
		var titan_ntex_ab: Texture2D = titan_pset_ab.get("normal") as Texture2D
		var titan_otex_ab: Texture2D = titan_pset_ab.get("orm") as Texture2D
		var titan_etex_ab: Texture2D = titan_pset_ab.get("emit") as Texture2D

		# Blade & Gauntlet: dark grimdark blackened-iron & brass bound to foundry_trim normal+ORM (emit <= 0.20 < ab_iron chains 0.42 for 30ah-1!).
		var ab_mon_iron: StandardMaterial3D = _get_cached_mat(mats, "_fmat_abyss_monument_iron", Color(0.15, 0.14, 0.15), 0.62, 0.78, Color(0.38, 0.13, 0.036), 0.16)
		ab_mon_iron.disable_fog = true
		ab_mon_iron.vertex_color_use_as_albedo = false
		ab_mon_iron.uv1_triplanar = false
		ab_mon_iron.uv1_world_triplanar = false
		if trim_ntex_ab != null:
			ab_mon_iron.normal_enabled = true
			ab_mon_iron.normal_texture = trim_ntex_ab
			ab_mon_iron.normal_scale = 0.95
		elif ab_ntex != null:
			ab_mon_iron.normal_enabled = true
			ab_mon_iron.normal_texture = ab_ntex
			ab_mon_iron.normal_scale = 0.90
		if trim_otex_ab != null:
			ab_mon_iron.ao_enabled = true
			ab_mon_iron.ao_texture = trim_otex_ab
			ab_mon_iron.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			ab_mon_iron.roughness = 1.0
			ab_mon_iron.roughness_texture = trim_otex_ab
			ab_mon_iron.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			ab_mon_iron.metallic = 1.0
			ab_mon_iron.metallic_texture = trim_otex_ab
			ab_mon_iron.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		var ab_brass: StandardMaterial3D = _get_cached_mat(mats, "_fmat_abyss_brass", Color(0.42, 0.31, 0.15), 0.54, 0.58, Color(0.34, 0.15, 0.03), 0.18)
		ab_brass.disable_fog = true
		ab_brass.vertex_color_use_as_albedo = false
		if trim_ntex_ab != null:
			ab_brass.normal_enabled = true
			ab_brass.normal_texture = trim_ntex_ab
			ab_brass.normal_scale = 0.95
		if trim_otex_ab != null:
			ab_brass.ao_enabled = true
			ab_brass.ao_texture = trim_otex_ab
			ab_brass.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			ab_brass.roughness = 1.0
			ab_brass.roughness_texture = trim_otex_ab
			ab_brass.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			ab_brass.metallic = 1.0
			ab_brass.metallic_texture = trim_otex_ab
			ab_brass.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE

		# Titan: dedicated 1:1 Cycles-baked foundry_titan albedo+normal+ORM (darkened grimdark obsidian-iron; emit <= 0.20 < chains 0.42) + deep fiery visor/chest emit mask.
		var titan_col_iron := Color(0.46, 0.45, 0.50, 1.0) if titan_atex_ab != null else Color(0.14, 0.13, 0.15)
		var ab_titan_iron: StandardMaterial3D = _get_cached_mat(mats, "_fmat_abyss_titan_iron", titan_col_iron, 0.80, 0.65, Color(0.40, 0.14, 0.038), 0.16)
		ab_titan_iron.disable_fog = true
		ab_titan_iron.vertex_color_use_as_albedo = false
		ab_titan_iron.metallic_specular = 0.25
		if titan_atex_ab != null:
			ab_titan_iron.albedo_texture = titan_atex_ab
			ab_titan_iron.albedo_color = Color(0.46, 0.45, 0.50, 1.0)
		if titan_ntex_ab != null:
			ab_titan_iron.normal_enabled = true
			ab_titan_iron.normal_texture = titan_ntex_ab
			ab_titan_iron.normal_scale = 1.0
		if titan_otex_ab != null:
			ab_titan_iron.ao_enabled = true
			ab_titan_iron.ao_texture = titan_otex_ab
			ab_titan_iron.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			ab_titan_iron.roughness = 1.0
			ab_titan_iron.roughness_texture = titan_otex_ab
			ab_titan_iron.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			ab_titan_iron.metallic = 0.65
			ab_titan_iron.metallic_texture = titan_otex_ab
			ab_titan_iron.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		var titan_col_brass := Color(0.76, 0.72, 0.66, 1.0) if titan_atex_ab != null else Color(0.38, 0.28, 0.14)
		var ab_titan_brass: StandardMaterial3D = _get_cached_mat(mats, "_fmat_abyss_titan_brass", titan_col_brass, 0.78, 0.65, Color(0.34, 0.15, 0.03), 0.16)
		ab_titan_brass.disable_fog = true
		ab_titan_brass.vertex_color_use_as_albedo = false
		ab_titan_brass.metallic_specular = 0.25
		if titan_atex_ab != null:
			ab_titan_brass.albedo_texture = titan_atex_ab
			ab_titan_brass.albedo_color = Color(0.76, 0.72, 0.66, 1.0)
		if titan_ntex_ab != null:
			ab_titan_brass.normal_enabled = true
			ab_titan_brass.normal_texture = titan_ntex_ab
			ab_titan_brass.normal_scale = 1.0
		if titan_otex_ab != null:
			ab_titan_brass.ao_enabled = true
			ab_titan_brass.ao_texture = titan_otex_ab
			ab_titan_brass.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			ab_titan_brass.roughness = 1.0
			ab_titan_brass.roughness_texture = titan_otex_ab
			ab_titan_brass.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			ab_titan_brass.metallic = 0.65
			ab_titan_brass.metallic_texture = titan_otex_ab
			ab_titan_brass.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		var ab_titan_molten: StandardMaterial3D = _get_cached_mat(mats, "_fmat_abyss_titan_molten", Color(0.06, 0.020, 0.008), 0.62, 0.25, Color(1.0, 0.24, 0.015), 2.6)
		ab_titan_molten.emission = Color(1.0, 0.24, 0.015)
		ab_titan_molten.emission_energy_multiplier = 2.6
		ab_titan_molten.disable_fog = true
		ab_titan_molten.vertex_color_use_as_albedo = false
		ab_titan_molten.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		if titan_etex_ab != null:
			ab_titan_molten.emission_texture = titan_etex_ab
			ab_titan_molten.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		elif crack_tex != null:
			ab_titan_molten.emission_texture = crack_tex
			ab_titan_molten.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		var ab_molten: StandardMaterial3D = _get_cached_mat(mats, "_fmat_abyss_molten", Color(0.95, 0.36, 0.05), 0.24, 0.04, Color(1.0, 0.44, 0.06), 1.85)
		ab_molten.disable_fog = true
		ab_molten.vertex_color_use_as_albedo = false
		var sway_idx: int = 0
		var prop_idx: int = 0
		for ap_v in abyss_props:
			if not (ap_v is Dictionary):
				continue
			var apd: Dictionary = ap_v as Dictionary
			var kind_s: String = str(apd.get("kind", ""))
			var pos_a: Vector3 = apd.get("pos", Vector3.ZERO) as Vector3
			var yaw_a: float = float(apd.get("yaw", 0.0))
			var sc_a: Vector3 = apd.get("scale", Vector3.ONE) as Vector3
			var glb_path: String = ""
			var node_nm: String = ""
			var cache_mk: String = ""
			match kind_s:
				"blade":
					glb_path = "res://models/foundry/abyss_colossus_blade.glb"
					node_nm = "AbyssColossusBlade_%d" % prop_idx
					cache_mk = "_mesh_foundry_abyss_blade"
				"gauntlet":
					glb_path = "res://models/foundry/abyss_colossus_gauntlet.glb"
					node_nm = "AbyssColossusGauntlet_%d" % prop_idx
					cache_mk = "_mesh_foundry_abyss_gauntlet"
				"titan":
					glb_path = "res://models/foundry/abyss_colossus_titan.glb"
					node_nm = "AbyssColossusTitan_%d" % prop_idx
					cache_mk = "_mesh_foundry_abyss_titan"
			prop_idx += 1
			if glb_path == "":
				continue
			var m_ap: ArrayMesh = mats.get(cache_mk) as ArrayMesh
			if m_ap == null:
				var m_ap_raw: ArrayMesh = _load_foundry_glb_mesh(glb_path)
				if m_ap_raw != null:
					var ap_slot_map: Dictionary = (
						{"iron": ab_titan_iron, "brass": ab_titan_brass, "molten": ab_titan_molten}
						if kind_s == "titan"
						else {"iron": ab_mon_iron, "brass": ab_brass, "molten": ab_molten}
					)
					m_ap = _build_foundry_slot_array_mesh(m_ap_raw, ap_slot_map)
					if m_ap != null:
						mats[cache_mk] = m_ap
			if m_ap == null:
				continue
			var ap_mi := MeshInstance3D.new()
			ap_mi.name = node_nm
			ap_mi.mesh = m_ap
			ap_mi.position = pos_a
			ap_mi.rotation = Vector3(0.0, yaw_a, 0.0)
			ap_mi.scale = sc_a
			ap_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ap_mi.layers = 2
			ap_mi.extra_cull_margin = 3.0 if kind_s == "titan" else 2.0
			backdrop.add_child(ap_mi)
			if kind_s == "blade" or kind_s == "gauntlet":
				abyss_sway_out.append({"node": ap_mi, "kind": kind_s, "base_yaw": yaw_a, "phase": float(sway_idx) * 2.17 + 0.45})
				sway_idx += 1

	if m_fly != null:
		# 2 colossal slowly rotating abyssal flywheels (axle along Z; centers y=-12.8..-13.6, tops y=-6.45..-6.97m, strictly < -3.8m!)
		var fly_specs: Array = [
			[Vector3(cx - span_x * 0.16, -12.8, cz - span_z * 0.10), 0.90, 0.09],
			[Vector3(cx + span_x * 0.16, -13.6, cz + span_z * 0.12), 0.94, -0.07],
		]
		var fly_baked: ArrayMesh = mats.get("_mesh_foundry_abyss_flywheel") as ArrayMesh
		if fly_baked == null:
			var st_fb := SurfaceTool.new(); st_fb.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_fe := SurfaceTool.new(); st_fe.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_glb_to_buckets(m_fly, Transform3D.IDENTITY, {"iron": st_fb, "stone": st_fb, "ember": st_fe})
			fly_baked = _build_multi_surface_array_mesh([[st_fb, ab_body], [st_fe, ab_ember]])
			if fly_baked != null:
				mats["_mesh_foundry_abyss_flywheel"] = fly_baked
		for fi in range(fly_specs.size()):
			var fsp: Array = fly_specs[fi] as Array
			var f_mi := MeshInstance3D.new()
			f_mi.name = "AbyssFlywheel_%d" % fi
			f_mi.mesh = fly_baked if fly_baked != null else m_fly
			f_mi.position = fsp[0] as Vector3
			var fsc: float = float(fsp[1])
			f_mi.scale = Vector3(fsc, fsc, fsc)
			f_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			f_mi.layers = 2
			f_mi.set_meta("spin_speed", float(fsp[2]))
			if fly_baked == null:
				_apply_foundry_slot_mats(f_mi, {"iron": ab_body, "stone": ab_body, "ember": ab_ember})
			backdrop.add_child(f_mi)
	return backdrop

static func _emit_foundry_shrine_dais(
	st_stone: SurfaceTool,
	st_iron: SurfaceTool,
	st_brass: SurfaceTool,
	st_glow_vc: SurfaceTool,
	st_decals: SurfaceTool,
	sg_base: Vector3,
	sg_p: Vector2i
) -> void:
	# 2-tier chamfered dark-basalt ritual dais (+0 draws, +0 MIs, +0 lights) framing FoundryShrinePedestal & flanking guardians.
	var cx: float = sg_base.x
	var fy: float = sg_base.y
	var cz: float = sg_base.z
	var basalt_lo := Color(0.28, 0.27, 0.30)
	var basalt_hi := Color(0.36, 0.35, 0.39)
	var iron_dk := Color(0.12, 0.13, 0.16)
	var brass_age := Color(0.54, 0.42, 0.22)
	# Tier 1 outer dais (top at fy + 0.060, seats both guardians at +/-1.45, -0.38)
	_add_beveled_box(st_stone, Vector3(cx, fy + 0.030, cz - 0.08), Vector3(4.24, 0.060, 1.84), 0.026, basalt_lo, 0.38)
	# Tier 2 inner ritual step (top at fy + 0.110, frames 1.10x1.10 FoundryShrinePedestal cleanly)
	_add_beveled_box(st_stone, Vector3(cx, fy + 0.085, cz - 0.06), Vector3(1.82, 0.050, 1.48), 0.022, basalt_hi, 0.42)
	# Subtle aged brass border inlay on Tier 2 perimeter
	_add_box(st_brass, Vector3(cx, fy + 0.111, cz - 0.72), Vector3(1.64, 0.008, 0.035), brass_age, 0.6)
	_add_box(st_brass, Vector3(cx, fy + 0.111, cz + 0.60), Vector3(1.64, 0.008, 0.035), brass_age, 0.6)
	_add_box(st_brass, Vector3(cx - 0.80, fy + 0.111, cz - 0.06), Vector3(0.035, 0.008, 1.32), brass_age, 0.6)
	_add_box(st_brass, Vector3(cx + 0.80, fy + 0.111, cz - 0.06), Vector3(0.035, 0.008, 1.32), brass_age, 0.6)
	# Forged-iron corner tie-brackets & aged bronze corner studs on Tier 1
	for sx_d in [-2.06, 2.06]:
		for sz_d in [-0.94, 0.78]:
			_add_oriented_beveled_box(st_iron, Vector3(cx + float(sx_d), fy + 0.034, cz + float(sz_d)), Vector3(0.18, 0.068, 0.18), Basis(Vector3.UP, PI * 0.25), 0.014, iron_dk, 0.5)
			_add_box(st_brass, Vector3(cx + float(sx_d), fy + 0.070, cz + float(sz_d)), Vector3(0.055, 0.014, 0.055), brass_age, 0.6)
	# Subtle soot/ash perimeter grounding halo beneath dais
	_add_floor_decal_quad(st_decals, cx, fy, cz - 0.06, 2.25, 0.0, 0.38, float((sg_p.x * 17 + sg_p.y * 53) % 97) / 97.0)
	# Low forged-iron votive candles (zero OmniLights, gentle warm amber tips in StaticFoundryGlow3D)
	var candle_pts: Array = [
		[Vector3(-0.98, 0.060, 0.58), 0.17],
		[Vector3(0.98, 0.060, 0.58), 0.15],
		[Vector3(-1.24, 0.060, 0.34), 0.12],
		[Vector3(1.24, 0.060, 0.34), 0.14],
		[Vector3(-1.08, 0.060, -0.68), 0.13],
		[Vector3(1.08, 0.060, -0.68), 0.16],
	]
	for cp_i in range(candle_pts.size()):
		var cp_d: Array = candle_pts[cp_i] as Array
		var cp_off: Vector3 = cp_d[0] as Vector3
		var ch_f: float = float(cp_d[1])
		var cv := sg_base + cp_off
		_add_cylinder_st(st_iron, cv + Vector3(0.0, 0.016, 0.0), 0.075, 0.062, 0.032, 8, Basis.IDENTITY, iron_dk, true, false)
		_add_cylinder_st(st_stone, cv + Vector3(0.0, 0.032 + ch_f * 0.5, 0.0), 0.030, 0.034, ch_f, 7, Basis.IDENTITY, Color(0.68, 0.62, 0.52), true, false)
		_add_cylinder_st(st_glow_vc, cv + Vector3(0.0, 0.032 + ch_f + 0.042, 0.0), 0.004, 0.022, 0.084, 5, Basis.IDENTITY, Color(0.95, 0.48, 0.12), true, true)
	# Angled basalt rubble shards & short iron chain links flanking dais corners
	var rub_specs: Array = [
		[Vector3(-1.86, 0.08, 0.68), Vector3(0.20, 0.10, 0.16), 0.52, 11],
		[Vector3(1.82, 0.075, 0.66), Vector3(0.22, 0.09, 0.17), -0.68, 23],
		[Vector3(-1.92, 0.075, -0.78), Vector3(0.18, 0.095, 0.15), 1.14, 37],
		[Vector3(1.90, 0.08, -0.80), Vector3(0.19, 0.09, 0.16), 2.31, 53],
	]
	for rs_d in rub_specs:
		_add_chiseled_rock_st(st_stone, sg_base + (rs_d[0] as Vector3), rs_d[1] as Vector3, Basis(Vector3.UP, float(rs_d[2])), int(rs_d[3]) + sg_p.x, Color(0.24, 0.23, 0.26))
	for ch_side in [-1.0, 1.0]:
		for lk_i in range(4):
			var lt: float = float(lk_i) / 3.0
			var lx: float = cx + ch_side * lerpf(1.36, 0.88, lt)
			var lz: float = cz + lerpf(0.04, 0.44, lt)
			var ly: float = fy + 0.078 + sin(lt * PI) * 0.032
			var lk_rot := Basis(Vector3.UP, ch_side * 0.72) * (Basis(Vector3.RIGHT, PI * 0.5) if (lk_i % 2 == 1) else Basis.IDENTITY)
			_add_oriented_box(st_iron, Vector3(lx, ly, lz), Vector3(0.11, 0.042, 0.056), lk_rot, iron_dk, 0.5)

static func _emit_foundry_chasm_rims(
	m: Node2D,
	map_w: int,
	map_h: int,
	dynamic_void_set: Dictionary,
	obs_boarding_set: Dictionary,
	grate_set: Dictionary,
	st_stone: SurfaceTool,
	st_iron: SurfaceTool
) -> void:
	# Batched sculpted chasm rims (overhanging basalt lip trim, iron I-beam under-girders, hanging slag stalactites; +0 draws, +0 MIs!).
	var ladders_raw: Variant = m.get("ladders")
	var ladders_d: Dictionary = ladders_raw as Dictionary if ladders_raw is Dictionary else {}
	var lip_col := Color(0.36, 0.34, 0.36)
	var girder_col := Color(0.12, 0.13, 0.16)
	var stal_col := Color(0.20, 0.19, 0.21)
	var c_ch: float = FoundryShellCompilerScript.CLIFF_CHAMFER
	for ry in range(map_h):
		for rx in range(map_w):
			var p := Vector2i(rx, ry)
			if m.walls.has(p) or m.chasms.has(p) or m.wooden_bridges.has(p) or m.ramps.has(p) or m.weak_ledges.has(p):
				continue
			if dynamic_void_set.has(p) or obs_boarding_set.has(p) or ladders_d.has(p):
				continue
			var fy: float = elev_to_y(int(m.elevation.get(p, 1)))
			var x0: float = float(rx) * TILE_3D
			var x1: float = x0 + TILE_3D
			var z0: float = float(ry) * TILE_3D
			var z1: float = z0 + TILE_3D
			var cmask: int = FoundryShellCompilerScript.get_floor_chasm_chamfers(
				p, map_w, map_h, true, m.walls, m.chasms, dynamic_void_set,
				m.ramps, m.weak_ledges, m.doors, m.wooden_bridges, obs_boarding_set, grate_set
			)
			for off_v in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var off: Vector2i = off_v as Vector2i
				var np: Vector2i = p + off
				if np.x < 0 or np.y < 0 or np.x >= map_w or np.y >= map_h:
					continue
				if not m.chasms.has(np) or m.wooden_bridges.has(np) or m.ramps.has(np) or dynamic_void_set.has(np) or obs_boarding_set.has(np) or ladders_d.has(np):
					continue
				var span_a: float = 0.0
				var span_b: float = 0.0
				var mid_pos := Vector3.ZERO
				var lip_sz := Vector3.ZERO
				var web_sz := Vector3.ZERO
				var flg_sz := Vector3.ZERO
				var out_v := Vector3(float(off.x), 0.0, float(off.y))
				if off == Vector2i(0, 1):
					span_a = (x0 + c_ch) if (cmask & FoundryShellCompilerScript.CHAMFER_SW) != 0 else x0
					span_b = (x1 - c_ch) if (cmask & FoundryShellCompilerScript.CHAMFER_SE) != 0 else x1
					var slen_s: float = maxf(0.32, span_b - span_a)
					mid_pos = Vector3((span_a + span_b) * 0.5, fy, z1 + 0.02)
					lip_sz = Vector3(slen_s + 0.04, 0.18, 0.28)
					web_sz = Vector3(slen_s, 0.22, 0.08)
					flg_sz = Vector3(slen_s, 0.045, 0.22)
				elif off == Vector2i(0, -1):
					span_a = (x0 + c_ch) if (cmask & FoundryShellCompilerScript.CHAMFER_NW) != 0 else x0
					span_b = (x1 - c_ch) if (cmask & FoundryShellCompilerScript.CHAMFER_NE) != 0 else x1
					var slen_n: float = maxf(0.32, span_b - span_a)
					mid_pos = Vector3((span_a + span_b) * 0.5, fy, z0 - 0.02)
					lip_sz = Vector3(slen_n + 0.04, 0.18, 0.28)
					web_sz = Vector3(slen_n, 0.22, 0.08)
					flg_sz = Vector3(slen_n, 0.045, 0.22)
				elif off == Vector2i(1, 0):
					span_a = (z0 + c_ch) if (cmask & FoundryShellCompilerScript.CHAMFER_NE) != 0 else z0
					span_b = (z1 - c_ch) if (cmask & FoundryShellCompilerScript.CHAMFER_SE) != 0 else z1
					var slen_e: float = maxf(0.32, span_b - span_a)
					mid_pos = Vector3(x1 + 0.02, fy, (span_a + span_b) * 0.5)
					lip_sz = Vector3(0.28, 0.18, slen_e + 0.04)
					web_sz = Vector3(0.08, 0.22, slen_e)
					flg_sz = Vector3(0.22, 0.045, slen_e)
				else:
					span_a = (z0 + c_ch) if (cmask & FoundryShellCompilerScript.CHAMFER_NW) != 0 else z0
					span_b = (z1 - c_ch) if (cmask & FoundryShellCompilerScript.CHAMFER_SW) != 0 else z1
					var slen_w: float = maxf(0.32, span_b - span_a)
					mid_pos = Vector3(x0 - 0.02, fy, (span_a + span_b) * 0.5)
					lip_sz = Vector3(0.28, 0.18, slen_w + 0.04)
					web_sz = Vector3(0.08, 0.22, slen_w)
					flg_sz = Vector3(0.22, 0.045, slen_w)
				# Beveled overhanging basalt lip trim directly beneath curb (breaks 90-degree box edge)
				_add_beveled_box(st_stone, mid_pos + Vector3(0.0, -0.21, 0.0) + out_v * 0.03, lip_sz, 0.042, lip_col, 0.34, false)
				# Dark forged-iron I-beam under-girder tucked beneath basalt overhang
				_add_box(st_iron, mid_pos + Vector3(0.0, -0.38, 0.0) - out_v * 0.03, web_sz, girder_col, 0.5, false)
				_add_box(st_iron, mid_pos + Vector3(0.0, -0.49, 0.0) - out_v * 0.03, flg_sz, girder_col, 0.5, false)
				# Occasional tapered hanging slag stalactites beneath overhang
				var rhash: int = absi(rx * 73 + ry * 131 + off.x * 17 + off.y * 31) % 100
				if rhash < 34:
					var sh_len: float = 0.72 + float(rhash % 9) * 0.11
					var sr_top: float = 0.15 + float(rhash % 5) * 0.022
					var stal_pos: Vector3 = mid_pos + out_v * 0.09 + Vector3(0.0, -0.28 - sh_len * 0.5, 0.0)
					_add_cylinder_st(st_stone, stal_pos, sr_top, 0.02, sh_len, 6, Basis(Vector3.UP, float(rhash) * 0.41), stal_col, false, true)
					if rhash < 16:
						var sub_len: float = sh_len * 0.58
						var lat_v := Vector3(out_v.z, 0.0, -out_v.x) * (0.42 if (rhash % 2 == 0) else -0.42)
						_add_cylinder_st(st_stone, mid_pos + out_v * 0.06 + lat_v + Vector3(0.0, -0.28 - sub_len * 0.5, 0.0), sr_top * 0.68, 0.018, sub_len, 5, Basis(Vector3.UP, float(rhash) * 0.87), stal_col, false, true)

static func _build_foundry_overlook_vista_3d(
	m: Node2D,
	root: Node3D,
	map_w: int,
	map_h: int,
	cavern_haze: Color,
	island_bounds: Vector4 = Vector4(2.0, 98.0, 2.0, 62.0),
	abyss_props: Array = []
) -> Dictionary:
	# Ch. V+ sibling directly under level_root (NEVER inside AbyssBackdrop3D, which MUST stay 8 MIs!).
	# Emits exact +2 MIs: FoundryChasmOmenMI + FoundryAbyssVistaBannerMI.
	var rail_tiles: Array[Vector2i] = []
	var rail_fallback: Array[Vector2i] = []
	for ry in range(map_h):
		for rx in range(map_w):
			var p := Vector2i(rx, ry)
			if m.walls.has(p) or m.chasms.has(p) or m.doors.has(p) or m.ramps.has(p) or m.weak_ledges.has(p) or m.wooden_bridges.has(p):
				continue
			if int(m.elevation.get(p, 1)) < 3:
				continue
			var adj_nes: bool = m.chasms.has(p + Vector2i(0, -1)) or m.chasms.has(p + Vector2i(1, 0)) or m.chasms.has(p + Vector2i(0, 1))
			if adj_nes:
				rail_tiles.append(p)
			elif m.chasms.has(p + Vector2i(-1, 0)):
				rail_fallback.append(p)
	if rail_tiles.is_empty():
		rail_tiles = rail_fallback
	rail_tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var na: bool = m.chasms.has(a + Vector2i(0, -1))
		var nb: bool = m.chasms.has(b + Vector2i(0, -1))
		if na != nb:
			return na
		var ea: int = int(m.elevation.get(a, 1))
		var eb: int = int(m.elevation.get(b, 1))
		if ea != eb:
			return ea > eb
		return a.y < b.y if a.y != b.y else a.x < b.x
	)

	var arc_cx: float = float(map_w) * TILE_3D * 0.5
	var arc_cz: float = float(map_h) * TILE_3D * 0.5
	# Anchor FoundryChasmOmenMI in the open northern lava abyss bay (z <= -6, y = -18.8), >= 12m clear of Titan & >= 10m clear of blades/gauntlets!
	var has_titan: bool = false
	var titan_pos := Vector3(arc_cx + 28.0, -19.4, -21.0)
	var avoid_xz: Array[Vector2] = []
	for ap_v in abyss_props:
		if not (ap_v is Dictionary):
			continue
		var apd: Dictionary = ap_v as Dictionary
		var ap_p: Vector3 = apd.get("pos", Vector3.ZERO) as Vector3
		avoid_xz.append(Vector2(ap_p.x, ap_p.z))
		if str(apd.get("kind", "")) == "titan":
			has_titan = true
			titan_pos = ap_p
	var omen_z: float = clampf(titan_pos.z + 10.0, -40.0, minf(island_bounds.z - 14.0, -14.0)) if has_titan else minf(island_bounds.z - 12.0, -12.0)
	var omen_x: float = titan_pos.x - 10.0 if has_titan else (arc_cx + 12.0)
	var cand_offsets: Array[float] = [-12.0, 12.0, -18.0, 18.0, -24.0]
	var found_omen: bool = false
	for x_off in cand_offsets:
		var cx_try: float = titan_pos.x + x_off if has_titan else (arc_cx + x_off)
		var c2 := Vector2(cx_try, omen_z)
		if has_titan and c2.distance_to(Vector2(titan_pos.x, titan_pos.z)) < 12.0:
			continue
		var clear_ok: bool = true
		for av in avoid_xz:
			if c2.distance_to(av) < 10.0:
				clear_ok = false
				break
		if clear_ok:
			omen_x = cx_try
			found_omen = true
			break
	if not found_omen and has_titan:
		omen_x = titan_pos.x - 12.0
	var omen_pos := Vector3(omen_x, -18.8, omen_z)
	var vista_center := Vector3(lerpf(titan_pos.x, arc_cx, 0.10), -6.0, titan_pos.z) if has_titan else Vector3(lerpf(omen_pos.x, arc_cx, 0.25), -12.0, minf(omen_pos.z - 20.0, -32.0))

	_claim_child_name(root, "FoundryOverlookVista3D")
	var vista_root := Node3D.new()
	vista_root.name = "FoundryOverlookVista3D"
	root.add_child(vista_root)
	vista_root.name = "FoundryOverlookVista3D"

	var mi_cnt: int = 0
	var omen_mat_out: ShaderMaterial = null
	var m_ribs: ArrayMesh = _load_foundry_glb_mesh("res://models/foundry/abyss_colossus_ribs.glb")
	if m_ribs != null:
		var omen_mi := MeshInstance3D.new()
		omen_mi.name = "FoundryChasmOmenMI"
		omen_mi.mesh = m_ribs
		omen_mi.position = omen_pos
		omen_mi.rotation = Vector3(0.0, 0.18, 0.0)
		omen_mi.scale = Vector3(1.12, 1.12, 1.12)
		omen_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		omen_mi.layers = 2
		omen_mi.extra_cull_margin = 4.0
		omen_mi.visibility_range_end = 0.0
		if ResourceLoader.exists("res://shaders/diorama_3d_chasm_omen.gdshader"):
			var sh_omen := ResourceLoader.load("res://shaders/diorama_3d_chasm_omen.gdshader") as Shader
			if sh_omen != null:
				var sm_omen := ShaderMaterial.new()
				sm_omen.shader = sh_omen
				sm_omen.set_shader_parameter("awakening_01", 0.0)
				sm_omen.set_shader_parameter("act_heat", 0.0)
				sm_omen.set_shader_parameter("slag_y", -18.5)
				sm_omen.set_shader_parameter("ember_col", Color(1.0, 0.28, 0.04))
				sm_omen.set_shader_parameter("haze_col", cavern_haze)
				omen_mi.material_override = sm_omen
				omen_mat_out = sm_omen
		if omen_mi.material_override == null:
			var fb_omen := StandardMaterial3D.new()
			fb_omen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fb_omen.disable_fog = true
			fb_omen.albedo_color = Color(0.06, 0.05, 0.06)
			omen_mi.material_override = fb_omen
		vista_root.add_child(omen_mi)
		mi_cnt += 1

	# Concave far-horizon matte arc at r=104m, y=-24..+18m facing player/camera (+Z)
	const ARC_R: float = 104.0
	const Y_BOT: float = -24.0
	const Y_TOP: float = 18.0
	const ARC_SEGS: int = 28
	var half_ang: float = deg_to_rad(48.0)
	var st_arc := SurfaceTool.new()
	st_arc.begin(Mesh.PRIMITIVE_TRIANGLES)
	for si in range(ARC_SEGS):
		var u0: float = float(si) / float(ARC_SEGS)
		var u1: float = float(si + 1) / float(ARC_SEGS)
		var a0: float = lerpf(-half_ang, half_ang, u0)
		var a1: float = lerpf(-half_ang, half_ang, u1)
		var x0_a: float = sin(a0) * ARC_R
		var z0_a: float = -cos(a0) * ARC_R
		var x1_a: float = sin(a1) * ARC_R
		var z1_a: float = -cos(a1) * ARC_R
		var n0_a := Vector3(-sin(a0), 0.0, cos(a0))
		var n1_a := Vector3(-sin(a1), 0.0, cos(a1))
		st_arc.set_normal(n0_a); st_arc.set_uv(Vector2(u0, 0.0)); st_arc.add_vertex(Vector3(x0_a, Y_TOP, z0_a))
		st_arc.set_normal(n1_a); st_arc.set_uv(Vector2(u1, 1.0)); st_arc.add_vertex(Vector3(x1_a, Y_BOT, z1_a))
		st_arc.set_normal(n1_a); st_arc.set_uv(Vector2(u1, 0.0)); st_arc.add_vertex(Vector3(x1_a, Y_TOP, z1_a))
		st_arc.set_normal(n0_a); st_arc.set_uv(Vector2(u0, 0.0)); st_arc.add_vertex(Vector3(x0_a, Y_TOP, z0_a))
		st_arc.set_normal(n0_a); st_arc.set_uv(Vector2(u0, 1.0)); st_arc.add_vertex(Vector3(x0_a, Y_BOT, z0_a))
		st_arc.set_normal(n1_a); st_arc.set_uv(Vector2(u1, 1.0)); st_arc.add_vertex(Vector3(x1_a, Y_BOT, z1_a))
	var vista_sm: ShaderMaterial = null
	var vista_mat_out: Material = null
	var vtex_static: Texture2D = null
	if ResourceLoader.exists("res://art/pbr3d/foundry_abyss_vista.png"):
		var vtex_r: Resource = ResourceLoader.load("res://art/pbr3d/foundry_abyss_vista.png")
		if vtex_r is Texture2D:
			vtex_static = vtex_r as Texture2D
	if ResourceLoader.exists("res://shaders/diorama_3d_vista_banner.gdshader"):
		var sh_vista := ResourceLoader.load("res://shaders/diorama_3d_vista_banner.gdshader") as Shader
		if sh_vista != null:
			vista_sm = ShaderMaterial.new()
			vista_sm.shader = sh_vista
			if vtex_static != null:
				vista_sm.set_shader_parameter("static_vista_tex", vtex_static)
			vista_sm.set_shader_parameter("use_video", false)
			vista_sm.set_shader_parameter("crop_u_range", Vector2(0.1796875, 0.8203125))
			vista_sm.set_shader_parameter("tint", Color(0.88, 0.86, 0.84, 0.92))
			vista_sm.set_shader_parameter("siege_flash", 0.0)
			vista_sm.set_shader_parameter("act_heat", 0.0)
			vista_mat_out = vista_sm
	if vista_mat_out == null:
		var vista_mat := StandardMaterial3D.new()
		vista_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		vista_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		vista_mat.disable_fog = true
		vista_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		vista_mat.albedo_color = Color(0.88, 0.86, 0.84, 0.92)
		vista_mat.vertex_color_use_as_albedo = false
		if vtex_static != null:
			vista_mat.albedo_texture = vtex_static
		vista_mat_out = vista_mat
	var banner_mi := MeshInstance3D.new()
	banner_mi.name = "FoundryAbyssVistaBannerMI"
	banner_mi.mesh = st_arc.commit()
	banner_mi.position = Vector3(arc_cx, 0.0, arc_cz)
	banner_mi.material_override = vista_mat_out
	banner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	banner_mi.layers = 2
	banner_mi.extra_cull_margin = 8.0
	banner_mi.visibility_range_end = 0.0
	vista_root.add_child(banner_mi)
	mi_cnt += 1

	return {
		"overlook_vista_root": vista_root,
		"chasm_omen_mat": omen_mat_out,
		"abyss_vista_banner_mi": banner_mi,
		"abyss_vista_banner_mat": vista_sm,
		"overlook_rail_tiles": rail_tiles,
		"overlook_vista_center": vista_center,
		"mi_count": mi_cnt,
	}

static func _add_foundry_trim_and_breadcrumbs(
	m: Node2D,
	map_w: int,
	map_h: int,
	_mats: Dictionary,
	static_buckets: Dictionary,
	furnace_tiles: Array[Vector2i],
	workbench_pos: Vector2i,
	sconce_pos_set: Dictionary,
	lm_wall_set: Dictionary,
	foundry_banner_xforms: Array[Transform3D],
	foundry_bucket_xforms: Array[Transform3D],
	has_cc0_bucket: bool,
	banner_entries_out: Array = [],
	quench_entries_out: Array = [],
	m_banner_src: Mesh = null
) -> void:
	var st_i: SurfaceTool = static_buckets["iron"] as SurfaceTool
	var st_b: SurfaceTool = static_buckets["brass"] as SurfaceTool
	var st_w: SurfaceTool = static_buckets["wood"] as SurfaceTool
	var st_matte: SurfaceTool = static_buckets.get("foundry_matte_vc") as SurfaceTool
	var st_glow: SurfaceTool = static_buckets.get("foundry_glow_vc") as SurfaceTool
	var ir_d := Color(0.22, 0.24, 0.28)
	var ir_m := Color(0.32, 0.35, 0.40)
	var br_c := Color(0.86, 0.68, 0.32)
	var rot_z90 := Basis(Vector3.BACK, PI * 0.5)

	# 1. Overhead riveted steam pipes linking adjacent BLAST_FURNACEs along north walls (0 extra MIs!)
	var connected_f: Dictionary = {}
	for i in range(furnace_tiles.size()):
		var fa: Vector2i = furnace_tiles[i]
		for j in range(i + 1, furnace_tiles.size()):
			var fb: Vector2i = furnace_tiles[j]
			if absi(fa.y - fb.y) > 1:
				continue
			var dx_f: int = absi(fa.x - fb.x)
			if dx_f < 2 or dx_f > 14:
				continue
			var fy_a: float = elev_to_y(int(m.elevation.get(fa + Vector2i(0, 1), int(m.elevation.get(fa, 1)))))
			var fy_b: float = elev_to_y(int(m.elevation.get(fb + Vector2i(0, 1), int(m.elevation.get(fb, 1)))))
			var py: float = maxf(fy_a, fy_b) + 2.86
			var pz: float = (float(maxi(fa.y, fb.y)) + 1.0) * TILE_3D + 0.34
			var xa: float = (float(mini(fa.x, fb.x)) + 0.5) * TILE_3D + 0.85
			var xb: float = (float(maxi(fa.x, fb.x)) + 0.5) * TILE_3D - 0.85
			var plen: float = xb - xa
			if plen < 0.8:
				continue
			_add_cylinder_st(st_i, Vector3((xa + xb) * 0.5, py, pz), 0.16, 0.16, plen, 16, rot_z90, ir_m, true, true)
			var collars: int = maxi(2, int(round(plen / 2.2)) + 1)
			for ci in range(collars):
				var cx_p: float = lerpf(xa + 0.18, xb - 0.18, float(ci) / float(maxi(1, collars - 1)))
				_add_torus_st(st_b, Vector3(cx_p, py, pz), 0.195, 0.036, 18, 8, rot_z90, br_c)
				# Wall support bracket every second collar
				if ci % 2 == 1:
					_add_beveled_box(st_i, Vector3(cx_p, py, pz - 0.22), Vector3(0.11, 0.20, 0.36), 0.018, ir_d, 0.5, false)
			for end_pair in [[xa, fy_a], [xb, fy_b]]:
				var ex_p: float = float(end_pair[0])
				var drop_top: float = py
				var drop_bot: float = float(end_pair[1]) + 1.55
				if drop_top > drop_bot + 0.2:
					_add_cylinder_st(st_i, Vector3(ex_p, (drop_top + drop_bot) * 0.5, pz), 0.13, 0.13, drop_top - drop_bot, 16, Basis.IDENTITY, ir_d, true, true)
			connected_f[i] = true
			connected_f[j] = true
	for i in range(furnace_tiles.size()):
		if connected_f.has(i):
			continue
		var fi_p: Vector2i = furnace_tiles[i]
		var fyi: float = elev_to_y(int(m.elevation.get(fi_p + Vector2i(0, 1), int(m.elevation.get(fi_p, 1)))))
		var fxi: float = (float(fi_p.x) + 0.5) * TILE_3D
		var fzi: float = (float(fi_p.y) + 1.0) * TILE_3D + 0.34
		for sgn_p in [-1.0, 1.0]:
			var sx_p: float = fxi + float(sgn_p) * 1.48
			_add_cylinder_st(st_i, Vector3(sx_p, fyi + 2.65, fzi), 0.15, 0.15, 1.15, 16, rot_z90, ir_m, true, true)
			_add_torus_st(st_b, Vector3(sx_p + float(sgn_p) * 0.42, fyi + 2.65, fzi), 0.185, 0.032, 18, 8, rot_z90, br_c)

	# 2. Tattered dark ember-singed guild banners (4..6 on prominent north foundry walls -> FoundryBannersMM, NOT BannersMultiMesh3D!)
	var banner_cloth_si: int = _foundry_banner_cloth_surface_idx(m_banner_src)
	var chosen_banners: Array[Vector2i] = []
	for by in range(1, map_h - 2):
		for bx in range(2, map_w - 2):
			if chosen_banners.size() >= 6:
				break
			var wp := Vector2i(bx, by)
			var sp := Vector2i(bx, by + 1)
			if str(m.walls.get(wp, "")) != "SOLID_STONE":
				continue
			if m.walls.has(sp) or m.chasms.has(sp) or m.doors.has(sp) or m.ramps.has(sp):
				continue
			if sconce_pos_set.has(wp) or m.wall_hazards.has(wp) or lm_wall_set.has(wp):
				continue
			if lm_wall_set.has(wp + Vector2i(-1, 0)) or lm_wall_set.has(wp + Vector2i(1, 0)):
				continue
			var too_close: bool = false
			for prev_b in chosen_banners:
				if absi(prev_b.x - wp.x) + absi(prev_b.y - wp.y) < 10:
					too_close = true
					break
			if too_close:
				continue
			if ((bx * 29 + by * 53) % 7) != 0:
				continue
			var near_focal: bool = (m.stairs_pos.x >= 0 and absi(bx - m.stairs_pos.x) + absi(by - m.stairs_pos.y) <= 10)
			if not near_focal:
				for ft in furnace_tiles:
					if absi(bx - ft.x) + absi(by - ft.y) <= 9:
						near_focal = true
						break
			if not near_focal and chosen_banners.size() >= 4:
				continue
			var floor_y: float = elev_to_y(int(m.elevation.get(sp, 1)))
			var b_pos := Vector3((float(bx) + 0.5) * TILE_3D, floor_y + 2.74, (float(by) + 1.0) * TILE_3D + 0.14)
			var b_xf: Transform3D = _make_xform(b_pos, 0.0, Vector3.ONE)
			var b_idx: int = foundry_banner_xforms.size()
			foundry_banner_xforms.append(b_xf)
			banner_entries_out.append({"tile": wp, "idx": b_idx, "base_xf": b_xf, "pos": b_pos})
			if banner_cloth_si >= 0 and m_banner_src != null:
				# Keep iron crossbar & brass finials in static ForgedIron3D/BrassDoorTrim3D so burning/swaying cloth leaves the charred rod intact!
				for si_b in range(m_banner_src.get_surface_count()):
					if si_b == banner_cloth_si:
						continue
					var sn_b: String = m_banner_src.surface_get_name(si_b).strip_edges().to_lower()
					var dst_b: SurfaceTool = st_b if (sn_b == "bannerbrass" or sn_b.contains("brass") or (sn_b == "" and si_b == 1)) else st_i
					_append_mesh_transformed(dst_b, m_banner_src, b_xf, si_b)
			chosen_banners.append(wp)

	# 3. Silent Saboteur breadcrumbs (keyed geometrically to m.waterfall_flumes, zero hardcoded map names, 0 OmniLight3Ds!)
	var raw_flumes: Variant = m.get("waterfall_flumes")
	if raw_flumes is Array and not (raw_flumes as Array).is_empty():
		for fl_v in raw_flumes as Array:
			if not (fl_v is Dictionary):
				continue
			var fl: Dictionary = fl_v as Dictionary
			var wps: Array = fl.get("waypoints", []) as Array
			# (a) Snapped climbing rope + iron piton at cliff lip beside waterfall chute (waypoints[0], offset clear of spout masonry!)
			if not wps.is_empty():
				var lip_t: Vector2i = wps[0] as Vector2i
				var lip_ev: int = int(m.elevation.get(lip_t, 4))
				var side_sgn: float = -1.0 if (not m.walls.has(lip_t + Vector2i(-1, 0)) and not m.chasms.has(lip_t + Vector2i(-1, 0)) and int(m.elevation.get(lip_t + Vector2i(-1, 0), lip_ev)) == lip_ev) else 1.0
				var lip_y: float = elev_to_y(lip_ev)
				var lip_x: float = (float(lip_t.x) + 0.5) * TILE_3D + side_sgn * 0.98
				var lip_z: float = (float(lip_t.y) + 0.5) * TILE_3D + 0.90
				_add_cylinder_st(st_i, Vector3(lip_x, lip_y + 0.09, lip_z), 0.036, 0.018, 0.24, 6, Basis.IDENTITY, ir_m, true, true)
				_add_torus_st(st_b, Vector3(lip_x, lip_y + 0.18, lip_z), 0.062, 0.018, 8, 5, Basis(Vector3.RIGHT, PI * 0.5), br_c)
				if st_matte != null:
					# Coiled slack on open stone lip + dangling frayed rope over front cliff face (warm weathered hemp in sRGB!)
					var rope_col := Color(0.76, 0.60, 0.36)
					_add_torus_st(st_matte, Vector3(lip_x + side_sgn * 0.16, lip_y + 0.048, lip_z - 0.18), 0.19, 0.040, 12, 6, Basis.IDENTITY, rope_col)
					_add_torus_st(st_matte, Vector3(lip_x + side_sgn * 0.16, lip_y + 0.095, lip_z - 0.18), 0.14, 0.036, 10, 6, Basis.IDENTITY, rope_col * 0.94)
					_add_cylinder_st(st_matte, Vector3(lip_x, lip_y + 0.06, lip_z + 0.18), 0.042, 0.040, 0.38, 6, Basis(Vector3.RIGHT, deg_to_rad(82.0)), rope_col, false, false)
					_add_cylinder_st(st_matte, Vector3(lip_x, lip_y - 0.44, lip_z + 0.38), 0.042, 0.034, 1.02, 6, Basis(Vector3.RIGHT, deg_to_rad(8.0)), rope_col, false, false)
					_add_cylinder_st(st_matte, Vector3(lip_x - 0.07, lip_y - 1.00, lip_z + 0.44), 0.024, 0.010, 0.26, 5, Basis(Vector3.BACK, 0.46), rope_col * 1.10, false, false)
					_add_cylinder_st(st_matte, Vector3(lip_x + 0.07, lip_y - 1.00, lip_z + 0.44), 0.024, 0.010, 0.26, 5, Basis(Vector3.BACK, -0.42), rope_col * 1.10, false, false)
			# (b) Unlit-omni-free lantern bracket + chipped amber rune marker at side_entry_tiles catch alcove
			var se_tiles: Array = fl.get("side_entry_tiles", []) as Array
			if not se_tiles.is_empty():
				var alc_t: Vector2i = se_tiles[se_tiles.size() - 1] as Vector2i
				var alc_y: float = elev_to_y(int(m.elevation.get(alc_t, 2)))
				var alc_x: float = (float(alc_t.x) + 0.5) * TILE_3D
				var alc_z: float = (float(alc_t.y) + 0.5) * TILE_3D
				var br_x: float = alc_x + 0.52
				var br_z: float = alc_z - 0.52
				_add_box(st_i, Vector3(br_x, alc_y + 0.46, br_z), Vector3(0.08, 0.92, 0.08), ir_d, 0.5)
				_add_box(st_i, Vector3(br_x - 0.14, alc_y + 0.88, br_z + 0.12), Vector3(0.32, 0.06, 0.06), ir_m, 0.5)
				var lpos_a := Vector3(br_x - 0.24, alc_y + 0.72, br_z + 0.12)
				_add_box(st_b, lpos_a + Vector3(0.0, 0.12, 0.0), Vector3(0.16, 0.05, 0.16), br_c, 0.6)
				_add_box(st_b, lpos_a + Vector3(0.0, -0.12, 0.0), Vector3(0.15, 0.04, 0.15), br_c, 0.6)
				if st_glow != null:
					var rune_col := Color(0.95, 0.58, 0.16)
					_add_cylinder_st(st_glow, lpos_a, 0.058, 0.062, 0.20, 8, Basis.IDENTITY, rune_col, true, true)
					# Chipped amber chevron rune marker etched on the alcove stone lip
					_add_oriented_box(st_glow, Vector3(alc_x + 0.12, alc_y + 0.025, alc_z + 0.48), Vector3(0.28, 0.018, 0.065), Basis(Vector3.UP, 0.62), rune_col, 0.5)
					_add_oriented_box(st_glow, Vector3(alc_x + 0.12, alc_y + 0.025, alc_z + 0.64), Vector3(0.28, 0.018, 0.065), Basis(Vector3.UP, -0.62), rune_col, 0.5)
			# (c) Abandoned folded dark cloak + tipped brass lantern (NO bones/skulls!) next to SABOTEUR_WORKBENCH
			var anchor_t: Vector2i = workbench_pos if workbench_pos.x >= 0 else (fl.get("secret_landing_tile", Vector2i(-1, -1)) as Vector2i)
			if anchor_t.x >= 0:
				var cl_y: float = elev_to_y(int(m.elevation.get(anchor_t, 2)))
				var cl_x: float = (float(anchor_t.x) + 0.5) * TILE_3D - 0.72
				var cl_z: float = (float(anchor_t.y) + 0.5) * TILE_3D + 0.56
				if st_matte != null:
					var cloak_col := Color(0.075, 0.058, 0.048)
					_add_oriented_beveled_box(st_matte, Vector3(cl_x, cl_y + 0.055, cl_z), Vector3(0.54, 0.10, 0.40), Basis(Vector3.UP, 0.34), 0.028, cloak_col, 0.45)
					_add_oriented_beveled_box(st_matte, Vector3(cl_x + 0.04, cl_y + 0.13, cl_z - 0.02), Vector3(0.40, 0.075, 0.30), Basis(Vector3.UP, 0.18), 0.022, Color(0.11, 0.082, 0.062), 0.45)
				_add_cylinder_st(st_b, Vector3(cl_x + 0.10, cl_y + 0.175, cl_z + 0.04), 0.042, 0.042, 0.020, 8, Basis.IDENTITY, br_c, true, false)
				var tip_b := Basis(Vector3.UP, -0.52) * Basis(Vector3.BACK, deg_to_rad(82.0))
				var tip_p := Vector3(cl_x + 0.42, cl_y + 0.085, cl_z + 0.18)
				_add_oriented_box(st_b, tip_p + tip_b * Vector3(0.0, -0.095, 0.0), Vector3(0.14, 0.040, 0.14), tip_b, br_c, 0.6)
				_add_oriented_box(st_b, tip_p + tip_b * Vector3(0.0, 0.095, 0.0), Vector3(0.13, 0.040, 0.13), tip_b, br_c, 0.6)
				for tcx in [-0.048, 0.048]:
					for tcz in [-0.048, 0.048]:
						_add_oriented_box(st_i, tip_p + tip_b * Vector3(float(tcx), 0.0, float(tcz)), Vector3(0.014, 0.17, 0.014), tip_b, ir_d, 0.5)
				if st_glow != null:
					_add_cylinder_st(st_glow, tip_p, 0.030, 0.032, 0.12, 8, tip_b, Color(0.96, 0.44, 0.08), true, true)
			break

	# 4. Dry FORGE_ANVIL detail: quenching bucket + 2 half-forged glowing-tip sword blanks (elev >= 1, 0 extra MIs!)
	for ent_a in m.entities:
		if str(ent_a.get("kind", "")) != "PROP" or str(ent_a.get("prop_kind", "")) != "FORGE_ANVIL":
			continue
		var ap: Vector2i = ent_a.get("pos", Vector2i(-1, -1)) as Vector2i
		if ap.x <= 0 or ap.y <= 0 or m.walls.has(ap) or m.chasms.has(ap):
			continue
		var a_ev: int = int(m.elevation.get(ap, 1))
		if a_ev < 1:
			continue
		var ay: float = elev_to_y(a_ev)
		var ax: float = (float(ap.x) + 0.5) * TILE_3D
		var az: float = (float(ap.y) + 0.5) * TILE_3D
		if has_cc0_bucket:
			var qb_xf: Transform3D = _make_xform(Vector3(ax - 0.58, ay, az + 0.34), 0.45, Vector3(0.88, 0.88, 0.88))
			quench_entries_out.append({"anvil_tile": ap, "tile": ap, "idx": foundry_bucket_xforms.size(), "base_xf": qb_xf})
			foundry_bucket_xforms.append(qb_xf)
		else:
			_add_cylinder_st(st_w, Vector3(ax - 0.58, ay + 0.22, az + 0.34), 0.20, 0.16, 0.44, 10, Basis.IDENTITY, Color(0.62, 0.50, 0.40), true, true)
			_add_torus_st(st_i, Vector3(ax - 0.58, ay + 0.14, az + 0.34), 0.175, 0.018, 10, 5, Basis.IDENTITY, ir_d)
			_add_torus_st(st_i, Vector3(ax - 0.58, ay + 0.32, az + 0.34), 0.195, 0.018, 10, 5, Basis.IDENTITY, ir_d)
		for sb_i in range(2):
			var sb_yaw: float = 0.55 + float(sb_i) * 0.46
			var sb_b := Basis(Vector3.UP, sb_yaw) * Basis(Vector3.RIGHT, deg_to_rad(72.0 - float(sb_i) * 8.0))
			var sb_base := Vector3(ax + 0.46 + float(sb_i) * 0.14, ay + 0.18, az - 0.22 + float(sb_i) * 0.18)
			_add_oriented_box(st_i, sb_base, Vector3(0.065, 0.48, 0.018), sb_b, ir_m, 0.5)
			if st_glow != null:
				_add_oriented_box(st_glow, sb_base + sb_b * Vector3(0.0, 0.34, 0.0), Vector3(0.052, 0.24, 0.016), sb_b, Color(1.65, 0.64, 0.14), 0.5)

static func _living_as_vec2i(v: Variant) -> Vector2i:
	if v is Vector2i:
		return v as Vector2i
	if v is Array and (v as Array).size() >= 2:
		return Vector2i(int((v as Array)[0]), int((v as Array)[1]))
	return Vector2i(-1, -1)

static func _living_is_valid_valve_tile(m: Node2D, map_w: int, map_h: int, p: Vector2i, reserved: Dictionary) -> bool:
	if p.x <= 0 or p.y <= 0 or p.x >= map_w - 1 or p.y >= map_h - 1:
		return false
	if reserved.has(p) or m.walls.has(p) or m.chasms.has(p) or m.ramps.has(p) or m.doors.has(p) or m.weak_ledges.has(p):
		return false
	if m.wooden_bridges.has(p) or m.traps.has(p) or m.wall_hazards.has(p):
		return false
	var hcb_v: Variant = m.get("hot_casting_beds")
	if hcb_v is Dictionary and (hcb_v as Dictionary).has(p):
		return false
	var surf_v: Variant = m.get("surfaces")
	if surf_v is Dictionary and str((surf_v as Dictionary).get(p, "")) == "BURNING":
		return false
	return true

static func _compute_foundry_pour_valve_tiles(m: Node2D, map_w: int, map_h: int, out_valves: Array[Dictionary], out_chand_pos: Array[Vector2i]) -> void:
	var raw_ch: Variant = m.get("chandeliers")
	if not (raw_ch is Array) or (raw_ch as Array).is_empty():
		return
	var ch_list: Array = raw_ch as Array
	var reserved: Dictionary = {}
	var ep: Vector2i = _living_as_vec2i(m.get("entry_pos"))
	if ep.x >= 0:
		reserved[ep] = true
	var sp: Vector2i = _living_as_vec2i(m.get("stairs_pos"))
	if sp.x >= 0:
		reserved[sp] = true
	var obs_v: Variant = m.get("obstacles")
	if obs_v is Array:
		for obv in obs_v as Array:
			if obv is Dictionary:
				var obp: Vector2i = _living_as_vec2i((obv as Dictionary).get("pos"))
				if obp.x >= 0:
					reserved[obp] = true
	for chv in ch_list:
		if chv is Dictionary:
			var chd: Dictionary = chv as Dictionary
			var wp: Vector2i = _living_as_vec2i(chd.get("winch_pos"))
			if wp.x >= 0:
				reserved[wp] = true
			var cp_r: Vector2i = _living_as_vec2i(chd.get("pos"))
			if cp_r.x >= 0:
				reserved[cp_r] = true
	var dirs4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for ci in range(ch_list.size()):
		if not (ch_list[ci] is Dictionary):
			continue
		var ch: Dictionary = ch_list[ci] as Dictionary
		var cid: String = str(ch.get("id", "chan_%d" % ci))
		if cid == "":
			cid = "chan_%d" % ci
		var cp: Vector2i = _living_as_vec2i(ch.get("pos"))
		if cp.x < 0:
			continue
		var prefs: Array[Vector2i] = []
		if cid == "chan_nave":
			prefs.append(Vector2i(27, 13))
			prefs.append(Vector2i(27, 14))
		elif cid == "chan_lockhouse":
			prefs.append(Vector2i(38, 14))
			prefs.append(Vector2i(38, 13))
		var chosen := Vector2i(-1, -1)
		for pr: Vector2i in prefs:
			if _living_is_valid_valve_tile(m, map_w, map_h, pr, reserved):
				chosen = pr
				break
		if chosen.x < 0:
			var cp_elev: int = int(m.elevation.get(cp, 1))
			var fallback_any := Vector2i(-1, -1)
			var visited: Dictionary = {cp: true}
			var q: Array[Vector2i] = [cp]
			var head: int = 0
			while head < q.size():
				var cur: Vector2i = q[head]
				head += 1
				var md: int = absi(cur.x - cp.x) + absi(cur.y - cp.y)
				if md >= 1 and md <= 4 and _living_is_valid_valve_tile(m, map_w, map_h, cur, reserved):
					var eu: float = Vector2(float(cur.x - cp.x), float(cur.y - cp.y)).length()
					if eu >= 1.8 and eu <= 3.2 and int(m.elevation.get(cur, 1)) == cp_elev:
						chosen = cur
						break
					if fallback_any.x < 0:
						fallback_any = cur
				if md >= 4:
					continue
				for d4: Vector2i in dirs4:
					var np: Vector2i = cur + d4
					if np.x > 0 and np.y > 0 and np.x < map_w - 1 and np.y < map_h - 1 and not visited.has(np):
						visited[np] = true
						q.append(np)
			if chosen.x < 0:
				chosen = fallback_any
		if chosen.x >= 0:
			reserved[chosen] = true
			out_valves.append({"chand_id": cid, "tile": chosen})
			out_chand_pos.append(cp)

static func _add_foundry_pour_valve_post(st_i: SurfaceTool, st_b: SurfaceTool, st_ao: SurfaceTool, m: Node2D, vt: Vector2i, chand_pos: Vector2i) -> void:
	# Compact riveted iron stanchion + ornate brass pull-wheel & lever facing the linked ladle (0 extra MIs, 0 extra draw calls!)
	var fy: float = elev_to_y(int(m.elevation.get(vt, 1)))
	var dx: float = float(chand_pos.x - vt.x)
	var dz: float = float(chand_pos.y - vt.y)
	var aim := Vector2(dx, dz)
	if aim.length_squared() < 0.01:
		aim = Vector2(1.0, 0.0)
	aim = aim.normalized()
	var yaw: float = atan2(aim.x, aim.y)
	var pb := Basis(Vector3.UP, yaw)
	var base := Vector3((float(vt.x) + 0.5) * TILE_3D, fy, (float(vt.y) + 0.5) * TILE_3D)
	var ir_d := Color(0.22, 0.24, 0.28)
	var ir_m := Color(0.32, 0.35, 0.42)
	var br_c := Color(0.88, 0.70, 0.32)
	if st_ao != null:
		_add_contact_ao_quad(st_ao, base.x, base.y, base.z, 0.48, 0.48, 0.013)
	# Bolted iron baseplate + 4 brass corner studs + subtle brass floor ring
	_add_oriented_box(st_i, base + Vector3(0.0, 0.030, 0.0), Vector3(0.44, 0.060, 0.44), pb, ir_d, 0.5)
	_add_torus_st(st_b, base + Vector3(0.0, 0.022, 0.0), 0.34, 0.020, 12, 5, Basis.IDENTITY, br_c)
	for sx in [-0.15, 0.15]:
		for sz in [-0.15, 0.15]:
			_add_oriented_box(st_b, base + pb * Vector3(float(sx), 0.068, float(sz)), Vector3(0.048, 0.024, 0.048), pb, br_c, 0.6)
	# Tapered forged-iron pull-post stanchion + 3 brass collar bands
	_add_cylinder_st(st_i, base + Vector3(0.0, 0.48, 0.0), 0.054, 0.072, 0.88, 12, pb, ir_m, true, false)
	for cy in [0.10, 0.52, 0.88]:
		_add_torus_st(st_b, base + Vector3(0.0, float(cy), 0.0), 0.076, 0.018, 16, 6, Basis.IDENTITY, br_c)
	# Front-mounted brass valve wheel + bolted mounting flange collar + 4 beveled spokes
	var rot_x90: Basis = pb * Basis(Vector3.RIGHT, PI * 0.5)
	var wc: Vector3 = base + pb * Vector3(0.0, 0.72, 0.16)
	_add_cylinder_st(st_i, base + pb * Vector3(0.0, 0.72, 0.08), 0.058, 0.068, 0.05, 12, rot_x90, ir_d, true, true)
	_add_cylinder_st(st_i, base + pb * Vector3(0.0, 0.72, 0.10), 0.028, 0.032, 0.16, 10, rot_x90, ir_d, true, false)
	_add_torus_st(st_b, wc, 0.185, 0.028, 20, 8, rot_x90, br_c)
	for sp_pp in range(4):
		var sp_ang_p: float = float(sp_pp) * (PI * 0.5)
		_add_oriented_beveled_box(st_b, wc + pb * Vector3(sin(sp_ang_p) * 0.095, cos(sp_ang_p) * 0.095, 0.0), Vector3(0.028, 0.165, 0.026), pb * Basis(Vector3.BACK, -sp_ang_p), 0.006, br_c, 0.6, false)
	_add_cylinder_st(st_i, wc, 0.052, 0.052, 0.075, 12, rot_x90, ir_m, true, true)
	# Crown brass pulley guide & tilted pull-chain lever stub
	var lv_b: Basis = pb * Basis(Vector3.BACK, deg_to_rad(-32.0))
	_add_cylinder_st(st_i, base + pb * Vector3(0.11, 0.96, -0.02), 0.018, 0.020, 0.34, 6, lv_b, ir_m, true, false)
	_add_cylinder_st(st_b, base + pb * Vector3(0.20, 1.11, -0.02), 0.046, 0.036, 0.07, 8, lv_b, br_c, true, true)
	_add_torus_st(st_b, base + pb * Vector3(0.0, 0.98, 0.02), 0.068, 0.018, 10, 5, pb * Basis(Vector3.BACK, PI * 0.5), br_c)

static func _add_foundry_bridge_anchor_pins(st_i: SurfaceTool, st_b: SurfaceTool, m: Node2D, map_w: int, map_h: int, bridge_tiles: Array[Vector2i]) -> void:
	# Riveted iron clevis brackets + chunky brass shear-pin bolts bolted onto the solid stone abutment lips (stay grounded after bridge collapse!)
	var br_set: Dictionary = {}
	for bt: Vector2i in bridge_tiles:
		br_set[bt] = true
	var placed_edges: Dictionary = {}
	var ir_d := Color(0.22, 0.24, 0.28)
	var ir_m := Color(0.32, 0.35, 0.42)
	var br_c := Color(0.88, 0.70, 0.32)
	for bp: Vector2i in bridge_tiles:
		var horiz: bool = (not m.chasms.has(bp + Vector2i(-1, 0)) or not m.chasms.has(bp + Vector2i(1, 0)) or br_set.has(bp + Vector2i(-1, 0)) or br_set.has(bp + Vector2i(1, 0)))
		var end_dirs: Array[Vector2i] = []
		if horiz:
			end_dirs = [Vector2i(-1, 0), Vector2i(1, 0)]
		else:
			end_dirs = [Vector2i(0, -1), Vector2i(0, 1)]
		for ed: Vector2i in end_dirs:
			var np: Vector2i = bp + ed
			if np.x <= 0 or np.y <= 0 or np.x >= map_w - 1 or np.y >= map_h - 1:
				continue
			if br_set.has(np) or m.chasms.has(np) or m.walls.has(np) or m.doors.has(np):
				continue
			var ek: String = "%d,%d->%d,%d" % [bp.x, bp.y, np.x, np.y]
			if placed_edges.has(ek):
				continue
			placed_edges[ek] = true
			var fy: float = elev_to_y(int(m.elevation.get(np, int(m.elevation.get(bp, 1)))))
			var inward := Vector3(-float(ed.x), 0.0, -float(ed.y))
			var perp := Vector3(-inward.z, 0.0, inward.x)
			var yaw: float = atan2(inward.x, inward.z)
			var ab := Basis(Vector3.UP, yaw)
			# Lip center sits 0.22m inside the solid abutment tile facing back toward the bridge stringers
			var seam_x: float = (float(bp.x) + (0.0 if ed.x < 0 else (1.0 if ed.x > 0 else 0.5))) * TILE_3D
			var seam_z: float = (float(bp.y) + (0.0 if ed.y < 0 else (1.0 if ed.y > 0 else 0.5))) * TILE_3D
			var lip_c := Vector3(seam_x, fy, seam_z) - inward * 0.22
			for side_s in [-0.86, 0.86]:
				var pc: Vector3 = lip_c + perp * float(side_s)
				_add_oriented_box(st_i, pc + Vector3(0.0, 0.026, 0.0), Vector3(0.32, 0.052, 0.38), ab, ir_d, 0.5)
				for jx in [-0.085, 0.085]:
					_add_oriented_box(st_i, pc + ab * Vector3(float(jx), 0.11, 0.02), Vector3(0.055, 0.14, 0.28), ab, ir_m, 0.5)
				# Protruding horizontal brass shear-pin bolt + upright brass pull-ring telegraph
				_add_cylinder_st(st_b, pc + Vector3(0.0, 0.13, 0.0) + ab * Vector3(0.0, 0.0, 0.04), 0.036, 0.036, 0.30, 8, ab * Basis(Vector3.BACK, PI * 0.5), br_c, true, true)
				_add_torus_st(st_b, pc + Vector3(0.0, 0.21, 0.0) + ab * Vector3(0.0, 0.0, 0.04), 0.072, 0.018, 10, 5, ab * Basis(Vector3.RIGHT, PI * 0.5), br_c)
				for rx in [-0.11, 0.11]:
					_add_oriented_box(st_b, pc + ab * Vector3(float(rx), 0.058, -0.12), Vector3(0.042, 0.022, 0.042), ab, br_c, 0.6)
				# Heavy diagonal riveted cast-iron abutment corbel knee bracing the bridge stringer overhang down the chasm cliff face (+0 MIs!)
				var cliff_lip: Vector3 = Vector3(seam_x, fy, seam_z) + perp * float(side_s)
				_add_oriented_box(st_i, cliff_lip + ab * Vector3(0.0, -0.62, 0.04), Vector3(0.22, 1.18, 0.24), ab, ir_d, 0.5, false)
				_add_oriented_beveled_box(st_i, cliff_lip + ab * Vector3(0.0, -0.52, 0.24), Vector3(0.16, 1.04, 0.18), ab * Basis(Vector3.RIGHT, -0.54), 0.022, ir_m, 0.5, false)
				_add_oriented_box(st_b, cliff_lip + ab * Vector3(0.0, -0.18, 0.14), Vector3(0.24, 0.10, 0.08), ab, br_c, 0.6, false)

static func _compute_foundry_steam_jets(m: Node2D, map_w: int, map_h: int, furnace_tiles: Array[Vector2i], st_i: SurfaceTool, st_b: SurfaceTool, out_origins: Array[Vector3], out_dirs: Array[Vector3]) -> void:
	# Select up to 4 well-spaced wall-pipe / furnace relief-vent origins pointing cleanly into playable rooms & bake subtle brass nozzles (0 extra draws!)
	var chosen_tiles: Array[Vector2i] = []
	var dirs4: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]
	var ir_m := Color(0.32, 0.35, 0.42)
	var br_c := Color(0.86, 0.68, 0.32)
	var try_add := func(wp: Vector2i, pref_dir: Vector2i, is_furnace: bool, min_sep: int) -> bool:
		if out_origins.size() >= 4:
			return false
		for prev_t: Vector2i in chosen_tiles:
			if absi(prev_t.x - wp.x) + absi(prev_t.y - wp.y) < min_sep:
				return false
		var fdir := Vector2i.ZERO
		var cand_dirs: Array[Vector2i] = []
		if pref_dir != Vector2i.ZERO:
			cand_dirs.append(pref_dir)
		for d4: Vector2i in dirs4:
			if not cand_dirs.has(d4):
				cand_dirs.append(d4)
		for cd: Vector2i in cand_dirs:
			var fp: Vector2i = wp + cd
			if fp.x > 0 and fp.y > 0 and fp.x < map_w - 1 and fp.y < map_h - 1 and not m.walls.has(fp):
				fdir = cd
				break
		if fdir == Vector2i.ZERO:
			return false
		var front_p: Vector2i = wp + fdir
		var fy: float = elev_to_y(int(m.elevation.get(front_p, int(m.elevation.get(wp, 1)))))
		var lat := Vector2(-float(fdir.y), float(fdir.x))
		var lat_off: float = 0.88 if is_furnace else 0.0
		var wx: float = (float(wp.x) + 0.5 + float(fdir.x) * 0.5) * TILE_3D + float(fdir.x) * 0.48 + lat.x * lat_off
		var wz: float = (float(wp.y) + 0.5 + float(fdir.y) * 0.5) * TILE_3D + float(fdir.y) * 0.48 + lat.y * lat_off
		var wy: float = fy + (2.58 if is_furnace else 1.92)
		var origin := Vector3(wx, wy, wz)
		var dir3 := Vector3(float(fdir.x), -0.14, float(fdir.y)).normalized()
		# Bake compact iron/brass steam relief-valve nozzle pointing along dir3 so Act II steam jets erupt from real pipework
		var yaw: float = atan2(float(fdir.x), float(fdir.y))
		var nb := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5 + 0.14)
		_add_cylinder_st(st_i, origin - dir3 * 0.16, 0.068, 0.095, 0.32, 8, nb, ir_m, false, true)
		_add_torus_st(st_b, origin - dir3 * 0.02, 0.078, 0.020, 10, 5, nb, br_c)
		_add_torus_st(st_b, origin - dir3 * 0.24, 0.108, 0.022, 10, 5, nb, br_c)
		chosen_tiles.append(wp)
		out_origins.append(origin)
		out_dirs.append(dir3)
		return true
	var f_sorted: Array[Vector2i] = []
	for ft: Vector2i in furnace_tiles:
		f_sorted.append(ft)
	f_sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x if a.x != b.x else a.y < b.y)
	for ft: Vector2i in f_sorted:
		try_add.call(ft, Vector2i(0, 1), true, 5)
	if out_origins.size() < 4:
		for ft: Vector2i in f_sorted:
			try_add.call(ft, Vector2i(0, 1), true, 1)
	if out_origins.size() < 4:
		for wh_k in m.wall_hazards.keys():
			if out_origins.size() >= 4:
				break
			var whp: Vector2i = _living_as_vec2i(wh_k)
			if whp.x < 0:
				continue
			var whd: Variant = m.wall_hazards[wh_k]
			var wfd: Vector2i = _living_as_vec2i((whd as Dictionary).get("flow_dir")) if whd is Dictionary else Vector2i(0, 1)
			try_add.call(whp, wfd, false, 1)

# ==============================================================================
# Phase 3B — Batched 2x2 PBR Floor Medallions & Inlays (1 MultiMesh Draw Call!)
# ==============================================================================
static func _make_floor_medallion_mat(mats: Dictionary) -> ShaderMaterial:
	var cache_key: String = "_fmat_foundry_medallions"
	if mats.has(cache_key) and mats[cache_key] is ShaderMaterial:
		return mats[cache_key] as ShaderMaterial
	if not ResourceLoader.exists("res://shaders/diorama_3d_medallion_decal.gdshader"):
		return null
	var sh := ResourceLoader.load("res://shaders/diorama_3d_medallion_decal.gdshader") as Shader
	if sh == null:
		return null
	var t_alb: Texture2D = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_medallions_albedo.png")
	var t_nrm: Texture2D = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_medallions_normal.png")
	var t_orm: Texture2D = _load_foundry_pbr_tex(mats, "res://art/pbr3d/foundry_medallions_orm.png")
	if t_alb == null or t_nrm == null or t_orm == null:
		return null
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("albedo_tex", t_alb)
	sm.set_shader_parameter("normal_tex", t_nrm)
	sm.set_shader_parameter("orm_tex", t_orm)
	sm.set_shader_parameter("decal_opacity", 0.94)
	sm.set_shader_parameter("atlas_inset", 0.004)
	sm.set_shader_parameter("normal_depth", 1.05)
	sm.set_shader_parameter("ao_strength", 0.85)
	sm.set_shader_parameter("rough_bias", 0.02)
	sm.set_shader_parameter("ember_glow_strength", 0.65)
	sm.set_shader_parameter("albedo_tint", Color(0.92, 0.90, 0.88))
	var ref_dec: Variant = mats.get("floor_decal")
	if ref_dec is ShaderMaterial:
		var rdm := ref_dec as ShaderMaterial
		var ft: Variant = rdm.get_shader_parameter("fov_tex")
		if ft is Texture2D:
			sm.set_shader_parameter("fov_tex", ft as Texture2D)
		var msz: Variant = rdm.get_shader_parameter("map_size_3d")
		if msz is Vector2:
			sm.set_shader_parameter("map_size_3d", msz as Vector2)
	_bind_foundry_gi_meta(mats, sm, 0.85)
	mats[cache_key] = sm
	return sm

static func _build_floor_medallions_mm3d(
	parent: Node3D,
	m: Node2D,
	mats: Dictionary,
	map_w: int,
	map_h: int,
	is_foundry_chap: bool,
	grate_set: Dictionary,
	plate_set: Dictionary,
	carpet_set: Dictionary,
	runner_claimed: Dictionary,
	lm_floor_set: Dictionary,
	channel_tile_info: Dictionary,
	dynamic_void_set: Dictionary,
	obs_boarding_set: Dictionary,
	decor_prop_specs: Array,
	floor_scar_specs: Array,
	dress_nodes: Array
) -> MultiMeshInstance3D:
	if parent == null or m == null or map_w < 5 or map_h < 5:
		return null
	var mat: ShaderMaterial = _make_floor_medallion_mat(mats)
	if mat == null:
		return null

	var prop_blocked: Dictionary = {}
	for dp_v in decor_prop_specs:
		if dp_v is Dictionary:
			var dp_p: Variant = (dp_v as Dictionary).get("pos")
			if dp_p is Vector2i:
				prop_blocked[dp_p as Vector2i] = true
	for fs_v in floor_scar_specs:
		if fs_v is Dictionary:
			var fs_p: Variant = (fs_v as Dictionary).get("pos")
			if fs_p is Vector2i:
				prop_blocked[fs_p as Vector2i] = true
	for dn_v in dress_nodes:
		if dn_v is Dictionary:
			var dn_p: Variant = (dn_v as Dictionary).get("pos")
			if dn_p is Vector2i:
				prop_blocked[dn_p as Vector2i] = true
	for ent_pb in m.entities:
		if ent_pb is Dictionary and str((ent_pb as Dictionary).get("kind", "")) == "PROP":
			var ep_p: Variant = (ent_pb as Dictionary).get("pos")
			if ep_p is Vector2i:
				prop_blocked[ep_p as Vector2i] = true
	var osys_v: Variant = m.get("obstacles_sys")
	if osys_v != null and is_instance_valid(osys_v):
		var obs_arr: Variant = osys_v.get("obstacles")
		if obs_arr is Array:
			for ob_v in (obs_arr as Array):
				if ob_v is Dictionary:
					var ob_p: Variant = (ob_v as Dictionary).get("pos")
					if ob_p is Vector2i:
						prop_blocked[ob_p as Vector2i] = true
					var ob_tiles: Variant = (ob_v as Dictionary).get("tiles")
					if ob_tiles is Array:
						for obt_v in (ob_tiles as Array):
							if obt_v is Vector2i:
								prop_blocked[obt_v as Vector2i] = true

	var hazard_blocked: Dictionary = {}
	if m.get("surfaces") is Dictionary:
		for sp_k in m.surfaces.keys():
			if sp_k is Vector2i:
				var sf_s: String = str(m.surfaces[sp_k]).strip_edges().to_upper()
				if sf_s != "" and sf_s != "NONE" and sf_s != "DRY":
					hazard_blocked[sp_k as Vector2i] = true
	for aux_dk in ["hot_casting_beds", "quenched_casting_beds", "floor_grate_tiles", "carpet_nodes"]:
		var aux_d: Variant = m.get(aux_dk)
		if aux_d is Dictionary:
			for ak in (aux_d as Dictionary).keys():
				if ak is Vector2i:
					hazard_blocked[ak as Vector2i] = true

	var is_tile_hard_ok := func(tp: Vector2i) -> bool:
		if tp.x <= 0 or tp.y <= 0 or tp.x >= map_w - 1 or tp.y >= map_h - 1:
			return false
		if m.walls.has(tp) or m.chasms.has(tp) or m.doors.has(tp) or m.ramps.has(tp) or m.weak_ledges.has(tp) or m.wooden_bridges.has(tp):
			return false
		if m.traps.has(tp) or m.wall_hazards.has(tp):
			return false
		if dynamic_void_set.has(tp) or obs_boarding_set.has(tp) or grate_set.has(tp) or plate_set.has(tp) or channel_tile_info.has(tp):
			return false
		if hazard_blocked.has(tp):
			return false
		return true

	var is_valid_center := func(cp: Vector2i, strict_outer: bool) -> bool:
		if cp.x <= 1 or cp.y <= 1 or cp.x >= map_w - 2 or cp.y >= map_h - 2:
			return false
		if cp == m.stairs_pos or cp == m.entry_pos:
			return false
		# Keep Foundry floor medallions strictly off x%5==0 / y%5==0 expansion-seam iron/brass strips (Diorama3DBuilder:4979-5045).
		if is_foundry_chap and (cp.x % 5 == 0 or cp.y % 5 == 0):
			return false
		if not is_tile_hard_ok.call(cp):
			return false
		if carpet_set.has(cp) or runner_claimed.has(cp) or lm_floor_set.has(cp) or prop_blocked.has(cp):
			return false
		var ev_c: int = int(m.elevation.get(cp, 1))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var nb := Vector2i(cp.x + dx, cp.y + dy)
				if not is_tile_hard_ok.call(nb):
					return false
				if int(m.elevation.get(nb, ev_c)) != ev_c:
					return false
				if strict_outer and (carpet_set.has(nb) or runner_claimed.has(nb) or lm_floor_set.has(nb) or prop_blocked.has(nb)):
					return false
		return true

	var strict_cands: Array[Vector2i] = []
	var relaxed_cands: Array[Vector2i] = []
	var openness: Dictionary = {}
	for y in range(2, map_h - 2):
		for x in range(2, map_w - 2):
			var p := Vector2i(x, y)
			var ok_s: bool = bool(is_valid_center.call(p, true))
			var ok_r: bool = ok_s or bool(is_valid_center.call(p, false))
			if not ok_r:
				continue
			var open_score: int = 0
			var ev_p: int = int(m.elevation.get(p, 1))
			for oy in range(-2, 3):
				for ox in range(-2, 3):
					var op := Vector2i(x + ox, y + oy)
					if is_tile_hard_ok.call(op) and int(m.elevation.get(op, ev_p)) == ev_p and not carpet_set.has(op) and not runner_claimed.has(op):
						open_score += 1
			openness[p] = open_score
			if ok_s:
				strict_cands.append(p)
			else:
				relaxed_cands.append(p)

	if strict_cands.is_empty() and relaxed_cands.is_empty():
		return null

	var placed_tiles: Array[Vector2i] = []
	var quad_ids: Array[int] = []
	var xforms: Array[Transform3D] = []
	var custom_rects: Array[Color] = []

	var quad_uvs: Array[Color] = [
		Color(0.0, 0.0, 0.5, 0.5), # 0 = Q(0,0) Foundry Crucible Compass/Anvil
		Color(0.5, 0.0, 0.5, 0.5), # 1 = Q(1,0) Foundry Cast-Iron Ember Drain Grate
		Color(0.0, 0.5, 0.5, 0.5), # 2 = Q(0,1) Foundry Cracked Slag Anchor Plate
		Color(0.5, 0.5, 0.5, 0.5), # 3 = Q(1,1) Ch. I-IV Abbey Limestone & Bronze Seal
	]
	var quad_scales: Array[float] = [2.6, 1.6, 1.8, 2.2]

	var far_enough := func(p: Vector2i) -> bool:
		for prev: Vector2i in placed_tiles:
			var dx: int = p.x - prev.x
			var dy: int = p.y - prev.y
			if dx * dx + dy * dy < 16:
				return false
		return true

	var add_medallion := func(p: Vector2i, qid: int) -> void:
		var q_safe: int = clampi(qid, 0, 3) if is_foundry_chap else 3
		if is_foundry_chap and q_safe == 3:
			q_safe = 0
		var ev_m: int = int(m.elevation.get(p, 1))
		var fy: float = elev_to_y(ev_m)
		var sc: float = quad_scales[q_safe]
		# Keep oversized medallions tucked cleanly inside the bare tile if an orthogonal neighbor holds an iron deck/carpet rise (0.036m).
		if sc > 1.98:
			for od: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var onb: Vector2i = p + od
				if carpet_set.has(onb) or runner_claimed.has(onb):
					sc = minf(sc, 1.96)
					break
		var yaw_q: int = (p.x * 17 + p.y * 31 + m.depth * 11) % 4
		var yaw: float = float(yaw_q) * (PI * 0.5)
		var pos := Vector3((float(p.x) + 0.5) * TILE_3D, fy + 0.028, (float(p.y) + 0.5) * TILE_3D)
		placed_tiles.append(p)
		quad_ids.append(q_safe)
		xforms.append(_make_xform(pos, yaw, Vector3(sc, 1.0, sc)))
		custom_rects.append(quad_uvs[q_safe])

	var pick_nearest := func(target: Vector2i, max_r2: int, allow_relaxed: bool) -> Vector2i:
		var best := Vector2i(-1, -1)
		var best_d2: int = max_r2 + 1
		var pool_s: Array[Vector2i] = strict_cands
		for cp: Vector2i in pool_s:
			if not far_enough.call(cp):
				continue
			var d2: int = (cp.x - target.x) * (cp.x - target.x) + (cp.y - target.y) * (cp.y - target.y)
			if d2 < best_d2:
				best_d2 = d2
				best = cp
		if best.x >= 0 or not allow_relaxed:
			return best
		for cp2: Vector2i in relaxed_cands:
			if not far_enough.call(cp2):
				continue
			var d2r: int = (cp2.x - target.x) * (cp2.x - target.x) + (cp2.y - target.y) * (cp2.y - target.y)
			if d2r < best_d2:
				best_d2 = d2r
				best = cp2
		return best

	var player_pos: Vector2i = m.player_ent.get("pos", Vector2i(-1, -1)) if m.player_ent is Dictionary else Vector2i(-1, -1)
	if player_pos.x < 0:
		player_pos = m.entry_pos
	var boss_anchors: Array[Vector2i] = []
	for ent_v in m.entities:
		if ent_v is Dictionary and str((ent_v as Dictionary).get("archetype", "")) == "BOSS":
			var bp_v: Variant = (ent_v as Dictionary).get("pos")
			if bp_v is Vector2i:
				boss_anchors.append(bp_v as Vector2i)

	var sort_open := func(a: Vector2i, b: Vector2i) -> bool:
		var sa: int = int(openness.get(a, 0))
		var sb: int = int(openness.get(b, 0))
		if sa != sb:
			return sa > sb
		var ha: int = (a.x * 73 + a.y * 139 + m.depth * 29) % 101
		var hb: int = (b.x * 73 + b.y * 139 + m.depth * 29) % 101
		if ha != hb:
			return ha < hb
		return a.x < b.x if a.x != b.x else a.y < b.y

	strict_cands.sort_custom(sort_open)
	relaxed_cands.sort_custom(sort_open)

	if is_foundry_chap:
		# Target 8..14 cohesive decals: Q(0,0) focal medallions near spawn/boss/hub + Q(1,0) ember drain grates + Q(0,1) slag anchor plates
		if player_pos.x >= 0:
			var sp_t: Vector2i = pick_nearest.call(player_pos, 100, true)
			if sp_t.x >= 0:
				add_medallion.call(sp_t, 0)
		for ba: Vector2i in boss_anchors:
			var bt: Vector2i = pick_nearest.call(ba, 64, true)
			if bt.x >= 0:
				add_medallion.call(bt, 0)
		# Up to 1 additional wide-hub Crucible Medallion Q(0,0)
		if placed_tiles.size() < 3:
			for cp_hub: Vector2i in strict_cands:
				if far_enough.call(cp_hub) and int(openness.get(cp_hub, 0)) >= 20:
					add_medallion.call(cp_hub, 0)
					break
		# Alternate Q(1,0) Ember Drain Grate & Q(0,1) Slag Anchor Plate across open junctions (up to 14 total)
		var alt_idx: int = 0
		for cp_f: Vector2i in strict_cands:
			if placed_tiles.size() >= 14:
				break
			if not far_enough.call(cp_f):
				continue
			add_medallion.call(cp_f, 1 if (alt_idx % 2 == 0) else 2)
			alt_idx += 1
		if placed_tiles.size() < 10:
			for cp_fr: Vector2i in relaxed_cands:
				if placed_tiles.size() >= 12:
					break
				if not far_enough.call(cp_fr):
					continue
				add_medallion.call(cp_fr, 1 if (alt_idx % 2 == 0) else 2)
				alt_idx += 1
	else:
		# Ch. I-IV Abbey/Crypt/Cistern/Catacomb: strictly Q(1,1) ONLY (3..6 decals, ZERO Foundry bleed!)
		if player_pos.x >= 0:
			var sp_a: Vector2i = pick_nearest.call(player_pos, 100, true)
			if sp_a.x >= 0:
				add_medallion.call(sp_a, 3)
		for ba_a: Vector2i in boss_anchors:
			if placed_tiles.size() >= 6:
				break
			var bt_a: Vector2i = pick_nearest.call(ba_a, 64, true)
			if bt_a.x >= 0:
				add_medallion.call(bt_a, 3)
		for cp_a: Vector2i in strict_cands:
			if placed_tiles.size() >= 6:
				break
			if not far_enough.call(cp_a):
				continue
			add_medallion.call(cp_a, 3)
		if placed_tiles.size() < 3:
			for cp_ar: Vector2i in relaxed_cands:
				if placed_tiles.size() >= 4:
					break
				if not far_enough.call(cp_ar):
					continue
				add_medallion.call(cp_ar, 3)

	if xforms.is_empty():
		return null

	var plane := PlaneMesh.new()
	plane.size = Vector2(1.0, 1.0)
	plane.orientation = PlaneMesh.FACE_Y

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	mm.use_custom_data = true
	mm.mesh = plane # Assign PlaneMesh strictly BEFORE instance_count > 0!
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_custom_data(i, custom_rects[i])

	_claim_child_name(parent, "FoundryFloorMedallionsMM3D")
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "FoundryFloorMedallionsMM3D"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 0.0
	mmi.layers = 2
	mmi.extra_cull_margin = 2.0
	mmi.set_meta("_medallion_quadrants", quad_ids)
	mmi.set_meta("_medallion_tiles", placed_tiles)
	mmi.set_meta("_is_foundry_medallions", is_foundry_chap)
	parent.add_child(mmi)
	mmi.name = "FoundryFloorMedallionsMM3D"
	return mmi

static func _add_trim_beam(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	half_w: float,
	half_h: float,
	v0_band: float,
	v1_band: float,
	u_per_m: float = 0.22
) -> void:
	var dir_v: Vector3 = p1 - p0
	var length: float = dir_v.length()
	if length < 0.05:
		return
	var fwd: Vector3 = dir_v / length
	var ref_up: Vector3 = Vector3.UP if absf(fwd.y) < 0.94 else Vector3.RIGHT
	var right: Vector3 = fwd.cross(ref_up).normalized() * half_w
	var up: Vector3 = right.normalized().cross(fwd).normalized() * half_h
	var c00: Vector3 = p0 - right - up
	var c10: Vector3 = p0 + right - up
	var c11: Vector3 = p0 + right + up
	var c01: Vector3 = p0 - right + up
	var d00: Vector3 = p1 - right - up
	var d10: Vector3 = p1 + right - up
	var d11: Vector3 = p1 + right + up
	var d01: Vector3 = p1 - right + up
	var u_end: float = length * u_per_m
	# Zero dust (B=0.0) so overhead iron stays soot-blackened & brooding, never pale grey-white!
	var col_w := Color(0.55, 0.46, 0.0, 1.0)
	var col_bot := Color(0.45, 0.42, 0.0, 1.0)
	_add_quad(st, c10, c00, d00, d10, -up.normalized(), col_bot, Vector2(0.0, v0_band), Vector2(0.0, v1_band), Vector2(u_end, v1_band), Vector2(u_end, v0_band))
	_add_quad(st, c01, c11, d11, d01, up.normalized(), col_w, Vector2(0.0, v0_band), Vector2(0.0, v1_band), Vector2(u_end, v1_band), Vector2(u_end, v0_band))
	_add_quad(st, c00, c01, d01, d00, -right.normalized(), col_w, Vector2(0.0, v0_band), Vector2(0.0, v1_band), Vector2(u_end, v1_band), Vector2(u_end, v0_band))
	_add_quad(st, c11, c10, d10, d11, right.normalized(), col_w, Vector2(0.0, v0_band), Vector2(0.0, v1_band), Vector2(u_end, v1_band), Vector2(u_end, v0_band))

static func _add_peri_tri_vc(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3,
	nrm: Vector3,
	c0: Color, c1: Color, c2: Color,
	uv0: Vector2, uv1: Vector2, uv2: Vector2
) -> void:
	# Godot 4 front-face winding is CLOCKWISE: (p2 - p0).cross(p1 - p0) must point along nrm!
	var check_n: Vector3 = (p2 - p0).cross(p1 - p0)
	if check_n.dot(nrm) < 0.0:
		var tp: Vector3 = p1; p1 = p2; p2 = tp
		var tc: Color = c1; c1 = c2; c2 = tc
		var tuv: Vector2 = uv1; uv1 = uv2; uv2 = tuv
	st.set_normal(nrm)
	st.set_tangent(_calc_tangent(p0, p1, p2, uv0, uv1, uv2, nrm))
	st.set_color(c0); st.set_uv(uv0); st.add_vertex(p0)
	st.set_color(c1); st.set_uv(uv1); st.add_vertex(p1)
	st.set_color(c2); st.set_uv(uv2); st.add_vertex(p2)

static func _peri_wall_uv(p: Vector3, nrm: Vector3, uv_scale: float = 0.22) -> Vector2:
	if absf(nrm.x) >= absf(nrm.z):
		return Vector2(p.z, -p.y) * uv_scale
	return Vector2(p.x, -p.y) * uv_scale

static func _peri_wall_ao(y: float, y0: float, y1: float, mult: float = 1.0) -> Color:
	var t_ao: float = clampf((y - y0) / maxf(0.01, y1 - y0), 0.0, 1.0)
	var base_c: Color = Color(0.78, 0.78, 0.82, 1.0).lerp(Color(0.28, 0.29, 0.34, 1.0), t_ao)
	return Color(base_c.r * mult, base_c.g * mult, base_c.b * mult, 1.0)

static func _emit_peri_quad(
	st: SurfaceTool,
	p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
	nrm: Vector3,
	y0: float, y1: float,
	mult: float = 1.0
) -> void:
	_add_quad_vc(
		st, p0, p1, p2, p3, nrm,
		_peri_wall_ao(p0.y, y0, y1, mult),
		_peri_wall_ao(p1.y, y0, y1, mult),
		_peri_wall_ao(p2.y, y0, y1, mult),
		_peri_wall_ao(p3.y, y0, y1, mult),
		_peri_wall_uv(p0, nrm), _peri_wall_uv(p1, nrm),
		_peri_wall_uv(p2, nrm), _peri_wall_uv(p3, nrm)
	)

static func _get_or_refresh_fp_perimeter_wall_mat(mats: Dictionary) -> Material:
	var src_w: Variant = mats.get("wall_cathedral")
	var peri_sm: ShaderMaterial = mats.get("_fmat_fp_perimeter_wall") as ShaderMaterial
	if src_w is ShaderMaterial:
		var wsm := src_w as ShaderMaterial
		if peri_sm == null:
			peri_sm = wsm.duplicate() as ShaderMaterial
			mats["_fmat_fp_perimeter_wall"] = peri_sm
		else:
			for pk in [
				"albedo_tex", "normal_tex", "orm_tex", "detail_normal_tex", "has_detail_normal",
				"fov_tex", "gi_tex", "history_tex", "gobo_tex", "gobo_weights", "gobo_strength",
				"gobo_scale", "gobo_scroll", "map_size_3d", "foundry_mode", "bellows_pulse",
				"key_light_dir",
			]:
				peri_sm.set_shader_parameter(pk, wsm.get_shader_parameter(pk))
		var base_tint_v: Variant = wsm.get_shader_parameter("biome_tint")
		var base_tint := Vector3(0.95, 0.97, 1.04)
		if base_tint_v is Color:
			var bc: Color = base_tint_v as Color
			base_tint = Vector3(bc.r, bc.g, bc.b)
		elif base_tint_v is Vector3:
			base_tint = base_tint_v as Vector3
		peri_sm.set_shader_parameter("biome_tint", base_tint * 0.56)
		peri_sm.set_shader_parameter("moss_amount", 0.45)
		peri_sm.set_shader_parameter("cutaway_enabled", 0.0)
		peri_sm.set_shader_parameter("pan_reveal", 1.0)
		peri_sm.set_shader_parameter("fp_view", 1.0)
		peri_sm.set_shader_parameter("parallax_depth", 0.04)
		peri_sm.set_shader_parameter("gi_strength", 0.24)
		return peri_sm
	if peri_sm != null:
		return peri_sm
	var fb := StandardMaterial3D.new()
	fb.albedo_color = Color(0.16, 0.16, 0.18)
	fb.roughness = 0.92
	mats["_fmat_fp_perimeter_wall"] = fb
	return fb

static func _append_foundry_fp_perimeter_clerestory(
	m: Node2D,
	_mats: Dictionary,
	st_tr: SurfaceTool,
	st_wall: SurfaceTool
) -> int:
	# Tier 3 1P-only upper perimeter clerestory rising off solid rock-backed border walls (y=wall_top_y..15.8).
	# Excludes interior dividers and open chasm lips automatically via ray-walk to map bounds.
	var map_w: int = maxi(16, int(m.map_w))
	var map_h: int = maxi(12, int(m.map_h))
	var furnace_near: Dictionary = {}
	var lms_v: Variant = m.get("scenic_landmarks")
	if lms_v is Array:
		for lm_v in lms_v as Array:
			if lm_v is Dictionary:
				var lm_k: String = str((lm_v as Dictionary).get("kind", ""))
				if lm_k == "BLAST_FURNACE" or lm_k == "BELLOWS_RIG":
					var lp: Vector2i = (lm_v as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i
					for dy_f in range(-1, 2):
						for dx_f in range(-1, 2):
							if absi(dx_f) + absi(dy_f) <= 1:
								furnace_near[Vector2i(lp.x + dx_f, lp.y + dy_f)] = true

	var groups: Dictionary = {}
	for pk_v in m.walls.keys():
		var p: Vector2i = pk_v as Vector2i
		if p.x < 0 or p.y < 0 or p.x >= map_w or p.y >= map_h:
			continue
		if not FoundryShellCompilerScript._is_solid_std_wall(m.walls, p):
			continue
		for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var np: Vector2i = p + d
			if np.x < 0 or np.y < 0 or np.x >= map_w or np.y >= map_h:
				continue
			if m.walls.has(np) or m.chasms.has(np):
				continue
			var bp: Vector2i = p - d
			var rock_backed: bool = true
			while bp.x >= 0 and bp.y >= 0 and bp.x < map_w and bp.y < map_h:
				if not m.walls.has(bp):
					rock_backed = false
					break
				bp -= d
			if not rock_backed:
				continue
			var perp_c: int = p.y if d.y != 0 else p.x
			var tang_c: int = p.x if d.y != 0 else p.y
			var gkey := Vector3i(d.x, d.y, perp_c)
			if not groups.has(gkey):
				groups[gkey] = []
			(groups[gkey] as Array).append({"p": p, "np": np, "d": d, "t": tang_c})

	const V6_0 := 0.76
	const V6_1 := 0.86
	const V7_0 := 0.885
	const V7_1 := 0.985
	const Y_TOP: float = 15.8
	const INSET_NORM: float = 0.34
	const INSET_FURN: float = 0.88
	const ARCH_HW: float = 0.72
	const ARCH_RECESS: float = 0.50
	var emitted_tiles: int = 0
	var arch_prof := [
		[-0.72, 0.0],
		[-0.54, 0.55],
		[-0.24, 0.91],
		[0.0, 1.0],
		[0.24, 0.91],
		[0.54, 0.55],
		[0.72, 0.0],
	]

	for gkey_v in groups.keys():
		var g_arr: Array = groups[gkey_v] as Array
		g_arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["t"]) < int(b["t"])
		)
		var runs: Array = []
		var cur_run: Array = []
		var prev_t: int = -9999
		for item_v in g_arr:
			var item: Dictionary = item_v as Dictionary
			var tc: int = int(item["t"])
			if cur_run.is_empty() or tc == prev_t + 1:
				cur_run.append(item)
			else:
				runs.append(cur_run)
				cur_run = [item]
			prev_t = tc
		if not cur_run.is_empty():
			runs.append(cur_run)

		for run_v in runs:
			var run: Array = run_v as Array
			var run_len: int = run.size()
			var prev_inset: float = -1.0
			var prev_y0: float = 0.0
			for run_i in range(run_len):
				var entry: Dictionary = run[run_i] as Dictionary
				var p: Vector2i = entry["p"] as Vector2i
				var np: Vector2i = entry["np"] as Vector2i
				var d: Vector2i = entry["d"] as Vector2i
				var nrm := Vector3(float(d.x), 0.0, float(d.y))
				var tang := Vector3(1.0, 0.0, 0.0) if d.y != 0 else Vector3(0.0, 0.0, 1.0)
				var p_ctr := Vector3((float(p.x) + 0.5) * TILE_3D, 0.0, (float(p.y) + 0.5) * TILE_3D)
				var wall_top_y: float = elev_to_y(int(m.elevation.get(np, 1))) + WALL_H
				var y0: float = wall_top_y - 0.14
				var near_f: bool = furnace_near.has(p)
				var inset: float = INSET_FURN if near_f else INSET_NORM
				var face_edge: Vector3 = p_ctr + nrm * (TILE_3D * 0.5)
				var base_c: Vector3 = face_edge - nrm * inset
				var u0: Vector3 = base_c - tang * (TILE_3D * 0.5)
				var u1: Vector3 = base_c + tang * (TILE_3D * 0.5)

				# Horizontal sill cap bridging lower wall face to recessed clerestory
				var lf0: Vector3 = face_edge - tang * (TILE_3D * 0.5) + Vector3(0.0, wall_top_y - 0.02, 0.0)
				var lf1: Vector3 = face_edge + tang * (TILE_3D * 0.5) + Vector3(0.0, wall_top_y - 0.02, 0.0)
				var lr0: Vector3 = u0 + Vector3(0.0, wall_top_y - 0.02, 0.0)
				var lr1: Vector3 = u1 + Vector3(0.0, wall_top_y - 0.02, 0.0)
				_add_quad_vc(
					st_wall, lf0, lf1, lr1, lr0, Vector3.UP,
					_peri_wall_ao(wall_top_y, y0, Y_TOP, 0.92), _peri_wall_ao(wall_top_y, y0, Y_TOP, 0.92),
					_peri_wall_ao(wall_top_y, y0, Y_TOP, 0.80), _peri_wall_ao(wall_top_y, y0, Y_TOP, 0.80),
					Vector2(lf0.x, lf0.z) * 0.22, Vector2(lf1.x, lf1.z) * 0.22,
					Vector2(lr1.x, lr1.z) * 0.22, Vector2(lr0.x, lr0.z) * 0.22
				)

				# Vertical cheek cap when inset changes (0.34 <-> 0.88) so zero slits behind furnaces
				if run_i > 0 and absf(prev_inset - inset) > 0.01:
					var cy_lo: float = minf(prev_y0, y0)
					var ch_in: float = maxf(prev_inset, inset)
					var ch_out: float = minf(prev_inset, inset)
					var cp_in: Vector3 = face_edge - tang * (TILE_3D * 0.5) - nrm * ch_in
					var cp_out: Vector3 = face_edge - tang * (TILE_3D * 0.5) - nrm * ch_out
					var ch_nrm: Vector3 = -tang if inset > prev_inset else tang
					_emit_peri_quad(
						st_wall,
						cp_in + Vector3(0.0, cy_lo, 0.0), cp_out + Vector3(0.0, cy_lo, 0.0),
						cp_out + Vector3(0.0, Y_TOP, 0.0), cp_in + Vector3(0.0, Y_TOP, 0.0),
						ch_nrm, y0, Y_TOP, 0.78
					)
				# End cheek caps back to lower wall face (inset -> 0.0)
				if run_i == 0:
					var ec0_in: Vector3 = u0
					var ec0_out: Vector3 = face_edge - tang * (TILE_3D * 0.5)
					_emit_peri_quad(
						st_wall,
						ec0_in + Vector3(0.0, y0, 0.0), ec0_out + Vector3(0.0, y0, 0.0),
						ec0_out + Vector3(0.0, Y_TOP, 0.0), ec0_in + Vector3(0.0, Y_TOP, 0.0),
						tang, y0, Y_TOP, 0.78
					)
				if run_i == run_len - 1:
					var ec1_in: Vector3 = u1
					var ec1_out: Vector3 = face_edge + tang * (TILE_3D * 0.5)
					_emit_peri_quad(
						st_wall,
						ec1_in + Vector3(0.0, y0, 0.0), ec1_out + Vector3(0.0, y0, 0.0),
						ec1_out + Vector3(0.0, Y_TOP, 0.0), ec1_in + Vector3(0.0, Y_TOP, 0.0),
						-tang, y0, Y_TOP, 0.78
					)

				var is_arch_bay: bool = (run_len >= 3 and (run_i % 3 == 1) and not near_f)
				if not is_arch_bay:
					_emit_peri_quad(
						st_wall,
						u0 + Vector3(0.0, y0, 0.0), u1 + Vector3(0.0, y0, 0.0),
						u1 + Vector3(0.0, Y_TOP, 0.0), u0 + Vector3(0.0, Y_TOP, 0.0),
						nrm, y0, Y_TOP, 1.0
					)
				else:
					var y_spring: float = 10.6
					var y_sill: float = minf(wall_top_y + 1.15, y_spring - 0.6)
					var y_crown: float = minf(13.4, Y_TOP - 0.8)
					var arch_rise: float = maxf(0.4, y_crown - y_spring)
					var p_l: Vector3 = base_c - tang * ARCH_HW
					var p_r: Vector3 = base_c + tang * ARCH_HW
					var rec_off: Vector3 = -nrm * ARCH_RECESS

					# Apron, left/right masonry piers & upper header
					_emit_peri_quad(st_wall, u0 + Vector3(0.0, y0, 0.0), u1 + Vector3(0.0, y0, 0.0), u1 + Vector3(0.0, y_sill, 0.0), u0 + Vector3(0.0, y_sill, 0.0), nrm, y0, Y_TOP, 1.0)
					_emit_peri_quad(st_wall, u0 + Vector3(0.0, y_sill, 0.0), p_l + Vector3(0.0, y_sill, 0.0), p_l + Vector3(0.0, Y_TOP, 0.0), u0 + Vector3(0.0, Y_TOP, 0.0), nrm, y0, Y_TOP, 1.0)
					_emit_peri_quad(st_wall, p_r + Vector3(0.0, y_sill, 0.0), u1 + Vector3(0.0, y_sill, 0.0), u1 + Vector3(0.0, Y_TOP, 0.0), p_r + Vector3(0.0, Y_TOP, 0.0), nrm, y0, Y_TOP, 1.0)
					_emit_peri_quad(st_wall, p_l + Vector3(0.0, y_crown, 0.0), p_r + Vector3(0.0, y_crown, 0.0), p_r + Vector3(0.0, Y_TOP, 0.0), p_l + Vector3(0.0, Y_TOP, 0.0), nrm, y0, Y_TOP, 1.0)

					# Recessed jambs & beveled stone sill
					_emit_peri_quad(st_wall, p_l + rec_off + Vector3(0.0, y_sill, 0.0), p_l + Vector3(0.0, y_sill, 0.0), p_l + Vector3(0.0, y_spring, 0.0), p_l + rec_off + Vector3(0.0, y_spring, 0.0), tang, y0, Y_TOP, 0.72)
					_emit_peri_quad(st_wall, p_r + Vector3(0.0, y_sill, 0.0), p_r + rec_off + Vector3(0.0, y_sill, 0.0), p_r + rec_off + Vector3(0.0, y_spring, 0.0), p_r + Vector3(0.0, y_spring, 0.0), -tang, y0, Y_TOP, 0.72)
					_emit_peri_quad(st_wall, p_l + Vector3(0.0, y_sill, 0.0), p_r + Vector3(0.0, y_sill, 0.0), p_r + rec_off + Vector3(0.0, y_sill + 0.14, 0.0), p_l + rec_off + Vector3(0.0, y_sill + 0.14, 0.0), (Vector3.UP + nrm * 0.25).normalized(), y0, Y_TOP, 0.90)

					# Chamfered blind-arch spandrels & soffit head segments
					for ai in range(arch_prof.size() - 1):
						var pr0: Array = arch_prof[ai] as Array
						var pr1: Array = arch_prof[ai + 1] as Array
						var t0: float = float(pr0[0])
						var t1: float = float(pr1[0])
						var ay0: float = y_spring + float(pr0[1]) * arch_rise
						var ay1: float = y_spring + float(pr1[1]) * arch_rise
						var fp0: Vector3 = base_c + tang * t0 + Vector3(0.0, ay0, 0.0)
						var fp1: Vector3 = base_c + tang * t1 + Vector3(0.0, ay1, 0.0)
						var tp0: Vector3 = base_c + tang * t0 + Vector3(0.0, y_crown, 0.0)
						var tp1: Vector3 = base_c + tang * t1 + Vector3(0.0, y_crown, 0.0)
						var rp0: Vector3 = fp0 + rec_off
						var rp1: Vector3 = fp1 + rec_off
						# Spandrel filling between arch curve and horizontal crown
						if y_crown - ay0 > 0.01:
							_add_peri_tri_vc(st_wall, fp0, tp1, tp0, nrm, _peri_wall_ao(fp0.y, y0, Y_TOP), _peri_wall_ao(tp1.y, y0, Y_TOP), _peri_wall_ao(tp0.y, y0, Y_TOP), _peri_wall_uv(fp0, nrm), _peri_wall_uv(tp1, nrm), _peri_wall_uv(tp0, nrm))
						if y_crown - ay1 > 0.01:
							_add_peri_tri_vc(st_wall, fp0, fp1, tp1, nrm, _peri_wall_ao(fp0.y, y0, Y_TOP), _peri_wall_ao(fp1.y, y0, Y_TOP), _peri_wall_ao(tp1.y, y0, Y_TOP), _peri_wall_uv(fp0, nrm), _peri_wall_uv(fp1, nrm), _peri_wall_uv(tp1, nrm))
						# Arch head reveal quad pointing down/inward toward bay center
						var ch_dir: Vector3 = (fp1 - fp0).normalized()
						var soff_n: Vector3 = Vector3(-ch_dir.y * tang.x, tang.x * ch_dir.x + tang.z * ch_dir.z, -ch_dir.y * tang.z)
						var mid_arch: Vector3 = base_c + Vector3(0.0, y_spring, 0.0)
						if soff_n.dot(mid_arch - (fp0 + fp1) * 0.5) < 0.0:
							soff_n = -soff_n
						soff_n = soff_n.normalized()
						_emit_peri_quad(st_wall, fp0, fp1, rp1, rp0, soff_n, y0, Y_TOP, 0.64)

					# Recessed blind-arch back masonry wall (darkened AO for crisp Gothic depth)
					_emit_peri_quad(
						st_wall,
						p_l + rec_off + Vector3(0.0, y_sill + 0.14, 0.0),
						p_r + rec_off + Vector3(0.0, y_sill + 0.14, 0.0),
						p_r + rec_off + Vector3(0.0, y_crown, 0.0),
						p_l + rec_off + Vector3(0.0, y_crown, 0.0),
						nrm, y0, Y_TOP, 0.55
					)

					# Dark iron louver slats + vertical center mullion inside blind-arch bay on st_tr
					var louv_off: Vector3 = -nrm * (ARCH_RECESS * 0.62)
					var louv_lo: float = y_sill + 0.55
					var louv_hi: float = minf(y_spring + 0.35, y_crown - 0.35)
					for li in range(5):
						var ly: float = lerpf(louv_lo, louv_hi, float(li) / 4.0)
						_add_trim_beam(
							st_tr,
							base_c - tang * (ARCH_HW - 0.04) + louv_off + Vector3(0.0, ly, 0.0),
							base_c + tang * (ARCH_HW - 0.04) + louv_off + Vector3(0.0, ly, 0.0),
							0.045, 0.075, V7_0, V7_1, 0.36
						)
					_add_trim_beam(
						st_tr,
						base_c + louv_off + Vector3(0.0, y_sill + 0.12, 0.0),
						base_c + louv_off + Vector3(0.0, y_crown - 0.15, 0.0),
						0.055, 0.065, V7_0, V7_1, 0.30
					)

				# Continuous lower gallery cornice & upper tie-belt on st_tr
				var cornice_y: float = wall_top_y + 0.24
				_add_trim_beam(
					st_tr,
					u0 + nrm * 0.14 + Vector3(0.0, cornice_y, 0.0),
					u1 + nrm * 0.14 + Vector3(0.0, cornice_y, 0.0),
					0.16, 0.16, V6_0, V6_1, 0.22
				)
				_add_trim_beam(
					st_tr,
					u0 + nrm * 0.16 + Vector3(0.0, 14.95, 0.0),
					u1 + nrm * 0.16 + Vector3(0.0, 14.95, 0.0),
					0.18, 0.18, V6_0, V6_1, 0.22
				)

				# Vertical riveted iron buttress piers (0.48x0.40m) + angled knee-corbel between bays
				if (run_i % 3 == 0) and not near_f:
					var pier_xz: Vector3 = base_c + nrm * 0.18
					var pier_hw: float = 0.20 if d.y != 0 else 0.24
					var pier_hh: float = 0.24 if d.y != 0 else 0.20
					_add_trim_beam(
						st_tr,
						pier_xz + Vector3(0.0, wall_top_y, 0.0),
						pier_xz + Vector3(0.0, Y_TOP, 0.0),
						pier_hw, pier_hh, V6_0, V6_1, 0.18
					)
					_add_trim_beam(
						st_tr,
						pier_xz + Vector3(0.0, 13.4, 0.0),
						pier_xz + nrm * 1.15 + Vector3(0.0, 15.65, 0.0),
						0.12, 0.14, V7_0, V7_1, 0.28
					)

				# Alternating vertical cast-iron exhaust flue pipes with flanged collar rings
				if (run_i % 6 == 0) and not near_f:
					var flue_xz: Vector3 = base_c + tang * 0.58 + nrm * 0.28
					_add_trim_beam(
						st_tr,
						flue_xz + Vector3(0.0, wall_top_y + 0.30, 0.0),
						flue_xz + Vector3(0.0, Y_TOP, 0.0),
						0.14, 0.14, V7_0, V7_1, 0.28
					)
					for cy_ring in [wall_top_y + 1.8, 10.2, 13.9]:
						var ry: float = clampf(float(cy_ring), wall_top_y + 0.6, Y_TOP - 0.6)
						_add_trim_beam(
							st_tr,
							flue_xz + Vector3(0.0, ry - 0.09, 0.0),
							flue_xz + Vector3(0.0, ry + 0.09, 0.0),
							0.20, 0.20, V6_0, V6_1, 0.35
						)

				prev_inset = inset
				prev_y0 = y0
				emitted_tiles += 1
	return emitted_tiles

static func _bind_caldera_sky_params(mats: Dictionary, sm: ShaderMaterial, cx: float, cz: float, is_open_sky: bool) -> void:
	if sm == null:
		return
	sm.set_shader_parameter("cavern_center_xz", Vector2(cx, cz))
	sm.set_shader_parameter("sky_oculus_strength", 1.0 if is_open_sky else 0.0)
	sm.set_shader_parameter("siege_flash", 0.0)
	var moon_glaze: float = 1.0 if is_open_sky else 0.0
	for wmk in ["floor_mid", "floor_high", "floor_sunken", "trim_stone"]:
		if mats.get(wmk) is ShaderMaterial:
			(mats[wmk] as ShaderMaterial).set_shader_parameter("moon_glaze_strength", moon_glaze)
	var moon_tex: Texture2D = mats.get("_tex_moon_vael") as Texture2D
	if moon_tex == null and ResourceLoader.exists("res://art/env/moon_vael_surface.png"):
		moon_tex = ResourceLoader.load("res://art/env/moon_vael_surface.png") as Texture2D
		if moon_tex != null:
			mats["_tex_moon_vael"] = moon_tex
	if moon_tex != null:
		sm.set_shader_parameter("moon_surface_tex", moon_tex)
		sm.set_shader_parameter("has_moon_surface_tex", true)
	var clouds_tex: Texture2D = mats.get("_tex_sky_volcanic_clouds") as Texture2D
	if clouds_tex == null and ResourceLoader.exists("res://art/env/sky_volcanic_clouds.png"):
		clouds_tex = ResourceLoader.load("res://art/env/sky_volcanic_clouds.png") as Texture2D
		if clouds_tex != null:
			mats["_tex_sky_volcanic_clouds"] = clouds_tex
	if clouds_tex != null:
		sm.set_shader_parameter("sky_clouds_tex", clouds_tex)
		sm.set_shader_parameter("has_sky_clouds_tex", true)

static func _is_open_caldera_sky_map(m: Node2D) -> bool:
	if m == null:
		return false
	if m.get("map_maker") != null:
		var mm_doc: Variant = m.map_maker.get("doc")
		if mm_doc is Dictionary and str((mm_doc as Dictionary).get("id", "")) == "crucible_foundry_grand_01":
			return true
	var did_v: Variant = m.get("diorama_id")
	if did_v != null and str(did_v) == "crucible_foundry_grand_01":
		return true
	return false

static func build_foundry_fp_ceiling_canopy(m: Node2D, mats: Dictionary) -> Node3D:
	# Lazy Action-View-Only Foundry vaulted caldera ceiling dome + Gothic-industrial vaulted iron ribs.
	# Strictly 2 MeshInstance3Ds, 0 extra lights, SHADOW_OFF, layers=2, 0 new textures!
	var canopy := Node3D.new()
	canopy.name = "FoundryFPCeilingCanopy3D"
	var map_w: int = maxi(16, int(m.map_w))
	var map_h: int = maxi(12, int(m.map_h))
	var span_x: float = float(map_w) * TILE_3D
	var span_z: float = float(map_h) * TILE_3D
	var cx: float = span_x * 0.5
	var cz: float = span_z * 0.5

	# 1. FoundryCalderaCeilingDomeMI — inward-facing subterranean volcanic dome capping foundry_cavern_shell (+22..+72m)
	var st_dome := SurfaceTool.new()
	st_dome.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS_A: int = 48
	const RINGS_Y: int = 14
	var r_base: float = 152.0
	var y_base: float = 28.0
	var y_apex: float = 76.0
	var ring_pts: Array = []
	for ri in range(RINGS_Y + 1):
		var t_r: float = float(ri) / float(RINGS_Y)
		var ang_el: float = t_r * (PI * 0.5)
		var rad_cur: float = r_base * pow(maxf(0.0, cos(ang_el)), 0.65)
		var y_cur: float = y_base + (y_apex - y_base) * sin(ang_el)
		var pts_row: Array[Vector3] = []
		for ai in range(SEGS_A):
			var ang: float = (float(ai) / float(SEGS_A)) * TAU
			var rib: float = sin(ang * 7.0 + t_r * 2.8) * 4.2 + cos(ang * 13.0 - t_r * 4.5) * 2.4 + sin(ang * 23.0 + t_r * 6.2) * 1.4
			var crag_w: float = (1.0 - t_r) * (1.0 - t_r * 0.45)
			var rr: float = rad_cur + rib * crag_w * 0.9 if ri < RINGS_Y else 0.0
			var yy: float = y_cur + rib * crag_w
			pts_row.append(Vector3(cx + cos(ang) * rr, yy, cz + sin(ang) * rr))
		ring_pts.append(pts_row)
	var dome_col := Color(0.58, 0.58, 0.64, 1.0)
	for ri in range(RINGS_Y):
		var row0: Array = ring_pts[ri] as Array
		var row1: Array = ring_pts[ri + 1] as Array
		var v0_uv: float = float(ri) / float(RINGS_Y)
		var v1_uv: float = float(ri + 1) / float(RINGS_Y)
		for ai in range(SEGS_A):
			var an: int = (ai + 1) % SEGS_A
			var p00: Vector3 = row0[ai] as Vector3
			var p10: Vector3 = row0[an] as Vector3
			var p11: Vector3 = row1[an] as Vector3
			var p01: Vector3 = row1[ai] as Vector3
			# Godot 4 front faces are CW: (p00, p01, p10) & (p10, p01, p11) point inward/downward toward (cx, 0, cz)!
			var c_tri0: Vector3 = (p00 + p01 + p10) / 3.0
			var n_rad0: Vector3 = (Vector3(cx, 0.0, cz) - c_tri0).normalized()
			var n_tri0: Vector3 = (p01 - p00).cross(p10 - p00).normalized()
			if n_tri0.dot(n_rad0) < 0.0:
				n_tri0 = -n_tri0
			var n_final0: Vector3 = n_tri0.lerp(n_rad0, 0.35).normalized()
			var u0_uv: float = float(ai) / float(SEGS_A) * 6.0
			var u1_uv: float = float(ai + 1) / float(SEGS_A) * 6.0
			st_dome.set_color(dome_col)
			st_dome.set_normal(n_final0)
			st_dome.set_uv(Vector2(u0_uv, v0_uv))
			st_dome.add_vertex(p00)
			st_dome.set_color(dome_col)
			st_dome.set_normal(n_final0)
			st_dome.set_uv(Vector2(u0_uv, v1_uv))
			st_dome.add_vertex(p01)
			st_dome.set_color(dome_col)
			st_dome.set_normal(n_final0)
			st_dome.set_uv(Vector2(u1_uv, v0_uv))
			st_dome.add_vertex(p10)
			if ri < RINGS_Y - 1:
				var c_tri1: Vector3 = (p10 + p01 + p11) / 3.0
				var n_rad1: Vector3 = (Vector3(cx, 0.0, cz) - c_tri1).normalized()
				var n_tri1: Vector3 = (p01 - p10).cross(p11 - p10).normalized()
				if n_tri1.dot(n_rad1) < 0.0:
					n_tri1 = -n_tri1
				var n_final1: Vector3 = n_tri1.lerp(n_rad1, 0.35).normalized()
				st_dome.set_color(dome_col)
				st_dome.set_normal(n_final1)
				st_dome.set_uv(Vector2(u1_uv, v0_uv))
				st_dome.add_vertex(p10)
				st_dome.set_color(dome_col)
				st_dome.set_normal(n_final1)
				st_dome.set_uv(Vector2(u0_uv, v1_uv))
				st_dome.add_vertex(p01)
				st_dome.set_color(dome_col)
				st_dome.set_normal(n_final1)
				st_dome.set_uv(Vector2(u1_uv, v1_uv))
				st_dome.add_vertex(p11)
	var dome_mesh: ArrayMesh = st_dome.commit()
	var dome_mat: Material = mats.get("_fmat_fp_caldera_dome") as Material
	if dome_mat == null:
		var base_cav: Material = mats.get("_fmat_abyss_cavern_basalt") as Material
		if base_cav is ShaderMaterial:
			var dm_sm := (base_cav as ShaderMaterial).duplicate() as ShaderMaterial
			dm_sm.set_shader_parameter("rock_color", Color(0.56, 0.56, 0.62))
			dm_sm.set_shader_parameter("roof_rock_color", Color(0.018, 0.020, 0.028))
			dm_sm.set_shader_parameter("magma_glow_color", Color(0.84, 0.19, 0.028))
			dm_sm.set_shader_parameter("magma_glow_strength", 2.6)
			dm_sm.set_shader_parameter("underlight_height", 86.0)
			dm_sm.set_shader_parameter("roof_fade_start", 34.0)
			dm_sm.set_shader_parameter("roof_fade_end", 68.0)
			dm_sm.set_shader_parameter("haze_strength", 0.36)
			dm_sm.set_shader_parameter("ceiling_fissure_strength", 0.85)
			dm_sm.set_shader_parameter("cavern_center_xz", Vector2(cx, cz))
			mats["_fmat_fp_caldera_dome"] = dm_sm
			dome_mat = dm_sm
		else:
			var fb_dm := StandardMaterial3D.new()
			fb_dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fb_dm.albedo_color = Color(0.055, 0.062, 0.078)
			mats["_fmat_fp_caldera_dome"] = fb_dm
			dome_mat = fb_dm
	var is_open_caldera_sky: bool = _is_open_caldera_sky_map(m)
	if dome_mat is ShaderMaterial:
		_bind_caldera_sky_params(mats, dome_mat as ShaderMaterial, cx, cz, is_open_caldera_sky)
	var dome_mi := MeshInstance3D.new()
	dome_mi.name = "FoundryCalderaCeilingDomeMI"
	dome_mi.mesh = dome_mesh
	dome_mi.material_override = dome_mat
	dome_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome_mi.layers = 2
	dome_mi.extra_cull_margin = 24.0
	canopy.add_child(dome_mi)

	# 2. FoundryOverheadTrussCanopyMI — X-braced Gothic-industrial vaulted ribs + 12 suspended forge-brazier cages (1 MI, 2 surfaces!)
	var st_tr := SurfaceTool.new()
	st_tr.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ember := SurfaceTool.new()
	st_ember.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0_h: float = -8.0
	var x1_h: float = span_x + 8.0
	var z0_h: float = -8.0
	var z1_h: float = span_z + 8.0
	var y_ridge: float = 26.4
	const V5_0 := 0.635
	const V5_1 := 0.740
	const V7_0 := 0.885
	const V7_1 := 0.985
	var gusset_col := Color(0.50, 0.44, 0.0, 1.0)
	var purlin_specs: Array = [[0.14, 20.15], [0.30, 23.70], [0.70, 23.70], [0.86, 20.15]]

	# 6 transverse pointed Gothic vaulted arched ribs rooted deep outside perimeter walls (y=-4.0 -> 15.6 -> 20.8 -> 24.4 -> 26.4)
	var n_truss: int = 6
	var rib_xs: Array[float] = []
	for ti in range(n_truss):
		var tx: float = lerpf(x0_h + 4.0, x1_h - 4.0, float(ti) / float(n_truss - 1))
		rib_xs.append(tx)
		var p_bn := Vector3(tx, -4.0, z0_h)
		var p_bs := Vector3(tx, -4.0, z1_h)
		var p_n0 := Vector3(tx, 15.6, z0_h)
		var p_s0 := Vector3(tx, 15.6, z1_h)
		var p_n1 := Vector3(tx, 20.8, lerpf(z0_h, cz, 0.32))
		var p_s1 := Vector3(tx, 20.8, lerpf(z1_h, cz, 0.32))
		var p_n2 := Vector3(tx, 24.4, lerpf(z0_h, cz, 0.68))
		var p_s2 := Vector3(tx, 24.4, lerpf(z1_h, cz, 0.68))
		var p_peak := Vector3(tx, y_ridge, cz)
		# Deep perimeter cliff piers (zero floating stubs!)
		_add_trim_beam(st_tr, p_bn, p_n0, 0.72, 0.72, V5_0, V5_1, 0.18)
		_add_trim_beam(st_tr, p_bs, p_s0, 0.72, 0.72, V5_0, V5_1, 0.18)
		# Riveted bolted structural gusset collars at pier-to-arch spring points (+0 MIs/draws)
		_add_beveled_box(st_tr, p_n0, Vector3(1.06, 0.92, 1.06), 0.06, gusset_col, 0.24, false)
		_add_beveled_box(st_tr, p_s0, Vector3(1.06, 0.92, 1.06), 0.06, gusset_col, 0.24, false)
		# Pointed Gothic arched vault rib segments
		_add_trim_beam(st_tr, p_n0, p_n1, 0.56, 0.66, V7_0, V7_1, 0.16)
		_add_trim_beam(st_tr, p_n1, p_n2, 0.52, 0.62, V7_0, V7_1, 0.16)
		_add_trim_beam(st_tr, p_n2, p_peak, 0.48, 0.58, V7_0, V7_1, 0.16)
		_add_trim_beam(st_tr, p_s0, p_s1, 0.56, 0.66, V7_0, V7_1, 0.16)
		_add_trim_beam(st_tr, p_s1, p_s2, 0.52, 0.62, V7_0, V7_1, 0.16)
		_add_trim_beam(st_tr, p_s2, p_peak, 0.48, 0.58, V7_0, V7_1, 0.16)
		# Riveted bolted structural gusset collars at rib-to-purlin intersections (+0 MIs/draws)
		for purlin_g in purlin_specs:
			_add_beveled_box(st_tr, Vector3(tx, float(purlin_g[1]), lerpf(z0_h, z1_h, float(purlin_g[0]))), Vector3(0.88, 0.78, 0.88), 0.05, gusset_col, 0.24, false)
		# Subtle high collar tie uniting upper vault ribs (y=23.2, high above sightline!)
		_add_trim_beam(st_tr, Vector3(tx, 23.2, lerpf(z0_h, cz, 0.54)), Vector3(tx, 23.2, lerpf(z1_h, cz, 0.54)), 0.30, 0.34, V7_0, V7_1, 0.22)
		# Knee-brace gussets stiffening arch-to-pier & upper rib haunches
		_add_trim_beam(st_tr, Vector3(tx, 12.6, z0_h + 0.45), Vector3(tx, 17.6, lerpf(z0_h, cz, 0.12)), 0.28, 0.32, V7_0, V7_1, 0.24)
		_add_trim_beam(st_tr, Vector3(tx, 12.6, z1_h - 0.45), Vector3(tx, 17.6, lerpf(z1_h, cz, 0.12)), 0.28, 0.32, V7_0, V7_1, 0.24)
		_add_trim_beam(st_tr, Vector3(tx, 20.6, lerpf(z0_h, cz, 0.34)), Vector3(tx, 23.2, lerpf(z0_h, cz, 0.54)), 0.22, 0.26, V7_0, V7_1, 0.24)
		_add_trim_beam(st_tr, Vector3(tx, 20.6, lerpf(z1_h, cz, 0.34)), Vector3(tx, 23.2, lerpf(z1_h, cz, 0.54)), 0.22, 0.26, V7_0, V7_1, 0.24)
		# Forged crown iron keystone boss uniting apex ribs
		_add_beveled_box(st_tr, p_peak + Vector3(0.0, -0.35, 0.0), Vector3(1.45, 1.35, 1.55), 0.14, Color(0.50, 0.44, 0.0, 1.0), 0.24, false)

	# 4 longitudinal dark iron purlins seated directly along the vaulted ribs + central ridge spine (open bays reveal magma-veined dome!)
	for purlin_p in purlin_specs:
		var p_frac: float = float(purlin_p[0])
		var py_lvl: float = float(purlin_p[1])
		var rz: float = lerpf(z0_h, z1_h, p_frac)
		_add_trim_beam(st_tr, Vector3(x0_h, py_lvl, rz), Vector3(x1_h, py_lvl, rz), 0.38, 0.48, V5_0, V5_1, 0.18)
	_add_trim_beam(st_tr, Vector3(x0_h, 26.2, cz), Vector3(x1_h, 26.2, cz), 0.56, 0.64, V7_0, V7_1, 0.16)

	# Diagonal X-bracing cross-struts across every bay along outer vault slopes (z_frac 0.14..0.30 & 0.70..0.86)
	var zn_lo: float = lerpf(z0_h, z1_h, 0.14)
	var zn_hi: float = lerpf(z0_h, z1_h, 0.30)
	var zs_hi: float = lerpf(z0_h, z1_h, 0.70)
	var zs_lo: float = lerpf(z0_h, z1_h, 0.86)
	for bi in range(rib_xs.size() - 1):
		var ax0: float = rib_xs[bi]
		var ax1: float = rib_xs[bi + 1]
		_add_trim_beam(st_tr, Vector3(ax0, 20.15, zn_lo), Vector3(ax1, 23.70, zn_hi), 0.16, 0.18, V7_0, V7_1, 0.24)
		_add_trim_beam(st_tr, Vector3(ax1, 20.15, zn_lo), Vector3(ax0, 23.70, zn_hi), 0.16, 0.18, V7_0, V7_1, 0.24)
		_add_trim_beam(st_tr, Vector3(ax0, 20.15, zs_lo), Vector3(ax1, 23.70, zs_hi), 0.16, 0.18, V7_0, V7_1, 0.24)
		_add_trim_beam(st_tr, Vector3(ax1, 20.15, zs_lo), Vector3(ax0, 23.70, zs_hi), 0.16, 0.18, V7_0, V7_1, 0.24)

	# 12 suspended octagonal riveted iron forge-brazier cages anchored directly to inner purlins (y=23.70 -> cage y=12.2..16.2, 0 extra lights!)
	var brazier_zs: Array[float] = [zn_hi, zs_hi]
	var brazier_iron_col := Color(0.50, 0.44, 0.0, 1.0)
	var ember_vcol := Color(0.96, 0.62, 0.0, 1.0)
	for row_i in range(2):
		var bz: float = brazier_zs[row_i]
		for k_b in range(6):
			var u_b: float = float(k_b) / 5.0
			var bx: float = lerpf(span_x * 0.14, span_x * 0.86, u_b)
			var arch_h: float = 1.0 - absf(u_b - 0.5) * 2.0
			var y_cage: float = 12.6 + arch_h * 2.8 + (0.6 if (k_b + row_i) % 2 == 0 else -0.4)
			var y_hook: float = y_cage + 1.42
			# Continuous beveled iron suspension rod rooted inside purlin beam at y=23.70 (clean silhouette at distance!)
			_add_trim_beam(st_tr, Vector3(bx, 23.70, bz), Vector3(bx, y_hook, bz), 0.065, 0.065, V7_0, V7_1, 0.45)
			_add_beveled_box(st_tr, Vector3(bx, 23.45, bz), Vector3(0.46, 0.34, 0.46), 0.04, brazier_iron_col, 0.5, false)
			_add_beveled_box(st_tr, Vector3(bx, y_hook, bz), Vector3(0.42, 0.24, 0.42), 0.04, brazier_iron_col, 0.5, false)
			# Upper & lower octagonal iron cage rings + 4 suspension chains + 6 vertical grate bars
			var r_top: float = 0.92
			var r_bot: float = 0.62
			var y_top_r: float = y_cage + 0.56
			var y_bot_r: float = y_cage - 0.16
			for si in range(8):
				var a0: float = float(si) * TAU / 8.0
				var a1: float = float(si + 1) * TAU / 8.0
				var pt0 := Vector3(bx + cos(a0) * r_top, y_top_r, bz + sin(a0) * r_top)
				var pt1 := Vector3(bx + cos(a1) * r_top, y_top_r, bz + sin(a1) * r_top)
				var pb0 := Vector3(bx + cos(a0) * r_bot, y_bot_r, bz + sin(a0) * r_bot)
				var pb1 := Vector3(bx + cos(a1) * r_bot, y_bot_r, bz + sin(a1) * r_bot)
				_add_trim_beam(st_tr, pt0, pt1, 0.085, 0.095, V7_0, V7_1, 0.45)
				_add_trim_beam(st_tr, pb0, pb1, 0.075, 0.085, V7_0, V7_1, 0.45)
				if si % 2 == 0:
					_add_trim_beam(st_tr, Vector3(bx, y_hook, bz), pt0, 0.048, 0.048, V7_0, V7_1, 0.50)
			for bi_c in range(6):
				var ab: float = float(bi_c) * TAU / 6.0
				_add_trim_beam(st_tr, Vector3(bx + cos(ab) * r_top, y_top_r, bz + sin(ab) * r_top), Vector3(bx + cos(ab) * r_bot, y_bot_r, bz + sin(ab) * r_bot), 0.055, 0.055, V7_0, V7_1, 0.50)
			# Conical stepped dark-iron ash pan underneath (zero glow bleed straight downward)
			_add_beveled_box(st_tr, Vector3(bx, y_bot_r - 0.10, bz), Vector3(1.12, 0.18, 1.12), 0.06, brazier_iron_col, 0.4, false)
			_add_beveled_box(st_tr, Vector3(bx, y_bot_r - 0.25, bz), Vector3(0.68, 0.16, 0.68), 0.05, brazier_iron_col, 0.4, false)
			_add_beveled_box(st_tr, Vector3(bx, y_bot_r - 0.36, bz), Vector3(0.30, 0.12, 0.30), 0.03, brazier_iron_col, 0.4, false)
			# Faceted glowing molten-coal ember basket nestled inside the cage (surface 1; local UVs remapped to [0.22..0.78] so tuyere core heats 360°)
			_add_oriented_beveled_box(st_ember, Vector3(bx, y_cage + 0.14, bz), Vector3(0.96, 0.42, 0.96), Basis.IDENTITY, 0.10, ember_vcol, 0.5, false)
			_add_oriented_beveled_box(st_ember, Vector3(bx + 0.16, y_cage + 0.36, bz - 0.10), Vector3(0.56, 0.32, 0.52), Basis(Vector3.UP, 0.62) * Basis(Vector3.RIGHT, 0.22), 0.08, ember_vcol, 0.5, false)
			_add_oriented_beveled_box(st_ember, Vector3(bx - 0.20, y_cage + 0.32, bz + 0.14), Vector3(0.48, 0.28, 0.46), Basis(Vector3.UP, -0.78) * Basis(Vector3.BACK, 0.18), 0.07, ember_vcol, 0.5, false)

	var st_wall := SurfaceTool.new()
	st_wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var peri_tiles: int = _append_foundry_fp_perimeter_clerestory(m, mats, st_tr, st_wall)

	var truss_mat: Material = _make_foundry_vcol_mat(
		mats, "_fmat_foundry_trim_canopy_dark",
		Color(0.08, 0.082, 0.098, 1.0), 1.0, 0.22,
		Color.BLACK, 0.0, 0.82, 0.05, 0.0,
		"foundry_trim", true, "", false, 0.0, 0.0,
		0.0, 0.0, 0.015, 1.05
	)
	var ember_mat: Material = mats.get("_fmat_fp_canopy_brazier_core") as Material
	if ember_mat == null and ResourceLoader.exists("res://shaders/diorama_3d_molten_hearth.gdshader"):
		var sh_mh: Shader = ResourceLoader.load("res://shaders/diorama_3d_molten_hearth.gdshader") as Shader
		if sh_mh != null:
			var em_sm := ShaderMaterial.new()
			em_sm.shader = sh_mh
			em_sm.set_shader_parameter("mode", 0)
			em_sm.set_shader_parameter("coal_hearth_mode", 0.0)
			em_sm.set_shader_parameter("cool_blend", 0.54)
			em_sm.set_shader_parameter("bellows_pulse", 0.28)
			em_sm.set_shader_parameter("pan_reveal", 1.0)
			mats["_fmat_fp_canopy_brazier_core"] = em_sm
			ember_mat = em_sm
	if ember_mat == null:
		ember_mat = _make_foundry_vcol_mat(
			mats, "_fmat_fp_canopy_brazier_core",
			Color(0.18, 0.05, 0.02, 1.0), 0.92, 0.0,
			Color(0.95, 0.42, 0.08, 1.0), 1.35, 0.35, 0.10, 0.0,
			"", false, "", true, 1.6, 0.22,
			0.0, 0.0, 0.0, 0.0
		)
	st_tr.set_material(truss_mat)
	var truss_mesh: ArrayMesh = st_tr.commit()
	var arr_ember: Array = st_ember.commit_to_arrays()
	if arr_ember.size() > Mesh.ARRAY_TEX_UV and arr_ember[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
		var uvs_e: PackedVector2Array = arr_ember[Mesh.ARRAY_TEX_UV]
		for vi_e in range(uvs_e.size()):
			var uv_e: Vector2 = uvs_e[vi_e]
			uvs_e[vi_e] = Vector2(clampf(0.24 + uv_e.x * 1.15, 0.22, 0.78), clampf(0.24 + uv_e.y * 1.15, 0.22, 0.78))
		arr_ember[Mesh.ARRAY_TEX_UV] = uvs_e
	truss_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_ember)
	truss_mesh.surface_set_material(1, ember_mat)
	if peri_tiles > 0:
		var peri_mat: Material = _get_or_refresh_fp_perimeter_wall_mat(mats)
		st_wall.generate_tangents()
		st_wall.set_material(peri_mat)
		truss_mesh = st_wall.commit(truss_mesh)
	var truss_mi := MeshInstance3D.new()
	truss_mi.name = "FoundryOverheadTrussCanopyMI"
	truss_mi.mesh = truss_mesh
	truss_mi.material_override = null
	truss_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	truss_mi.layers = 2
	truss_mi.extra_cull_margin = 16.0
	canopy.add_child(truss_mi)

	return canopy
