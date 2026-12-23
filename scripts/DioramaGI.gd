class_name DioramaGI
extends RefCounted

## Fast 2x tile-resolution wall-occluded multi-bounce 2D radiosity solver.
## Produces an RGBA8 ImageTexture (2*map_w x 2*map_h):
##   RGB = HDR linear bounce radiance encoded as (rgb / 2.0) in 0..255 (decode * 2.0 in shader)
##   A   = smooth 2x2 sub-texel wall & elevation crevice AO (255 open, ~64 tight corner)
## Blocked strictly by m.walls and closed (non-open) m.doors — zero light leaks across closed doors.
## Supports 0.30 s smooth door-spill interpolation via mark_dirty(true) + step(dt).

const FoundryAtmosphereScript = preload("res://scripts/FoundryAtmosphere.gd")

const SPILL_DURATION: float = 0.30
const DIFFUSE_RADIUS: int = 4
const HDR_ENCODE_SCALE: float = 127.5 # maps linear 0.0..2.0 -> 0..255
const HDR_DECODE_SCALE: float = 2.0 / 255.0
const AO_DECODE_SCALE: float = 1.0 / 255.0
const BLK_VAL: int = 255
# Strictly contractive neighbor weights indexed by open orthogonal neighbor count (0..4):
# CENTER_W + open_cnt * w <= 0.98 -> guaranteed stable, vivid doorway spill.
const CENTER_W: float = 0.22
const MAX_PROP_DECAY: float = 0.56
const NBR_WEIGHTS: Array[float] = [0.0, 0.54, 0.37, 0.255, 0.195]

var last_rebuild_us: int = 0
var dirty: bool = false

var _map_w: int = 0
var _map_h: int = 0
var _gw: int = 0
var _gh: int = 0
var _pw: int = 0 # padded tile grid width (map_w + 2)
var _ph: int = 0 # padded tile grid height (map_h + 2)
var _row_stride: int = 0

var _img: Image = null
var _tex: ImageTexture = null
var _mood_work_img: Image = null

# Reusable flat buffers (zero Dictionary allocations in inner flood-fill/diffusion loops)
var _blk: PackedByteArray = PackedByteArray()
var _blk_template: PackedByteArray = PackedByteArray()
var _elev: PackedInt32Array = PackedInt32Array()
var _elev_template: PackedInt32Array = PackedInt32Array()
var _nbr_w: PackedFloat32Array = PackedFloat32Array()
var _nbr_w_template: PackedFloat32Array = PackedFloat32Array()
var _tile_to_off: PackedInt32Array = PackedInt32Array()
var _work: PackedByteArray = PackedByteArray()
var _ao_seen: PackedByteArray = PackedByteArray()
var _zero_b: PackedByteArray = PackedByteArray()
var _queue: PackedInt32Array = PackedInt32Array()
var _rad: PackedVector3Array = PackedVector3Array()
var _emit: PackedVector3Array = PackedVector3Array()
var _zero_v3: PackedVector3Array = PackedVector3Array()

var _empty_rgba: PackedByteArray = PackedByteArray()
var _base_bytes: PackedByteArray = PackedByteArray()
var _curr_bytes: PackedByteArray = PackedByteArray()
var _prev_bytes: PackedByteArray = PackedByteArray()
var _disp_bytes: PackedByteArray = PackedByteArray()
var _blend_offs: PackedInt32Array = PackedInt32Array()
var _blend_count: int = 0
var _prev_active_offs: PackedInt32Array = PackedInt32Array()
var _prev_active_count: int = 0
var _curr_active_offs: PackedInt32Array = PackedInt32Array()
var _curr_active_count: int = 0
var _wet_tiles: PackedInt32Array = PackedInt32Array()

var _blend_t: float = 1.0
var _blending: bool = false
var _pending_smooth_spill: bool = false
var _has_built_once: bool = false

var _topo_walls_hash: int = -1
var _topo_walls_size: int = -1
var _topo_elev_hash: int = -1
var _topo_elev_size: int = -1
var _topo_doors_sig: int = -1
var _topo_doors_pos_sig: int = -1
var _topo_doors_size: int = -1
var _topo_chap: int = -1
var _sky_seed_tiles: PackedInt32Array = PackedInt32Array()
var _sky_chasms_sig: Vector2i = Vector2i(-1, -1)


func setup(map_w: int, map_h: int) -> void:
	var mw: int = maxi(1, map_w)
	var mh: int = maxi(1, map_h)
	var size_changed: bool = (mw != _map_w or mh != _map_h or _img == null or _tex == null)
	_map_w = mw
	_map_h = mh
	_gw = mw * 2
	_gh = mh * 2
	_pw = mw + 2
	_ph = mh + 2
	_row_stride = _gw * 4
	var pcount: int = _pw * _ph
	var bcount: int = _gw * _gh * 4

	if size_changed:
		_blk_template.resize(pcount)
		_blk_template.fill(0)
		var last_row: int = (_ph - 1) * _pw
		for px in range(_pw):
			_blk_template[px] = BLK_VAL
			_blk_template[last_row + px] = BLK_VAL
		for py in range(_ph):
			var pr: int = py * _pw
			_blk_template[pr] = BLK_VAL
			_blk_template[pr + _pw - 1] = BLK_VAL

		_elev_template.resize(pcount)
		_elev_template.fill(1)
		_nbr_w_template.resize(pcount)
		_nbr_w_template.fill(NBR_WEIGHTS[4])
		_zero_b.resize(pcount)
		_zero_b.fill(0)
		_zero_v3.resize(pcount)
		_zero_v3.fill(Vector3.ZERO)

		_tile_to_off.resize(pcount)
		_tile_to_off.fill(-1)
		for ty in range(_map_h):
			var prow: int = (ty + 1) * _pw + 1
			var brow: int = (ty * 2) * _row_stride
			for tx in range(_map_w):
				_tile_to_off[prow + tx] = brow + (tx * 2) * 4

		_queue.resize(pcount)
		_curr_active_offs.resize(pcount)
		_prev_active_offs.resize(pcount)
		_wet_tiles.resize(pcount)
		_blend_offs.resize(pcount * 2 + 128)
		_empty_rgba.resize(bcount)
		_empty_rgba.fill(0)
		var i: int = 3
		while i < bcount:
			_empty_rgba[i] = 255
			i += 4

	_blk = _blk_template.duplicate()
	_elev = _elev_template.duplicate()
	_nbr_w = _nbr_w_template.duplicate()
	_work = _zero_b.duplicate()
	_ao_seen = _zero_b.duplicate()
	_rad = _zero_v3.duplicate()
	_emit = _zero_v3.duplicate()
	_base_bytes = _empty_rgba.duplicate()
	_curr_bytes = _empty_rgba.duplicate()
	_prev_bytes = _empty_rgba.duplicate()
	_disp_bytes = _empty_rgba.duplicate()
	_curr_active_count = 0
	_prev_active_count = 0
	_blend_count = 0

	if size_changed:
		_mood_work_img = null
		_img = Image.create_from_data(_gw, _gh, false, Image.FORMAT_RGBA8, _disp_bytes)
		_tex = ImageTexture.create_from_image(_img)
	else:
		_img.set_data(_gw, _gh, false, Image.FORMAT_RGBA8, _disp_bytes)
		_tex.update(_img)

	_blend_t = 1.0
	_blending = false
	_pending_smooth_spill = false
	_has_built_once = false
	dirty = false
	_topo_walls_hash = -1
	_topo_walls_size = -1
	_topo_elev_hash = -1
	_topo_elev_size = -1
	_topo_doors_sig = -1
	_topo_doors_pos_sig = -1
	_topo_doors_size = -1
	_topo_chap = -1
	_sky_seed_tiles = PackedInt32Array()
	_sky_chasms_sig = Vector2i(-1, -1)


