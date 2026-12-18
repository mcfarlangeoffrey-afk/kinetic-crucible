extends RefCounted
class_name DioramaHistory

## Persistent 128x80 RGBA8 Battlefield History Texture (Phase V4 — event-stamped, <= 15 Hz upload!)
## Channels (sampled at fov_uv = clamp(world_pos.xz / map_size_3d)):
##   R = Scorch / Soot (permanent per floor; cleared on clear()/setup())
##   G = Wetness / Oil Porosity (dries gently over ~45 s)
##   B = Boulder / Skid / Footprint Trails & Scuffs (fades gently over ~18 s)
##   A = Cooling Magma Crack Glow (decays orange -> crimson -> ash over ~6 s)

const TEX_W: int = 128
const TEX_H: int = 80
const TILE_SIZE: float = 48.0
const UPLOAD_INTERVAL: float = 1.0 / 15.0

const DECAY_RATE_G: float = 255.0 / 45.0 # ~45 s wetness drying
const DECAY_RATE_B: float = 255.0 / 18.0 # ~18 s scuff fade
const DECAY_RATE_A: float = 255.0 / 6.0  # ~6 s magma crack cooling

var _map_w: int = 44
var _map_h: int = 28
var _buf: PackedByteArray = PackedByteArray()
var _img: Image = null
var _tex: ImageTexture = null

var _dirty: bool = false
var _upload_accum: float = UPLOAD_INTERVAL
var _has_active_decay: bool = false
var _dec_g: float = 0.0
var _dec_b: float = 0.0
var _dec_a: float = 0.0

# Tight bounding box of texels that may hold non-zero decaying channels (G/B/A)
var _act_min_x: int = TEX_W
var _act_min_y: int = TEX_H
var _act_max_x: int = -1
var _act_max_y: int = -1


func setup(map_w: int, map_h: int) -> void:
	_map_w = maxi(1, map_w)
	_map_h = maxi(1, map_h)
	var byte_len: int = TEX_W * TEX_H * 4
	if _buf.size() != byte_len:
		_buf.resize(byte_len)
	_buf.fill(0)
	if _img == null or _img.get_width() != TEX_W or _img.get_height() != TEX_H or _img.get_format() != Image.FORMAT_RGBA8:
		_img = Image.create_from_data(TEX_W, TEX_H, false, Image.FORMAT_RGBA8, _buf)
	else:
		_img.set_data(TEX_W, TEX_H, false, Image.FORMAT_RGBA8, _buf)
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
	else:
		_tex.update(_img)
	_dirty = false
	_upload_accum = UPLOAD_INTERVAL
	_reset_decay_state()


func clear() -> void:
	if _buf.is_empty():
		setup(_map_w, _map_h)
		return
	_buf.fill(0)
	_reset_decay_state()
	_dirty = false
	_upload_accum = UPLOAD_INTERVAL
	if _img != null:
		_img.set_data(TEX_W, TEX_H, false, Image.FORMAT_RGBA8, _buf)
		if _tex != null:
			_tex.update(_img)


func dispose() -> void:
	_buf = PackedByteArray()
	_img = null
	_tex = null
	_dirty = false
	_reset_decay_state()


