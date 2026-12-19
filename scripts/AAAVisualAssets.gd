class_name AAAVisualAssets
extends RefCounted

## Shared procedural AAA visual lookup tables (cached once per run):
##  - get_noise_lut(): 256x256 RGBA8 mipmapped seamlessly-tileable utility LUT
##      R = 3-octave tileable FBM [0..1] (macro weathering, mist, soot, decals)
##      G = Fine hammered/mineral grain [0..1] (forged metal, stone grit)
##      B = Tileable Voronoi f2-f1 edge distance [0..1] (fractured stone, ice cracks)
##      A = Uncorrelated micro hash / cellular sparkle [0..1]
##  - get_voronoi_jitter_lut(): 64x64 RG8 deterministic PCG2D cell-jitter LUT
##      Exact PCG2D hash22_int(ivec2(x, y)) quantized to 0..255 (0 emulated uint32 muls/px on Iris Xe)
##  - get_chapter_lut(chapter): 16x16x16 RGBA8 ImageTexture3D filmic color grade
##      Ch. 1-4: Cathedral / Abbey (cool slate shadows, crisp limestone, candlelit gold)
##      Ch. 5-6: Obsidian Foundry (deep obsidian shadows, basalt contrast, molten amber/copper)

static var _noise_lut_cache: ImageTexture = null
static var _voronoi_jitter_lut: ImageTexture = null
static var _chapter_lut_cache: Dictionary = {}

static func _hash_u32(x: int, y: int, seed: int) -> float:
	var n: int = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0x7FFFFFFF
	n = (n ^ (n >> 13)) * 1274126177
	n = (n ^ (n >> 16)) & 0x7FFFFFFF
	return float(n & 0xFFFF) / 65535.0

static func _build_periodic_grid(period: int, seed: int) -> PackedFloat32Array:
	var grid := PackedFloat32Array()
	grid.resize(period * period)
	for gy in range(period):
		var row := gy * period
		for gx in range(period):
			grid[row + gx] = _hash_u32(gx, gy, seed)
	return grid

static func _fill_axis_lut(size: int, period: int, i0: PackedInt32Array, i1: PackedInt32Array, w: PackedFloat32Array) -> void:
	var inv_size: float = float(period) / float(size)
	for p in range(size):
		var fp: float = float(p) * inv_size
		var idx: int = int(floor(fp))
		var frac: float = fp - float(idx)
		i0[p] = idx % period
		i1[p] = (idx + 1) % period
		w[p] = frac * frac * (3.0 - 2.0 * frac)