func mark_dirty(smooth_spill: bool = false) -> void:
	dirty = true
	if smooth_spill:
		_pending_smooth_spill = true


func is_dirty() -> bool:
	return dirty


func get_texture() -> ImageTexture:
	return _tex


func get_image() -> Image:
	return _img


func get_size() -> Vector2i:
	return Vector2i(_gw, _gh)


func sample_rgb_at_tile(tp: Vector2i) -> Color:
	if tp.x < 0 or tp.y < 0 or tp.x >= _map_w or tp.y >= _map_h or _curr_bytes.is_empty():
		return Color(0.0, 0.0, 0.0, 1.0)
	var o0: int = _tile_to_off[(tp.y + 1) * _pw + (tp.x + 1)]
	if o0 < 0:
		return Color(0.0, 0.0, 0.0, 1.0)
	var o1: int = o0 + _row_stride
	var sr: int = _curr_bytes[o0] + _curr_bytes[o0 + 4] + _curr_bytes[o1] + _curr_bytes[o1 + 4]
	var sg: int = _curr_bytes[o0 + 1] + _curr_bytes[o0 + 5] + _curr_bytes[o1 + 1] + _curr_bytes[o1 + 5]
	var sb: int = _curr_bytes[o0 + 2] + _curr_bytes[o0 + 6] + _curr_bytes[o1 + 2] + _curr_bytes[o1 + 6]
	var sa: int = _curr_bytes[o0 + 3] + _curr_bytes[o0 + 7] + _curr_bytes[o1 + 3] + _curr_bytes[o1 + 7]
	return Color(
		float(sr) * (0.25 * HDR_DECODE_SCALE),
		float(sg) * (0.25 * HDR_DECODE_SCALE),
		float(sb) * (0.25 * HDR_DECODE_SCALE),
		float(sa) * (0.25 * AO_DECODE_SCALE)
	)


func step(dt: float) -> bool:
	if not _blending or _img == null or _tex == null:
		return false
	var d: float = maxf(0.0, dt)
	if d <= 0.0 and _blend_t < 1.0:
		return false
	_blend_t = minf(1.0, _blend_t + d / SPILL_DURATION)
	if _blend_t >= 1.0:
		_disp_bytes = _curr_bytes.duplicate()
		_blending = false
		_img.set_data(_gw, _gh, false, Image.FORMAT_RGBA8, _disp_bytes)
		_tex.update(_img)
		return true

	# Smoothstep curve for organic doorway light-spill
	var t: float = _blend_t * _blend_t * (3.0 - 2.0 * _blend_t)
	var w_curr: int = clampi(int(round(t * 256.0)), 0, 256)
	var w_prev: int = 256 - w_curr
	var stride: int = _row_stride
	var prev: PackedByteArray = _prev_bytes
	var curr: PackedByteArray = _curr_bytes
	var boffs: PackedInt32Array = _blend_offs
	var bc: int = _blend_count
	var disp: PackedByteArray = _disp_bytes
	_disp_bytes = PackedByteArray() # move ownership (refcount 1) -> zero CoW copy & fast local indexing
	for k in range(bc):
		var o0: int = boffs[k]
		var o1: int = o0 + stride
		disp[o0] = (prev[o0] * w_prev + curr[o0] * w_curr) >> 8
		disp[o0 + 1] = (prev[o0 + 1] * w_prev + curr[o0 + 1] * w_curr) >> 8
		disp[o0 + 2] = (prev[o0 + 2] * w_prev + curr[o0 + 2] * w_curr) >> 8
		disp[o0 + 3] = (prev[o0 + 3] * w_prev + curr[o0 + 3] * w_curr) >> 8
		disp[o0 + 4] = (prev[o0 + 4] * w_prev + curr[o0 + 4] * w_curr) >> 8
		disp[o0 + 5] = (prev[o0 + 5] * w_prev + curr[o0 + 5] * w_curr) >> 8
		disp[o0 + 6] = (prev[o0 + 6] * w_prev + curr[o0 + 6] * w_curr) >> 8
		disp[o0 + 7] = (prev[o0 + 7] * w_prev + curr[o0 + 7] * w_curr) >> 8
		disp[o1] = (prev[o1] * w_prev + curr[o1] * w_curr) >> 8
		disp[o1 + 1] = (prev[o1 + 1] * w_prev + curr[o1 + 1] * w_curr) >> 8
		disp[o1 + 2] = (prev[o1 + 2] * w_prev + curr[o1 + 2] * w_curr) >> 8
		disp[o1 + 3] = (prev[o1 + 3] * w_prev + curr[o1 + 3] * w_curr) >> 8
		disp[o1 + 4] = (prev[o1 + 4] * w_prev + curr[o1 + 4] * w_curr) >> 8
		disp[o1 + 5] = (prev[o1 + 5] * w_prev + curr[o1 + 5] * w_curr) >> 8
		disp[o1 + 6] = (prev[o1 + 6] * w_prev + curr[o1 + 6] * w_curr) >> 8
		disp[o1 + 7] = (prev[o1 + 7] * w_prev + curr[o1 + 7] * w_curr) >> 8
	_disp_bytes = disp
	_img.set_data(_gw, _gh, false, Image.FORMAT_RGBA8, _disp_bytes)
	_tex.update(_img)
	return true


