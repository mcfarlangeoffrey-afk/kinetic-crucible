class_name FoundryAtmosphere
extends RefCounted

## Foundry Campaign 1 ("Cathedral of Iron") — Atmosphere, GI Mood/Bounce & Architectural Placement Helper.
## Strictly read-only on `m` (Node2D / Main) with zero preload of Main.gd.
##
## DioramaGI.gd contract notes (verified against scripts/DioramaGI.gd):
##   - Image format: Image.FORMAT_RGBA8, dimensions (2 * map_w) x (2 * map_h).
##   - RGB encodes linear HDR bounce radiance in [0.0, 2.0] via byte = clampi(round(v * 127.5), 0, 255).
##     Shaders decode via `gi_s.rgb * 2.0 * gi_strength` (diorama_3d_world / world_wall / character_opaque).
##   - Alpha stores smooth 2x2 sub-texel wall & elevation crevice AO (64..255 open, 112 blocked wall).
##     `apply_foundry_mood_and_bounce` preserves the alpha channel verbatim.
##   - Coordinate mapping: tile (tx, ty) maps to sub-texels [2*tx..2*tx+1, 2*ty..2*ty+1];
##     world XZ maps to UV = world_pos.xz / Vector2(map_w * TILE_3D, map_h * TILE_3D).

const TILE_3D: float = 2.0
const ELEV_STEP_Y: float = 1.15
const WALL_H: float = 3.15
const OUTER_COLLAR_MULT: float = 1.18
const ABYSS_Y: float = -18.5

const HDR_ENCODE_SCALE: float = 127.5 # linear 0.0..2.0 -> 0..255
const HDR_DECODE_SCALE: float = 2.0 / 255.0
const MOOD_LINEAR_GAIN: float = 0.86
const VAULT_ARCH_BASE_SPAN: float = 8.0 # foundry_vault_arch.glb spans local x = -4.0..+4.0
const SMOKESTACK_TIP_LOCAL_Y: float = 2.25
const WALL_CHAMFER_M: float = 0.46
const CHAMFER_DIAG_INSET: float = 0.24
const _CHAMFER_NW: int = 1
const _CHAMFER_NE: int = 2
const _CHAMFER_SE: int = 4
const _CHAMFER_SW: int = 8

const _CARDINALS: Array[Vector2i] = [
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 0),
	Vector2i(-1, 0),
]

# Precomputed palette colors (sRGB hex from Cathedral of Iron art direction)
const _COL_SPAWN := Color(0.356863, 0.517647, 0.721569, 1.0)     # #5b84b8 cold slate-blue night-draft
const _COL_SMELTER := Color(0.850980, 0.372549, 0.168627, 1.0)   # #d95f2b deep soot-amber-crimson
const _COL_POURING := Color(0.788235, 0.415686, 0.180392, 1.0)   # #c96a2e burnt-umber & molten copper
const _COL_NAVE := Color(0.784314, 0.572549, 0.227451, 1.0)      # #c8923a royal molten-gold chiaroscuro
const _COL_QUENCH := Color(0.219608, 0.698039, 0.768627, 1.0)    # #38b2c4 glacial moonlight-cyan
const _COL_CATWALK := Color(0.435294, 0.596078, 0.800000, 1.0)   # #6f98cc high cool-steel moonlight
const _COL_LOCKHOUSE := Color(0.760784, 0.231373, 0.168627, 1.0) # #c23b2b soot-black & furnace-crimson
const _COL_SHRINE := Color(0.415686, 0.470588, 0.721569, 1.0)    # #6a78b8 pale silver-cobalt
const _COL_FALLBACK_WARM := Color(0.788235, 0.470588, 0.203922, 1.0) # #c97834 warm forge-amber
const _CH5_SHADOW_FLOOR := Vector3(0.042, 0.048, 0.062) # linear HDR shadow floor on open Ch. V floor tiles


static func _elev_to_y(elev: int) -> float:
	if elev <= 0:
		return 0.0
	return float(clampi(elev, 0, 4)) * ELEV_STEP_Y


static func _tile_center_xz(p: Vector2i) -> Vector2:
	return Vector2((float(p.x) + 0.5) * TILE_3D, (float(p.y) + 0.5) * TILE_3D)


static func _get_dict(m: Node2D, prop: String) -> Dictionary:
	var v: Variant = m.get(prop)
	return v as Dictionary if v is Dictionary else {}


static func _get_arr(m: Node2D, prop: String) -> Array:
	var v: Variant = m.get(prop)
	return v as Array if v is Array else []


static func _to_vec2i(v: Variant, fallback: Vector2i = Vector2i(-1, -1)) -> Vector2i:
	if v is Vector2i:
		return v as Vector2i
	if v is Array and (v as Array).size() >= 2:
		var a: Array = v as Array
		return Vector2i(int(a[0]), int(a[1]))
	return fallback


static func _to_rect2i(v: Variant) -> Rect2i:
	if v is Rect2i:
		return v as Rect2i
	if v is Array and (v as Array).size() >= 4:
		var a: Array = v as Array
		return Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))
	return Rect2i(0, 0, 0, 0)


static func _get_player_pos(m: Node2D) -> Vector2i:
	var pe_v: Variant = m.get("player_ent")
	if pe_v is Dictionary:
		var pp: Vector2i = _to_vec2i((pe_v as Dictionary).get("pos", Vector2i(-1, -1)))
		if pp.x >= 0 and pp.y >= 0:
			return pp
	return _to_vec2i(m.get("player_pos"), Vector2i(-1, -1))


static func _get_entry_pos(m: Node2D) -> Vector2i:
	return _to_vec2i(m.get("entry_pos"), Vector2i(-1, -1))


static func _get_stairs_pos(m: Node2D) -> Vector2i:
	return _to_vec2i(m.get("stairs_pos"), Vector2i(-1, -1))


static func _soft_knee(v: float) -> float:
	if not is_finite(v) or v <= 0.0:
		return 0.0
	if v <= 1.45:
		return v
	var ex: float = v - 1.45
	return 1.45 + 0.47 * (ex / (0.47 + ex))


static func _merge_bounce(existing: float, add_v: float) -> float:
	if add_v <= 0.0:
		return existing
	if existing <= 0.0:
		return add_v
	return maxf(existing, add_v) + minf(existing, add_v) * 0.28


static func _is_std_solid_wall(walls_d: Dictionary, p: Vector2i) -> bool:
	if not walls_d.has(p):
		return false
	var wk: String = str(walls_d[p])
	return wk != "CRACKED_WALL" and wk != "PORTCULLIS" and wk != "PORTCULLIS_GATE"


static func _is_isolated_column_wall(
	p: Vector2i,
	mw: int,
	mh: int,
	is_outer_collar: bool,
	walls_d: Dictionary,
	chasms_d: Dictionary,
	doors_d: Dictionary,
	wall_haz_d: Dictionary,
	lm_wall_set: Dictionary
) -> bool:
	if is_outer_collar or str(walls_d.get(p, "")) != "SOLID_STONE":
		return false
	if wall_haz_d.has(p) or lm_wall_set.has(p):
		return false
	var open_cnt: int = 0
	for nd in _CARDINALS:
		var np: Vector2i = p + nd
		if np.x < 0 or np.y < 0 or np.x >= mw or np.y >= mh:
			return false
		if doors_d.has(np) or chasms_d.has(np):
			return false
		if walls_d.has(np):
			if not _is_std_solid_wall(walls_d, np):
				return false
		else:
			open_cnt += 1
	return open_cnt >= 3


static func _get_wall_corner_chamfer_mask(
	p: Vector2i,
	mw: int,
	mh: int,
	walls_d: Dictionary,
	doors_d: Dictionary,
	wall_haz_d: Dictionary,
	lm_wall_set: Dictionary
) -> int:
	if str(walls_d.get(p, "")) != "SOLID_STONE":
		return 0
	if wall_haz_d.has(p) or lm_wall_set.has(p):
		return 0
	var np_w := Vector2i(p.x - 1, p.y)
	var np_e := Vector2i(p.x + 1, p.y)
	var np_n := Vector2i(p.x, p.y - 1)
	var np_s := Vector2i(p.x, p.y + 1)
	var open_w: bool = (p.x - 1 < 0) or (not walls_d.has(np_w) and not doors_d.has(np_w))
	var open_e: bool = (p.x + 1 >= mw) or (not walls_d.has(np_e) and not doors_d.has(np_e))
	var open_n: bool = (p.y - 1 < 0) or (not walls_d.has(np_n) and not doors_d.has(np_n))
	var open_s: bool = (p.y + 1 >= mh) or (not walls_d.has(np_s) and not doors_d.has(np_s))
	var mask: int = 0
	if open_w and open_n:
		mask |= _CHAMFER_NW
	if open_e and open_n:
		mask |= _CHAMFER_NE
	if open_e and open_s:
		mask |= _CHAMFER_SE
	if open_w and open_s:
		mask |= _CHAMFER_SW
	return mask


static func _has_chamfer_corner(mask: int, sx: int, sz: int) -> bool:
	var bit: int = (_CHAMFER_NW if sx < 0 else _CHAMFER_NE) if sz < 0 else (_CHAMFER_SW if sx < 0 else _CHAMFER_SE)
	return (mask & bit) != 0


static func _get_chamfer_corner_inset_xz(mask: int, preferred_yaw: float) -> Vector2:
	if mask == 0:
		return Vector2.ZERO
	var net := Vector2.ZERO
	if (mask & _CHAMFER_NW) != 0:
		net += Vector2(-1.0, -1.0)
	if (mask & _CHAMFER_NE) != 0:
		net += Vector2(1.0, -1.0)
	if (mask & _CHAMFER_SE) != 0:
		net += Vector2(1.0, 1.0)
	if (mask & _CHAMFER_SW) != 0:
		net += Vector2(-1.0, 1.0)
	if net.length_squared() > 0.001:
		return -net.normalized() * CHAMFER_DIAG_INSET
	# Symmetric opposite-corner fallback: inset away from the finial's primary facing corner
	var pref := Vector2(sin(preferred_yaw), cos(preferred_yaw))
	return -pref.normalized() * CHAMFER_DIAG_INSET if pref.length_squared() > 0.001 else Vector2.ZERO


static func _get_chamfer_face_trim_hint(mask: int, nd: Vector2i) -> Vector2:
	if mask == 0:
		return Vector2(0.0, 1.0)
	var c_neg: bool = false
	var c_pos: bool = false
	if nd.y > 0:
		c_neg = (mask & _CHAMFER_SW) != 0
		c_pos = (mask & _CHAMFER_SE) != 0
	elif nd.y < 0:
		c_neg = (mask & _CHAMFER_NW) != 0
		c_pos = (mask & _CHAMFER_NE) != 0
	elif nd.x > 0:
		c_neg = (mask & _CHAMFER_NE) != 0
		c_pos = (mask & _CHAMFER_SE) != 0
	elif nd.x < 0:
		c_neg = (mask & _CHAMFER_NW) != 0
		c_pos = (mask & _CHAMFER_SW) != 0
	if c_neg and c_pos:
		return Vector2(0.0, 0.50)
	if c_neg:
		return Vector2(WALL_CHAMFER_M * 0.5, 0.62)
	if c_pos:
		return Vector2(-WALL_CHAMFER_M * 0.5, 0.62)
	return Vector2(0.0, 1.0)


static func _has_open_neighbor_raw(walls_d: Dictionary, mw: int, mh: int, p: Vector2i, rad: int) -> bool:
	if p.y + 1 < mh and not walls_d.has(Vector2i(p.x, p.y + 1)):
		return true
	if p.y - 1 >= 0 and not walls_d.has(Vector2i(p.x, p.y - 1)):
		return true
	if p.x + 1 < mw and not walls_d.has(Vector2i(p.x + 1, p.y)):
		return true
	if p.x - 1 >= 0 and not walls_d.has(Vector2i(p.x - 1, p.y)):
		return true
	if rad <= 1:
		for dy_i in [-1, 1]:
			var ny_i: int = p.y + int(dy_i)
			if ny_i < 0 or ny_i >= mh:
				continue
			for dx_i in [-1, 1]:
				var nx_i: int = p.x + int(dx_i)
				if nx_i >= 0 and nx_i < mw and not walls_d.has(Vector2i(nx_i, ny_i)):
					return true
		return false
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


## Replicates Diorama3DBuilder._compute_wall_top_y_region identically.
## Maps built standard wall Vector2i -> Vector3(base_y, top_y, is_outer_collar_01).
static func _compute_wall_top_y_map(walls_d: Dictionary, elev_d: Dictionary, mw: int, mh: int) -> Dictionary:
	var out: Dictionary = {}
	for wy in range(mh):
		for wx in range(mw):
			var wp := Vector2i(wx, wy)
			if not _is_std_solid_wall(walls_d, wp):
				continue
			if not _has_open_neighbor_raw(walls_d, mw, mh, wp, 2):
				continue
			var is_oc: bool = not _has_open_neighbor_raw(walls_d, mw, mh, wp, 1)
			var m_ae: int = 0
			if is_oc:
				var r2_max: int = 0
				for dy_r in range(-2, 3):
					var ny_r: int = wy + dy_r
					if ny_r < 0 or ny_r >= mh:
						continue
					for dx_r in range(-2, 3):
						var nx_r: int = wx + dx_r
						if nx_r >= 0 and nx_r < mw:
							var np2 := Vector2i(nx_r, ny_r)
							if not walls_d.has(np2):
								r2_max = maxi(r2_max, int(elev_d.get(np2, 1)))
				m_ae = maxi(0, r2_max - 1)
			else:
				for nd in _CARDINALS:
					var np: Vector2i = wp + nd
					if np.x >= 0 and np.y >= 0 and np.x < mw and np.y < mh and not walls_d.has(np):
						m_ae = maxi(m_ae, int(elev_d.get(np, 1)))
			var base_y: float = _elev_to_y(m_ae)
			var top_y: float = base_y + (WALL_H * OUTER_COLLAR_MULT if is_oc else WALL_H)
			out[wp] = Vector3(base_y, top_y, 1.0 if is_oc else 0.0)
	return out


static func _collect_shrine_positions(m: Node2D) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen: Dictionary = {}
	for ev in _get_arr(m, "entities"):
		if not (ev is Dictionary):
			continue
		var e: Dictionary = ev as Dictionary
		if str(e.get("kind", "")) == "PROP" and str(e.get("prop_kind", "")).to_upper() == "SHRINE":
			var sp: Vector2i = _to_vec2i(e.get("pos", Vector2i(-1, -1)))
			if sp.x >= 0 and sp.y >= 0 and not seen.has(sp):
				seen[sp] = true
				out.append(sp)
	for pv in _get_arr(m, "props"):
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		if str(p.get("prop_kind", "")).to_upper() == "SHRINE":
			var sp2: Vector2i = _to_vec2i(p.get("pos", Vector2i(-1, -1)))
			if sp2.x >= 0 and sp2.y >= 0 and not seen.has(sp2):
				seen[sp2] = true
				out.append(sp2)
	return out