func stamp_scorch(wpos_2d: Vector2, radius_tiles: float, intensity: float = 0.85, magma_glow: float = 0.0) -> void:
	var r_byte: int = clampi(int(round(intensity * 255.0)), 0, 255)
	var a_byte: int = clampi(int(round(magma_glow * 255.0)), 0, 255)
	if r_byte <= 0 and a_byte <= 0:
		return
	if _buf.is_empty():
		setup(_map_w, _map_h)
	var sx: float = float(TEX_W) / float(_map_w)
	var sy: float = float(TEX_H) / float(_map_h)
	var cx: float = (wpos_2d.x / TILE_SIZE) * sx - 0.5
	var cy: float = (wpos_2d.y / TILE_SIZE) * sy - 0.5
	var rad_t: float = maxf(0.1, radius_tiles)
	var rx: float = maxf(1.0, rad_t * sx)
	var ry: float = maxf(1.0, rad_t * sy)
	var x0: int = clampi(int(floor(cx - rx)), 0, TEX_W - 1)
	var y0: int = clampi(int(floor(cy - ry)), 0, TEX_H - 1)
	var x1: int = clampi(int(ceil(cx + rx)), 0, TEX_W - 1)
	var y1: int = clampi(int(ceil(cy + ry)), 0, TEX_H - 1)
	if x0 > x1 or y0 > y1:
		return
	var inv_rx: float = 1.0 / rx
	var inv_ry: float = 1.0 / ry
	var changed: bool = false
	var stamped_magma: bool = false
	for py in range(y0, y1 + 1):
		var dy: float = (float(py) - cy) * inv_ry
		var dy2: float = dy * dy
		if dy2 >= 1.0:
			continue
		var row_off: int = py * TEX_W * 4
		for px in range(x0, x1 + 1):
			var dx: float = (float(px) - cx) * inv_rx
			var d2: float = dx * dx + dy2
			if d2 >= 1.0:
				continue
			var falloff: float = 1.0 - d2
			var idx: int = row_off + px * 4
			if r_byte > 0:
				var rv: int = int(float(r_byte) * falloff + 0.5)
				if rv > _buf[idx]:
					_buf[idx] = rv
					changed = true
			if a_byte > 0:
				var av: int = int(float(a_byte) * falloff + 0.5)
				if av > _buf[idx + 3]:
					_buf[idx + 3] = av
					changed = true
					stamped_magma = true
	if stamped_magma:
		_expand_active_bounds(x0, y0, x1, y1)
	if changed:
		_dirty = true


func stamp_wet(wpos_2d: Vector2, radius_tiles: float, intensity: float = 0.80) -> void:
	_stamp_single_channel(wpos_2d, radius_tiles, intensity, 1, true)


func stamp_trail(wpos_2d: Vector2, radius_tiles: float, intensity: float = 0.55) -> void:
	_stamp_single_channel(wpos_2d, radius_tiles, intensity, 2, true)


func step(dt: float) -> bool:
	if _buf.is_empty() or _img == null or _tex == null:
		return false
	var safe_dt: float = maxf(0.0, dt)
	_upload_accum = minf(_upload_accum + safe_dt, UPLOAD_INTERVAL * 2.0)

	if _has_active_decay and safe_dt > 0.0:
		_dec_g += safe_dt * DECAY_RATE_G
		_dec_b += safe_dt * DECAY_RATE_B
		_dec_a += safe_dt * DECAY_RATE_A
		var sg: int = int(_dec_g)
		var sb: int = int(_dec_b)
		var sa: int = int(_dec_a)
		if (sg > 0 or sb > 0 or sa > 0) and (_upload_accum >= UPLOAD_INTERVAL or sa >= 4 or sb >= 2 or sg >= 2):
			_dec_g -= float(sg)
			_dec_b -= float(sb)
			_dec_a -= float(sa)
			var any_left: bool = false
			var any_changed: bool = false
			var nx0: int = TEX_W
			var ny0: int = TEX_H
			var nx1: int = -1
			var ny1: int = -1
			var x0: int = clampi(_act_min_x, 0, TEX_W - 1)
			var y0: int = clampi(_act_min_y, 0, TEX_H - 1)
			var x1: int = clampi(_act_max_x, 0, TEX_W - 1)
			var y1: int = clampi(_act_max_y, 0, TEX_H - 1)
			for py in range(y0, y1 + 1):
				var row_off: int = py * TEX_W * 4
				for px in range(x0, x1 + 1):
					var idx: int = row_off + px * 4
					var gv: int = _buf[idx + 1]
					var bv: int = _buf[idx + 2]
					var av: int = _buf[idx + 3]
					if gv > 0 and sg > 0:
						gv = maxi(0, gv - sg)
						_buf[idx + 1] = gv
						any_changed = true
					if bv > 0 and sb > 0:
						bv = maxi(0, bv - sb)
						_buf[idx + 2] = bv
						any_changed = true
					if av > 0 and sa > 0:
						av = maxi(0, av - sa)
						_buf[idx + 3] = av
						any_changed = true
					if (gv | bv | av) != 0:
						any_left = true
						if px < nx0: nx0 = px
						if px > nx1: nx1 = px
						if py < ny0: ny0 = py
						if py > ny1: ny1 = py
			if any_changed:
				_dirty = true
			if any_left:
				_act_min_x = nx0
				_act_min_y = ny0
				_act_max_x = nx1
				_act_max_y = ny1
			else:
				_reset_decay_state()

	if _dirty and _upload_accum >= UPLOAD_INTERVAL:
		_dirty = false
		_upload_accum = 0.0
		_img.set_data(TEX_W, TEX_H, false, Image.FORMAT_RGBA8, _buf)
		_tex.update(_img)
		return true
	return false