func rebuild_from_main(m: Node, chapter: int, bellows_pulse: float = 0.0) -> void:
	var t_start: int = Time.get_ticks_usec()
	dirty = false
	if m == null:
		last_rebuild_us = Time.get_ticks_usec() - t_start
		return

	var mw_v: Variant = m.get("map_w")
	var mh_v: Variant = m.get("map_h")
	var req_w: int = int(mw_v) if (mw_v is int and int(mw_v) > 0) else _map_w
	var req_h: int = int(mh_v) if (mh_v is int and int(mh_v) > 0) else _map_h
	if req_w <= 0 or req_h <= 0:
		req_w = maxi(1, req_w)
		req_h = maxi(1, req_h)
	if req_w != _map_w or req_h != _map_h or _img == null or _tex == null:
		setup(req_w, req_h)

	var walls_v: Variant = m.get("walls")
	var walls_d: Dictionary = walls_v as Dictionary if walls_v is Dictionary else {}
	var doors_v: Variant = m.get("doors")
	var doors_d: Dictionary = doors_v as Dictionary if doors_v is Dictionary else {}
	var elev_v: Variant = m.get("elevation")
	var elev_d: Dictionary = elev_v as Dictionary if elev_v is Dictionary else {}

	# Fast topology signature check: rebuild _blk / 2x2 AO / skylight only when geometry, doors, or chapter change.
	var d_sigs: Vector2i = _compute_doors_sigs(doors_d)
	var d_sig: int = d_sigs.x
	var d_pos_sig: int = d_sigs.y
	var w_size: int = walls_d.size()
	var e_size: int = elev_d.size()
	var w_hash: int = walls_d.hash()
	var e_hash: int = elev_d.hash()
	var door_only_changed: bool = (
		_has_built_once
		and w_size == _topo_walls_size
		and w_hash == _topo_walls_hash
		and e_size == _topo_elev_size
		and e_hash == _topo_elev_hash
		and chapter == _topo_chap
		and doors_d.size() == _topo_doors_size
		and d_pos_sig == _topo_doors_pos_sig
		and d_sig != _topo_doors_sig
	)
	var topo_changed: bool = (
		not _has_built_once
		or w_size != _topo_walls_size
		or w_hash != _topo_walls_hash
		or doors_d.size() != _topo_doors_size
		or d_pos_sig != _topo_doors_pos_sig
		or d_sig != _topo_doors_sig
		or e_size != _topo_elev_size
		or e_hash != _topo_elev_hash
		or chapter != _topo_chap
	)
	if door_only_changed:
		_update_doors_in_topology(walls_d, doors_d)
		_topo_doors_sig = d_sig
	elif topo_changed:
		_rebuild_topology_and_ao(walls_d, doors_d, elev_d, chapter)
		_topo_walls_size = w_size
		_topo_walls_hash = w_hash
		_topo_doors_size = doors_d.size()
		_topo_doors_pos_sig = d_pos_sig
		_topo_doors_sig = d_sig
		_topo_elev_size = e_size
		_topo_elev_hash = e_hash
		_topo_chap = chapter

	var do_smooth: bool = _pending_smooth_spill and _has_built_once
	_pending_smooth_spill = false
	if do_smooth:
		_prev_bytes = _disp_bytes.duplicate()
		var tmp_offs: PackedInt32Array = _prev_active_offs
		_prev_active_offs = _curr_active_offs
		_curr_active_offs = tmp_offs
		_prev_active_count = _curr_active_count

	var pw: int = _pw
	var blk: PackedByteArray = _blk # read-only alias (no CoW)
	_work = blk.duplicate()
	_emit = _zero_v3.duplicate()
	var qtail: int = 0
	var bp: float = clampf(bellows_pulse, 0.0, 1.0)
	var bellows_k: float = 0.88 + 0.24 * bp

	var is_open_caldera_foundry: bool = false
	var chasms_d: Dictionary = {}
	if chapter >= 5:
		var chasms_v: Variant = m.get("chasms")
		if chasms_v is Dictionary and not (chasms_v as Dictionary).is_empty():
			var slug_v: Variant = m.get("active_campaign_map_slug")
			var dio_v: Variant = m.get("diorama_id")
			var slug_ok: bool = (
				(slug_v is String and (slug_v as String) == "crucible_foundry_grand_01")
				or (dio_v is String and (dio_v as String) == "crucible_foundry_grand_01")
			)
			if not slug_ok:
				var mm_v: Variant = m.get("map_maker")
				if mm_v is Object:
					var doc_v: Variant = (mm_v as Object).get("doc")
					if doc_v is Dictionary:
						slug_ok = str((doc_v as Dictionary).get("id", "")) == "crucible_foundry_grand_01"
				elif mm_v is Dictionary:
					var doc_d: Variant = (mm_v as Dictionary).get("doc")
					if doc_d is Dictionary:
						slug_ok = str((doc_d as Dictionary).get("id", "")) == "crucible_foundry_grand_01"
			if slug_ok:
				is_open_caldera_foundry = true
				chasms_d = chasms_v as Dictionary

	# 1. Gather all emissive light sources (crisp warm-amber AgX hues, zero Dictionary allocations in inner loop)
	if is_open_caldera_foundry:
		var ch_sig := Vector2i(chasms_d.size(), chasms_d.hash())
		if not _has_built_once or (topo_changed and not door_only_changed) or ch_sig != _sky_chasms_sig:
			_sky_chasms_sig = ch_sig
			var sky_max_y: int = mini(9, _map_h)
			var sky_seen := PackedByteArray()
			sky_seen.resize((sky_max_y + 2) * pw)
			sky_seen.fill(0)
			var tmp_sky: Array[int] = []
			for cp_v in chasms_d.keys():
				if not (cp_v is Vector2i):
					continue
				var cp: Vector2i = cp_v as Vector2i
				if cp.y > 9 or cp.x < -1 or cp.y < -1 or cp.x > _map_w:
					continue
				for off in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
					var np: Vector2i = cp + off
					if np.x < 0 or np.y < 0 or np.x >= _map_w or np.y >= sky_max_y:
						continue
					var nidx: int = (np.y + 1) * pw + (np.x + 1)
					if sky_seen[nidx] != 0:
						continue
					sky_seen[nidx] = 1
					if walls_d.has(np) or chasms_d.has(np):
						continue
					tmp_sky.append(nidx)
			_sky_seed_tiles = PackedInt32Array(tmp_sky)
		var sky_col := Vector3(0.18, 0.28, 0.48)
		for k_sky in range(_sky_seed_tiles.size()):
			var sidx: int = _sky_seed_tiles[k_sky]
			if blk[sidx] == 0:
				_emit[sidx] = (_emit[sidx] + sky_col).min(Vector3(2.2, 2.2, 2.2))
				if _work[sidx] == 0:
					_work[sidx] = 1
					_queue[qtail] = sidx
					qtail += 1
	var quenched_v: Variant = m.get("quenched_casting_beds")
	var quenched_d: Dictionary = quenched_v as Dictionary if quenched_v is Dictionary else {}
	var beds_v: Variant = m.get("hot_casting_beds")
	if beds_v is Dictionary and not (beds_v as Dictionary).is_empty():
		var bed_col := Vector3(1.65, 0.72, 0.16) * bellows_k
		var beds_d: Dictionary = beds_v as Dictionary
		var has_q: bool = not quenched_d.is_empty()
		for p in beds_d:
			if p is Vector2i and (not has_q or not quenched_d.has(p)):
				qtail = _seed_tile(p as Vector2i, bed_col, blk, qtail)

	var surf_v: Variant = m.get("surfaces")
	var wet_count: int = 0
	var wet_tiles: PackedInt32Array = _wet_tiles
	_wet_tiles = PackedInt32Array()
	if surf_v is Dictionary and not (surf_v as Dictionary).is_empty():
		var surf_d: Dictionary = surf_v as Dictionary
		var burn_col := Vector3(1.58, 0.68, 0.14) * (0.90 + 0.18 * bp)
		var acid_col := Vector3(0.30, 1.12, 0.24)
		for p in surf_d:
			if not (p is Vector2i):
				continue
			var sk_v: Variant = surf_d[p]
			if not (sk_v is String):
				continue
			var sk: String = sk_v as String
			if sk == "BURNING":
				qtail = _seed_tile(p as Vector2i, burn_col, blk, qtail)
			elif sk == "ACID":
				qtail = _seed_tile(p as Vector2i, acid_col, blk, qtail)
			elif sk == "WET":
				var wp_i: Vector2i = p as Vector2i
				if wp_i.x >= 0 and wp_i.y >= 0 and wp_i.x < _map_w and wp_i.y < _map_h:
					var wi: int = (wp_i.y + 1) * pw + (wp_i.x + 1)
					if blk[wi] == 0:
						wet_tiles[wet_count] = wi
						wet_count += 1
			elif sk == "LAVA" or sk == "MOLTEN":
				qtail = _seed_tile(p as Vector2i, Vector3(1.75, 0.74, 0.16) * bellows_k, blk, qtail)
			elif sk == "ELECTRIFIED":
				qtail = _seed_tile(p as Vector2i, Vector3(0.24, 0.68, 1.12), blk, qtail)

	var bow_v: Variant = m.get("burning_oil_water")
	if bow_v is Dictionary and not (bow_v as Dictionary).is_empty():
		var bow_d: Dictionary = bow_v as Dictionary
		var bow_col := Vector3(1.72, 0.76, 0.18) * (0.90 + 0.18 * bp)
		for p in bow_d:
			if p is Vector2i and int(bow_d[p]) > 0:
				qtail = _seed_tile(p as Vector2i, bow_col, blk, qtail)

	var ents_v: Variant = m.get("entities")
	if ents_v is Array and not (ents_v as Array).is_empty():
		var braz_col := Vector3(1.42, 0.72, 0.20) * (0.92 + 0.12 * bp)
		var pylon_col := Vector3(0.28, 0.82, 1.22)
		for ev in ents_v as Array:
			if not (ev is Dictionary):
				continue
			var e: Dictionary = ev as Dictionary
			var kind_v: Variant = e.get("kind")
			if not (kind_v is String) or (kind_v as String) != "PROP" or int(e.get("hp", 1)) <= 0:
				continue
			var pk_v: Variant = e.get("prop_kind")
			if not (pk_v is String):
				continue
			var pk: String = pk_v as String
			if pk == "BRAZIER":
				if bool(e.get("lit", true)) and not bool(e.get("tipped", false)):
					var ep: Variant = e.get("pos")
					if ep is Vector2i:
						qtail = _seed_tile(ep as Vector2i, braz_col, blk, qtail)
			elif pk == "ARC_PYLON" and bool(e.get("powered", false)):
				var pp: Variant = e.get("pos")
				if pp is Vector2i:
					qtail = _seed_tile(pp as Vector2i, pylon_col, blk, qtail)

	var ch_v: Variant = m.get("chandeliers")
	if ch_v is Array and not (ch_v as Array).is_empty():
		var ch_col := Vector3(1.02, 0.68, 0.28)
		for cv in ch_v as Array:
			if not (cv is Dictionary):
				continue
			var ch: Dictionary = cv as Dictionary
			if not bool(ch.get("dropped", false)) and bool(ch.get("lit", true)):
				var cp: Variant = ch.get("pos")
				if cp is Vector2i:
					qtail = _seed_tile(cp as Vector2i, ch_col, blk, qtail)

	var obs_v: Variant = m.get("obstacles")
	if obs_v is Array and not (obs_v as Array).is_empty():
		for ov in obs_v as Array:
			if not (ov is Dictionary):
				continue
			var ob: Dictionary = ov as Dictionary
			if bool(ob.get("destroyed", false)):
				continue
			var ok: String = str(ob.get("kind", ""))
			var ost: String = str(ob.get("state", "IDLE"))
			if ost == "QUENCHED" or ost == "JAMMED":
				continue
			var op_v: Variant = ob.get("pos")
			if not (op_v is Vector2i):
				continue
			var op: Vector2i = op_v as Vector2i
			var odir_v: Variant = ob.get("dir", Vector2i(0, 1))
			var odir: Vector2i = odir_v as Vector2i if odir_v is Vector2i else Vector2i(0, 1)
			var act_k: float = 1.15 if ost == "ACTIVE" else (0.95 if ost == "TELEGRAPH" else 0.50)
			if ok == "SHOCK_COIL":
				qtail = _seed_tile_or_neighbor(op, odir, Vector3(0.32, 0.90, 1.42) * act_k, blk, qtail)
			elif ok == "SLAG_SLUICE":
				qtail = _seed_tile_or_neighbor(op, odir, Vector3(1.52, 0.64, 0.14) * act_k * bellows_k, blk, qtail)
			elif ok == "FLAME_VENT":
				qtail = _seed_tile_or_neighbor(op, odir, Vector3(1.64, 0.70, 0.15) * act_k * bellows_k, blk, qtail)
			elif ok == "FURNACE" or ok.contains("FURNACE"):
				qtail = _seed_tile_or_neighbor(op, odir, Vector3(1.78, 0.76, 0.18) * bellows_k, blk, qtail)

	var lm_v: Variant = m.get("scenic_landmarks")
	if lm_v is Array and not (lm_v as Array).is_empty():
		for lv in lm_v as Array:
			if not (lv is Dictionary):
				continue
			var slm: Dictionary = lv as Dictionary
			var sk: String = str(slm.get("kind", "")).to_upper()
			var sp_v: Variant = slm.get("pos")
			if not (sp_v is Vector2i):
				continue
			var sp: Vector2i = sp_v as Vector2i
			var sdir_v: Variant = slm.get("dir", Vector2i(0, 1))
			var sdir: Vector2i = sdir_v as Vector2i if sdir_v is Vector2i else Vector2i(0, 1)
			if sdir == Vector2i.ZERO:
				sdir = Vector2i(0, 1)
			if sk == "BLAST_FURNACE":
				qtail = _seed_tile_or_neighbor(sp, sdir, Vector3(1.88, 0.80, 0.18) * bellows_k, blk, qtail)
			elif sk == "MOLTEN_CASCADE":
				qtail = _seed_tile_or_neighbor(sp, sdir, Vector3(1.75, 0.74, 0.16) * bellows_k, blk, qtail)
			elif sk == "CASTING_BED" or sk == "COLOSSUS_MOLD":
				if not quenched_d.has(sp):
					qtail = _seed_tile(sp, Vector3(1.48, 0.64, 0.14) * bellows_k, blk, qtail)
			elif sk == "CRUCIBLE_CAULDRON":
				qtail = _seed_tile(sp, Vector3(1.28, 0.56, 0.12) * bellows_k, blk, qtail)
			elif sk == "SLAG_CHANNEL":
				var slen: int = clampi(int(slm.get("length", 1)), 1, 12)
				var sc_col := Vector3(1.24, 0.50, 0.10) * bellows_k
				for si in range(slen):
					qtail = _seed_tile(sp + sdir * si, sc_col, blk, qtail)
			elif sk == "SCENIC_WATERFALL":
				qtail = _seed_tile_or_neighbor(sp, sdir, Vector3(0.08, 0.24, 0.34), blk, qtail)
			elif sk == "ROSE_WINDOW":
				var ck: String = str(slm.get("color_kind", "GOLD")).to_upper()
				var rw_col := Vector3(0.28, 0.44, 0.72)
				if ck == "GOLD" or ck == "AMBER":
					rw_col = Vector3(0.72, 0.54, 0.22)
				elif ck == "CRIMSON" or ck == "RED":
					rw_col = Vector3(0.72, 0.20, 0.24)
				qtail = _seed_tile_or_neighbor(sp, sdir, rw_col, blk, qtail)
			elif sk.contains("MOLTEN") or sk.contains("FURNACE") or sk.contains("KILN") or sk.contains("LAVA"):
				qtail = _seed_tile_or_neighbor(sp, sdir, Vector3(1.58, 0.66, 0.14) * bellows_k, blk, qtail)

	# 2. Bounded wall-occluded BFS to collect active diffusion frontier in distance order (work==0 -> unseen open).
	# Move PackedArray ownership into locals (refcount 1) for ~3x faster GDScript indexing with zero CoW copies!
	var work: PackedByteArray = _work
	_work = PackedByteArray()
	var queue: PackedInt32Array = _queue
	_queue = PackedInt32Array()
	var max_d: int = (DIFFUSE_RADIUS + 2) if chapter >= 5 else (DIFFUSE_RADIUS + 1)
	var qhead: int = 0
	var emit_count: int = qtail
	while qhead < qtail:
		var cur: int = queue[qhead]
		qhead += 1
		var nd: int = work[cur] + 1
		if nd > max_d:
			continue
		var n1: int = cur - 1
		if work[n1] == 0:
			work[n1] = nd
			queue[qtail] = n1
			qtail += 1
		var n2: int = cur + 1
		if work[n2] == 0:
			work[n2] = nd
			queue[qtail] = n2
			qtail += 1
		var n3: int = cur - pw
		if work[n3] == 0:
			work[n3] = nd
			queue[qtail] = n3
			qtail += 1
		var n4: int = cur + pw
		if work[n4] == 0:
			work[n4] = nd
			queue[qtail] = n4
			qtail += 1
	_work = work

	# 3. Multi-bounce wall-occluded radiosity in BFS distance order (1 forward + 1 backward sweep).
	# Forward sweep propagates component-wise max-decay across all DIFFUSE_RADIUS rings in one pass (vivid doorway
	# spill, zero blowout when emitters cluster, crisp color mixing); backward sweep smooths via normalized neighbor
	# averaging for silky multi-bounce falloff. Blocked tiles stay Vector3.ZERO; 4-connected -> zero corner-pinch leaks.
	var rad: PackedVector3Array = _emit
	_emit = PackedVector3Array()
	var nbr_w: PackedFloat32Array = _nbr_w # read-only alias
	# Indices [emit_count..qtail-1] are strictly non-emitters (emit == ZERO), skipping redundant .max(emit) calls.
	for k in range(emit_count, qtail):
		var idx: int = queue[k]
		var r_l: Vector3 = rad[idx - 1]
		var r_r: Vector3 = rad[idx + 1]
		var r_u: Vector3 = rad[idx - pw]
		var r_d: Vector3 = rad[idx + pw]
		var m_x: float = maxf(maxf(r_l.x, r_r.x), maxf(r_u.x, r_d.x)) * MAX_PROP_DECAY
		var m_y: float = maxf(maxf(r_l.y, r_r.y), maxf(r_u.y, r_d.y)) * MAX_PROP_DECAY
		var m_z: float = maxf(maxf(r_l.z, r_r.z), maxf(r_u.z, r_d.z)) * MAX_PROP_DECAY
		rad[idx] = Vector3(m_x, m_y, m_z)
	for k in range(qtail - 1, emit_count - 1, -1):
		var idx: int = queue[k]
		var r_c: Vector3 = rad[idx]
		var r_l: Vector3 = rad[idx - 1]
		var r_r: Vector3 = rad[idx + 1]
		var r_u: Vector3 = rad[idx - pw]
		var r_d: Vector3 = rad[idx + pw]
		rad[idx] = r_c * CENTER_W + (r_l + r_r + r_u + r_d) * nbr_w[idx]

	var is_foundry_gi: bool = (
		chapter >= 5
		or (m != null and m.has_method("is_foundry_chapter") and bool(m.call("is_foundry_chapter")))
	) and (m is Node2D)

	# 4. Pack HDR RGB (/ 2.0) into 2x2 RGBA8 sub-texels while preserving precomputed 2x2 AO & skylight in _base_bytes.
	var curr: PackedByteArray = _base_bytes.duplicate()
	var act_offs: PackedInt32Array = _curr_active_offs
	_curr_active_offs = PackedInt32Array()
	var offs: PackedInt32Array = _tile_to_off # read-only alias
	var stride: int = _row_stride
	var ac: int = 0
	for k in range(qtail):
		var idx: int = queue[k]
		var v: Vector3 = rad[idx]
		if v.x + v.y + v.z < 0.014:
			continue
		var o0: int = offs[idx]
		var ri: int = mini(255, curr[o0] + int(v.x * HDR_ENCODE_SCALE))
		var gi: int = mini(255, curr[o0 + 1] + int(v.y * HDR_ENCODE_SCALE))
		var bi: int = mini(255, curr[o0 + 2] + int(v.z * HDR_ENCODE_SCALE))
		var rgb24: int = ri | (gi << 8) | (bi << 16)
		var o1: int = o0 + stride
		curr.encode_u32(o0, rgb24 | (curr[o0 + 3] << 24))
		curr.encode_u32(o0 + 4, rgb24 | (curr[o0 + 7] << 24))
		curr.encode_u32(o1, rgb24 | (curr[o1 + 3] << 24))
		curr.encode_u32(o1 + 4, rgb24 | (curr[o1 + 7] << 24))
		if not is_foundry_gi:
			act_offs[ac] = o0
			ac += 1
	# Stamp subtle cool cyan sheen directly on WET tiles (keeps flooded cisterns from bloating BFS or clipping fire reach).
	for wk in range(wet_count):
		var wi: int = wet_tiles[wk]
		var ow0: int = offs[wi]
		var wr: int = mini(255, curr[ow0] + 7)
		var wg: int = mini(255, curr[ow0 + 1] + 20)
		var wb: int = mini(255, curr[ow0 + 2] + 30)
		var wrgb24: int = wr | (wg << 8) | (wb << 16)
		var ow1: int = ow0 + stride
		curr.encode_u32(ow0, wrgb24 | (curr[ow0 + 3] << 24))
		curr.encode_u32(ow0 + 4, wrgb24 | (curr[ow0 + 7] << 24))
		curr.encode_u32(ow1, wrgb24 | (curr[ow1 + 3] << 24))
		curr.encode_u32(ow1 + 4, wrgb24 | (curr[ow1 + 7] << 24))
		if not is_foundry_gi and ac < act_offs.size():
			act_offs[ac] = ow0
			ac += 1
	_wet_tiles = wet_tiles
	_queue = queue
	_rad = rad
	_curr_bytes = curr
	_curr_active_offs = act_offs
	_curr_active_count = ac

	if is_foundry_gi:
		if _mood_work_img == null or _mood_work_img.get_width() != _gw or _mood_work_img.get_height() != _gh or _mood_work_img.get_format() != Image.FORMAT_RGBA8:
			_mood_work_img = Image.create_from_data(_gw, _gh, false, Image.FORMAT_RGBA8, _curr_bytes)
		else:
			_mood_work_img.set_data(_gw, _gh, false, Image.FORMAT_RGBA8, _curr_bytes)
		FoundryAtmosphereScript.apply_foundry_mood_and_bounce(_mood_work_img, m as Node2D, bellows_pulse)
		var mood_bytes: PackedByteArray = _mood_work_img.get_data()
		if mood_bytes.size() == _curr_bytes.size():
			_curr_bytes = mood_bytes

	if do_smooth:
		var bc: int = 0
		if is_foundry_gi:
			var pb_f: PackedByteArray = _prev_bytes
			var cb_b: PackedByteArray = _curr_bytes
			if pb_f.size() == cb_b.size():
				for ty_b in range(_map_h):
					var prow_b: int = (ty_b + 1) * pw + 1
					for tx_b in range(_map_w):
						var o0_b: int = offs[prow_b + tx_b]
						var o1_b: int = o0_b + stride
						if (
							cb_b[o0_b] != pb_f[o0_b] or cb_b[o0_b + 1] != pb_f[o0_b + 1] or cb_b[o0_b + 2] != pb_f[o0_b + 2] or cb_b[o0_b + 3] != pb_f[o0_b + 3]
							or cb_b[o0_b + 4] != pb_f[o0_b + 4] or cb_b[o0_b + 5] != pb_f[o0_b + 5] or cb_b[o0_b + 6] != pb_f[o0_b + 6] or cb_b[o0_b + 7] != pb_f[o0_b + 7]
							or cb_b[o1_b] != pb_f[o1_b] or cb_b[o1_b + 1] != pb_f[o1_b + 1] or cb_b[o1_b + 2] != pb_f[o1_b + 2] or cb_b[o1_b + 3] != pb_f[o1_b + 3]
							or cb_b[o1_b + 4] != pb_f[o1_b + 4] or cb_b[o1_b + 5] != pb_f[o1_b + 5] or cb_b[o1_b + 6] != pb_f[o1_b + 6] or cb_b[o1_b + 7] != pb_f[o1_b + 7]
						):
							_blend_offs[bc] = o0_b
							bc += 1
			else:
				for ty_b2 in range(_map_h):
					var prow_b2: int = (ty_b2 + 1) * pw + 1
					for tx_b2 in range(_map_w):
						_blend_offs[bc] = offs[prow_b2 + tx_b2]
						bc += 1
		elif topo_changed and not door_only_changed:
			for ty in range(_map_h):
				var prow: int = (ty + 1) * pw + 1
				for tx in range(_map_w):
					_blend_offs[bc] = offs[prow + tx]
					bc += 1
		else:
			for k in range(ac):
				_blend_offs[bc] = _curr_active_offs[k]
				bc += 1
			for k in range(_prev_active_count):
				_blend_offs[bc] = _prev_active_offs[k]
				bc += 1
			if door_only_changed:
				for dp in doors_d:
					if dp is Vector2i:
						var dv: Vector2i = dp as Vector2i
						for dy in range(-1, 2):
							var ny: int = dv.y + dy
							if ny < 0 or ny >= _map_h:
								continue
							for dx in range(-1, 2):
								var nx: int = dv.x + dx
								if nx >= 0 and nx < _map_w and bc < _blend_offs.size():
									_blend_offs[bc] = offs[(ny + 1) * pw + (nx + 1)]
									bc += 1
		_blend_count = bc
		_blend_t = 0.0
		_blending = true
	else:
		_disp_bytes = _curr_bytes
		_blending = false
		_blend_t = 1.0
		_img.set_data(_gw, _gh, false, Image.FORMAT_RGBA8, _disp_bytes)
		_tex.update(_img)

	_has_built_once = true
	last_rebuild_us = Time.get_ticks_usec() - t_start