static func _collect_island_tiles(start: Vector2i, walls_d: Dictionary, chasms_d: Dictionary, mw: int, mh: int, max_dist: int, max_count: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if start.x < 0 or start.y < 0 or start.x >= mw or start.y >= mh:
		return out
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = [start]
	var dists: Array[int] = [0]
	visited[start] = true
	var qhead: int = 0
	while qhead < queue.size() and out.size() <= max_count:
		var cur: Vector2i = queue[qhead]
		var cd: int = dists[qhead]
		qhead += 1
		out.append(cur)
		if cd >= max_dist:
			continue
		for nd in _CARDINALS:
			var np: Vector2i = cur + nd
			if np.x < 0 or np.y < 0 or np.x >= mw or np.y >= mh:
				continue
			if visited.has(np) or walls_d.has(np) or chasms_d.has(np):
				continue
			visited[np] = true
			queue.append(np)
			dists.append(cd + 1)
	return out


static func _hash_tile(x: int, y: int, salt: int = 0) -> float:
	var h: int = (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	h = h & 0x7fffffff
	return float(h % 10007) / 10007.0


# ==============================================================================
# 1. Room Mood Palette
# ==============================================================================

## Returns `{ "tint": Color, "strength": float }` for a Foundry room name + elevation.
## Matches by case-insensitive keywords so future Foundry maps inherit the palette automatically.
static func get_room_mood_color(room_name: String, elev: int) -> Dictionary:
	var rn: String = room_name.to_lower()
	# Order matters: more specific rooms (Shrine, Quench, Nave) before broader terms (Vaulted, Gallery, Stamping).
	if rn.contains("shrine") or rn.contains("tempering") or rn.contains("leyline") or rn.contains("sanctum") or rn.contains("altar"):
		return {"tint": _COL_SHRINE, "strength": 0.78}
	if rn.contains("quench") or rn.contains("hoist") or rn.contains("sunken") or rn.contains("sump") or rn.contains("cistern"):
		return {"tint": _COL_QUENCH, "strength": 0.72}
	if rn.contains("overseer") or rn.contains("crucible") or rn.contains("nave") or rn.contains("arena") or rn.contains("cathedral") or rn.contains("central"):
		return {"tint": _COL_NAVE, "strength": 0.50}
	if rn.contains("lockhouse") or rn.contains("dispatch") or rn.contains("press") or rn.contains("vaulted") or rn.contains("stamping"):
		return {"tint": _COL_LOCKHOUSE, "strength": 0.56}
	if rn.contains("sniper") or rn.contains("catwalk") or rn.contains("foreman"):
		return {"tint": _COL_CATWALK, "strength": 0.64}
	if rn.contains("smelter") or rn.contains("valve") or rn.contains("blast") or rn.contains("exhaust") or rn.contains("kiln") or rn.contains("furnace"):
		return {"tint": _COL_SMELTER, "strength": 0.54}
	if rn.contains("pouring") or rn.contains("terrace") or rn.contains("casting") or rn.contains("slag") or rn.contains("foundry"):
		return {"tint": _COL_POURING, "strength": 0.48}
	if rn.contains("parapet") or rn.contains("ore") or rn.contains("charging") or rn.contains("spawn") or rn.contains("arrival") or rn.contains("overlook") or rn.contains("loading") or rn.contains("gatehouse"):
		return {"tint": _COL_SPAWN, "strength": 0.64}
	if rn.contains("gallery"):
		return {"tint": _COL_CATWALK, "strength": 0.42}

	if elev <= 0:
		return {"tint": _COL_QUENCH, "strength": 0.38}
	if elev >= 4:
		return {"tint": _COL_SPAWN, "strength": 0.36}
	return {"tint": _COL_FALLBACK_WARM, "strength": 0.26}


# ==============================================================================
# 2. GI Mood & Upward Emissive Bounce Injection
# ==============================================================================

static var _gi_cache_sig: Array = []
static var _gi_cache_mw: int = 0
static var _gi_cache_mh: int = 0
static var _gi_cache_pw: int = 0
static var _gi_cache_blk: PackedByteArray = PackedByteArray()
static var _gi_cache_mr: PackedFloat32Array = PackedFloat32Array()
static var _gi_cache_mg: PackedFloat32Array = PackedFloat32Array()
static var _gi_cache_mb: PackedFloat32Array = PackedFloat32Array()
static var _gi_cache_sbr: PackedFloat32Array = PackedFloat32Array() # bellows-modulated bounce (bellows_k = 1.0)
static var _gi_cache_sbg: PackedFloat32Array = PackedFloat32Array()
static var _gi_cache_sbb: PackedFloat32Array = PackedFloat32Array()
static var _gi_cache_cbr: PackedFloat32Array = PackedFloat32Array() # calm-modulated bounce (calm_k = 1.0)
static var _gi_cache_cbg: PackedFloat32Array = PackedFloat32Array()
static var _gi_cache_cbb: PackedFloat32Array = PackedFloat32Array()
static var _gi_cache_vdamp: PackedFloat32Array = PackedFloat32Array() # violet/cool spill dampening (0..0.48)
static var _gi_cache_act_idx: PackedInt32Array = PackedInt32Array()
static var _gi_cache_act_off: PackedInt32Array = PackedInt32Array()


static func _stamp_radial_padded(
	br: PackedFloat32Array,
	bg: PackedFloat32Array,
	bb: PackedFloat32Array,
	blk: PackedByteArray,
	mw: int,
	mh: int,
	pw: int,
	cx: float,
	cz: float,
	radius: float,
	cr: float,
	cg: float,
	cb: float,
	allow_chasm: bool
) -> void:
	var ri: int = int(ceil(radius))
	var x0: int = maxi(0, int(floor(cx)) - ri)
	var x1: int = mini(mw - 1, int(ceil(cx)) + ri)
	var y0: int = maxi(0, int(floor(cz)) - ri)
	var y1: int = mini(mh - 1, int(ceil(cz)) + ri)
	var r2: float = radius * radius
	var inv_r: float = 1.0 / maxf(0.25, radius)
	var max_b: int = 2 if allow_chasm else 0
	for ty in range(y0, y1 + 1):
		var dy: float = float(ty) - cz
		var dy2: float = dy * dy
		var row: int = (ty + 1) * pw + 1
		for tx in range(x0, x1 + 1):
			var idx: int = row + tx
			var bv: int = blk[idx]
			if bv == 1 or bv > max_b:
				continue
			var dx: float = float(tx) - cx
			var d2: float = dx * dx + dy2
			if d2 >= r2:
				continue
			var u: float = 1.0 - sqrt(d2) * inv_r
			var w: float = u * u * (1.25 - 0.25 * u)
			var ar: float = cr * w
			var or0: float = br[idx]
			br[idx] = ar if or0 <= 0.0 else (maxf(or0, ar) + minf(or0, ar) * 0.28)
			var ag: float = cg * w
			var og0: float = bg[idx]
			bg[idx] = ag if og0 <= 0.0 else (maxf(og0, ag) + minf(og0, ag) * 0.28)
			var ab: float = cb * w
			var ob0: float = bb[idx]
			bb[idx] = ab if ob0 <= 0.0 else (maxf(ob0, ab) + minf(ob0, ab) * 0.28)


static func _mood_to_linear_vec(tint: Color, strength: float) -> Vector3:
	var lin: Color = tint.srgb_to_linear()
	var gain: float = clampf(strength, 0.0, 1.5) * MOOD_LINEAR_GAIN
	return Vector3(lin.r * gain, lin.g * gain, lin.b * gain)


static func _compute_doors_hash(doors_d: Dictionary) -> int:
	var sig: int = 17
	for dp in doors_d:
		if dp is Vector2i:
			var dv: Vector2i = dp as Vector2i
			var dd: Variant = doors_d[dp]
			var is_open: int = 1 if (dd is Dictionary and bool((dd as Dictionary).get("open", false))) else 0
			var ph: int = (dv.x * 73856093) ^ (dv.y * 19349663)
			sig = sig ^ (ph if is_open == 0 else ((ph * 31) ^ 83492791))
	return sig


static func _rebuild_gi_cache(
	mw: int,
	mh: int,
	m: Node2D,
	walls_d: Dictionary,
	doors_d: Dictionary,
	chasms_d: Dictionary,
	elev_d: Dictionary,
	rooms_raw: Array,
	landmarks: Array,
	quenched_d: Dictionary,
	hot_beds_d: Dictionary,
	stairs_p: Vector2i
) -> void:
	var pw: int = mw + 2
	var ph: int = mh + 2
	var pcount: int = pw * ph

	var blk := PackedByteArray()
	blk.resize(pcount)
	blk.fill(0)
	var last_row: int = (ph - 1) * pw
	for px in range(pw):
		blk[px] = 1
		blk[last_row + px] = 1
	for py in range(ph):
		var pr: int = py * pw
		blk[pr] = 1
		blk[pr + pw - 1] = 1

	for wp in walls_d:
		if wp is Vector2i:
			var wv: Vector2i = wp as Vector2i
			if wv.x >= 0 and wv.y >= 0 and wv.x < mw and wv.y < mh:
				blk[(wv.y + 1) * pw + (wv.x + 1)] = 1
	for dp in doors_d:
		if dp is Vector2i:
			var dv: Vector2i = dp as Vector2i
			if dv.x >= 0 and dv.y >= 0 and dv.x < mw and dv.y < mh:
				var dd: Variant = doors_d[dp]
				if not (dd is Dictionary and bool((dd as Dictionary).get("open", false))):
					blk[(dv.y + 1) * pw + (dv.x + 1)] = 1
	for cp in chasms_d:
		if cp is Vector2i:
			var cv: Vector2i = cp as Vector2i
			if cv.x >= 0 and cv.y >= 0 and cv.x < mw and cv.y < mh:
				var ci: int = (cv.y + 1) * pw + (cv.x + 1)
				if blk[ci] == 0:
					blk[ci] = 2

	var elev_arr := PackedInt32Array()
	elev_arr.resize(pcount)
	elev_arr.fill(1)
	for ep in elev_d:
		if ep is Vector2i:
			var ev: Vector2i = ep as Vector2i
			if ev.x >= 0 and ev.y >= 0 and ev.x < mw and ev.y < mh:
				elev_arr[(ev.y + 1) * pw + (ev.x + 1)] = int(elev_d[ep])

	# Collect active (non-wall) and open (floor-only) padded indices & 2x RGBA8 byte offsets
	var stride_2x: int = mw * 8
	var open_idx := PackedInt32Array(); open_idx.resize(mw * mh)
	var act_idx := PackedInt32Array(); act_idx.resize(mw * mh)
	var act_off := PackedInt32Array(); act_off.resize(mw * mh)
	var oc: int = 0
	var ac: int = 0
	var fb_low: Vector3 = _mood_to_linear_vec(_COL_QUENCH, 0.36)
	var fb_mid: Vector3 = _mood_to_linear_vec(_COL_FALLBACK_WARM, 0.24)
	var fb_high: Vector3 = _mood_to_linear_vec(_COL_SPAWN, 0.36)
	var mr := PackedFloat32Array(); mr.resize(pcount); mr.fill(0.0)
	var mg := PackedFloat32Array(); mg.resize(pcount); mg.fill(0.0)
	var mb := PackedFloat32Array(); mb.resize(pcount); mb.fill(0.0)

	for ty in range(mh):
		var prow: int = (ty + 1) * pw + 1
		var brow: int = (ty * 2) * stride_2x
		for tx in range(mw):
			var idx: int = prow + tx
			var bv: int = blk[idx]
			if bv == 1:
				continue
			act_idx[ac] = idx
			act_off[ac] = brow + tx * 8
			ac += 1
			if bv == 0:
				open_idx[oc] = idx
				oc += 1
				var ez: int = elev_arr[idx]
				if ez <= 0:
					mr[idx] = fb_low.x; mg[idx] = fb_low.y; mb[idx] = fb_low.z
				elif ez >= 4:
					mr[idx] = fb_high.x; mg[idx] = fb_high.y; mb[idx] = fb_high.z
				else:
					mr[idx] = fb_mid.x; mg[idx] = fb_mid.y; mb[idx] = fb_mid.z
	open_idx.resize(oc)
	act_idx.resize(ac)
	act_off.resize(ac)

	# Paint sorted room_meta rects (descending area so smaller specialized chambers win overlaps)
	var rooms_sorted: Array = []
	for rm_v in rooms_raw:
		if not (rm_v is Dictionary):
			continue
		var rm: Dictionary = rm_v as Dictionary
		var rr: Rect2i = _to_rect2i(rm.get("rect", Rect2i(0, 0, 0, 0)))
		if rr.size.x <= 0 or rr.size.y <= 0:
			continue
		rooms_sorted.append({"name": str(rm.get("name", "")), "rect": rr, "area": rr.size.x * rr.size.y})
	rooms_sorted.sort_custom(func(a: Variant, b: Variant) -> bool:
		return int((a as Dictionary)["area"]) > int((b as Dictionary)["area"])
	)
	for r_item in rooms_sorted:
		var rd: Dictionary = r_item as Dictionary
		var rr: Rect2i = rd["rect"] as Rect2i
		var mid_x: int = clampi(rr.position.x + (rr.size.x >> 1), 0, mw - 1)
		var mid_y: int = clampi(rr.position.y + (rr.size.y >> 1), 0, mh - 1)
		var mood_d: Dictionary = get_room_mood_color(str(rd["name"]), elev_arr[(mid_y + 1) * pw + (mid_x + 1)])
		var mv: Vector3 = _mood_to_linear_vec(mood_d["tint"] as Color, float(mood_d["strength"]))
		var rx0: int = maxi(0, rr.position.x)
		var ry0: int = maxi(0, rr.position.y)
		var rx1: int = mini(mw, rr.position.x + rr.size.x)
		var ry1: int = mini(mh, rr.position.y + rr.size.y)
		for ty in range(ry0, ry1):
			var row: int = (ty + 1) * pw + 1
			for tx in range(rx0, rx1):
				var idx: int = row + tx
				if blk[idx] == 0:
					mr[idx] = mv.x; mg[idx] = mv.y; mb[idx] = mv.z

	# Two inlined wall/chasm-aware separable tent blur passes strictly over `open_idx` (zero bounds checks!)
	var tr := PackedFloat32Array(); tr.resize(pcount); tr.fill(0.0)
	var tg := PackedFloat32Array(); tg.resize(pcount); tg.fill(0.0)
	var tb := PackedFloat32Array(); tb.resize(pcount); tb.fill(0.0)
	for _pass in range(2):
		for k in range(oc):
			var idx: int = open_idx[k]
			var ar: float = mr[idx] * 0.50; var ag: float = mg[idx] * 0.50; var ab: float = mb[idx] * 0.50
			var ws: float = 0.50
			if blk[idx - 1] == 0:
				ar += mr[idx - 1] * 0.25; ag += mg[idx - 1] * 0.25; ab += mb[idx - 1] * 0.25; ws += 0.25
			if blk[idx + 1] == 0:
				ar += mr[idx + 1] * 0.25; ag += mg[idx + 1] * 0.25; ab += mb[idx + 1] * 0.25; ws += 0.25
			var iw: float = 1.0 / ws
			tr[idx] = ar * iw; tg[idx] = ag * iw; tb[idx] = ab * iw
		for k in range(oc):
			var idx: int = open_idx[k]
			var ar2: float = tr[idx] * 0.50; var ag2: float = tg[idx] * 0.50; var ab2: float = tb[idx] * 0.50
			var ws2: float = 0.50
			if blk[idx - pw] == 0:
				ar2 += tr[idx - pw] * 0.25; ag2 += tg[idx - pw] * 0.25; ab2 += tb[idx - pw] * 0.25; ws2 += 0.25
			if blk[idx + pw] == 0:
				ar2 += tr[idx + pw] * 0.25; ag2 += tg[idx + pw] * 0.25; ab2 += tb[idx + pw] * 0.25; ws2 += 0.25
			var iw2: float = 1.0 / ws2
			mr[idx] = ar2 * iw2; mg[idx] = ag2 * iw2; mb[idx] = ab2 * iw2

	# Accumulate bellows-modulated and calm-modulated unit-gain bounce buffers
	var sbr := PackedFloat32Array(); sbr.resize(pcount); sbr.fill(0.0)
	var sbg := PackedFloat32Array(); sbg.resize(pcount); sbg.fill(0.0)
	var sbb := PackedFloat32Array(); sbb.resize(pcount); sbb.fill(0.0)
	var cbr := PackedFloat32Array(); cbr.resize(pcount); cbr.fill(0.0)
	var cbg := PackedFloat32Array(); cbg.resize(pcount); cbg.fill(0.0)
	var cbb := PackedFloat32Array(); cbb.resize(pcount); cbb.fill(0.0)
	var vdamp := PackedFloat32Array(); vdamp.resize(pcount); vdamp.fill(0.0)

	# Gentle warm-spill dampening inside strongly cool/violet rooms so distant braziers don't muddy moonlight/cyan
	for k in range(oc):
		var idx: int = open_idx[k]
		var rv: float = mr[idx]; var bv2: float = mb[idx]
		if bv2 > 0.16 and bv2 > rv * 1.45:
			vdamp[idx] = clampf((bv2 - rv) * 0.95, 0.0, 0.34)

	var grotto_mood: Vector3 = _mood_to_linear_vec(Color(0.45, 0.32, 0.88, 1.0), 0.78)
	for lv in landmarks:
		if not (lv is Dictionary):
			continue
		var slm: Dictionary = lv as Dictionary
		var sk: String = str(slm.get("kind", "")).to_upper()
		var sp: Vector2i = _to_vec2i(slm.get("pos", Vector2i(-1, -1)))
		if sp.x < 0 or sp.y < 0 or sp.x >= mw or sp.y >= mh:
			continue
		var sdir: Vector2i = _to_vec2i(slm.get("dir", Vector2i(0, 1)), Vector2i(0, 1))
		if sdir == Vector2i.ZERO:
			sdir = Vector2i(0, 1)

		if sk == "SABOTEUR_WORKBENCH":
			var island: Array[Vector2i] = _collect_island_tiles(sp, walls_d, chasms_d, mw, mh, 5, 42)
			if island.size() <= 40:
				for itp in island:
					var ii: int = (itp.y + 1) * pw + (itp.x + 1)
					if blk[ii] == 0:
						mr[ii] = lerpf(mr[ii], grotto_mood.x, 0.88)
						mg[ii] = lerpf(mg[ii], grotto_mood.y, 0.88)
						mb[ii] = lerpf(mb[ii], grotto_mood.z, 0.88)
						vdamp[ii] = maxf(vdamp[ii], 0.32)
			else:
				_stamp_radial_padded(cbr, cbg, cbb, blk, mw, mh, pw, float(sp.x), float(sp.y), 3.4, 0.28, 0.14, 0.68, false)
			_stamp_radial_padded(cbr, cbg, cbb, blk, mw, mh, pw, float(sp.x), float(sp.y), 2.3, 0.62, 0.30, 0.08, false)
		elif sk == "COLOSSUS_MOLD":
			if not quenched_d.has(sp):
				_stamp_radial_padded(sbr, sbg, sbb, blk, mw, mh, pw, float(sp.x), float(sp.y), 4.4, 1.12, 0.60, 0.12, true)
		elif sk == "BLAST_FURNACE":
			_stamp_radial_padded(sbr, sbg, sbb, blk, mw, mh, pw, float(sp.x) + float(sdir.x) * 0.95, float(sp.y) + float(sdir.y) * 0.95, 3.6, 0.92, 0.33, 0.055, true)
		elif sk == "MOLTEN_CASCADE":
			_stamp_radial_padded(sbr, sbg, sbb, blk, mw, mh, pw, float(sp.x) + float(sdir.x) * 0.85, float(sp.y) + float(sdir.y) * 0.85, 3.5, 0.94, 0.38, 0.075, true)
		elif sk == "SLAG_CHANNEL":
			var slen: int = clampi(int(slm.get("length", 1)), 1, 12)
			for si in range(slen):
				var stp: Vector2i = sp + sdir * si
				if stp.x >= 0 and stp.y >= 0 and stp.x < mw and stp.y < mh:
					_stamp_radial_padded(sbr, sbg, sbb, blk, mw, mh, pw, float(stp.x), float(stp.y), 2.3, 0.62, 0.19, 0.03, true)
		elif sk == "CASTING_BED":
			if not quenched_d.has(sp) and not hot_beds_d.has(sp):
				_stamp_radial_padded(sbr, sbg, sbb, blk, mw, mh, pw, float(sp.x), float(sp.y), 2.7, 0.56, 0.21, 0.04, false)

	for hbp in hot_beds_d:
		if hbp is Vector2i and not quenched_d.has(hbp):
			var hp: Vector2i = hbp as Vector2i
			if hp.x >= 0 and hp.y >= 0 and hp.x < mw and hp.y < mh:
				_stamp_radial_padded(sbr, sbg, sbb, blk, mw, mh, pw, float(hp.x), float(hp.y), 2.9, 0.72, 0.26, 0.045, false)

	# Shrines: vivid storm-violet / arcane cobalt aura clashing cleanly against nearby forge amber.
	var shrines: Array[Vector2i] = _collect_shrine_positions(m)
	for shp in shrines:
		if shp.x < 0 or shp.y < 0 or shp.x >= mw or shp.y >= mh:
			continue
		var srad: float = 4.8
		var srad2: float = srad * srad
		var inv_sr: float = 1.0 / srad
		var sx0: int = maxi(0, shp.x - 5); var sx1: int = mini(mw - 1, shp.x + 5)
		var sy0: int = maxi(0, shp.y - 5); var sy1: int = mini(mh - 1, shp.y + 5)
		for ty in range(sy0, sy1 + 1):
			var dy: float = float(ty - shp.y); var dy2: float = dy * dy
			var row: int = (ty + 1) * pw + 1
			for tx in range(sx0, sx1 + 1):
				var idx: int = row + tx
				if blk[idx] != 0:
					continue
				var dx: float = float(tx - shp.x)
				var d2: float = dx * dx + dy2
				if d2 >= srad2:
					continue
				var u: float = 1.0 - sqrt(d2) * inv_sr
				var w: float = u * u
				var ar: float = 0.46 * w; var ag: float = 0.22 * w; var ab: float = 1.32 * w
				var or0: float = cbr[idx]; cbr[idx] = ar if or0 <= 0.0 else (maxf(or0, ar) + minf(or0, ar) * 0.28)
				var og0: float = cbg[idx]; cbg[idx] = ag if og0 <= 0.0 else (maxf(og0, ag) + minf(og0, ag) * 0.28)
				var ob0: float = cbb[idx]; cbb[idx] = ab if ob0 <= 0.0 else (maxf(ob0, ab) + minf(ob0, ab) * 0.28)
				vdamp[idx] = maxf(vdamp[idx], w * 0.48)

	# Exit Dais (stairs_pos): imperial burnished gold radial wash.
	if stairs_p.x >= 0 and stairs_p.y >= 0 and stairs_p.x < mw and stairs_p.y < mh:
		_stamp_radial_padded(cbr, cbg, cbb, blk, mw, mh, pw, float(stairs_p.x), float(stairs_p.y), 3.8, 0.88, 0.54, 0.11, false)

	# Chasm magma bed, molten rim under-glow & cached Chasm-Edge Volcanic Up-Bounce (2.2-tile radius, open floor only).
	var chasm_rim_seen := PackedByteArray()
	chasm_rim_seen.resize(pcount)
	chasm_rim_seen.fill(0)
	for cp in chasms_d:
		if not (cp is Vector2i):
			continue
		var cv: Vector2i = cp as Vector2i
		if cv.x < 0 or cv.y < 0 or cv.x >= mw or cv.y >= mh:
			continue
		var cidx: int = (cv.y + 1) * pw + (cv.x + 1)
		if blk[cidx] == 2:
			sbr[cidx] = maxf(sbr[cidx], 0.34); sbg[cidx] = maxf(sbg[cidx], 0.105); sbb[cidx] = maxf(sbb[cidx], 0.018)
		for nd_i in range(4):
			var nd_v: Vector2i = _CARDINALS[nd_i]
			var ntx: int = cv.x + nd_v.x
			var nty: int = cv.y + nd_v.y
			var nidx: int = (nty + 1) * pw + (ntx + 1)
			if blk[nidx] == 0:
				var ek: float = 0.78 if elev_arr[nidx] >= 4 else 1.0
				var rr0: float = 0.26 * ek; var rg0: float = 0.082 * ek; var rb0: float = 0.015 * ek
				if rr0 > sbr[nidx]: sbr[nidx] = rr0
				if rg0 > sbg[nidx]: sbg[nidx] = rg0
				if rb0 > sbb[nidx]: sbb[nidx] = rb0
				if blk[cidx] == 2 and chasm_rim_seen[nidx] == 0:
					chasm_rim_seen[nidx] = 1
					_stamp_radial_padded(cbr, cbg, cbb, blk, mw, mh, pw, float(ntx), float(nty), 2.2, 0.20, 0.08, 0.025, false)

	_gi_cache_mw = mw
	_gi_cache_mh = mh
	_gi_cache_pw = pw
	_gi_cache_blk = blk
	_gi_cache_mr = mr; _gi_cache_mg = mg; _gi_cache_mb = mb
	_gi_cache_sbr = sbr; _gi_cache_sbg = sbg; _gi_cache_sbb = sbb
	_gi_cache_cbr = cbr; _gi_cache_cbg = cbg; _gi_cache_cbb = cbb
	_gi_cache_vdamp = vdamp
	_gi_cache_act_idx = act_idx
	_gi_cache_act_off = act_off


## Smoothly injects the 8-room Foundry palette, Secret Grotto amethyst-candlelight,
## Exit Dais imperial gold, and directional upward emissive bounce into a DioramaGI Image.
## Preserves the alpha (2x2 crevice AO) channel untouched.
static func apply_foundry_mood_and_bounce(img: Image, m: Node2D, bellows_pulse: float = 0.0) -> void:
	if img == null or m == null:
		return
	var gw: int = img.get_width()
	var gh: int = img.get_height()
	if gw <= 0 or gh <= 0:
		return

	var mw_v: Variant = m.get("map_w")
	var mh_v: Variant = m.get("map_h")
	var mw: int = int(mw_v) if (mw_v is int and int(mw_v) > 0) else maxi(1, gw >> 1)
	var mh: int = int(mh_v) if (mh_v is int and int(mh_v) > 0) else maxi(1, gh >> 1)

	var bp: float = clampf(bellows_pulse if is_finite(bellows_pulse) else 0.0, 0.0, 1.0)
	var bellows_k: float = 0.88 + 0.24 * bp
	var calm_k: float = 0.94 + 0.06 * bp

	var walls_d: Dictionary = _get_dict(m, "walls")
	var doors_d: Dictionary = _get_dict(m, "doors")
	var chasms_d: Dictionary = _get_dict(m, "chasms")
	var elev_d: Dictionary = _get_dict(m, "elevation")
	var rooms_raw: Array = _get_arr(m, "room_meta")
	var landmarks: Array = _get_arr(m, "scenic_landmarks")
	var quenched_d: Dictionary = _get_dict(m, "quenched_casting_beds")
	var hot_beds_d: Dictionary = _get_dict(m, "hot_casting_beds")
	var stairs_p: Vector2i = _get_stairs_pos(m)

	var sig: Array = [
		m.get_instance_id(), mw, mh,
		walls_d.size(), walls_d.hash(),
		doors_d.size(), _compute_doors_hash(doors_d),
		chasms_d.size(), chasms_d.hash(),
		elev_d.size(), elev_d.hash(),
		rooms_raw.size(), rooms_raw.hash(), landmarks.size(),
		quenched_d.size(), quenched_d.hash(),
		hot_beds_d.size(), hot_beds_d.hash(),
		stairs_p,
	]
	if sig != _gi_cache_sig or _gi_cache_mw != mw or _gi_cache_mh != mh:
		_rebuild_gi_cache(mw, mh, m, walls_d, doors_d, chasms_d, elev_d, rooms_raw, landmarks, quenched_d, hot_beds_d, stairs_p)
		_gi_cache_sig = sig

	var mr: PackedFloat32Array = _gi_cache_mr
	var mg: PackedFloat32Array = _gi_cache_mg
	var mb: PackedFloat32Array = _gi_cache_mb
	var sbr: PackedFloat32Array = _gi_cache_sbr
	var sbg: PackedFloat32Array = _gi_cache_sbg
	var sbb: PackedFloat32Array = _gi_cache_sbb
	var cbr: PackedFloat32Array = _gi_cache_cbr
	var cbg: PackedFloat32Array = _gi_cache_cbg
	var cbb: PackedFloat32Array = _gi_cache_cbb
	var vdamp: PackedFloat32Array = _gi_cache_vdamp
	var fmt: Image.Format = img.get_format()

	# Fast path: standard DioramaGI 2x RGBA8 image (single loop over active non-wall tiles, zero helper calls!)
	# Mirrors DioramaGI.gd (all 4 sub-texels share smoothed tile RGB; GPU filter_linear blends smoothly; A is preserved).
	if fmt == Image.FORMAT_RGBA8 and gw == mw * 2 and gh == mh * 2:
		var bytes: PackedByteArray = img.get_data()
		var stride: int = gw * 4
		var blk_fast: PackedByteArray = _gi_cache_blk
		var act_idx: PackedInt32Array = _gi_cache_act_idx
		var act_off: PackedInt32Array = _gi_cache_act_off
		var ac: int = act_idx.size()
		for k in range(ac):
			var idx: int = act_idx[k]
			var o0: int = act_off[k]
			var er: float = float(bytes[o0]) * HDR_DECODE_SCALE
			var eg: float = float(bytes[o0 + 1]) * HDR_DECODE_SCALE
			var eb: float = float(bytes[o0 + 2]) * HDR_DECODE_SCALE
			var vd: float = vdamp[idx]
			if vd > 0.001:
				# Fade dampening near peak local flames so lit braziers stay fiery while distant stone reads cool/violet
				var hot_fade: float = 1.0 if er < 0.85 else clampf((1.45 - er) * 1.666667, 0.0, 1.0)
				var dmul: float = 1.0 - vd * hot_fade
				er *= dmul
				if mb[idx] > mr[idx] and mr[idx] > mg[idx] * 1.1:
					eg *= dmul
			var luma: float = er * 0.299 + eg * 0.587 + eb * 0.114
			var mood_k: float = 1.0 - clampf(luma * 0.36, 0.0, 0.50)

			var brv: float = sbr[idx] * bellows_k + cbr[idx] * calm_k
			var bgv: float = sbg[idx] * bellows_k + cbg[idx] * calm_k
			var bbv: float = sbb[idx] * bellows_k + cbb[idx] * calm_k

			var fr: float = (brv if er <= 0.0 else (maxf(er, brv) + minf(er, brv) * 0.28)) + mr[idx] * mood_k
			var fg: float = (bgv if eg <= 0.0 else (maxf(eg, bgv) + minf(eg, bgv) * 0.28)) + mg[idx] * mood_k
			var fb: float = (bbv if eb <= 0.0 else (maxf(eb, bbv) + minf(eb, bbv) * 0.28)) + mb[idx] * mood_k
			if blk_fast[idx] == 0:
				if fr < _CH5_SHADOW_FLOOR.x: fr = _CH5_SHADOW_FLOOR.x
				if fg < _CH5_SHADOW_FLOOR.y: fg = _CH5_SHADOW_FLOOR.y
				if fb < _CH5_SHADOW_FLOOR.z: fb = _CH5_SHADOW_FLOOR.z
			if fr > 1.45:
				var exr: float = fr - 1.45
				fr = 1.45 + 0.47 * (exr / (0.47 + exr))
			if fg > 1.45:
				var exg: float = fg - 1.45
				fg = 1.45 + 0.47 * (exg / (0.47 + exg))
			if fb > 1.45:
				var exb: float = fb - 1.45
				fb = 1.45 + 0.47 * (exb / (0.47 + exb))
			var ri: int = clampi(int(fr * HDR_ENCODE_SCALE + 0.5), 0, 255)
			var gi: int = clampi(int(fg * HDR_ENCODE_SCALE + 0.5), 0, 255)
			var bi: int = clampi(int(fb * HDR_ENCODE_SCALE + 0.5), 0, 255)
			bytes[o0] = ri; bytes[o0 + 1] = gi; bytes[o0 + 2] = bi
			bytes[o0 + 4] = ri; bytes[o0 + 5] = gi; bytes[o0 + 6] = bi
			var o1: int = o0 + stride
			bytes[o1] = ri; bytes[o1 + 1] = gi; bytes[o1 + 2] = bi
			bytes[o1 + 4] = ri; bytes[o1 + 5] = gi; bytes[o1 + 6] = bi
		img.set_data(gw, gh, false, Image.FORMAT_RGBA8, bytes)
		return

	# Generic fallback for non-2x RGBA8 / RGB8 / RGBAF / RGBAH images
	var blk: PackedByteArray = _gi_cache_blk
	var pw: int = _gi_cache_pw
	var is_float: bool = (fmt == Image.FORMAT_RGBAF or fmt == Image.FORMAT_RGBF or fmt == Image.FORMAT_RGBAH or fmt == Image.FORMAT_RGBH)
	var inv_sx: float = float(mw) / float(gw)
	var inv_sy: float = float(mh) / float(gh)
	for py in range(gh):
		var ty: int = clampi(int((float(py) + 0.5) * inv_sy), 0, mh - 1)
		var prow: int = (ty + 1) * pw + 1
		for px in range(gw):
			var tx: int = clampi(int((float(px) + 0.5) * inv_sx), 0, mw - 1)
			var idx: int = prow + tx
			if blk[idx] == 1:
				continue
			var c0: Color = img.get_pixel(px, py)
			var er: float = (c0.r if is_float else c0.r * 2.0) if is_finite(c0.r) else 0.0
			var eg: float = (c0.g if is_float else c0.g * 2.0) if is_finite(c0.g) else 0.0
			var eb: float = (c0.b if is_float else c0.b * 2.0) if is_finite(c0.b) else 0.0
			var luma: float = er * 0.299 + eg * 0.587 + eb * 0.114
			var mood_k: float = 1.0 - clampf(luma * 0.36, 0.0, 0.50)
			var brv: float = sbr[idx] * bellows_k + cbr[idx] * calm_k
			var bgv: float = sbg[idx] * bellows_k + cbg[idx] * calm_k
			var bbv: float = sbb[idx] * bellows_k + cbb[idx] * calm_k
			var raw_fr: float = _merge_bounce(er, brv) + mr[idx] * mood_k
			var raw_fg: float = _merge_bounce(eg, bgv) + mg[idx] * mood_k
			var raw_fb: float = _merge_bounce(eb, bbv) + mb[idx] * mood_k
			if blk[idx] == 0:
				raw_fr = maxf(raw_fr, _CH5_SHADOW_FLOOR.x)
				raw_fg = maxf(raw_fg, _CH5_SHADOW_FLOOR.y)
				raw_fb = maxf(raw_fb, _CH5_SHADOW_FLOOR.z)
			var fr: float = _soft_knee(raw_fr)
			var fg: float = _soft_knee(raw_fg)
			var fb: float = _soft_knee(raw_fb)
			if is_float:
				img.set_pixel(px, py, Color(fr, fg, fb, c0.a))
			else:
				img.set_pixel(px, py, Color(clampf(fr * 0.5, 0.0, 1.0), clampf(fg * 0.5, 0.0, 1.0), clampf(fb * 0.5, 0.0, 1.0), c0.a))


# ==============================================================================
# 3. Cathedral Architectural & Abyss Placements
# ==============================================================================

static func _empty_placements() -> Dictionary:
	var empty_amethyst: Array[Rect2i] = []
	return {
		"vault_arches": [],
		"smokestacks": [],
		"corner_finials": [],
		"abyss_props": [],
		"abyss_waterfalls": [],
		"gantry_shadows": [],
		"parallax_chains": [],
		"amethyst_rooms": empty_amethyst,
	}


static func _room_category(room_name: String) -> String:
	var rn: String = room_name.to_lower()
	if rn.contains("shrine") or rn.contains("tempering") or rn.contains("leyline") or rn.contains("sanctum"):
		return "shrine"
	if rn.contains("overseer") or rn.contains("crucible") or rn.contains("nave") or rn.contains("arena") or rn.contains("cathedral"):
		return "nave"
	if rn.contains("lockhouse") or rn.contains("dispatch") or rn.contains("press") or rn.contains("vaulted"):
		return "lockhouse"
	if rn.contains("parapet") or rn.contains("ore") or rn.contains("charging") or rn.contains("spawn") or rn.contains("arrival") or rn.contains("overlook"):
		return "spawn"
	return "other"


static func _pick_vault_arch_for_room(
	cat: String,
	rname: String,
	rr: Rect2i,
	mw: int,
	mh: int,
	walls_d: Dictionary,
	wall_top_map: Dictionary,
	chasms_d: Dictionary,
	elev_d: Dictionary,
	weak_d: Dictionary,
	ramps_d: Dictionary,
	doors_d: Dictionary,
	wall_haz_d: Dictionary,
	lm_wall_set: Dictionary,
	blocked_floor_set: Dictionary,
	player_p: Vector2i,
	entry_p: Vector2i,
	stairs_p: Vector2i,
	ore_cart_pts: Array[Vector2i],
	colossus_p: Vector2i,
	shrine_pts: Array[Vector2i],
	gantry_pts: Array[Vector2i],
	chan_pts: Array[Vector2i],
	gate_pts: Array[Vector2i],
	existing_arches: Array
) -> Dictionary:
	# Determine dominant walkable elevation of this room
	var elev_hist: Dictionary = {}
	for ty in range(maxi(0, rr.position.y), mini(mh, rr.position.y + rr.size.y)):
		for tx in range(maxi(0, rr.position.x), mini(mw, rr.position.x + rr.size.x)):
			var tp := Vector2i(tx, ty)
			if walls_d.has(tp) or chasms_d.has(tp):
				continue
			var ez: int = int(elev_d.get(tp, 1))
			elev_hist[ez] = int(elev_hist.get(ez, 0)) + 1
	var target_elev: int = 1
	var best_cnt: int = -1
	for ek in elev_hist.keys():
		var c: int = int(elev_hist[ek])
		if c > best_cnt:
			best_cnt = c
			target_elev = int(ek)
	var floor_y: float = _elev_to_y(target_elev)

	var best_score: float = -1.0e9
	var best_arch: Dictionary = {}
	var prefer_ew: bool = (cat == "nave" or cat == "shrine")

	# Scan both orientations: ori 0 = E-W (yaw 0.0, piers along X), ori 1 = N-S (yaw PI/2, piers along Z)
	for ori in range(2):
		var is_ew: bool = (ori == 0)
		var yaw: float = 0.0 if is_ew else PI * 0.5
		var row_min: int = maxi(1, (rr.position.y if is_ew else rr.position.x))
		var row_max: int = mini((mh - 2) if is_ew else (mw - 2), (rr.position.y + rr.size.y - 1) if is_ew else (rr.position.x + rr.size.x - 1))
		var col_min: int = maxi(1, (rr.position.x if is_ew else rr.position.y) - 1)
		var col_max: int = mini((mw - 2) if is_ew else (mh - 2), (rr.position.x + rr.size.x) if is_ew else (rr.position.y + rr.size.y))

		for fixed in range(row_min, row_max + 1):
			for a in range(col_min, col_max - 2):
				for span_tiles in range(4, 7): # 4..6 tiles = 8..12 m (matches foundry_vault_arch.glb 3..6 tile span)
					var b: int = a + span_tiles
					if b > col_max:
						continue
					var pa := Vector2i(a, fixed) if is_ew else Vector2i(fixed, a)
					var pb := Vector2i(b, fixed) if is_ew else Vector2i(fixed, b)

					var a_is_wall: bool = wall_top_map.has(pa) and not wall_haz_d.has(pa) and not lm_wall_set.has(pa)
					var b_is_wall: bool = wall_top_map.has(pb) and not wall_haz_d.has(pb) and not lm_wall_set.has(pb)
					if walls_d.has(pa) and not a_is_wall:
						continue
					if walls_d.has(pb) and not b_is_wall:
						continue

					if a_is_wall:
						var wha: Vector3 = wall_top_map[pa] as Vector3
						if wha.y < floor_y + 1.0 or wha.x > floor_y + 0.25:
							continue
					else:
						if chasms_d.has(pa) or weak_d.has(pa) or ramps_d.has(pa) or doors_d.has(pa) or blocked_floor_set.has(pa):
							continue
						if int(elev_d.get(pa, 1)) != target_elev:
							continue

					if b_is_wall:
						var whb: Vector3 = wall_top_map[pb] as Vector3
						if whb.y < floor_y + 1.0 or whb.x > floor_y + 0.25:
							continue
					else:
						if chasms_d.has(pb) or weak_d.has(pb) or ramps_d.has(pb) or doors_d.has(pb) or blocked_floor_set.has(pb):
							continue
						if int(elev_d.get(pb, 1)) != target_elev:
							continue

					# Every strictly interior tile between piers must be open floor (no wall/chasm)
					var interior_ok: bool = true
					for k in range(a + 1, b):
						var pk := Vector2i(k, fixed) if is_ew else Vector2i(fixed, k)
						if walls_d.has(pk) or chasms_d.has(pk):
							interior_ok = false
							break
					if not interior_ok:
						continue

					# Tuck wall-seated piers 0.55 m inside the stone face so they anchor flush without poking outward.
					var ca_f: float = (float(a) + 0.5) * TILE_3D + (0.55 if a_is_wall else 0.0)
					var cb_f: float = (float(b) + 0.5) * TILE_3D - (0.55 if b_is_wall else 0.0)
					var span_m: float = cb_f - ca_f
					if span_m < 6.4 or span_m > 12.4:
						continue
					var mid_f: float = (ca_f + cb_f) * 0.5
					var fixed_f: float = (float(fixed) + 0.5) * TILE_3D
					var pos := Vector3(mid_f, floor_y, fixed_f) if is_ew else Vector3(fixed_f, floor_y, mid_f)

					# Maintain generous separation from already-placed arches
					var too_close: bool = false
					for ea in existing_arches:
						var ep: Vector3 = (ea as Dictionary)["pos"] as Vector3
						if Vector2(ep.x - pos.x, ep.z - pos.z).length() < 9.0:
							too_close = true
							break
					if too_close:
						continue

					var sx: float = clampf(span_m / VAULT_ARCH_BASE_SPAN, 0.78, 1.55)
					var sy: float = clampf(0.86 + (sx - 0.90) * 0.34, 0.86, 1.10)
					var sc := Vector3(sx, sy, 1.0)

					var score: float = 0.0
					if a_is_wall:
						score += 44.0
					if b_is_wall:
						score += 44.0
					if is_ew == prefer_ew:
						score += 24.0
					# Slight bonus for clean rim-edge floor piers (adjacent to chasm/wall/drop) so center combat stays open.
					for ep_t in [pa, pb]:
						var ept: Vector2i = ep_t as Vector2i
						if not walls_d.has(ept):
							var is_rim: bool = false
							for nd in _CARDINALS:
								var nq: Vector2i = ept + nd
								if chasms_d.has(nq) or walls_d.has(nq) or int(elev_d.get(nq, target_elev)) < target_elev:
									is_rim = true
									break
							if is_rim:
								score += 12.0

					# Avoid camera-blocking south pier directly in front of player or ORE_CART (5,4)
					if player_p.x >= 0:
						for ep_t in [pa, pb]:
							var ept: Vector2i = ep_t as Vector2i
							if ept == player_p or (ept.x == player_p.x and ept.y >= player_p.y and ept.y <= player_p.y + 3):
								score -= 180.0
							elif Vector2(ept - player_p).length() < 1.1:
								score -= 80.0
					for ocp in ore_cart_pts:
						for ep_t in [pa, pb]:
							var ept: Vector2i = ep_t as Vector2i
							if ept == ocp or (absi(ept.x - ocp.x) <= 2 and ept.y >= ocp.y and ept.y <= ocp.y + 3):
								score -= 140.0
						if not is_ew and fixed <= ocp.x + 2 and absi(fixed - ocp.x) <= 4 and a <= ocp.y and b >= ocp.y:
							score -= 90.0
					if stairs_p.x >= 0:
						for ep_t in [pa, pb]:
							if Vector2((ep_t as Vector2i) - stairs_p).length() < 2.2:
								score -= 120.0
					if entry_p.x >= 0 and not is_ew and fixed <= entry_p.x:
						score -= 45.0

					# Keep clear of gantry cranes & hanging molten ladles (chandeliers)
					for gp in gantry_pts:
						var gxz: Vector2 = _tile_center_xz(gp)
						var gd: float = Vector2(pos.x - gxz.x, pos.z - gxz.y).length()
						if gd < 3.6:
							score -= 120.0
					for chp in chan_pts:
						var chxz: Vector2 = _tile_center_xz(chp)
						var cd: float = Vector2(pos.x - chxz.x, pos.z - chxz.y).length()
						if cd < 3.2:
							score -= 160.0
						elif cat == "nave" and is_ew and pos.z < chxz.y - 2.4 and pos.z > chxz.y - 6.0:
							score += 24.0

					# Category-specific hero framing bonuses
					if cat == "spawn":
						var anchor_x: int = player_p.x if player_p.x >= 0 else (rr.position.x + (rr.size.x >> 1))
						if not is_ew:
							# Clear the obstructing center vault arch from the spawn/Title sightline!
							if absi(fixed - anchor_x) <= 6:
								continue
							var dx_p: int = fixed - anchor_x
							if dx_p >= 7:
								score += 42.0
							elif dx_p <= -7:
								score += 18.0
						else:
							if a <= anchor_x + 5 and b >= anchor_x - 5:
								continue
						# Keep east of ORE_CART (5,4) and away from far eastern edge
						if not ore_cart_pts.is_empty() and fixed >= ore_cart_pts[0].x + 5:
							score += 18.0
						score -= absf(span_m - 8.0) * 3.0
					elif cat == "nave":
						if colossus_p.x >= 0 and is_ew:
							var cm_z: float = (float(colossus_p.y) + 0.5) * TILE_3D
							var cm_x: float = (float(colossus_p.x) + 0.5) * TILE_3D
							var dz_cm: float = pos.z - cm_z
							if dz_cm >= 1.5 and dz_cm <= 3.5:
								score += 48.0
							elif dz_cm >= -0.5 and dz_cm < 1.5:
								score += 14.0
							score -= absf(pos.x - cm_x) * 2.5
						# Keep free-standing floor piers out of the central Nave combat aisle
						if is_ew:
							var nave_mid_x: float = float(colossus_p.x if colossus_p.x >= 0 else (rr.position.x + (rr.size.x >> 1))) + 0.5
							for ep_t in [pa, pb]:
								var ept: Vector2i = ep_t as Vector2i
								if not walls_d.has(ept) and absf(float(ept.x) - nave_mid_x) < 2.2:
									score -= 60.0
						score -= absf(span_m - 12.0) * 2.5
					elif cat == "shrine":
						if not shrine_pts.is_empty() and is_ew:
							var best_sh_d: float = 999.0
							var ref_sh: Vector2i = shrine_pts[0]
							var rmid := Vector2(float(rr.position.x) + float(rr.size.x) * 0.5, float(rr.position.y) + float(rr.size.y) * 0.5)
							for shp in shrine_pts:
								var dsh: float = Vector2(shp).distance_to(rmid)
								if dsh < best_sh_d:
									best_sh_d = dsh
									ref_sh = shp
							# Frame north of the shrine altar so the arch opens majestically behind it
							if fixed < ref_sh.y and fixed >= ref_sh.y - 4:
								score += 42.0
							score -= absf(pos.x - (float(ref_sh.x) + 0.5) * TILE_3D) * 5.0
					elif cat == "lockhouse":
						# Frame the Lockhouse entrance gate cleanly (away from the Exit Dais & chandelier)
						if not is_ew and not gate_pts.is_empty():
							var near_gate: float = 999.0
							var g_y_diff: float = 999.0
							for gtp in gate_pts:
								var gxz2: Vector2 = _tile_center_xz(gtp)
								var dg: float = Vector2(pos.x - gxz2.x, pos.z - gxz2.y).length()
								if dg < near_gate:
									near_gate = dg
									g_y_diff = absf(pos.z - gxz2.y)
							if near_gate >= 1.5 and near_gate <= 5.0:
								score += 54.0
							score -= g_y_diff * 4.0
						elif not is_ew:
							score += 18.0 - absf(float(fixed) - float(rr.position.x + 2)) * 2.0
						score -= absf(span_m - 8.0) * 2.5

					# Gentle centering tie-breaker
					var rcx: float = (float(rr.position.x) + float(rr.size.x) * 0.5) * TILE_3D
					var rcz: float = (float(rr.position.y) + float(rr.size.y) * 0.5) * TILE_3D
					score -= Vector2(pos.x - rcx, pos.z - rcz).length() * 0.6

					if score > best_score:
						best_score = score
						best_arch = {
							"pos": pos,
							"yaw": yaw,
							"scale": sc,
							"room": rname,
							"_pier_a": pa,
							"_pier_b": pb,
						}
	return best_arch


static func _compute_chasm_clear_radius(
	tx_f: float,
	ty_f: float,
	solid_grid: PackedByteArray,
	mw: int,
	mh: int,
	search_r: int = 8
) -> float:
	var cx: int = int(round(tx_f))
	var cy: int = int(round(ty_f))
	var best_d: float = float(search_r + 1) * TILE_3D
	for dy in range(-search_r, search_r + 1):
		var ny: int = cy + dy
		if ny < 0 or ny >= mh:
			continue
		var row: int = ny * mw
		for dx in range(-search_r, search_r + 1):
			var nx: int = cx + dx
			if nx < 0 or nx >= mw:
				continue
			if solid_grid[row + nx] != 0:
				var d: float = Vector2((float(nx) + 0.5 - (tx_f + 0.5)) * TILE_3D, (float(ny) + 0.5 - (ty_f + 0.5)) * TILE_3D).length()
				if d < best_d:
					best_d = d
	return best_d


## Computes all Cathedral of Iron architectural, roofline, abyss, waterfall, gantry shadow,
## parallax chain, and amethyst god-ray room placements.
##
## Transform convention notes for Wave 2 cat-builder:
##   - `vault_arches`: base `foundry_vault_arch.glb` spans local X = -4..+4 m; apply
##     `Transform3D(Basis(Vector3.UP, yaw).scaled_local(scale), pos)` (NOT `.scaled(scale)`!).
##   - `smokestacks`: `pos` is exact wall_top_y center; `tip = pos + Vector3(0, 2.25 * scale, 0)`.
##   - `corner_finials`: `pos` is exact wall_top_y center of an exposed 90-deg outer solid wall corner.
##   - `abyss_props`: `"blade"` and `"gauntlet"` use top chain-hook origin (`y = 0` hangs down);
##     `"titan"` sits at `y = ABYSS_Y - 0.5 = -19.0` facing `+Z` (`yaw ~ 0`).
##   - `abyss_waterfalls`: `pos` is the top pour lip on the cliff face; `height = pos.y - ABYSS_Y`;
##     outward pour direction is `+Z` at `yaw = 0.0` (`+X` at `+PI/2`, `-X` at `-PI/2`).
##   - `gantry_shadows`: `Vector4(min_x, min_z, max_x, max_z)` world XZ rects (`z > x`, `w > y`).
##   - `parallax_chains`: `pos` is the top anchor (matching `_build_abyss_chain_3d`, hanging downward `-Y`).
static func compute_cathedral_placements(m: Node2D, is_foundry: bool) -> Dictionary:
	var result: Dictionary = _empty_placements()
	if not is_foundry or m == null:
		return result

	var mw_v: Variant = m.get("map_w")
	var mh_v: Variant = m.get("map_h")
	var mw: int = int(mw_v) if mw_v is int else 0
	var mh: int = int(mh_v) if mh_v is int else 0
	if mw <= 2 or mh <= 2:
		return result

	var walls_d: Dictionary = _get_dict(m, "walls")
	var chasms_d: Dictionary = _get_dict(m, "chasms")
	var elev_d: Dictionary = _get_dict(m, "elevation")
	var weak_d: Dictionary = _get_dict(m, "weak_ledges")
	var ramps_d: Dictionary = _get_dict(m, "ramps")
	var doors_d: Dictionary = _get_dict(m, "doors")
	var wall_haz_d: Dictionary = _get_dict(m, "wall_hazards")
	var landmarks: Array = _get_arr(m, "scenic_landmarks")
	var obstacles: Array = _get_arr(m, "obstacles")
	var chandeliers: Array = _get_arr(m, "chandeliers")
	var decor_props: Array = _get_arr(m, "decor_props")
	var entities: Array = _get_arr(m, "entities")
	var props_arr: Array = _get_arr(m, "props")
	var room_meta: Array = _get_arr(m, "room_meta")

	var player_p: Vector2i = _get_player_pos(m)
	var entry_p: Vector2i = _get_entry_pos(m)
	var stairs_p: Vector2i = _get_stairs_pos(m)

	var wall_top_map: Dictionary = _compute_wall_top_y_map(walls_d, elev_d, mw, mh)

	# Build solid_grid (1 = rendered wall in wall_top_map OR cracked/portcullis wall OR non-chasm floor/bridge)
	var solid_grid := PackedByteArray()
	solid_grid.resize(mw * mh)
	solid_grid.fill(0)
	for ty in range(mh):
		var row: int = ty * mw
		for tx in range(mw):
			var tp := Vector2i(tx, ty)
			if walls_d.has(tp):
				if wall_top_map.has(tp) or _has_open_neighbor_raw(walls_d, mw, mh, tp, 2):
					solid_grid[row + tx] = 1
			elif not chasms_d.has(tp):
				solid_grid[row + tx] = 1

	# Collect landmark / prop occupancy sets
	var lm_wall_set: Dictionary = {}
	var col_lm_block_set: Dictionary = {}
	var furnace_pts: Array[Vector2i] = []
	var blocked_floor_set: Dictionary = {}
	var gantry_specs: Array = []
	var gantry_pts: Array[Vector2i] = []
	var colossus_p := Vector2i(-1, -1)
	var workbench_pts: Array[Vector2i] = []
	var existing_cascades: Array[Vector2] = []
	var avoid_abyss_pts: Array[Vector2] = [] # world XZ + radius handled below

	for lv in landmarks:
		if not (lv is Dictionary):
			continue
		var slm: Dictionary = lv as Dictionary
		var sk: String = str(slm.get("kind", "")).to_upper()
		var sp: Vector2i = _to_vec2i(slm.get("pos", Vector2i(-1, -1)))
		if sp.x < 0 or sp.y < 0:
			continue
		blocked_floor_set[sp] = true
		if sk in ["BLAST_FURNACE", "BELLOWS_RIG", "ROSE_WINDOW"]:
			lm_wall_set[sp] = true
			blocked_floor_set[sp + Vector2i(0, 1)] = true
			if sk != "BLAST_FURNACE" and sk != "BELLOWS_RIG":
				col_lm_block_set[sp] = true
		if sk == "BLAST_FURNACE":
			furnace_pts.append(sp)
		elif sk == "COLOSSUS_MOLD" and colossus_p.x < 0:
			colossus_p = sp
		elif sk == "SABOTEUR_WORKBENCH":
			workbench_pts.append(sp)
		elif sk == "GANTRY_CRANE":
			gantry_pts.append(sp)
			gantry_specs.append(slm)
		elif sk == "MOLTEN_CASCADE" or sk == "SCENIC_WATERFALL":
			existing_cascades.append(_tile_center_xz(sp))
			avoid_abyss_pts.append(_tile_center_xz(sp))
		elif sk == "FOUNDRY_WHEEL":
			avoid_abyss_pts.append(_tile_center_xz(sp))
		elif sk == "SLAG_CHANNEL" or sk == "SPILLWAY_GUTTER":
			var sdir: Vector2i = _to_vec2i(slm.get("dir", Vector2i(0, 1)), Vector2i(0, 1))
			var slen: int = clampi(int(slm.get("length", 1)), 1, 16)
			for si in range(slen):
				blocked_floor_set[sp + sdir * si] = true

	var gate_pts: Array[Vector2i] = []
	for ov in obstacles:
		if not (ov is Dictionary):
			continue
		var ob: Dictionary = ov as Dictionary
		var ok: String = str(ob.get("kind", "")).to_upper()
		var oid: String = str(ob.get("id", "")).to_lower()
		var op: Vector2i = _to_vec2i(ob.get("pos", Vector2i(-1, -1)))
		if op.x < 0 or op.y < 0:
			continue
		var odir: Vector2i = _to_vec2i(ob.get("dir", Vector2i(1, 0)), Vector2i(1, 0))
		var olen: int = clampi(int(ob.get("length", 1)), 1, 12)
		for oi in range(olen):
			var otp: Vector2i = op + odir * oi
			blocked_floor_set[otp] = true
			if ok == "SAW_TRACK" or ok == "RAIL_SHUTTLE" or oid.contains("saw_chasm"):
				avoid_abyss_pts.append(_tile_center_xz(otp))
		if ok.contains("GATE"):
			gate_pts.append(op)

	for dp_v in decor_props:
		if dp_v is Dictionary:
			var dpp: Vector2i = _to_vec2i((dp_v as Dictionary).get("pos", Vector2i(-1, -1)))
			if dpp.x >= 0 and dpp.y >= 0:
				blocked_floor_set[dpp] = true

	var ore_cart_pts: Array[Vector2i] = []
	for dp_v in decor_props:
		if dp_v is Dictionary and str((dp_v as Dictionary).get("kind", "")).to_upper() == "ORE_CART":
			var ocp: Vector2i = _to_vec2i((dp_v as Dictionary).get("pos", Vector2i(-1, -1)))
			if ocp.x >= 0:
				ore_cart_pts.append(ocp)

	for ev in entities:
		if ev is Dictionary:
			var ep: Vector2i = _to_vec2i((ev as Dictionary).get("pos", Vector2i(-1, -1)))
			if ep.x >= 0 and ep.y >= 0:
				blocked_floor_set[ep] = true
	for pv in props_arr:
		if pv is Dictionary:
			var pp2: Vector2i = _to_vec2i((pv as Dictionary).get("pos", Vector2i(-1, -1)))
			if pp2.x >= 0 and pp2.y >= 0:
				blocked_floor_set[pp2] = true
	if player_p.x >= 0:
		blocked_floor_set[player_p] = true
	if entry_p.x >= 0:
		blocked_floor_set[entry_p] = true
	if stairs_p.x >= 0:
		blocked_floor_set[stairs_p] = true

	var chan_pts: Array[Vector2i] = []
	for cv in chandeliers:
		if cv is Dictionary:
			var cp: Vector2i = _to_vec2i((cv as Dictionary).get("pos", Vector2i(-1, -1)))
			if cp.x >= 0 and cp.y >= 0:
				chan_pts.append(cp)

	var shrine_pts: Array[Vector2i] = _collect_shrine_positions(m)

	# --- 3a. Vault Arches (3-4 hero arches: Spawn, Nave, Shrine, optional Lockhouse) ---
	var vault_arches: Array = []
	var arch_wall_piers: Dictionary = {}
	var rooms_by_cat: Dictionary = {"spawn": [], "nave": [], "shrine": [], "lockhouse": [], "other": []}
	for rm_v in room_meta:
		if not (rm_v is Dictionary):
			continue
		var rm: Dictionary = rm_v as Dictionary
		var rr: Rect2i = _to_rect2i(rm.get("rect", Rect2i(0, 0, 0, 0)))
		if rr.size.x <= 0 or rr.size.y <= 0:
			continue
		var rn: String = str(rm.get("name", "Room"))
		var cat: String = _room_category(rn)
		(rooms_by_cat[cat] as Array).append({"name": rn, "rect": rr})

	var target_order: Array[String] = ["spawn", "nave", "shrine", "lockhouse"]
	for cat in target_order:
		var bucket: Array = rooms_by_cat[cat] as Array
		if bucket.is_empty():
			continue
		var rd: Dictionary = bucket[0] as Dictionary
		var picked: Dictionary = _pick_vault_arch_for_room(
			cat, str(rd["name"]), rd["rect"] as Rect2i,
			mw, mh, walls_d, wall_top_map, chasms_d, elev_d, weak_d, ramps_d, doors_d, wall_haz_d,
			lm_wall_set, blocked_floor_set, player_p, entry_p, stairs_p, ore_cart_pts,
			colossus_p, shrine_pts, gantry_pts, chan_pts, gate_pts, vault_arches
		)
		if not picked.is_empty():
			var pa_v: Vector2i = picked["_pier_a"] as Vector2i
			var pb_v: Vector2i = picked["_pier_b"] as Vector2i
			if walls_d.has(pa_v):
				arch_wall_piers[pa_v] = true
			if walls_d.has(pb_v):
				arch_wall_piers[pb_v] = true
			picked.erase("_pier_a")
			picked.erase("_pier_b")
			vault_arches.append(picked)

	# Fallback if a smaller Foundry map lacks one of the 4 named categories (aim for >= 3)
	if vault_arches.size() < 3:
		var extras: Array = (rooms_by_cat["other"] as Array).duplicate()
		extras.sort_custom(func(a: Variant, b: Variant) -> bool:
			var ra: Rect2i = (a as Dictionary)["rect"] as Rect2i
			var rb: Rect2i = (b as Dictionary)["rect"] as Rect2i
			return ra.size.x * ra.size.y > rb.size.x * rb.size.y
		)
		for rd_e in extras:
			if vault_arches.size() >= 3:
				break
			var rd2: Dictionary = rd_e as Dictionary
			var picked2: Dictionary = _pick_vault_arch_for_room(
				"other", str(rd2["name"]), rd2["rect"] as Rect2i,
				mw, mh, walls_d, wall_top_map, chasms_d, elev_d, weak_d, ramps_d, doors_d, wall_haz_d,
				lm_wall_set, blocked_floor_set, player_p, entry_p, stairs_p, ore_cart_pts,
				colossus_p, shrine_pts, gantry_pts, chan_pts, gate_pts, vault_arches
			)
			if not picked2.is_empty():
				var pa2: Vector2i = picked2["_pier_a"] as Vector2i
				var pb2: Vector2i = picked2["_pier_b"] as Vector2i
				if walls_d.has(pa2):
					arch_wall_piers[pa2] = true
				if walls_d.has(pb2):
					arch_wall_piers[pb2] = true
				picked2.erase("_pier_a")
				picked2.erase("_pier_b")
				vault_arches.append(picked2)

	# --- 3b. Smokestacks (6-10 on thick north/outer solid '#' wall tops, spaced >= 4 tiles) ---
	var stack_cands: Array = []
	for wp_v in wall_top_map.keys():
		var wp: Vector2i = wp_v as Vector2i
		if wall_haz_d.has(wp) or lm_wall_set.has(wp) or arch_wall_piers.has(wp):
			continue
		if str(walls_d.get(wp, "")) != "SOLID_STONE":
			continue
		var is_oc_f: bool = (wall_top_map[wp] as Vector3).z > 0.5
		if _is_isolated_column_wall(wp, mw, mh, is_oc_f, walls_d, chasms_d, doors_d, wall_haz_d, col_lm_block_set):
			continue
		# Avoid BLAST_FURNACE chimneys (within Chebyshev 1)
		var near_furnace: bool = false
		for fp in furnace_pts:
			if maxi(absi(wp.x - fp.x), absi(wp.y - fp.y)) <= 1:
				near_furnace = true
				break
		if near_furnace:
			continue
		# Avoid blocking camera directly south of an open floor without also bordering open south
		var open_n: bool = wp.y > 0 and not walls_d.has(wp + Vector2i(0, -1))
		var open_s: bool = wp.y + 1 < mh and not walls_d.has(wp + Vector2i(0, 1))
		var open_s2: bool = wp.y + 2 < mh and not walls_d.has(wp + Vector2i(0, 2))
		var open_n2: bool = wp.y - 2 >= 0 and not walls_d.has(wp + Vector2i(0, -2))
		var open_e: bool = wp.x + 1 < mw and not walls_d.has(wp + Vector2i(1, 0))
		var open_w: bool = wp.x > 0 and not walls_d.has(wp + Vector2i(-1, 0))
		if (open_n or open_n2) and not (open_s or open_s2):
			continue
		var built_nbrs: int = 0
		for nd in _CARDINALS:
			if wall_top_map.has(wp + nd):
				built_nbrs += 1
		if built_nbrs < 2:
			continue
		var is_oc: bool = (wall_top_map[wp] as Vector3).z > 0.5
		var void_n: bool = wp.y == 0 or not wall_top_map.has(wp + Vector2i(0, -1))
		var score_s: float = 0.0
		if is_oc:
			score_s += 32.0
		if void_n and not open_n:
			score_s += 26.0 # dramatic north outer roofline silhouette
		if open_s or open_s2:
			score_s += 22.0 # looms directly behind a north chamber wall
		if open_e or open_w:
			score_s += 8.0
		score_s += float(built_nbrs) * 4.0
		score_s -= (float(wp.y) / float(mh)) * 14.0 # gently favor north/mid roofline
		score_s += _hash_tile(wp.x, wp.y, 13) * 3.0
		stack_cands.append({"tile": wp, "score": score_s})

	stack_cands.sort_custom(func(a: Variant, b: Variant) -> bool:
		var sa: float = float((a as Dictionary)["score"])
		var sb: float = float((b as Dictionary)["score"])
		if absf(sa - sb) > 0.0001:
			return sa > sb
		var ta: Vector2i = (a as Dictionary)["tile"] as Vector2i
		var tb: Vector2i = (b as Dictionary)["tile"] as Vector2i
		return ta.y < tb.y if ta.y != tb.y else ta.x < tb.x
	)

	var smokestacks: Array = []
	var stack_tiles: Dictionary = {}
	var target_stacks: int = clampi(int(round(float(mw + mh) * 0.10)), 6, 10)
	for min_sep in [5.5, 4.2]:
		var sep_f: float = float(min_sep)
		for sc_item in stack_cands:
			if smokestacks.size() >= target_stacks:
				break
			var wp: Vector2i = (sc_item as Dictionary)["tile"] as Vector2i
			if stack_tiles.has(wp):
				continue
			var ok_sep: bool = true
			for ex in smokestacks:
				var et: Vector2i = (ex as Dictionary)["tile"] as Vector2i
				if Vector2(et - wp).length() < sep_f:
					ok_sep = false
					break
			if not ok_sep:
				continue
			var top_y: float = (wall_top_map[wp] as Vector3).y
			var sc_val: float = 0.92 + _hash_tile(wp.x, wp.y, 29) * 0.26
			var yaw_val: float = float(int((wp.x * 7 + wp.y * 13) & 3)) * (PI * 0.5)
			var pos_v := Vector3((float(wp.x) + 0.5) * TILE_3D, top_y, (float(wp.y) + 0.5) * TILE_3D)
			var tip_v := pos_v + Vector3(0.0, SMOKESTACK_TIP_LOCAL_Y * sc_val, 0.0)
			smokestacks.append({
				"tile": wp,
				"pos": pos_v,
				"yaw": yaw_val,
				"scale": sc_val,
				"tip": tip_v,
			})
			stack_tiles[wp] = true
		if smokestacks.size() >= 6:
			break

	# --- 3c. Corner Finials (8-16 exposed outer 90-deg solid '#' wall corners) ---
	var finial_cands: Array = []
	for wp_v in wall_top_map.keys():
		var wp: Vector2i = wp_v as Vector2i
		if wall_haz_d.has(wp) or lm_wall_set.has(wp) or stack_tiles.has(wp) or arch_wall_piers.has(wp):
			continue
		if str(walls_d.get(wp, "")) != "SOLID_STONE":
			continue
		var is_oc_f: bool = (wall_top_map[wp] as Vector3).z > 0.5
		if _is_isolated_column_wall(wp, mw, mh, is_oc_f, walls_d, chasms_d, doors_d, wall_haz_d, col_lm_block_set):
			continue
		var near_door: bool = false
		for nd in _CARDINALS:
			if doors_d.has(wp + nd):
				near_door = true
				break
		if near_door:
			continue
		# Avoid foreground south-wall finial right between camera and player/stairs
		if player_p.x >= 0 and absi(wp.x - player_p.x) <= 1 and wp.y > player_p.y and wp.y <= player_p.y + 3:
			continue
		if stairs_p.x >= 0 and absi(wp.x - stairs_p.x) <= 1 and wp.y > stairs_p.y and wp.y <= stairs_p.y + 3:
			continue

		var nw_n: bool = wp.y > 0 and not walls_d.has(wp + Vector2i(0, -1))
		var nw_s: bool = wp.y + 1 < mh and not walls_d.has(wp + Vector2i(0, 1))
		var nw_e: bool = wp.x + 1 < mw and not walls_d.has(wp + Vector2i(1, 0))
		var nw_w: bool = wp.x > 0 and not walls_d.has(wp + Vector2i(-1, 0))
		var open_cnt: int = int(nw_n) + int(nw_s) + int(nw_e) + int(nw_w)
		var is_l_corner: bool = (nw_n and nw_e) or (nw_n and nw_w) or (nw_s and nw_e) or (nw_s and nw_w)
		if open_cnt < 2 or not is_l_corner:
			continue
		var score_f: float = 20.0 + float(open_cnt) * 6.0
		if nw_s:
			score_f += 14.0 # south-facing exposed bastion corners catch camera light best
		# Slight bonus for corners with chasm drop nearby
		for nd in _CARDINALS:
			if chasms_d.has(wp + nd):
				score_f += 10.0
				break
		score_f += _hash_tile(wp.x, wp.y, 47) * 4.0
		var fyaw: float = 0.0
		if nw_s and nw_e:
			fyaw = PI * 0.25
		elif nw_s and nw_w:
			fyaw = -PI * 0.25
		elif nw_n and nw_e:
			fyaw = PI * 0.75
		else:
			fyaw = -PI * 0.75
		finial_cands.append({"tile": wp, "score": score_f, "yaw": fyaw})

	finial_cands.sort_custom(func(a: Variant, b: Variant) -> bool:
		var sa: float = float((a as Dictionary)["score"])
		var sb: float = float((b as Dictionary)["score"])
		if absf(sa - sb) > 0.0001:
			return sa > sb
		var ta: Vector2i = (a as Dictionary)["tile"] as Vector2i
		var tb: Vector2i = (b as Dictionary)["tile"] as Vector2i
		return ta.y < tb.y if ta.y != tb.y else ta.x < tb.x
	)

	var corner_finials: Array = []
	var target_finials: int = 14
	for min_fsep in [3.2, 2.2]:
		var fsep: float = float(min_fsep)
		for fc_item in finial_cands:
			if corner_finials.size() >= target_finials:
				break
			var wp: Vector2i = (fc_item as Dictionary)["tile"] as Vector2i
			var ok_f: bool = true
			for ex in corner_finials:
				var et: Vector2i = (ex as Dictionary)["tile"] as Vector2i
				if et == wp or Vector2(et - wp).length() < fsep:
					ok_f = false
					break
			if not ok_f:
				continue
			var top_y: float = (wall_top_map[wp] as Vector3).y
			var fsc: float = 0.88 + _hash_tile(wp.x, wp.y, 61) * 0.20
			var fyaw_sel: float = float((fc_item as Dictionary)["yaw"])
			var fin_cmask: int = _get_wall_corner_chamfer_mask(wp, mw, mh, walls_d, doors_d, wall_haz_d, lm_wall_set)
			var fin_in: Vector2 = _get_chamfer_corner_inset_xz(fin_cmask, fyaw_sel)
			corner_finials.append({
				"tile": wp,
				"pos": Vector3((float(wp.x) + 0.5) * TILE_3D + fin_in.x, top_y, (float(wp.y) + 0.5) * TILE_3D + fin_in.y),
				"yaw": fyaw_sel,
				"scale": fsc,
			})
		if corner_finials.size() >= 10:
			break

	# Secondary fill using outer-collar 90-deg silhouette corners for compact rectangular Foundry maps
	if corner_finials.size() < 8:
		var oc_cands: Array = []
		for wp_v in wall_top_map.keys():
			var wp: Vector2i = wp_v as Vector2i
			if (wall_top_map[wp] as Vector3).z < 0.5 or stack_tiles.has(wp) or arch_wall_piers.has(wp) or lm_wall_set.has(wp):
				continue
			if str(walls_d.get(wp, "")) != "SOLID_STONE":
				continue
			var vn: bool = not wall_top_map.has(wp + Vector2i(0, -1))
			var vs: bool = not wall_top_map.has(wp + Vector2i(0, 1))
			var ve: bool = not wall_top_map.has(wp + Vector2i(1, 0))
			var vw: bool = not wall_top_map.has(wp + Vector2i(-1, 0))
			if int(vn) + int(vs) + int(ve) + int(vw) < 2:
				continue
			if not ((vn and ve) or (vn and vw) or (vs and ve) or (vs and vw)):
				continue
			oc_cands.append(wp)
		oc_cands.sort_custom(func(a: Variant, b: Variant) -> bool:
			var ta: Vector2i = a as Vector2i
			var tb: Vector2i = b as Vector2i
			return ta.y < tb.y if ta.y != tb.y else ta.x < tb.x
		)
		for wp_o in oc_cands:
			if corner_finials.size() >= 8:
				break
			var wp: Vector2i = wp_o as Vector2i
			var ok_o: bool = true
			for ex in corner_finials:
				if Vector2((ex as Dictionary)["tile"] as Vector2i - wp).length() < 3.0:
					ok_o = false
					break
			if not ok_o:
				continue
			var top_yo: float = (wall_top_map[wp] as Vector3).y
			var oc_cmask: int = _get_wall_corner_chamfer_mask(wp, mw, mh, walls_d, doors_d, wall_haz_d, lm_wall_set)
			var oc_in: Vector2 = _get_chamfer_corner_inset_xz(oc_cmask, PI * 0.25)
			corner_finials.append({
				"tile": wp,
				"pos": Vector3((float(wp.x) + 0.5) * TILE_3D + oc_in.x, top_yo, (float(wp.y) + 0.5) * TILE_3D + oc_in.y),
				"yaw": PI * 0.25,
				"scale": 0.96,
			})

	# --- 3d. Abyss Props (3: "blade", "gauntlet", "titan") ---
	# Compute exact AbyssBackdrop3D flywheel & ribcage XZ positions (matches Diorama3DBuilder.gd L8261-8403)
	var backdrop_avoid: Array[Vector2] = []
	var titan_backdrop_avoid: Array[Vector2] = []
	if not chasms_d.is_empty():
		var cmin_x: float = 1.0e9; var cmax_x: float = -1.0e9
		var cmin_z: float = 1.0e9; var cmax_z: float = -1.0e9
		var csum_x: float = 0.0; var csum_z: float = 0.0; var ccnt: int = 0
		for ck in chasms_d.keys():
			if ck is Vector2i:
				var cv: Vector2i = ck as Vector2i
				var wx: float = (float(cv.x) + 0.5) * TILE_3D
				var wz: float = (float(cv.y) + 0.5) * TILE_3D
				cmin_x = minf(cmin_x, wx); cmax_x = maxf(cmax_x, wx)
				cmin_z = minf(cmin_z, wz); cmax_z = maxf(cmax_z, wz)
				csum_x += wx; csum_z += wz; ccnt += 1
		if ccnt > 0:
			var acx: float = csum_x / float(ccnt)
			var acz: float = csum_z / float(ccnt)
			var aspan_x: float = maxf(18.0, cmax_x - cmin_x)
			var aspan_z: float = maxf(14.0, cmax_z - cmin_z)
			backdrop_avoid.append(Vector2(acx - 2.8, acz - 2.8)) # rib 0
			backdrop_avoid.append(Vector2(acx + minf(11.0, aspan_x * 0.20), acz + minf(5.0, aspan_z * 0.14))) # rib 1
			backdrop_avoid.append(Vector2(acx - aspan_x * 0.16, acz - aspan_z * 0.10)) # flywheel 0
			backdrop_avoid.append(Vector2(acx + aspan_x * 0.16, acz + aspan_z * 0.12)) # flywheel 1
			for ba_v in backdrop_avoid:
				titan_backdrop_avoid.append(ba_v)
			titan_backdrop_avoid.append(Vector2(acx - aspan_x * 0.18, acz - aspan_z * 0.20)) # arch 0
			titan_backdrop_avoid.append(Vector2(acx + aspan_x * 0.16, acz + aspan_z * 0.06)) # arch 1
			titan_backdrop_avoid.append(Vector2(acx - aspan_x * 0.06, acz + aspan_z * 0.26)) # arch 2
	for wb in workbench_pts:
		avoid_abyss_pts.append(_tile_center_xz(wb))

	# Also compute Secret Grotto island tile centroids to keep well clear
	var grotto_rects: Array[Rect2i] = []
	for wb in workbench_pts:
		var isl: Array[Vector2i] = _collect_island_tiles(wb, walls_d, chasms_d, mw, mh, 5, 42)
		if isl.size() > 0 and isl.size() <= 40:
			var gx0: int = wb.x; var gx1: int = wb.x
			var gy0: int = wb.y; var gy1: int = wb.y
			for it in isl:
				gx0 = mini(gx0, it.x); gx1 = maxi(gx1, it.x)
				gy0 = mini(gy0, it.y); gy1 = maxi(gy1, it.y)
				avoid_abyss_pts.append(_tile_center_xz(it))
			grotto_rects.append(Rect2i(gx0, gy0, gx1 - gx0 + 1, gy1 - gy0 + 1))
		else:
			var rx0: int = clampi(wb.x - 2, 0, mw - 1)
			var ry0: int = clampi(wb.y - 2, 0, mh - 1)
			grotto_rects.append(Rect2i(rx0, ry0, mini(5, mw - rx0), mini(5, mh - ry0)))

	# Gather open interior chasm pocket centers (sampled at 0.5-tile steps inside m.chasms)
	var chasm_pockets: Array = []
	for ck in chasms_d.keys():
		if not (ck is Vector2i):
			continue
		var cv: Vector2i = ck as Vector2i
		if cv.x < 1 or cv.y < 1 or cv.x >= mw - 1 or cv.y >= mh - 1:
			continue
		# Quick skip narrow 1-tile slits
		if solid_grid[cv.y * mw + cv.x - 1] != 0 and solid_grid[cv.y * mw + cv.x + 1] != 0:
			continue
		if solid_grid[(cv.y - 1) * mw + cv.x] != 0 and solid_grid[(cv.y + 1) * mw + cv.x] != 0:
			continue
		for oy in [0.0, 0.5]:
			for ox in [0.0, 0.5]:
				var txf: float = float(cv.x) + float(ox)
				var tyf: float = float(cv.y) + float(oy)
				var clr: float = _compute_chasm_clear_radius(txf, tyf, solid_grid, mw, mh, 5)
				if clr < 2.8:
					continue
				var wx: float = (txf + 0.5) * TILE_3D
				var wz: float = (tyf + 0.5) * TILE_3D
				var bad: bool = false
				for av in avoid_abyss_pts:
					if Vector2(wx - av.x, wz - av.y).length() < 3.6:
						bad = true
						break
				if bad:
					continue
				for ba in backdrop_avoid:
					if Vector2(wx - ba.x, wz - ba.y).length() < 6.0:
						bad = true
						break
				if bad:
					continue
				chasm_pockets.append({"xz": Vector2(wx, wz), "clr": clr})

	chasm_pockets.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ca: float = float((a as Dictionary)["clr"])
		var cb: float = float((b as Dictionary)["clr"])
		if absf(ca - cb) > 0.05:
			return ca > cb
		var pa: Vector2 = (a as Dictionary)["xz"] as Vector2
		var pb: Vector2 = (b as Dictionary)["xz"] as Vector2
		return pa.x < pb.x if absf(pa.x - pb.x) > 0.05 else pa.y < pb.y
	)

	var abyss_props: Array = []
	var abyss_used_xz: Array[Vector2] = []

	# Pick "blade" (hanging greatsword, crossguard ~3.4m wide, hangs 11.5m down from top eyelet)
	var blade_xz := Vector2(-9999.0, -9999.0)
	var blade_clr: float = 0.0
	var spawn_ref: Vector2 = _tile_center_xz(player_p) if player_p.x >= 0 else Vector2(float(mw) * 0.35 * TILE_3D, float(mh) * 0.30 * TILE_3D)
	var best_blade_score: float = -1.0e9
	for pk in chasm_pockets:
		var pxz: Vector2 = (pk as Dictionary)["xz"] as Vector2
		var clr: float = float((pk as Dictionary)["clr"])
		if clr < 2.9:
			continue
		var sc_b: float = clr * 14.0 - pxz.distance_to(spawn_ref + Vector2(10.0, 5.0)) * 0.35
		if sc_b > best_blade_score:
			best_blade_score = sc_b
			blade_xz = pxz
			blade_clr = clr
	if blade_xz.x < -5000.0:
		# Outer NW/N void fallback
		blade_xz = Vector2(maxf(8.0, float(mw) * 0.28 * TILE_3D), -8.0)
		blade_clr = 8.0
	var blade_sc: float = clampf((blade_clr - 0.5) / 3.0, 0.78, 1.08)
	abyss_props.append({
		"kind": "blade",
		"pos": Vector3(blade_xz.x, -2.4, blade_xz.y),
		"yaw": 0.24,
		"scale": Vector3(blade_sc, clampf(blade_sc * 1.08, 0.88, 1.12), blade_sc),
		"chain_top_y": 22.0,
	})
	abyss_used_xz.append(blade_xz)

	# Pick "gauntlet" (hanging armored gauntlet, ~3.1m wide, hangs 7.2m down from wrist eyelet)
	var gaunt_xz := Vector2(-9999.0, -9999.0)
	var gaunt_clr: float = 0.0
	var best_gaunt_score: float = -1.0e9
	var nave_ref: Vector2 = _tile_center_xz(colossus_p) if colossus_p.x >= 0 else Vector2(float(mw) * 0.60 * TILE_3D, float(mh) * 0.52 * TILE_3D)
	for pk in chasm_pockets:
		var pxz: Vector2 = (pk as Dictionary)["xz"] as Vector2
		var clr: float = float((pk as Dictionary)["clr"])
		if clr < 2.85:
			continue
		if pxz.distance_to(blade_xz) < 16.0:
			continue
		var sc_g: float = clr * 14.0 - pxz.distance_to(nave_ref + Vector2(10.0, 10.0)) * 0.30
		if sc_g > best_gaunt_score:
			best_gaunt_score = sc_g
			gaunt_xz = pxz
			gaunt_clr = clr
	if gaunt_xz.x < -5000.0:
		# Outer NE/SW void fallback
		gaunt_xz = Vector2(float(mw) * 0.78 * TILE_3D, -8.0)
		gaunt_clr = 8.0
	var gaunt_sc: float = clampf((gaunt_clr - 0.5) / 2.8, 0.80, 1.12)
	abyss_props.append({
		"kind": "gauntlet",
		"pos": Vector3(gaunt_xz.x, -2.6, gaunt_xz.y),
		"yaw": -0.34,
		"scale": Vector3(gaunt_sc, clampf(gaunt_sc * 1.06, 0.88, 1.12), gaunt_sc),
		"chain_top_y": 22.0,
	})
	abyss_used_xz.append(gaunt_xz)

	# Pick "titan" (abyss_colossus_titan.glb: local y = 0.0..15.2, x = -6.97..6.97, z = -3.08..3.08, facing +Z).
	# Anchor opposite real playable north-chasm overlook tiles (elev >= 3 bordering north chasm) so the player can
	# actually see the awakened Colossus rising out of the outer lava bay instead of hiding behind an unwalkable wall!
	var north_rail_xs: Array[float] = []
	var north_rail_zs: Array[float] = []
	for ry_nr in range(mh):
		for rx_nr in range(mw):
			var p_nr := Vector2i(rx_nr, ry_nr)
			if walls_d.has(p_nr) or chasms_d.has(p_nr) or doors_d.has(p_nr) or ramps_d.has(p_nr):
				continue
			if int(elev_d.get(p_nr, 1)) < 3:
				continue
			if chasms_d.has(p_nr + Vector2i(0, -1)) and ry_nr <= maxi(6, int(mh * 0.25)):
				north_rail_xs.append((float(rx_nr) + 0.5) * TILE_3D)
				north_rail_zs.append((float(ry_nr) + 0.5) * TILE_3D)
	var has_north_rail: bool = not north_rail_xs.is_empty()
	var rail_avg_x: float = float(mw) * 0.5 * TILE_3D
	var rail_min_x: float = rail_avg_x
	var rail_max_x: float = rail_avg_x
	var rail_min_z: float = 6.0
	if has_north_rail:
		var rsum_x: float = 0.0
		rail_min_x = 1.0e9
		rail_max_x = -1.0e9
		rail_min_z = 1.0e9
		for i_nr in range(north_rail_xs.size()):
			var rxv: float = north_rail_xs[i_nr]
			rsum_x += rxv
			rail_min_x = minf(rail_min_x, rxv)
			rail_max_x = maxf(rail_max_x, rxv)
			rail_min_z = minf(rail_min_z, north_rail_zs[i_nr])
		rail_avg_x = rsum_x / float(north_rail_xs.size())
	var titan_base_y: float = ABYSS_Y - 0.9
	var titan_sc: float = 1.48 if has_north_rail else 1.04
	var titan_xz := Vector2(clampf(rail_avg_x - 6.0, 6.0, float(mw - 4) * TILE_3D) if has_north_rail else (float(mw) * 0.78 * TILE_3D), -40.0 if has_north_rail else -25.0)
	var titan_yaw: float = 0.0
	var best_titan_score: float = -1.0e9
	var map_mid_x: float = float(mw) * 0.5 * TILE_3D
	var titan_pitch_rad: float = deg_to_rad(15.5 if has_north_rail else 39.5)
	var titan_sin_p: float = sin(titan_pitch_rad)
	var titan_cos_p: float = cos(titan_pitch_rad)
	var titan_tan_v: float = tan(deg_to_rad(15.5)) # fov = 31.0 deg
	var y_crown: float = titan_base_y + 15.0 * titan_sc
	var y_visor: float = titan_base_y + 11.2 * titan_sc
	var y_hbot: float = titan_base_y + 7.8 * titan_sc
	var max_north_y: int = maxi(4, int(mh * 0.30))

	# Precompute northernmost solid tile & height per column for fast skyline-clearance scoring
	var col_ny := PackedInt32Array(); col_ny.resize(mw); col_ny.fill(mh)
	var col_nh := PackedFloat32Array(); col_nh.resize(mw); col_nh.fill(0.0)
	for tx in range(mw):
		for ty_s in range(mh):
			if solid_grid[ty_s * mw + tx] != 0:
				col_ny[tx] = ty_s
				var wp_n := Vector2i(tx, ty_s)
				col_nh[tx] = (wall_top_map[wp_n] as Vector3).y if wall_top_map.has(wp_n) else (_elev_to_y(int(elev_d.get(wp_n, 1))) + WALL_H)
				break

	if has_north_rail:
		# Place Colossus directly inside the open outer bay north-northwest of playable overlook parapet tiles
		# (e.g., x ≈ 6..18m, z ≈ -36..-44m on Foundry) so crown, glowing visor & chest rise unoccluded beside the hero.
		var ideal_x: float = maxf(6.0, rail_min_x - 1.0)
		var ideal_z: float = minf(rail_min_z - 45.0, -38.0)
		for ty in range(-23, -15):
			var wz_nr: float = (float(ty) + 0.5) * TILE_3D
			for tx in range(2, mw - 3):
				var wx_nr: float = (float(tx) + 0.5) * TILE_3D
				if absf(wx_nr - ideal_x) > 14.0:
					continue
				if solid_grid[maxi(0, col_ny[tx]) * mw + tx] != 0 and walls_d.has(Vector2i(tx, col_ny[tx])):
					continue
				var clr_nr: float = _compute_chasm_clear_radius(float(tx), float(ty), solid_grid, mw, mh, 14)
				if clr_nr < 16.0:
					continue
				var cand_nr := Vector2(wx_nr, wz_nr)
				var ok_nr: bool = true
				for ux_nr in abyss_used_xz:
					if ux_nr.distance_to(cand_nr) < 18.0:
						ok_nr = false
						break
				if not ok_nr:
					continue
				for ba_nr in titan_backdrop_avoid:
					if ba_nr.distance_to(cand_nr) < 16.0:
						ok_nr = false
						break
				if not ok_nr:
					continue
				# Score clear sightline toward the rightmost open north-rail tile (arrival overlook framing)
				var sc_nr: float = -absf(wx_nr - ideal_x) * 2.2 - absf(wz_nr - ideal_z) * 1.4
				# Penalize columns where a tall northern wall sits between Titan and the overlook parapet
				var wall_pen: float = 0.0
				for cx_nr in range(mini(tx, int(rail_max_x / TILE_3D)), maxi(tx, int(rail_max_x / TILE_3D)) + 1):
					if cx_nr >= 0 and cx_nr < mw and walls_d.has(Vector2i(cx_nr, col_ny[cx_nr])):
						wall_pen += 6.0
				sc_nr -= wall_pen
				if sc_nr > best_titan_score:
					best_titan_score = sc_nr
					titan_xz = cand_nr
					titan_yaw = clampf((rail_max_x - wx_nr) * 0.022, -0.36, 0.36)
	else:
		for tx in range(4, mw - 3):
			var ny: int = col_ny[tx]
			if ny >= max_north_y:
				continue
			# Require a continuous north bay (avoid steep side cliffs) and find nearest playable floor south of the lip
			var bay_max_h: float = 0.0
			var bay_min_ny: int = ny
			var bay_ok: bool = true
			for dx_b in range(-2, 3):
				var bx: int = tx + dx_b
				if bx < 0 or bx >= mw or col_ny[bx] >= max_north_y + 2:
					bay_ok = false
					break
				bay_min_ny = mini(bay_min_ny, col_ny[bx])
				bay_max_h = maxf(bay_max_h, col_nh[bx])
			if not bay_ok or (ny - bay_min_ny) > 2:
				continue
			var focus_ty: int = -1
			var focus_y: float = 2.30
			for ty_f in range(ny + 1, mini(mh - 1, ny + 8)):
				var fp := Vector2i(tx, ty_f)
				if not walls_d.has(fp) and not chasms_d.has(fp):
					focus_ty = ty_f + 1
					focus_y = _elev_to_y(int(elev_d.get(fp, 2)))
					break
			if focus_ty < 0:
				continue
			var wx: float = (float(tx) + 0.5) * TILE_3D
			var focus_z: float = (float(focus_ty) + 0.5) * TILE_3D
			var lip_z: float = float(ny) * TILE_3D

			var stack_pen: float = 0.0
			for st_v in smokestacks:
				var stp: Vector3 = (st_v as Dictionary)["pos"] as Vector3
				var sdx: float = absf(wx - stp.x)
				if sdx < 5.0:
					stack_pen += (5.0 - sdx) * 6.0
			# Avoid placing the titan directly behind a vertical hanging suspension chain (blade/gauntlet)
			for ux_c in abyss_used_xz:
				var cdx: float = absf(wx - ux_c.x)
				if cdx < 8.0:
					stack_pen += (8.0 - cdx) * 8.0

			for ty in range(-16, 1):
				var wz: float = (float(ty) + 0.5) * TILE_3D
				# Keep colossal titan ~24m+ north of the fortress lip so it frames as a towering abyss vista instead of hugging the wall
				if (lip_z - wz) < 26.0:
					continue
				var clr_t: float = _compute_chasm_clear_radius(float(tx), float(ty), solid_grid, mw, mh, 14)
				if clr_t < 16.0:
					continue
				var cand_xz := Vector2(wx, wz)
				var ok_t: bool = true
				for ux in abyss_used_xz:
					if ux.distance_to(cand_xz) < 20.0:
						ok_t = false
						break
				if not ok_t:
					continue
				for ba in titan_backdrop_avoid:
					if ba.distance_to(cand_xz) < 22.0:
						ok_t = false
						break
				if not ok_t:
					continue

				var sc_t: float = -stack_pen + float(ny) * 5.5 - bay_max_h * 1.5
				# Evaluate un-occluded skyline visibility across tight (1.45), standard (1.20), and wide (0.84) iso zooms
				for z_spec in [[1.45, 48.0, 28.0, 12.0], [1.20, 42.0, 26.0, 18.0], [0.84, 24.0, 26.0, 20.0]]:
					var zs: Array = z_spec as Array
					var dist: float = clampf(30.8 / float(zs[0]), 15.5, 48.0)
					var cam_y: float = focus_y + titan_sin_p * dist
					var cam_z: float = focus_z + titan_cos_p * dist
					var dz_tot: float = cam_z - wz
					if dz_tot <= 4.0:
						continue
					var t_lip: float = (cam_z - lip_z) / dz_tot
					if t_lip <= 0.0 or t_lip >= 1.0:
						continue
					var fwd_y: float = -titan_sin_p
					var fwd_z: float = -titan_cos_p
					var up_y: float = titan_cos_p
					var up_z: float = -titan_sin_p
					var rel_z: float = wz - cam_z
					for p_spec in [[y_visor, float(zs[1])], [y_crown, float(zs[2])], [y_hbot, float(zs[3])]]:
						var ps: Array = p_spec as Array
						var py: float = float(ps[0])
						var ray_lip_y: float = cam_y + (py - cam_y) * t_lip
						if ray_lip_y <= bay_max_h + 0.15:
							continue
						var rel_y: float = py - cam_y
						var zc: float = rel_y * fwd_y + rel_z * fwd_z
						if zc <= 1.0:
							continue
						var ndc_y: float = (rel_y * up_y + rel_z * up_z) / (zc * titan_tan_v)
						if ndc_y >= -0.85 and ndc_y <= 0.94:
							sc_t += float(ps[1]) * (1.0 + clampf(0.94 - ndc_y, 0.0, 0.35) * 0.6)
						elif is_equal_approx(py, y_crown) and ndc_y > 0.94:
							sc_t -= (ndc_y - 0.94) * 140.0
				# Prefer centered clear sightline inside the deepest recessed north bay at crisp vista standoff (lip_z - 31m)
				sc_t -= absf(wx - map_mid_x) * 0.12
				sc_t -= absf((lip_z - wz) - 31.0) * 1.4
				if sc_t > best_titan_score:
					best_titan_score = sc_t
					titan_xz = cand_xz
					titan_yaw = clampf((map_mid_x - wx) * 0.004, -0.18, 0.18)
	abyss_props.append({
		"kind": "titan",
		"pos": Vector3(titan_xz.x, titan_base_y, titan_xz.y),
		"yaw": titan_yaw,
		"scale": Vector3(titan_sc, titan_sc, titan_sc),
		"chain_top_y": titan_base_y,
	})
	abyss_used_xz.append(titan_xz)

	# --- 3e. Abyss Waterfalls (2-3 distant cliffside molten slag ribbons pouring off outer cliffs) ---
	var wf_dirs: Array = [
		[Vector2i(0, 1), 0.0, 26.0],          # South (+Z) — straight toward camera
		[Vector2i(-1, 0), -PI * 0.5, 16.0],   # West (-X)
		[Vector2i(1, 0), PI * 0.5, 16.0],     # East (+X)
	]
	var wf_cands: Array = []
	for wp_v in wall_top_map.keys():
		var wp: Vector2i = wp_v as Vector2i
		var wh: Vector3 = wall_top_map[wp] as Vector3
		var is_oc: bool = wh.z > 0.5
		if not is_oc:
			continue
		for wd_item in wf_dirs:
			var wd: Vector2i = (wd_item as Array)[0] as Vector2i
			var wyaw: float = float((wd_item as Array)[1])
			var dir_bonus: float = float((wd_item as Array)[2])
			var void_ok: bool = true
			for step_i in range(1, 5):
				var np: Vector2i = wp + wd * step_i
				if np.x >= 0 and np.y >= 0 and np.x < mw and np.y < mh and solid_grid[np.y * mw + np.x] != 0:
					void_ok = false
					break
			if not void_ok:
				continue
			# Require flanking solid wall on at least one perpendicular side so waterfall sits on a broad cliff face
			var perp := Vector2i(-wd.y, wd.x)
			if not wall_top_map.has(wp + perp) or not wall_top_map.has(wp - perp):
				continue
			var lip_xz := Vector2((float(wp.x) + 0.5 + float(wd.x) * 0.52) * TILE_3D, (float(wp.y) + 0.5 + float(wd.y) * 0.52) * TILE_3D)
			var too_near: bool = false
			for ec in existing_cascades:
				if ec.distance_to(lip_xz) < 8.0:
					too_near = true
					break
			if too_near:
				continue
			for ux in abyss_used_xz:
				if ux.distance_to(lip_xz) < 6.0:
					too_near = true
					break
			if too_near:
				continue
			var lip_y: float = clampf(wh.y - 2.15, -1.2, 4.2)
			var sc_w: float = dir_bonus + _hash_tile(wp.x, wp.y, 73) * 6.0
			# Prefer mid-lower map cliffs visible in foreground/flanks (avoid tucked corners)
			if wp.x >= 4 and wp.x <= mw - 5:
				sc_w += 8.0
			if wp.y >= int(mh * 0.45):
				sc_w += 10.0
			wf_cands.append({"tile": wp, "xz": lip_xz, "y": lip_y, "yaw": wyaw, "score": sc_w})

	wf_cands.sort_custom(func(a: Variant, b: Variant) -> bool:
		var sa: float = float((a as Dictionary)["score"])
		var sb: float = float((b as Dictionary)["score"])
		if absf(sa - sb) > 0.0001:
			return sa > sb
		var ta: Vector2i = (a as Dictionary)["tile"] as Vector2i
		var tb: Vector2i = (b as Dictionary)["tile"] as Vector2i
		return ta.x < tb.x if ta.x != tb.x else ta.y < tb.y
	)

	var abyss_waterfalls: Array = []
	var wf_used_xz: Array[Vector2] = []
	for min_wsep in [24.0, 14.0]:
		var wsep: float = float(min_wsep)
		for wfc in wf_cands:
			if abyss_waterfalls.size() >= 3:
				break
			var wxz: Vector2 = (wfc as Dictionary)["xz"] as Vector2
			var ok_w: bool = true
			for ex in wf_used_xz:
				if ex.distance_to(wxz) < wsep:
					ok_w = false
					break
			if not ok_w:
				continue
			var wt: Vector2i = (wfc as Dictionary)["tile"] as Vector2i
			var ly: float = float((wfc as Dictionary)["y"])
			var width_w: float = 1.65 + _hash_tile(wt.x, wt.y, 89) * 0.70
			abyss_waterfalls.append({
				"pos": Vector3(wxz.x, ly, wxz.y),
				"yaw": float((wfc as Dictionary)["yaw"]),
				"width": width_w,
				"height": maxf(8.0, ly - ABYSS_Y),
			})
			wf_used_xz.append(wxz)
		if abyss_waterfalls.size() >= 2:
			break

	# --- 3f. Gantry Shadows (<= 2 Vector4 world XZ [min_x, min_z, max_x, max_z] rects) ---
	var gantry_shadows: Array[Vector4] = []
	var paired_chans: Dictionary = {}
	gantry_specs.sort_custom(func(a: Variant, b: Variant) -> bool:
		var pa: Vector2i = _to_vec2i((a as Dictionary).get("pos", Vector2i.ZERO))
		var pb: Vector2i = _to_vec2i((b as Dictionary).get("pos", Vector2i.ZERO))
		return pa.x < pb.x if pa.x != pb.x else pa.y < pb.y
	)
	for gs_v in gantry_specs:
		if gantry_shadows.size() >= 2:
			break
		var gs: Dictionary = gs_v as Dictionary
		var gp: Vector2i = _to_vec2i(gs.get("pos", Vector2i(-1, -1)))
		if gp.x < 0 or gp.y < 0:
			continue
		var sf: float = clampf(float(gs.get("scale", 1.0)), 0.5, 2.2)
		var is_axis_x: bool = str(gs.get("axis", "Z")).to_upper() == "X"
		var half_span: float = 3.8 * sf + 0.4
		var gcx: float = (float(gp.x) + 0.5) * TILE_3D
		var gcz: float = (float(gp.y) + 0.5) * TILE_3D - 0.10 * TILE_3D
		var min_x: float = gcx - (1.4 if is_axis_x else half_span)
		var max_x: float = gcx + (1.4 if is_axis_x else half_span)
		var min_z: float = gcz - (half_span if is_axis_x else 1.4)
		var max_z: float = gcz + (half_span if is_axis_x else 1.4)
		# Expand rect across paired chandelier trolley span (e.g. chan_nave / chan_lockhouse)
		for ci in range(chandeliers.size()):
			var cv: Variant = chandeliers[ci]
			if not (cv is Dictionary):
				continue
			var cp: Vector2i = _to_vec2i((cv as Dictionary).get("pos", Vector2i(-1, -1)))
			if cp.x < 0 or cp.y < 0:
				continue
			if Vector2(cp - gp).length() <= 6.5:
				var ccx: float = (float(cp.x) + 0.5) * TILE_3D
				var ccz: float = (float(cp.y) + 0.5) * TILE_3D
				min_x = minf(min_x, ccx - 1.6)
				max_x = maxf(max_x, ccx + 1.6)
				min_z = minf(min_z, ccz - 1.6)
				max_z = maxf(max_z, ccz + 1.6)
				paired_chans[ci] = true
		gantry_shadows.append(Vector4(min_x, min_z, max_x, max_z))

	if gantry_shadows.size() < 2:
		for ci in range(chandeliers.size()):
			if gantry_shadows.size() >= 2:
				break
			if paired_chans.has(ci) or not (chandeliers[ci] is Dictionary):
				continue
			var ch: Dictionary = chandeliers[ci] as Dictionary
			var cp: Vector2i = _to_vec2i(ch.get("pos", Vector2i(-1, -1)))
			if cp.x < 0 or cp.y < 0:
				continue
			var ccx: float = (float(cp.x) + 0.5) * TILE_3D
			var ccz: float = (float(cp.y) + 0.5) * TILE_3D
			var min_x2: float = ccx - 3.6
			var max_x2: float = ccx + 3.6
			var min_z2: float = ccz - 1.8
			var max_z2: float = ccz + 1.8
			var win_p: Vector2i = _to_vec2i(ch.get("winch_pos", Vector2i(-1, -1)))
			if win_p.x >= 0 and win_p.y >= 0 and Vector2(win_p - cp).length() <= 6.0:
				var wcx: float = (float(win_p.x) + 0.5) * TILE_3D
				var wcz: float = (float(win_p.y) + 0.5) * TILE_3D
				min_x2 = minf(min_x2, wcx - 1.0)
				max_x2 = maxf(max_x2, wcx + 1.0)
				min_z2 = minf(min_z2, wcz - 1.0)
				max_z2 = maxf(max_z2, wcz + 1.0)
			gantry_shadows.append(Vector4(min_x2, min_z2, max_x2, max_z2))

	# --- 3g. Parallax Chains (<= 4 subtle foreground outer-cliff border chains, away from playable center) ---
	var parallax_chains: Array = []
	var map_center := Vector2(float(mw) * 0.5 * TILE_3D, float(mh) * 0.5 * TILE_3D)
	var chain_cands: Array = []
	var border_dirs: Array = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]
	for wp_v in wall_top_map.keys():
		var wp: Vector2i = wp_v as Vector2i
		var wh: Vector3 = wall_top_map[wp] as Vector3
		if wh.z < 0.5:
			continue
		for bd_v in border_dirs:
			var bd: Vector2i = bd_v as Vector2i
			var clear_ok: bool = true
			for si in range(1, 5):
				var np: Vector2i = wp + bd * si
				if np.x >= 0 and np.y >= 0 and np.x < mw and np.y < mh and solid_grid[np.y * mw + np.x] != 0:
					clear_ok = false
					break
			if not clear_ok:
				continue
			var cxz := Vector2((float(wp.x) + 0.5 + float(bd.x) * 2.6) * TILE_3D, (float(wp.y) + 0.5 + float(bd.y) * 2.6) * TILE_3D)
			if cxz.distance_to(map_center) < minf(float(mw), float(mh)) * 0.36 * TILE_3D:
				continue
			if player_p.x >= 0 and cxz.distance_to(_tile_center_xz(player_p)) < 12.0:
				continue
			if stairs_p.x >= 0 and cxz.distance_to(_tile_center_xz(stairs_p)) < 12.0:
				continue
			var conflict: bool = false
			for ux in abyss_used_xz:
				if ux.distance_to(cxz) < 8.0:
					conflict = true
					break
			if conflict:
				continue
			for wx in wf_used_xz:
				if wx.distance_to(cxz) < 6.0:
					conflict = true
					break
			if conflict:
				continue
			var sc_c: float = wh.y * 2.5 + cxz.distance_to(map_center) * 0.35 + _hash_tile(wp.x, wp.y, 101) * 4.0
			if bd == Vector2i(0, 1):
				sc_c += 10.0 # gentle foreground framing along south rim
			chain_cands.append({"tile": wp, "xz": cxz, "top_y": wh.y + 4.8, "score": sc_c})

	chain_cands.sort_custom(func(a: Variant, b: Variant) -> bool:
		return float((a as Dictionary)["score"]) > float((b as Dictionary)["score"])
	)
	var chain_used_xz: Array[Vector2] = []
	for cc in chain_cands:
		if parallax_chains.size() >= 4:
			break
		var cxz: Vector2 = (cc as Dictionary)["xz"] as Vector2
		var ok_c: bool = true
		for ex in chain_used_xz:
			if ex.distance_to(cxz) < 22.0:
				ok_c = false
				break
		if not ok_c:
			continue
		var ct: Vector2i = (cc as Dictionary)["tile"] as Vector2i
		var r_sc: float = 1.30 + _hash_tile(ct.x, ct.y, 109) * 0.35
		var y_sc: float = 2.15 + _hash_tile(ct.x, ct.y, 127) * 0.45
		parallax_chains.append({
			"pos": Vector3(cxz.x, float((cc as Dictionary)["top_y"]), cxz.y),
			"scale": Vector3(r_sc, y_sc, r_sc),
		})
		chain_used_xz.append(cxz)

	# --- 3h. Amethyst Rooms (SE Shrine + Secret Grotto rects for godray_amethyst tinting) ---
	var amethyst_rooms: Array[Rect2i] = []
	for rm_v in room_meta:
		if not (rm_v is Dictionary):
			continue
		var rm: Dictionary = rm_v as Dictionary
		var rn: String = str(rm.get("name", ""))
		if _room_category(rn) == "shrine":
			var rr: Rect2i = _to_rect2i(rm.get("rect", Rect2i(0, 0, 0, 0)))
			if rr.size.x > 0 and rr.size.y > 0 and not amethyst_rooms.has(rr):
				amethyst_rooms.append(rr)
	for gr in grotto_rects:
		if gr.size.x > 0 and gr.size.y > 0 and not amethyst_rooms.has(gr):
			amethyst_rooms.append(gr)

	result["vault_arches"] = vault_arches
	result["smokestacks"] = smokestacks
	result["corner_finials"] = corner_finials
	result["abyss_props"] = abyss_props
	result["abyss_waterfalls"] = abyss_waterfalls
	result["gantry_shadows"] = gantry_shadows
	result["parallax_chains"] = parallax_chains
	result["amethyst_rooms"] = amethyst_rooms
	return result