static func get_noise_lut() -> ImageTexture:
	if _noise_lut_cache != null:
		return _noise_lut_cache

	const SIZE: int = 256
	const MASK8: int = 7

	# Precompute periodic value grids for tileable FBM (R: 4, 8, 16) and fine grain (G: 16, 32, 64)
	var g4 := _build_periodic_grid(4, 11)
	var g8 := _build_periodic_grid(8, 29)
	var g16a := _build_periodic_grid(16, 53)
	var g16b := _build_periodic_grid(16, 97)
	var g32 := _build_periodic_grid(32, 131)
	var g64 := _build_periodic_grid(64, 193)

	var x0_4 := PackedInt32Array(); x0_4.resize(SIZE)
	var x1_4 := PackedInt32Array(); x1_4.resize(SIZE)
	var wx_4 := PackedFloat32Array(); wx_4.resize(SIZE)
	_fill_axis_lut(SIZE, 4, x0_4, x1_4, wx_4)

	var x0_8 := PackedInt32Array(); x0_8.resize(SIZE)
	var x1_8 := PackedInt32Array(); x1_8.resize(SIZE)
	var wx_8 := PackedFloat32Array(); wx_8.resize(SIZE)
	_fill_axis_lut(SIZE, 8, x0_8, x1_8, wx_8)

	var x0_16 := PackedInt32Array(); x0_16.resize(SIZE)
	var x1_16 := PackedInt32Array(); x1_16.resize(SIZE)
	var wx_16 := PackedFloat32Array(); wx_16.resize(SIZE)
	_fill_axis_lut(SIZE, 16, x0_16, x1_16, wx_16)

	var x0_32 := PackedInt32Array(); x0_32.resize(SIZE)
	var x1_32 := PackedInt32Array(); x1_32.resize(SIZE)
	var wx_32 := PackedFloat32Array(); wx_32.resize(SIZE)
	_fill_axis_lut(SIZE, 32, x0_32, x1_32, wx_32)

	var x0_64 := PackedInt32Array(); x0_64.resize(SIZE)
	var x1_64 := PackedInt32Array(); x1_64.resize(SIZE)
	var wx_64 := PackedFloat32Array(); wx_64.resize(SIZE)
	_fill_axis_lut(SIZE, 64, x0_64, x1_64, wx_64)

	# Precompute 8x8 tileable jittered Voronoi feature points (32 px per cell)
	var vx := PackedFloat32Array(); vx.resize(64)
	var vy := PackedFloat32Array(); vy.resize(64)
	for cy in range(8):
		for cx in range(8):
			var ci := cy * 8 + cx
			vx[ci] = 0.16 + 0.68 * _hash_u32(cx, cy, 313)
			vy[ci] = 0.16 + 0.68 * _hash_u32(cx, cy, 577)

	var bytes := PackedByteArray()
	bytes.resize(SIZE * SIZE * 4)
	var ptr: int = 0
	const INV_CELL: float = 1.0 / 32.0

	for y in range(SIZE):
		var y0_4 := x0_4[y] * 4
		var y1_4 := x1_4[y] * 4
		var wy4 := wx_4[y]

		var y0_8 := x0_8[y] * 8
		var y1_8 := x1_8[y] * 8
		var wy8 := wx_8[y]

		var y0_16 := x0_16[y] * 16
		var y1_16 := x1_16[y] * 16
		var wy16 := wx_16[y]

		var y0_32 := x0_32[y] * 32
		var y1_32 := x1_32[y] * 32
		var wy32 := wx_32[y]

		var y0_64 := x0_64[y] * 64
		var y1_64 := x1_64[y] * 64
		var wy64 := wx_64[y]

		var cy_base: int = y >> 5
		var fy: float = float(y & 31) * INV_CELL
		var cy_m1: int = ((cy_base - 1) & MASK8) * 8
		var cy_0: int = (cy_base & MASK8) * 8
		var cy_p1: int = ((cy_base + 1) & MASK8) * 8

		for x in range(SIZE):
			# --- R: 3-octave tileable FBM (periods 4, 8, 16) ---
			var a4 := g4[y0_4 + x0_4[x]]; var b4 := g4[y0_4 + x1_4[x]]
			var c4 := g4[y1_4 + x0_4[x]]; var d4 := g4[y1_4 + x1_4[x]]
			var n4 := lerpf(lerpf(a4, b4, wx_4[x]), lerpf(c4, d4, wx_4[x]), wy4)

			var a8 := g8[y0_8 + x0_8[x]]; var b8 := g8[y0_8 + x1_8[x]]
			var c8 := g8[y1_8 + x0_8[x]]; var d8 := g8[y1_8 + x1_8[x]]
			var n8 := lerpf(lerpf(a8, b8, wx_8[x]), lerpf(c8, d8, wx_8[x]), wy8)

			var a16 := g16a[y0_16 + x0_16[x]]; var b16 := g16a[y0_16 + x1_16[x]]
			var c16 := g16a[y1_16 + x0_16[x]]; var d16 := g16a[y1_16 + x1_16[x]]
			var n16 := lerpf(lerpf(a16, b16, wx_16[x]), lerpf(c16, d16, wx_16[x]), wy16)

			var fbm_raw: float = n4 * 0.5714 + n8 * 0.2857 + n16 * 0.1429
			var fbm_r: float = clampf((fbm_raw - 0.18) * 1.48, 0.0, 0.96)

			# --- G: Fine hammered/mineral grain (periods 16, 32, 64) ---
			var a16b := g16b[y0_16 + x0_16[x]]; var b16b := g16b[y0_16 + x1_16[x]]
			var c16b := g16b[y1_16 + x0_16[x]]; var d16b := g16b[y1_16 + x1_16[x]]
			var n16b := lerpf(lerpf(a16b, b16b, wx_16[x]), lerpf(c16b, d16b, wx_16[x]), wy16)

			var a32 := g32[y0_32 + x0_32[x]]; var b32 := g32[y0_32 + x1_32[x]]
			var c32 := g32[y1_32 + x0_32[x]]; var d32 := g32[y1_32 + x1_32[x]]
			var n32 := lerpf(lerpf(a32, b32, wx_32[x]), lerpf(c32, d32, wx_32[x]), wy32)

			var a64 := g64[y0_64 + x0_64[x]]; var b64 := g64[y0_64 + x1_64[x]]
			var c64 := g64[y1_64 + x0_64[x]]; var d64 := g64[y1_64 + x1_64[x]]
			var n64 := lerpf(lerpf(a64, b64, wx_64[x]), lerpf(c64, d64, wx_64[x]), wy64)

			var grain_raw: float = n16b * 0.45 + n32 * 0.35 + n64 * 0.20
			var grain_g: float = clampf((grain_raw - 0.14) * 1.38, 0.0, 1.0)

			# --- B: Tileable 8x8 Voronoi f2 - f1 edge distance ---
			var cx_base: int = x >> 5
			var fx: float = float(x & 31) * INV_CELL
			var cx_m1: int = (cx_base - 1) & MASK8
			var cx_0: int = cx_base & MASK8
			var cx_p1: int = (cx_base + 1) & MASK8

			var f1: float = 8.0
			var f2: float = 8.0

			# Unrolled 3x3 Voronoi neighbor search
			for row_i in range(3):
				var oy: float = float(row_i - 1)
				var r_off: int = cy_m1 if row_i == 0 else (cy_0 if row_i == 1 else cy_p1)

				var i_l := r_off + cx_m1
				var dx_l := -1.0 + vx[i_l] - fx
				var dy_l := oy + vy[i_l] - fy
				var d_l := dx_l * dx_l + dy_l * dy_l
				if d_l < f1:
					f2 = f1; f1 = d_l
				elif d_l < f2:
					f2 = d_l

				var i_c := r_off + cx_0
				var dx_c := vx[i_c] - fx
				var dy_c := oy + vy[i_c] - fy
				var d_c := dx_c * dx_c + dy_c * dy_c
				if d_c < f1:
					f2 = f1; f1 = d_c
				elif d_c < f2:
					f2 = d_c

				var i_r := r_off + cx_p1
				var dx_r := 1.0 + vx[i_r] - fx
				var dy_r := oy + vy[i_r] - fy
				var d_r := dx_r * dx_r + dy_r * dy_r
				if d_r < f1:
					f2 = f1; f1 = d_r
				elif d_r < f2:
					f2 = d_r

			var vor_edge: float = clampf(sqrt(f2) - sqrt(f1), 0.0, 1.0)

			# --- A: Micro hash / sparkle (tileable on 256x256 torus) ---
			var micro_a: float = _hash_u32(x, y, 811)

			bytes[ptr] = int(fbm_r * 255.0 + 0.5)
			bytes[ptr + 1] = int(grain_g * 255.0 + 0.5)
			bytes[ptr + 2] = int(vor_edge * 255.0 + 0.5)
			bytes[ptr + 3] = int(micro_a * 255.0 + 0.5)
			ptr += 4

	var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	_noise_lut_cache = ImageTexture.create_from_image(img)
	return _noise_lut_cache