func _seed_tile(tp: Vector2i, col: Vector3, blk: PackedByteArray, qtail: int) -> int:
	if tp.x < 0 or tp.y < 0 or tp.x >= _map_w or tp.y >= _map_h:
		return qtail
	var idx: int = (tp.y + 1) * _pw + (tp.x + 1)
	if blk[idx] != 0:
		return qtail
	_emit[idx] = (_emit[idx] + col).min(Vector3(2.2, 2.2, 2.2))
	if _work[idx] == 0:
		_work[idx] = 1
		_queue[qtail] = idx
		return qtail + 1
	return qtail


func _seed_tile_or_neighbor(tp: Vector2i, pref_dir: Vector2i, col: Vector3, blk: PackedByteArray, qtail: int) -> int:
	if tp.x >= 0 and tp.y >= 0 and tp.x < _map_w and tp.y < _map_h:
		if blk[(tp.y + 1) * _pw + (tp.x + 1)] == 0:
			return _seed_tile(tp, col, blk, qtail)
	var np: Vector2i = tp + pref_dir
	if np.x >= 0 and np.y >= 0 and np.x < _map_w and np.y < _map_h:
		if blk[(np.y + 1) * _pw + (np.x + 1)] == 0:
			return _seed_tile(np, col, blk, qtail)
	var alt_dirs: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]
	for ad in alt_dirs:
		var ap: Vector2i = tp + ad
		if ap.x >= 0 and ap.y >= 0 and ap.x < _map_w and ap.y < _map_h:
			if blk[(ap.y + 1) * _pw + (ap.x + 1)] == 0:
				return _seed_tile(ap, col, blk, qtail)
	return qtail