# ==============================================================================
# 4. Generic Organic 90-Degree Grid Breakup & Grounded Vignettes (Ch. V+ ONLY)
# ==============================================================================

## Deterministically computes world-space Transform3D placements from the tile grid
## to break up razor-straight 90-degree cliff faces, flat wall tops, exterior corners,
## and isolated floor props into organic gothic-volcanic silhouettes (0 map-JSON edits!).
## Strictly returns empty arrays when `not is_foundry` (zero bleed onto Ch. I-IV).
static func compute_organic_breakup_placements(m: Node2D, is_foundry: bool, cat_placements: Dictionary = {}) -> Dictionary:
	var rocks_a: Array[Transform3D] = []
	var rocks_b: Array[Transform3D] = []
	var parapets: Array[Transform3D] = []
	var buttresses: Array[Transform3D] = []
	var rubble: Array[Transform3D] = []
	var parapet_edges: Dictionary = {}
	var out: Dictionary = {
		"cliff_rocks_a": rocks_a,
		"cliff_rocks_b": rocks_b,
		"parapet_caps": parapets,
		"corner_buttresses": buttresses,
		"rubble_skirts": rubble,
		"parapet_edges": parapet_edges,
	}
	if not is_foundry or m == null:
		return out
	var mw: int = int(m.get("map_w"))
	var mh: int = int(m.get("map_h"))
	if mw < 4 or mh < 4:
		return out

	var walls_d: Dictionary = _get_dict(m, "walls")
	var chasms_d: Dictionary = _get_dict(m, "chasms")
	var elev_d: Dictionary = _get_dict(m, "elevation")
	var doors_d: Dictionary = _get_dict(m, "doors")
	var ramps_d: Dictionary = _get_dict(m, "ramps")
	var bridges_d: Dictionary = _get_dict(m, "wooden_bridges")
	var hazards_d: Dictionary = _get_dict(m, "wall_hazards")
	var weak_d: Dictionary = _get_dict(m, "weak_ledges")
	var player_p: Vector2i = _get_player_pos(m)
	var entry_p: Vector2i = _get_entry_pos(m)
	var stairs_p: Vector2i = _get_stairs_pos(m)
	var wall_top_map: Dictionary = _compute_wall_top_y_map(walls_d, elev_d, mw, mh)

	# Build exclusion sets for interactables, landmarks, and waterfall lips
	var blocked_floor: Dictionary = {}
	var blocked_wall_top: Dictionary = {}
	var blocked_wall_face: Dictionary = {}
	for key_p in [player_p, entry_p, stairs_p]:
		if key_p.x >= 0 and key_p.y >= 0:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					blocked_floor[key_p + Vector2i(dx, dy)] = true
	for dp_v in doors_d.keys():
		var dp: Vector2i = dp_v as Vector2i
		blocked_floor[dp] = true
		blocked_wall_face[dp] = true
		for nd in _CARDINALS:
			blocked_floor[dp + nd] = true
			blocked_wall_top[dp + nd] = true
			blocked_wall_face[dp + nd] = true
	for rp_v in ramps_d.keys():
		var rp: Vector2i = rp_v as Vector2i
		blocked_floor[rp] = true
		for nd in _CARDINALS:
			blocked_floor[rp + nd] = true
	for bp_v in bridges_d.keys():
		var bp: Vector2i = bp_v as Vector2i
		blocked_floor[bp] = true
		for nd in _CARDINALS:
			blocked_floor[bp + nd] = true
	for wp_v in weak_d.keys():
		blocked_floor[wp_v as Vector2i] = true
	for hz_v in hazards_d.keys():
		var hp: Vector2i = hz_v as Vector2i
		blocked_wall_top[hp] = true
		blocked_wall_face[hp] = true
		for nd in _CARDINALS:
			blocked_wall_face[hp + nd] = true
	for ck in ["smokestacks", "corner_finials", "vault_arches"]:
		var arr_c: Variant = cat_placements.get(ck)
		if arr_c is Array:
			for item_v in arr_c as Array:
				if item_v is Dictionary:
					var idict: Dictionary = item_v as Dictionary
					var tp_c: Vector2i = _to_vec2i(idict.get("tile", Vector2i(-1, -1)))
					if tp_c.x >= 0 and tp_c.y >= 0:
						blocked_wall_top[tp_c] = true
	var wf_xz_list: Array[Vector2] = []
	var wf_arr_v: Variant = cat_placements.get("abyss_waterfalls")
	if wf_arr_v is Array:
		for wfv in wf_arr_v as Array:
			if wfv is Dictionary:
				var wfp: Vector3 = (wfv as Dictionary).get("pos", Vector3.ZERO) as Vector3
				wf_xz_list.append(Vector2(wfp.x, wfp.z))
	for obv in _get_arr(m, "obstacles"):
		if obv is Dictionary:
			var obp: Vector2i = _to_vec2i((obv as Dictionary).get("pos", Vector2i(-1, -1)))
			if obp.x >= 0 and obp.y >= 0:
				blocked_floor[obp] = true
				for nd in _CARDINALS:
					blocked_floor[obp + nd] = true
				if walls_d.has(obp):
					blocked_wall_top[obp] = true
					blocked_wall_face[obp] = true

	var vignette_anchors: Array = []
	var lm_wall_set_org: Dictionary = {}
	var col_lm_block_org: Dictionary = {}
	for lmv in _get_arr(m, "scenic_landmarks"):
		if not (lmv is Dictionary):
			continue
		var lm: Dictionary = lmv as Dictionary
		var lk: String = str(lm.get("kind", "")).to_upper()
		var lp: Vector2i = _to_vec2i(lm.get("pos", Vector2i(-1, -1)))
		if lp.x < 0 or lp.y < 0:
			continue
		if lk in ["BLAST_FURNACE", "BELLOWS_RIG", "ROSE_WINDOW"]:
			lm_wall_set_org[lp] = true
			if lk != "BLAST_FURNACE" and lk != "BELLOWS_RIG":
				col_lm_block_org[lp] = true
		if lk in ["BLAST_FURNACE", "WATER_CASCADE", "MOLTEN_CASCADE", "GANTRY_CRANE", "FOUNDRY_WHEEL", "CRUCIBLE_CAULDRON"]:
			blocked_wall_top[lp] = true
			blocked_wall_face[lp] = true
			for nd in _CARDINALS:
				blocked_wall_face[lp + nd] = true
			if lk in ["WATER_CASCADE", "MOLTEN_CASCADE"]:
				wf_xz_list.append(_tile_center_xz(lp))
		else:
			blocked_floor[lp] = true
			if lk == "SABOTEUR_WORKBENCH":
				vignette_anchors.append({"tile": lp, "kind": "BENCH", "dir": _to_vec2i(lm.get("dir", Vector2i(0, 1)), Vector2i(0, 1))})
			elif lk == "DERAILED_CART":
				vignette_anchors.append({"tile": lp, "kind": "CART", "dir": _to_vec2i(lm.get("dir", Vector2i(1, 0)), Vector2i(1, 0))})

	for ev in _get_arr(m, "entities"):
		if not (ev is Dictionary):
			continue
		var e: Dictionary = ev as Dictionary
		var ep: Vector2i = _to_vec2i(e.get("pos", Vector2i(-1, -1)))
		if ep.x < 0 or ep.y < 0:
			continue
		if str(e.get("kind", "")) == "PROP":
			var pk: String = str(e.get("prop_kind", "")).to_upper()
			blocked_floor[ep] = true
			if pk == "SHRINE":
				vignette_anchors.append({"tile": ep, "kind": "SHRINE", "dir": Vector2i(0, 1)})
			elif pk == "OIL_CASK":
				vignette_anchors.append({"tile": ep, "kind": pk, "dir": Vector2i(0, 1)})

	# Also keep explicit void check helper for out-of-bounds / chasm
	var is_void := func(tp: Vector2i) -> bool:
		if tp.x < 0 or tp.y < 0 or tp.x >= mw or tp.y >= mh:
			return true
		return chasms_d.has(tp) and not bridges_d.has(tp)
	var is_walkable := func(tp: Vector2i) -> bool:
		if tp.x < 0 or tp.y < 0 or tp.x >= mw or tp.y >= mh:
			return false
		return (not walls_d.has(tp)) and (not chasms_d.has(tp))
	var is_narrow := func(tp: Vector2i) -> bool:
		var w_ew: bool = (tp.x - 1 < 0 or walls_d.has(tp + Vector2i(-1, 0))) and (tp.x + 1 >= mw or walls_d.has(tp + Vector2i(1, 0)))
		var w_ns: bool = (tp.y - 1 < 0 or walls_d.has(tp + Vector2i(0, -1))) and (tp.y + 1 >= mh or walls_d.has(tp + Vector2i(0, 1)))
		return w_ew or w_ns
	var near_wf := func(xz: Vector2, min_d: float) -> bool:
		var md2: float = min_d * min_d
		for wxz in wf_xz_list:
			if wxz.distance_squared_to(xz) < md2:
				return true
		return false

	var isolated_col_walls: Dictionary = {}
	for wpk_v in wall_top_map.keys():
		var wpk: Vector2i = wpk_v as Vector2i
		var is_oc_k: bool = (wall_top_map[wpk] as Vector3).z > 0.5
		if _is_isolated_column_wall(wpk, mw, mh, is_oc_k, walls_d, chasms_d, doors_d, hazards_d, col_lm_block_org):
			isolated_col_walls[wpk] = true
			blocked_wall_top[wpk] = true
			blocked_wall_face[wpk] = true

	# --- 1. Cliff Rocks (foundry_cliff_rock_a/b.glb, <= 68 total, hugging exposed chasm/outer-perimeter 90-deg cliffs) ---
	# rock_a: 2.40 x 3.00 x 1.80 (y=0 base); rock_b: 2.00 x 3.60 x 1.60 (y=0 base, sink base so overhang never hovers)
	var rock_cands: Array = []
	for wy in range(mh):
		for wx in range(mw):
			var p := Vector2i(wx, wy)
			var is_w: bool = wall_top_map.has(p)
			var is_f: bool = (not is_w) and (not walls_d.has(p)) and (not chasms_d.has(p)) and (not bridges_d.has(p)) and (not ramps_d.has(p)) and (not weak_d.has(p))
			if not is_w and not is_f:
				continue
			if is_w and blocked_wall_face.has(p):
				continue
			for nd in _CARDINALS:
				var np: Vector2i = p + nd
				if not is_void.call(np):
					continue
				# Skip if adjacent bridge spans right off this edge
				if np.x >= 0 and np.y >= 0 and np.x < mw and np.y < mh and bridges_d.has(np):
					continue
				var edge_xz := Vector2((float(wx) + 0.5 + float(nd.x) * 0.5) * TILE_3D, (float(wy) + 0.5 + float(nd.y) * 0.5) * TILE_3D)
				if near_wf.call(edge_xz, 3.8):
					continue
				var h0: float = _hash_tile(wx, wy, 307 + nd.x * 13 + nd.y * 29)
				var is_outer: bool = (np.x < 0 or np.y < 0 or np.x >= mw or np.y >= mh)
				var pri: float = h0 * 10.0 + (7.0 if is_w else 0.8) + (2.0 if nd == Vector2i(0, -1) else (1.0 if nd.x != 0 else -1.5)) + (1.5 if is_outer else 0.0)
				rock_cands.append({"tile": p, "dir": nd, "is_wall": is_w, "edge_xz": edge_xz, "pri": pri})
	rock_cands.sort_custom(func(a: Variant, b: Variant) -> bool:
		var pa: float = float((a as Dictionary)["pri"])
		var pb: float = float((b as Dictionary)["pri"])
		if absf(pa - pb) > 0.0001:
			return pa > pb
		var ta: Vector2i = (a as Dictionary)["tile"] as Vector2i
		var tb: Vector2i = (b as Dictionary)["tile"] as Vector2i
		return ta.x < tb.x if ta.x != tb.x else ta.y < tb.y
	)
	var rock_used_xz: Array[Vector2] = []
	var max_rocks: int = 72
	for rc_v in rock_cands:
		if rocks_a.size() + rocks_b.size() >= max_rocks:
			break
		var rc: Dictionary = rc_v as Dictionary
		var exz: Vector2 = rc["edge_xz"] as Vector2
		var ok_r: bool = true
		for ux in rock_used_xz:
			if ux.distance_squared_to(exz) < 9.61: # 3.1m min spacing
				ok_r = false
				break
		if not ok_r:
			continue
		var tp: Vector2i = rc["tile"] as Vector2i
		var nd: Vector2i = rc["dir"] as Vector2i
		var is_w: bool = bool(rc["is_wall"])
		var h1: float = _hash_tile(tp.x, tp.y, 401)
		var h2: float = _hash_tile(tp.x, tp.y, 419)
		var h3: float = _hash_tile(tp.x, tp.y, 433)
		var use_b: bool = is_w and (h1 >= 0.48)
		if not is_w and h1 > 0.36:
			continue
		var base_h: float = 3.60 if use_b else 3.00
		var sc_u: float = lerpf(0.78, 1.32, h2)
		var sc_x: float = sc_u * lerpf(0.92, 1.12, h3)
		var sc_y: float = sc_u * lerpf(0.88, 1.14, h1)
		var sc_z: float = sc_u * lerpf(0.90, 1.08, _hash_tile(tp.x, tp.y, 449))
		var sink: float = lerpf(0.45, 0.85, h3)
		var dir_v := Vector2(float(nd.x), float(nd.y))
		var pos_xz: Vector2
		var pos_y: float
		if is_w:
			var wh: Vector3 = wall_top_map[tp] as Vector3
			# Prevent large rocks from poking through the opposite face of a 1-tile-thick wall into an interior room
			if not walls_d.has(tp - nd):
				sc_z = minf(sc_z, 0.88)
				sc_x = minf(sc_x, 0.96)
			# Keep south-facing cliff rocks tucked below wall top so 38.4-deg camera sightlines stay wide open
			var top_clear: float = 1.10 if nd == Vector2i(0, 1) else 0.30
			var desired_top: float = wh.y - top_clear - (lerpf(0.0, 2.2, h1) if nd != Vector2i(0, 1) else lerpf(0.4, 2.2, h1))
			pos_y = maxf(minf(wh.x - sink, desired_top - base_h * sc_y), -9.8)
			# Embed firmly inside vertical cliff wall so rock_b overhang and tapered undersides never dangle in mid-air
			var inset_w: float = lerpf(0.48, 0.70, h2) if nd == Vector2i(0, 1) else lerpf(0.38, 0.62, h2)
			pos_xz = exz - dir_v * inset_w
		else:
			var fy: float = _elev_to_y(int(elev_d.get(tp, 1)))
			sc_z = minf(sc_z, 0.84)
			sc_y = minf(sc_y, 0.94)
			# Strictly below playable floor deck and inset deeply into cliff mass (zero dangling tapered undersides!)
			pos_y = maxf(fy - base_h * sc_y - lerpf(0.75, 1.35, h1) - sink * 0.5, -10.2)
			pos_xz = exz - dir_v * 0.46
		var base_yaw: float = atan2(dir_v.x, dir_v.y) + lerpf(-0.42, 0.42, h3)
		var xf_r := Transform3D(Basis(Vector3.UP, base_yaw).scaled_local(Vector3(sc_x, sc_y, sc_z)), Vector3(pos_xz.x, pos_y, pos_xz.y))
		if use_b:
			rocks_b.append(xf_r)
		else:
			rocks_a.append(xf_r)
		rock_used_xz.append(exz)

	# --- 2. Parapet Caps (foundry_parapet_cap.glb, <= 170 total, priority-distributed across interior & 2-tile perimeter walls) ---
	# Size: 2.00 x 0.42 x 0.56 (y=0 base, x in [-1, 1]).
	var wt_keys: Array = wall_top_map.keys()
	wt_keys.sort_custom(func(a: Variant, b: Variant) -> bool:
		var va: Vector2i = a as Vector2i
		var vb: Vector2i = b as Vector2i
		return va.x < vb.x if va.x != vb.x else va.y < vb.y
	)
	var max_parapets: int = 184
	var par_cands: Array = []
	for wp_v in wt_keys:
		var wp: Vector2i = wp_v as Vector2i
		if blocked_wall_top.has(wp):
			continue
		var wh: Vector3 = wall_top_map[wp] as Vector3
		var wall_top_y: float = wh.y
		var s_np: Vector2i = wp + Vector2i(0, 1)
		var n_np: Vector2i = wp + Vector2i(0, -1)
		var is_south_fg_wall: bool = is_void.call(s_np) and is_walkable.call(n_np)
		var is_north_wall: bool = (wp.y <= 8) and not is_south_fg_wall
		for nd in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var np: Vector2i = wp + nd
			var in_b: bool = (np.x >= 0 and np.y >= 0 and np.x < mw and np.y < mh)
			if in_b and walls_d.has(np):
				continue
			if in_b and doors_d.has(np):
				continue
			var h_p: float = _hash_tile(wp.x, wp.y, 509 + nd.x * 17 + nd.y * 31)
			var keep_prob: float = 0.0
			var sc_x_lo: float = 0.96
			var sc_x_hi: float = 1.02
			var sc_y_lo: float = 0.84
			var sc_y_hi: float = 1.12
			var sc_z_lo: float = 0.94
			var sc_z_hi: float = 1.08
			var y_sink: float = 0.04
			var yaw_jit: float = 0.032
			var pri_p: float = 0.0
			if is_south_fg_wall:
				# Keep south foreground perimeter walls sparse & recessed so 38.4-deg camera sightlines stay open!
				if nd != Vector2i(0, -1):
					continue
				keep_prob = 0.16
				sc_y_lo = 0.48
				sc_y_hi = 0.62
				y_sink = 0.12
				pri_p = -3.0 + h_p
			elif is_north_wall and (nd == Vector2i(0, 1) or nd == Vector2i(0, -1)):
				# Asymmetric northern parapet crenellations: clustered bastion merlons alternating with breached embrasure gaps!
				var adj_walk_n: bool = is_walkable.call(np)
				var adj_void_n: bool = is_void.call(np)
				var cl_phase: int = int(floor((float(wp.x) + _hash_tile(wp.x / 3, wp.y, 701) * 1.4) / 3.0))
				var is_merlon_cluster: bool = (_hash_tile(cl_phase, wp.y, 733 + nd.y * 19) > 0.36)
				keep_prob = 0.84 if is_merlon_cluster else 0.38
				if is_merlon_cluster:
					sc_x_lo = 0.64
					sc_x_hi = 0.96
					sc_y_lo = 1.42
					sc_y_hi = 2.24
					sc_z_lo = 1.02
					sc_z_hi = 1.28
					y_sink = 0.02
					yaw_jit = 0.055
					pri_p = (5.2 if (adj_walk_n or adj_void_n) else 3.4) + h_p * 3.0
				else:
					sc_x_lo = 0.56
					sc_x_hi = 0.86
					sc_y_lo = 0.38
					sc_y_hi = 0.58
					sc_z_lo = 0.86
					sc_z_hi = 1.04
					y_sink = 0.06
					yaw_jit = 0.048
					pri_p = (3.0 if (adj_walk_n or adj_void_n) else 1.8) + h_p * 2.5
			elif nd == Vector2i(0, 1):
				# Interior back wall facing camera: heroic weathered gothic battlements with occasional missing tooth
				var adj_walk: bool = is_walkable.call(np)
				keep_prob = 0.78 if adj_walk else 0.56
				pri_p = (4.0 if adj_walk else 2.2) + h_p * 3.0
			elif nd == Vector2i(0, -1):
				# Outer rim facing abyss: jagged silhouette breakup (covers 2-tile outer collars too)
				var adj_void: bool = is_void.call(np)
				keep_prob = 0.72 if adj_void else 0.24
				pri_p = (3.0 if adj_void else 0.5) + h_p * 3.0
			else:
				keep_prob = 0.62
				pri_p = 2.6 + h_p * 3.0
			if h_p >= keep_prob:
				continue
			var h_p2: float = _hash_tile(wp.x, wp.y, 541 + nd.x * 7 + nd.y * 19)
			var h_p3: float = _hash_tile(wp.x, wp.y, 563 + nd.x * 11 + nd.y * 23)
			var dir_v := Vector2(float(nd.x), float(nd.y))
			var edge_xz := Vector2((float(wp.x) + 0.5 + dir_v.x * 0.5) * TILE_3D, (float(wp.y) + 0.5 + dir_v.y * 0.5) * TILE_3D)
			var par_cmask: int = 0 if isolated_col_walls.has(wp) else _get_wall_corner_chamfer_mask(wp, mw, mh, walls_d, doors_d, hazards_d, lm_wall_set_org)
			var par_trim: Vector2 = _get_chamfer_face_trim_hint(par_cmask, nd)
			var cap_xz: Vector2 = edge_xz - dir_v * 0.28
			if nd.y != 0:
				cap_xz.x += par_trim.x
			else:
				cap_xz.y += par_trim.x
			var base_yaw: float = atan2(dir_v.x, dir_v.y)
			if h_p2 > 0.52:
				base_yaw += PI
			base_yaw += lerpf(-yaw_jit, yaw_jit, h_p3)
			var sc_c := Vector3(lerpf(sc_x_lo, sc_x_hi, h_p2) * par_trim.y, lerpf(sc_y_lo, sc_y_hi, h_p3), lerpf(sc_z_lo, sc_z_hi, h_p2))
			par_cands.append({
				"pri": pri_p,
				"ekey": "%d_%d_%d_%d" % [wp.x, wp.y, nd.x, nd.y],
				"xf": Transform3D(Basis(Vector3.UP, base_yaw).scaled_local(sc_c), Vector3(cap_xz.x, wall_top_y - y_sink, cap_xz.y)),
			})
	# Asymmetric northern walkway parapet curbs on chasm-facing northern deck edges (outside spawn sightline!)
	for wy_nw in range(0, mini(mh, 9)):
		for wx_nw in range(mw):
			var wpn := Vector2i(wx_nw, wy_nw)
			if walls_d.has(wpn) or chasms_d.has(wpn) or doors_d.has(wpn) or ramps_d.has(wpn) or bridges_d.has(wpn) or weak_d.has(wpn) or blocked_floor.has(wpn):
				continue
			if player_p.x >= 0 and absi(wpn.x - player_p.x) <= 3:
				continue
			var fy_nw: float = _elev_to_y(int(elev_d.get(wpn, 1)))
			for nd_nw in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
				var np_nw: Vector2i = wpn + nd_nw
				if not is_void.call(np_nw):
					continue
				var h_nw: float = _hash_tile(wpn.x, wpn.y, 907 + nd_nw.x * 13 + nd_nw.y * 29)
				if h_nw >= 0.62:
					continue
				var h_nw2: float = _hash_tile(wpn.x, wpn.y, 941 + nd_nw.x * 17)
				var h_nw3: float = _hash_tile(wpn.x, wpn.y, 977 + nd_nw.y * 23)
				var dir_nw := Vector2(float(nd_nw.x), float(nd_nw.y))
				var edge_nw := Vector2((float(wpn.x) + 0.5 + dir_nw.x * 0.5) * TILE_3D, (float(wpn.y) + 0.5 + dir_nw.y * 0.5) * TILE_3D)
				var cap_nw: Vector2 = edge_nw - dir_nw * 0.22
				var yaw_nw: float = atan2(dir_nw.x, dir_nw.y) + lerpf(-0.065, 0.065, h_nw3)
				var sc_nw := Vector3(lerpf(0.56, 0.92, h_nw2), lerpf(0.46, 0.88, h_nw3), lerpf(0.58, 0.78, h_nw2))
				par_cands.append({
					"pri": 3.8 + h_nw * 2.5,
					"ekey": "nw_%d_%d_%d_%d" % [wpn.x, wpn.y, nd_nw.x, nd_nw.y],
					"xf": Transform3D(Basis(Vector3.UP, yaw_nw).scaled_local(sc_nw), Vector3(cap_nw.x, fy_nw - 0.05, cap_nw.y)),
				})
	par_cands.sort_custom(func(a: Variant, b: Variant) -> bool:
		var pa: float = float((a as Dictionary)["pri"])
		var pb: float = float((b as Dictionary)["pri"])
		if absf(pa - pb) > 0.0001:
			return pa > pb
		return str((a as Dictionary)["ekey"]) < str((b as Dictionary)["ekey"])
	)
	for pc_v in par_cands:
		if parapets.size() >= max_parapets:
			break
		var pcd: Dictionary = pc_v as Dictionary
		parapets.append(pcd["xf"] as Transform3D)
		parapet_edges[str(pcd["ekey"])] = true

	# --- 3. Corner Buttresses (foundry_corner_buttress.glb, <= 58 total, breaking 90-deg exterior corners + northern parapet spurs) ---
	# Size: 0.77 x 3.20 x 0.91 (y=0 base, z in [-0.06, +0.85] projecting along +Z).
	var butt_used_xz: Array[Vector2] = []
	var max_buttresses: int = 58
	var corner_pairs: Array = [
		[Vector2i(1, 0), Vector2i(0, 1)],
		[Vector2i(-1, 0), Vector2i(0, 1)],
		[Vector2i(1, 0), Vector2i(0, -1)],
		[Vector2i(-1, 0), Vector2i(0, -1)],
	]
	for wp_v in wt_keys:
		if buttresses.size() >= max_buttresses:
			break
		var wp: Vector2i = wp_v as Vector2i
		if blocked_wall_face.has(wp):
			continue
		var wh: Vector3 = wall_top_map[wp] as Vector3
		for cp_v in corner_pairs:
			if buttresses.size() >= max_buttresses:
				break
			var d1: Vector2i = (cp_v as Array)[0] as Vector2i
			var d2: Vector2i = (cp_v as Array)[1] as Vector2i
			var p1: Vector2i = wp + d1
			var p2: Vector2i = wp + d2
			var pd: Vector2i = wp + d1 + d2
			var p1_in: bool = (p1.x >= 0 and p1.y >= 0 and p1.x < mw and p1.y < mh)
			var p2_in: bool = (p2.x >= 0 and p2.y >= 0 and p2.x < mw and p2.y < mh)
			var pd_in: bool = (pd.x >= 0 and pd.y >= 0 and pd.x < mw and pd.y < mh)
			if (p1_in and walls_d.has(p1)) or (p2_in and walls_d.has(p2)) or (pd_in and walls_d.has(pd)):
				continue
			if (p1_in and (doors_d.has(p1) or ramps_d.has(p1) or bridges_d.has(p1))) or (p2_in and (doors_d.has(p2) or ramps_d.has(p2) or bridges_d.has(p2))):
				continue
			if pd_in and (blocked_floor.has(pd) or doors_d.has(pd) or ramps_d.has(pd) or bridges_d.has(pd)):
				continue
			# Skip true 1-tile walkways (walls on opposite sides) so buttress never crowds movement or sightlines
			if (is_walkable.call(p1) and is_narrow.call(p1)) or (is_walkable.call(p2) and is_narrow.call(p2)) or (is_walkable.call(pd) and is_narrow.call(pd)):
				continue
			var diag_v := Vector2(float(d1.x + d2.x), float(d1.y + d2.y))
			var cxz := Vector2((float(wp.x) + 0.5 + diag_v.x * 0.44) * TILE_3D, (float(wp.y) + 0.5 + diag_v.y * 0.44) * TILE_3D)
			if near_wf.call(cxz, 3.2):
				continue
			var ok_b: bool = true
			for ux in butt_used_xz:
				if ux.distance_squared_to(cxz) < 12.96: # 3.6m min spacing
					ok_b = false
					break
			if not ok_b:
				continue
			var is_chasm_c: bool = is_void.call(pd)
			var h_b: float = _hash_tile(wp.x, wp.y, 617 + d1.x * 11 + d2.y * 29)
			if not is_chasm_c and h_b > 0.85:
				continue
			var foot_y: float = wh.x - 0.65 if is_chasm_c else (_elev_to_y(int(elev_d.get(pd, 1))) - 0.10)
			if foot_y >= wh.y - 1.4:
				continue
			var sc_y: float = clampf((wh.y - foot_y) / 3.20, 0.72, 1.38)
			var sc_xz: float = lerpf(0.92, 1.08, h_b)
			var yaw_b: float = atan2(diag_v.x, diag_v.y)
			var butt_cmask: int = _get_wall_corner_chamfer_mask(wp, mw, mh, walls_d, doors_d, hazards_d, lm_wall_set_org)
			var place_xz: Vector2 = (cxz - diag_v.normalized() * CHAMFER_DIAG_INSET) if _has_chamfer_corner(butt_cmask, d1.x, d2.y) else cxz
			buttresses.append(Transform3D(Basis(Vector3.UP, yaw_b).scaled_local(Vector3(sc_xz, sc_y, sc_xz)), Vector3(place_xz.x, foot_y, place_xz.y)))
			butt_used_xz.append(cxz)

	# Pass 3b: Asymmetric northern parapet buttress spurs & cantilevered walkway crane-strut stanchions
	for wp_v in wt_keys:
		if buttresses.size() >= max_buttresses:
			break
		var wp: Vector2i = wp_v as Vector2i
		if wp.y > 6 or blocked_wall_face.has(wp) or isolated_col_walls.has(wp):
			continue
		if player_p.x >= 0 and absi(wp.x - player_p.x) <= 3:
			continue
		var wh: Vector3 = wall_top_map[wp] as Vector3
		for nd_sp in [Vector2i(0, 1), Vector2i(0, -1)]:
			if buttresses.size() >= max_buttresses:
				break
			var np_sp: Vector2i = wp + nd_sp
			var np_in: bool = (np_sp.x >= 0 and np_sp.y >= 0 and np_sp.x < mw and np_sp.y < mh)
			if np_in and (walls_d.has(np_sp) or doors_d.has(np_sp) or ramps_d.has(np_sp) or bridges_d.has(np_sp) or blocked_floor.has(np_sp)):
				continue
			if np_in and is_walkable.call(np_sp) and is_narrow.call(np_sp):
				continue
			var h_sp: float = _hash_tile(wp.x, wp.y, 683 + nd_sp.y * 37)
			if h_sp >= 0.42:
				continue
			var dir_sp := Vector2(float(nd_sp.x), float(nd_sp.y))
			var sxz := Vector2((float(wp.x) + 0.5 + dir_sp.x * 0.44) * TILE_3D, (float(wp.y) + 0.5 + dir_sp.y * 0.44) * TILE_3D)
			if near_wf.call(sxz, 3.2):
				continue
			var ok_sp: bool = true
			for ux in butt_used_xz:
				if ux.distance_squared_to(sxz) < 23.04: # 4.8m asymmetric spacing along northern wall line
					ok_sp = false
					break
			if not ok_sp:
				continue
			var foot_sp: float = (wh.x - 0.55) if is_void.call(np_sp) else (_elev_to_y(int(elev_d.get(np_sp, 1))) - 0.08)
			if foot_sp >= wh.y - 1.2:
				continue
			var sc_y_sp: float = clampf((wh.y - foot_sp) / 3.20, 0.76, 1.32)
			var sc_xz_sp: float = lerpf(0.88, 1.16, h_sp)
			var angle_off: float = (0.28 if ((wp.x + wp.y) % 2 == 0) else -0.32) * (0.75 + h_sp)
			var yaw_sp: float = atan2(dir_sp.x, dir_sp.y) + angle_off
			buttresses.append(Transform3D(Basis(Vector3.UP, yaw_sp).scaled_local(Vector3(sc_xz_sp, sc_y_sp, sc_xz_sp * 1.12)), Vector3(sxz.x, foot_sp, sxz.y)))
			butt_used_xz.append(sxz)

	for wy_st in range(0, mini(mh, 9)):
		if buttresses.size() >= max_buttresses:
			break
		for wx_st in range(mw):
			if buttresses.size() >= max_buttresses:
				break
			var wst := Vector2i(wx_st, wy_st)
			if walls_d.has(wst) or chasms_d.has(wst) or doors_d.has(wst) or ramps_d.has(wst) or bridges_d.has(wst) or weak_d.has(wst) or blocked_floor.has(wst):
				continue
			if player_p.x >= 0 and absi(wst.x - player_p.x) <= 3:
				continue
			var fy_st: float = _elev_to_y(int(elev_d.get(wst, 1)))
			for nd_st in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
				if buttresses.size() >= max_buttresses:
					break
				if not is_void.call(wst + nd_st):
					continue
				var h_st: float = _hash_tile(wst.x, wst.y, 751 + nd_st.x * 19 + nd_st.y * 41)
				if h_st >= 0.36:
					continue
				var dir_st := Vector2(float(nd_st.x), float(nd_st.y))
				var st_xz := Vector2((float(wst.x) + 0.5 + dir_st.x * 0.42) * TILE_3D, (float(wst.y) + 0.5 + dir_st.y * 0.42) * TILE_3D)
				if near_wf.call(st_xz, 3.4):
					continue
				var ok_st: bool = true
				for ux in butt_used_xz:
					if ux.distance_squared_to(st_xz) < 17.64: # 4.2m min spacing
						ok_st = false
						break
				if not ok_st:
					continue
				var sc_y_st: float = lerpf(0.74, 1.08, h_st)
				var foot_st: float = fy_st - 3.20 * sc_y_st + lerpf(0.32, 0.78, h_st)
				var yaw_st: float = atan2(dir_st.x, dir_st.y) + lerpf(-0.22, 0.22, _hash_tile(wst.x, wst.y, 787))
				buttresses.append(Transform3D(Basis(Vector3.UP, yaw_st).scaled_local(Vector3(0.84, sc_y_st, 0.92)), Vector3(st_xz.x, foot_st, st_xz.y)))
				butt_used_xz.append(st_xz)

	# --- 4. Rubble Skirts (foundry_rubble_skirt.glb, <= 64 total, grounding vignettes & interior wall bases) ---
	# Size: 1.80 x 0.55 x 0.90 (y=0 base). Keep interior wall offset <= 0.35m from wall face!
	var rub_used_xz: Array[Vector2] = []
	var max_rubble: int = 64
	# Pass 4a: Storytelling vignette collars around workbench, shrines, pillars, casks, furnaces, derailed carts
	for va_v in vignette_anchors:
		if rubble.size() >= 26:
			break
		var va: Dictionary = va_v as Dictionary
		var tp: Vector2i = va["tile"] as Vector2i
		if not is_walkable.call(tp):
			continue
		var vk: String = str(va["kind"])
		var vd: Vector2i = va["dir"] as Vector2i
		var fy: float = _elev_to_y(int(elev_d.get(tp, 1)))
		var tcxz: Vector2 = _tile_center_xz(tp)
		var hv: float = _hash_tile(tp.x, tp.y, 709)
		if vk == "BENCH" or vk == "SHRINE":
			var fwd := Vector2(float(vd.x), float(vd.y)).normalized() if vd != Vector2i.ZERO else Vector2(0.0, 1.0)
			var side := Vector2(-fwd.y, fwd.x)
			for sgn in [-1.0, 1.0]:
				var rxz: Vector2 = tcxz - fwd * 0.42 + side * (float(sgn) * 0.68)
				var ryaw: float = atan2(fwd.x, fwd.y) + float(sgn) * 0.48
				var rsc := Vector3(lerpf(0.46, 0.58, hv), lerpf(0.42, 0.60, hv), lerpf(0.42, 0.52, hv))
				rubble.append(Transform3D(Basis(Vector3.UP, ryaw).scaled_local(rsc), Vector3(rxz.x, fy - 0.04, rxz.y)))
				rub_used_xz.append(rxz)
		elif vk == "OIL_CASK":
			if hv > 0.42:
				continue
			# Tuck toward nearest wall or away from south camera sightline
			var back_d := Vector2(0.0, -1.0)
			for nd in _CARDINALS:
				if walls_d.has(tp + nd):
					back_d = Vector2(float(nd.x), float(nd.y))
					break
			var rxz2: Vector2 = tcxz + back_d * 0.50
			var ok_rv: bool = true
			for ux in rub_used_xz:
				if ux.distance_squared_to(rxz2) < 4.0:
					ok_rv = false
					break
			if not ok_rv:
				continue
			var rsc2 := Vector3(lerpf(0.42, 0.56, hv), lerpf(0.40, 0.58, hv), lerpf(0.40, 0.50, hv))
			rubble.append(Transform3D(Basis(Vector3.UP, atan2(-back_d.x, -back_d.y) + (hv - 0.5) * 0.8).scaled_local(rsc2), Vector3(rxz2.x, fy - 0.04, rxz2.y)))
			rub_used_xz.append(rxz2)
		elif vk == "CART":
			var rxz3: Vector2 = tcxz + Vector2(-0.52, -0.44)
			rubble.append(Transform3D(Basis(Vector3.UP, 0.62).scaled_local(Vector3(0.58, 0.52, 0.48)), Vector3(rxz3.x, fy - 0.04, rxz3.y)))
			rub_used_xz.append(rxz3)

	# Pass 4b: Interior wall-base collars (tight offset <= 0.30m from wall face, keeping walkable centers clear)
	for wp_v in wt_keys:
		if rubble.size() >= max_rubble:
			break
		var wp: Vector2i = wp_v as Vector2i
		if blocked_wall_face.has(wp):
			continue
		for nd in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]:
			if rubble.size() >= max_rubble:
				break
			var fp: Vector2i = wp + nd
			if not is_walkable.call(fp) or blocked_floor.has(fp):
				continue
			if is_narrow.call(fp):
				continue
			var hr: float = _hash_tile(wp.x, wp.y, 821 + nd.x * 13 + nd.y * 29)
			var prob_r: float = 0.42 if nd == Vector2i(0, 1) else 0.28
			if hr >= prob_r:
				continue
			var dir_v := Vector2(float(nd.x), float(nd.y))
			var edge_xz := Vector2((float(wp.x) + 0.5 + dir_v.x * 0.5) * TILE_3D, (float(wp.y) + 0.5 + dir_v.y * 0.5) * TILE_3D)
			var rxz: Vector2 = edge_xz + dir_v * lerpf(0.10, 0.22, hr)
			var ok_rb: bool = true
			for ux in rub_used_xz:
				if ux.distance_squared_to(rxz) < 14.44: # 3.8m min spacing
					ok_rb = false
					break
			if not ok_rb:
				continue
			var hr2: float = _hash_tile(wp.x, wp.y, 853)
			var fy: float = _elev_to_y(int(elev_d.get(fp, 1)))
			var rsc := Vector3(lerpf(0.66, 0.94, hr2), lerpf(0.50, 0.86, hr), lerpf(0.42, 0.62, hr2))
			var ryaw: float = atan2(dir_v.x, dir_v.y) + (PI if hr2 > 0.5 else 0.0) + (hr - 0.14) * 0.18
			rubble.append(Transform3D(Basis(Vector3.UP, ryaw).scaled_local(rsc), Vector3(rxz.x, fy - 0.04, rxz.y)))
			rub_used_xz.append(rxz)

	return out