static func get_voronoi_jitter_lut() -> ImageTexture:
	if _voronoi_jitter_lut != null:
		return _voronoi_jitter_lut

	const SIZE: int = 64
	const MASK32: int = 0xFFFFFFFF
	const INV_24: float = 1.0 / 16777216.0

	var bytes := PackedByteArray()
	bytes.resize(SIZE * SIZE * 2)
	var ptr: int = 0

	for y in range(SIZE):
		var uy0: int = ((y & MASK32) * 1664525 + 1013904223) & MASK32
		for x in range(SIZE):
			var ux: int = ((x & MASK32) * 1664525 + 1013904223) & MASK32
			var uy: int = uy0
			ux = (ux + ((uy * 1664525) & MASK32)) & MASK32
			uy = (uy + ((ux * 1664525) & MASK32)) & MASK32
			ux = (ux ^ (ux >> 16)) & MASK32
			uy = (uy ^ (uy >> 16)) & MASK32
			ux = (ux * 1664525) & MASK32
			uy = (uy * 1664525) & MASK32
			ux = (ux ^ (ux >> 16)) & MASK32
			uy = (uy ^ (uy >> 16)) & MASK32
			var hx: float = float(ux >> 8) * INV_24
			var hy: float = float(uy >> 8) * INV_24
			bytes[ptr] = clampi(int(round(hx * 255.0)), 0, 255)
			bytes[ptr + 1] = clampi(int(round(hy * 255.0)), 0, 255)
			ptr += 2

	var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RG8, bytes)
	_voronoi_jitter_lut = ImageTexture.create_from_image(img)
	return _voronoi_jitter_lut