func _compute_doors_sigs(doors_d: Dictionary) -> Vector2i:
	var sig: int = 17
	var pos_sig: int = 31
	for dp in doors_d:
		if not (dp is Vector2i):
			continue
		var dv: Vector2i = dp as Vector2i
		var dd: Variant = doors_d[dp]
		var is_open: int = 1 if (dd is Dictionary and bool((dd as Dictionary).get("open", false))) else 0
		var ph: int = (dv.x * 73856093) ^ (dv.y * 19349663)
		pos_sig = pos_sig ^ ph
		sig = sig ^ (ph if is_open == 0 else ((ph * 31) ^ 83492791))
	return Vector2i(sig, pos_sig)


func _stamp_tile_ao_and_weight(idx: int, blk: PackedByteArray, elev: PackedInt32Array, offs: PackedInt32Array) -> void:
	var pw: int = _pw
	var o0: int = offs[idx]
	if o0 < 0:
		return
	var o1: int = o0 + _row_stride
	if blk[idx] != 0:
		_nbr_w[idx] = 0.0
		_base_bytes[o0] = 0
		_base_bytes[o0 + 1] = 0
		_base_bytes[o0 + 2] = 0
		_base_bytes[o0 + 4] = 0
		_base_bytes[o0 + 5] = 0
		_base_bytes[o0 + 6] = 0
		_base_bytes[o1] = 0
		_base_bytes[o1 + 1] = 0
		_base_bytes[o1 + 2] = 0
		_base_bytes[o1 + 4] = 0
		_base_bytes[o1 + 5] = 0
		_base_bytes[o1 + 6] = 0
		_base_bytes[o0 + 3] = 112
		_base_bytes[o0 + 7] = 112
		_base_bytes[o1 + 3] = 112
		_base_bytes[o1 + 7] = 112
		return
	var bl: int = blk[idx - 1] >> 7
	var br: int = blk[idx + 1] >> 7
	var bu: int = blk[idx - pw] >> 7
	var bd: int = blk[idx + pw] >> 7
	_nbr_w[idx] = NBR_WEIGHTS[4 - (bl + br + bu + bd)]
	var d_ul: int = blk[idx - pw - 1] >> 7
	var d_ur: int = blk[idx - pw + 1] >> 7
	var d_dl: int = blk[idx + pw - 1] >> 7
	var d_dr: int = blk[idx + pw + 1] >> 7
	var ev_c: int = elev[idx]
	var el: int = 1 if elev[idx - 1] > ev_c else 0
	var er: int = 1 if elev[idx + 1] > ev_c else 0
	var eu: int = 1 if elev[idx - pw] > ev_c else 0
	var ed: int = 1 if elev[idx + pw] > ev_c else 0
	_base_bytes[o0 + 3] = maxi(64, 255 - (bl + bu) * 72 - d_ul * 47 - (el + eu) * 38)
	_base_bytes[o0 + 7] = maxi(64, 255 - (br + bu) * 72 - d_ur * 47 - (er + eu) * 38)
	_base_bytes[o1 + 3] = maxi(64, 255 - (bl + bd) * 72 - d_dl * 47 - (el + ed) * 38)
	_base_bytes[o1 + 7] = maxi(64, 255 - (br + bd) * 72 - d_dr * 47 - (er + ed) * 38)