func get_texture() -> ImageTexture:
	return _tex


func sample_pixel_at_tile(tp: Vector2i) -> Color:
	if _buf.is_empty():
		return Color(0.0, 0.0, 0.0, 0.0)
	var u: float = (float(tp.x) + 0.5) / float(_map_w)
	var v: float = (float(tp.y) + 0.5) / float(_map_h)
	var px: int = clampi(int(floor(u * float(TEX_W))), 0, TEX_W - 1)
	var py: int = clampi(int(floor(v * float(TEX_H))), 0, TEX_H - 1)
	var idx: int = (py * TEX_W + px) * 4
	return Color(
		float(_buf[idx]) / 255.0,
		float(_buf[idx + 1]) / 255.0,
		float(_buf[idx + 2]) / 255.0,
		float(_buf[idx + 3]) / 255.0
	)


func _stamp_single_channel(wpos_2d: Vector2, radius_tiles: float, intensity: float, chan_off: int, decays: bool) -> void:
	var val_byte: int = clampi(int(round(intensity * 255.0)), 0, 255)
	if val_byte <= 0:
		return
	if _buf.is_empty():
		setup(_map_w, _map_h)
	var sx: float = float(TEX_W) / float(_map_w)
	var sy: float = float(TEX_H) / float(_map_h)
	var cx: float = (wpos_2d.x / TILE_SIZE) * sx - 0.5
	var cy: float = (wpos_2d.y / TILE_SIZE) * sy - 0.5
	var rad_t: float = maxf(0.1, radius_tiles)
	var rx: float = maxf(1.0, rad_t * sx)
	var ry: float = maxf(1.0, rad_t * sy)
	var x0: int = clampi(int(floor(cx - rx)), 0, TEX_W - 1)
	var y0: int = clampi(int(floor(cy - ry)), 0, TEX_H - 1)
	var x1: int = clampi(int(ceil(cx + rx)), 0, TEX_W - 1)
	var y1: int = clampi(int(ceil(cy + ry)), 0, TEX_H - 1)
	if x0 > x1 or y0 > y1:
		return
	var inv_rx: float = 1.0 / rx
	var inv_ry: float = 1.0 / ry
	var changed: bool = false
	for py in range(y0, y1 + 1):
		var dy: float = (float(py) - cy) * inv_ry
		var dy2: float = dy * dy
		if dy2 >= 1.0:
			continue
		var row_off: int = py * TEX_W * 4 + chan_off
		for px in range(x0, x1 + 1):
			var dx: float = (float(px) - cx) * inv_rx
			var d2: float = dx * dx + dy2
			if d2 >= 1.0:
				continue
			var v: int = int(float(val_byte) * (1.0 - d2) + 0.5)
			var idx: int = row_off + px * 4
			if v > _buf[idx]:
				_buf[idx] = v
				changed = true
	if changed:
		_dirty = true
		if decays:
			_expand_active_bounds(x0, y0, x1, y1)


func _expand_active_bounds(x0: int, y0: int, x1: int, y1: int) -> void:
	if not _has_active_decay:
		_has_active_decay = true
		_dec_g = 0.0
		_dec_b = 0.0
		_dec_a = 0.0
	if x0 < _act_min_x: _act_min_x = x0
	if y0 < _act_min_y: _act_min_y = y0
	if x1 > _act_max_x: _act_max_x = x1
	if y1 > _act_max_y: _act_max_y = y1


func _reset_decay_state() -> void:
	_has_active_decay = false
	_dec_g = 0.0
	_dec_b = 0.0
	_dec_a = 0.0
	_act_min_x = TEX_W
	_act_min_y = TEX_H
	_act_max_x = -1
	_act_max_y = -1