static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(edge1 - edge0, 0.0001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func get_chapter_lut(chapter: int) -> ImageTexture3D:
	var key: int = 5 if chapter >= 5 else 1
	if _chapter_lut_cache.has(key):
		return _chapter_lut_cache[key] as ImageTexture3D

	const N: int = 16
	const INV_NM1: float = 1.0 / 15.0
	var is_foundry: bool = (key >= 5)

	# Filmic palette anchors (calibrated to keep neutral mid-grey clean and avoid crushing blacks or clipping highlights)
	var sh_tint := Vector3(0.95, 0.96, 1.04) if is_foundry else Vector3(0.92, 0.97, 1.09)
	var mid_tint := Vector3(1.01, 0.995, 0.985) if is_foundry else Vector3(0.99, 1.00, 1.015)
	var hi_tint := Vector3(1.08, 0.99, 0.89) if is_foundry else Vector3(1.06, 1.01, 0.93)
	var contrast_amt: float = 0.11 if is_foundry else 0.08
	var sat_boost: float = 1.06 if is_foundry else 1.04
	var toe_depth: float = 0.045 if is_foundry else 0.032

	var layers: Array[Image] = []
	layers.resize(N)

	for bi in range(N):
		var b_in: float = float(bi) * INV_NM1
		var slice_bytes := PackedByteArray()
		slice_bytes.resize(N * N * 4)
		var p: int = 0
		for gi in range(N):
			var g_in: float = float(gi) * INV_NM1
			for ri in range(N):
				var r_in: float = float(ri) * INV_NM1

				var luma: float = 0.2126 * r_in + 0.7152 * g_in + 0.0722 * b_in

				# 1. Luminance-preserving filmic S-curve + velvety obsidian shadow toe (preserves 0.0, ~0.5, and 1.0!)
				var s_curve: float = luma * luma * (3.0 - 2.0 * luma)
				var toe: float = luma * (1.0 - toe_depth * (1.0 - _smoothstep(0.0, 0.34, luma)))
				var target_luma: float = lerpf(toe, s_curve, contrast_amt)
				var luma_scale: float = (target_luma / luma) if luma > 0.0005 else 1.0

				var r: float = r_in * luma_scale
				var g: float = g_in * luma_scale
				var b: float = b_in * luma_scale

				# 2. Gentle chroma preservation / micro-saturation lift centered on midtones (zero neon oversat!)
				var mid_chroma_w: float = _smoothstep(0.06, 0.30, luma) * (1.0 - _smoothstep(0.75, 0.98, luma))
				var eff_sat: float = lerpf(1.0, sat_boost, mid_chroma_w)
				var cur_luma: float = 0.2126 * r + 0.7152 * g + 0.0722 * b
				r = lerpf(cur_luma, r, eff_sat)
				g = lerpf(cur_luma, g, eff_sat)
				b = lerpf(cur_luma, b, eff_sat)

				# 3. 3-zone filmic split-tone (attenuated cleanly at pure white 1.0 so speculars stay crisp)
				var w_sh: float = pow(1.0 - luma, 2.2)
				var w_hi: float = _smoothstep(0.42, 0.90, luma) * (1.0 - 0.55 * _smoothstep(0.90, 1.0, luma))
				var w_mid: float = maxf(0.0, 1.0 - w_sh - w_hi)
				var w_sum: float = maxf(w_sh + w_mid + w_hi, 0.0001)
				var tint_r: float = (sh_tint.x * w_sh + mid_tint.x * w_mid + hi_tint.x * w_hi) / w_sum
				var tint_g: float = (sh_tint.y * w_sh + mid_tint.y * w_mid + hi_tint.y * w_hi) / w_sum
				var tint_b: float = (sh_tint.z * w_sh + mid_tint.z * w_mid + hi_tint.z * w_hi) / w_sum

				r = clampf(r * tint_r, 0.0, 1.0)
				g = clampf(g * tint_g, 0.0, 1.0)
				b = clampf(b * tint_b, 0.0, 1.0)

				slice_bytes[p] = int(r * 255.0 + 0.5)
				slice_bytes[p + 1] = int(g * 255.0 + 0.5)
				slice_bytes[p + 2] = int(b * 255.0 + 0.5)
				slice_bytes[p + 3] = 255
				p += 4

		layers[bi] = Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, slice_bytes)

	var tex3d := ImageTexture3D.new()
	var err := tex3d.create(Image.FORMAT_RGBA8, N, N, N, false, layers)
	if err != OK:
		push_warning("AAAVisualAssets: ImageTexture3D.create failed with err %d" % err)
	_chapter_lut_cache[key] = tex3d
	return tex3d