func _rebuild_topology_and_ao(walls_d: Dictionary, doors_d: Dictionary, elev_d: Dictionary, chapter: int) -> void:
	var pw: int = _pw
	_blk = _blk_template.duplicate()
	_elev = _elev_template.duplicate()
	_nbr_w = _nbr_w_template.duplicate()
	_base_bytes = _empty_rgba.duplicate()
	_ao_seen = _zero_b.duplicate()

	for wp in walls_d:
		if wp is Vector2i:
			var wv: Vector2i = wp as Vector2i
			if wv.x >= 0 and wv.y >= 0 and wv.x < _map_w and wv.y < _map_h:
				_blk[(wv.y + 1) * pw + (wv.x + 1)] = BLK_VAL

	for dp in doors_d:
		if dp is Vector2i:
			var dv: Vector2i = dp as Vector2i
			if dv.x >= 0 and dv.y >= 0 and dv.x < _map_w and dv.y < _map_h:
				var dd: Variant = doors_d[dp]
				if not (dd is Dictionary and bool((dd as Dictionary).get("open", false))):
					_blk[(dv.y + 1) * pw + (dv.x + 1)] = BLK_VAL

	var has_elev: bool = not elev_d.is_empty()
	if has_elev:
		for ep in elev_d:
			if ep is Vector2i:
				var ev: Vector2i = ep as Vector2i
				if ev.x >= 0 and ev.y >= 0 and ev.x < _map_w and ev.y < _map_h:
					_elev[(ev.y + 1) * pw + (ev.x + 1)] = int(elev_d[ep])

	var blk_ro: PackedByteArray = _blk
	var elev_ro: PackedInt32Array = _elev
	var offs: PackedInt32Array = _tile_to_off
	var stride: int = _row_stride

	# Sparse AO update: only visit tiles touching walls, closed doors, map edges, or elevation steps.
	for wp in walls_d:
		if wp is Vector2i:
			var wv: Vector2i = wp as Vector2i
			if wv.x >= 0 and wv.y >= 0 and wv.x < _map_w and wv.y < _map_h:
				var c: int = (wv.y + 1) * pw + (wv.x + 1)
				for dy in [-pw, 0, pw]:
					var r: int = c + dy
					for dx in [-1, 0, 1]:
						var ni: int = r + dx
						if _ao_seen[ni] == 0:
							_ao_seen[ni] = 1
							_stamp_tile_ao_and_weight(ni, blk_ro, elev_ro, offs)

	for dp in doors_d:
		if dp is Vector2i:
			var dv: Vector2i = dp as Vector2i
			if dv.x >= 0 and dv.y >= 0 and dv.x < _map_w and dv.y < _map_h:
				var c: int = (dv.y + 1) * pw + (dv.x + 1)
				for dy in [-pw, 0, pw]:
					var r: int = c + dy
					for dx in [-1, 0, 1]:
						var ni: int = r + dx
						if _ao_seen[ni] == 0:
							_ao_seen[ni] = 1
							_stamp_tile_ao_and_weight(ni, blk_ro, elev_ro, offs)

	# Perimeter tiles (in case a map omits outer border walls)
	for tx in range(_map_w):
		var it: int = pw + 1 + tx
		if _ao_seen[it] == 0:
			_ao_seen[it] = 1
			_stamp_tile_ao_and_weight(it, blk_ro, elev_ro, offs)
		var ib: int = _map_h * pw + 1 + tx
		if _ao_seen[ib] == 0:
			_ao_seen[ib] = 1
			_stamp_tile_ao_and_weight(ib, blk_ro, elev_ro, offs)
	for ty in range(1, _map_h - 1):
		var il: int = (ty + 1) * pw + 1
		if _ao_seen[il] == 0:
			_ao_seen[il] = 1
			_stamp_tile_ao_and_weight(il, blk_ro, elev_ro, offs)
		var ir: int = (ty + 1) * pw + _map_w
		if _ao_seen[ir] == 0:
			_ao_seen[ir] = 1
			_stamp_tile_ao_and_weight(ir, blk_ro, elev_ro, offs)

	# Subtle cool clerestory skylight strictly on open elevated (ev >= 2) dais interiors + step AO.
	if has_elev:
		var sky_r: int = 4 if (chapter == 2 or chapter == 5) else 6
		var sky_g: int = 8 if (chapter == 2 or chapter == 5) else 11
		var sky_b: int = 14 if (chapter == 2 or chapter == 5) else 19
		for ep in elev_d:
			if not (ep is Vector2i):
				continue
			var ev: Vector2i = ep as Vector2i
			if ev.x < 0 or ev.y < 0 or ev.x >= _map_w or ev.y >= _map_h:
				continue
			var idx: int = (ev.y + 1) * pw + (ev.x + 1)
			var hval: int = elev_ro[idx]
			if hval >= 2 and blk_ro[idx] == 0:
				if (blk_ro[idx - 1] | blk_ro[idx + 1] | blk_ro[idx - pw] | blk_ro[idx + pw]) == 0:
					var o0s: int = offs[idx]
					var o1s: int = o0s + stride
					_base_bytes[o0s] = sky_r
					_base_bytes[o0s + 1] = sky_g
					_base_bytes[o0s + 2] = sky_b
					_base_bytes[o0s + 4] = sky_r
					_base_bytes[o0s + 5] = sky_g
					_base_bytes[o0s + 6] = sky_b
					_base_bytes[o1s] = sky_r
					_base_bytes[o1s + 1] = sky_g
					_base_bytes[o1s + 2] = sky_b
					_base_bytes[o1s + 4] = sky_r
					_base_bytes[o1s + 5] = sky_g
					_base_bytes[o1s + 6] = sky_b
			if hval != 1:
				for ni in [idx, idx - 1, idx + 1, idx - pw, idx + pw]:
					if _ao_seen[ni] == 0:
						_ao_seen[ni] = 1
						_stamp_tile_ao_and_weight(ni, blk_ro, elev_ro, offs)


func _update_doors_in_topology(walls_d: Dictionary, doors_d: Dictionary) -> void:
	var pw: int = _pw
	for dp in doors_d:
		if not (dp is Vector2i):
			continue
		var dv: Vector2i = dp as Vector2i
		if dv.x < 0 or dv.y < 0 or dv.x >= _map_w or dv.y >= _map_h:
			continue
		var dd: Variant = doors_d[dp]
		var is_open: bool = (dd is Dictionary and bool((dd as Dictionary).get("open", false)))
		var is_wall: bool = walls_d.has(dv)
		_blk[(dv.y + 1) * pw + (dv.x + 1)] = 0 if (is_open and not is_wall) else BLK_VAL
	var blk_ro: PackedByteArray = _blk
	var elev_ro: PackedInt32Array = _elev
	var offs: PackedInt32Array = _tile_to_off
	for dp in doors_d:
		if not (dp is Vector2i):
			continue
		var dv: Vector2i = dp as Vector2i
		if dv.x < 0 or dv.y < 0 or dv.x >= _map_w or dv.y >= _map_h:
			continue
		var c: int = (dv.y + 1) * pw + (dv.x + 1)
		for dy in [-pw, 0, pw]:
			var r: int = c + dy
			for dx in [-1, 0, 1]:
				_stamp_tile_ao_and_weight(r + dx, blk_ro, elev_ro, offs)
