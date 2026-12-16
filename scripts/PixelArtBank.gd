extends RefCounted
class_name PixelArtBank

## Next-Gen HD-2D Dark-Fantasy Art & Normal-Map Bank for Kinetic Crucible (Godot 4)
## - Slices high-detail cobblestone quadrants & tall 3/4 masonry walls with Sobel Normal Maps
## - Loads 64x64 HD-2D character & prop sprites with border flood-fill chroma-key cutout + edge despill
## - Generates wall-base Ambient Occlusion (AO) shadow strips & organic floor clutter decals

var floor_variants: Array[CanvasTexture] = []
var floor_high_variants: Array[CanvasTexture] = []
var floor_sunken_variants: Array[CanvasTexture] = []
var floor_tex: CanvasTexture
var floor_alt_tex: CanvasTexture
var wall_tex: CanvasTexture
var wall_moss_tex: CanvasTexture
var wall_top_tex: CanvasTexture
var wall_top_crumbled_tex: CanvasTexture
var wall_cracked_tex: CanvasTexture
var wall_water_grate_tex: CanvasTexture
var wall_oil_pipe_tex: CanvasTexture
var wall_grate_ruptured_tex: CanvasTexture
var wall_portcullis_tex: CanvasTexture
var entry_stairs_tex: CanvasTexture
var floor_grate_tex: CanvasTexture
var decor_crate_tex: CanvasTexture
var decor_rack_tex: CanvasTexture
var decor_ore_cart_tex: CanvasTexture
var decor_barrels_tex: CanvasTexture
var weak_ledge_tex: Texture2D
var pressure_plate_tex: CanvasTexture
var cliff_moss_tex: Texture2D
var bones_decal_tex: Texture2D
var door_wood_tex: CanvasTexture
var door_wood_open_tex: CanvasTexture
var door_iron_tex: CanvasTexture
var door_iron_open_tex: CanvasTexture
var chasm_tex: Texture2D
var wall_ao_tex: Texture2D
var wall_ao_left_tex: Texture2D
var wall_ao_right_tex: Texture2D
var carpet_tex: CanvasTexture
var scorch_tex: Texture2D
var ember_tex: Texture2D
var rubble_tex: Texture2D
var splinter_tex: Texture2D
var bootprint_tex: Texture2D
var medallion_tex: CanvasTexture
var arch_lintel_tex: CanvasTexture
var chasm_strata_tex: Texture2D
var title_crest_tex: Texture2D
var decal_textures: Array[Texture2D] = []

var hero_tex: CanvasTexture
var goblin_tex: CanvasTexture
var orc_tex: CanvasTexture
var boss_tex: CanvasTexture
var brazier_tex: CanvasTexture
var oil_cask_tex: CanvasTexture
var boulder_tex: CanvasTexture
var ramp_tex: CanvasTexture
var ledge_lip_tex: Texture2D
var cliff_south_tex: CanvasTexture
var cliff_side_tex: CanvasTexture
var floor_high_tex: CanvasTexture
var floor_sunken_tex: CanvasTexture
var bridge_plank_h_tex: CanvasTexture
var bridge_plank_v_tex: CanvasTexture
var soft_shadow_tex: Texture2D
var anvil_tex: CanvasTexture
var prism_tex: CanvasTexture
var stairs_tex: CanvasTexture
var shrine_tex: CanvasTexture
var crown_tex: CanvasTexture
var ally_tex: CanvasTexture

var surf_ice_tex: Texture2D
var surf_oil_tex: Texture2D
var surf_wet_tex: Texture2D
var surf_fire_tex: Texture2D

func _load_baked_pbr(asset_name: String, shininess: float = 0.55, use_linear: bool = true) -> CanvasTexture:
	var base_path: String = "res://art/baked/%s" % asset_name
	var alb_path: String = "%s_albedo.png" % base_path
	if not FileAccess.file_exists(alb_path):
		return null
	var alb_img := Image.new()
	if alb_img.load(ProjectSettings.globalize_path(alb_path)) != OK:
		return null
	if alb_img.get_format() != Image.FORMAT_RGBA8:
		alb_img.convert(Image.FORMAT_RGBA8)
	var ct := CanvasTexture.new()
	ct.diffuse_texture = ImageTexture.create_from_image(alb_img)
	var nrm_path: String = "%s_normal.png" % base_path
	if FileAccess.file_exists(nrm_path):
		var nrm_img := Image.new()
		if nrm_img.load(ProjectSettings.globalize_path(nrm_path)) == OK:
			if nrm_img.get_format() != Image.FORMAT_RGBA8:
				nrm_img.convert(Image.FORMAT_RGBA8)
			ct.normal_texture = ImageTexture.create_from_image(nrm_img)
	if ct.normal_texture == null:
		return _wrap_with_normal_map(alb_img, 1.4, use_linear)
	var spec_path: String = "%s_spec.png" % base_path
	if FileAccess.file_exists(spec_path):
		var spec_img := Image.new()
		if spec_img.load(ProjectSettings.globalize_path(spec_path)) == OK:
			if spec_img.get_format() != Image.FORMAT_RGBA8:
				spec_img.convert(Image.FORMAT_RGBA8)
			ct.specular_texture = ImageTexture.create_from_image(spec_img)
			ct.specular_shininess = shininess
	ct.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if use_linear else CanvasItem.TEXTURE_FILTER_NEAREST
	return ct

func _load_baked_floor_variants(prefix: String, shininess: float = 0.42) -> Array[CanvasTexture]:
	var out: Array[CanvasTexture] = []
	for i in range(4):
		var ct: CanvasTexture = _load_baked_pbr("%s_%d" % [prefix, i], shininess, true)
		if ct == null:
			var empty_arr: Array[CanvasTexture] = []
			return empty_arr
		out.append(ct)
	return out

func _init() -> void:
	# Blender 5.3 Cycles-baked Painterly Grimdark PBR 96px architectural kit (Albedo + True 3D Normal + Specular!)
	floor_variants = _load_baked_floor_variants("floor_mid", 0.42)
	if floor_variants.is_empty():
		floor_variants = _load_floor_quadrants("res://art/floor_stone.jpg", 96, 0.95)
	floor_high_variants = _load_baked_floor_variants("floor_high", 0.56)
	if floor_high_variants.is_empty():
		floor_high_variants = _load_tier_floor_quadrants("res://art/floor_stone.jpg", 96, true)
	floor_sunken_variants = _load_baked_floor_variants("floor_sunken", 0.68)
	if floor_sunken_variants.is_empty():
		floor_sunken_variants = _load_tier_floor_quadrants("res://art/floor_stone.jpg", 96, false)
	floor_tex = floor_variants[0]
	floor_alt_tex = floor_variants[1] if floor_variants.size() > 1 else floor_variants[0]
	floor_high_tex = floor_high_variants[0]
	floor_sunken_tex = floor_sunken_variants[0]
	wall_tex = _load_baked_pbr("wall_stone", 0.46)
	if wall_tex == null: wall_tex = _load_wall_tile("res://art/wall_stone.jpg", 96, 124, 2.8)
	wall_moss_tex = _load_baked_pbr("wall_moss", 0.42)
	if wall_moss_tex == null: wall_moss_tex = _load_wall_tile_mossy("res://art/wall_stone.jpg", 96, 124, 2.8)
	wall_top_tex = _load_baked_pbr("wall_top", 0.44)
	if wall_top_tex == null: wall_top_tex = _load_wall_top_from_stone("res://art/wall_stone.jpg", 96, 96, 2.2)
	wall_top_crumbled_tex = _load_baked_pbr("wall_top_crumbled", 0.40)
	if wall_top_crumbled_tex == null: wall_top_crumbled_tex = _load_wall_top_crumbled("res://art/wall_stone.jpg", 96, 96, 2.6)
	wall_cracked_tex = _load_baked_pbr("wall_cracked", 0.46)
	if wall_cracked_tex == null: wall_cracked_tex = _make_cracked_wall_tex(96, 124)
	wall_water_grate_tex = _load_baked_pbr("wall_water_grate", 0.72)
	if wall_water_grate_tex == null: wall_water_grate_tex = _load_wall_hazard_tex("res://art/wall_stone.jpg", 96, 124, "WATER_GRATE")
	wall_oil_pipe_tex = _load_baked_pbr("wall_oil_pipe", 0.76)
	if wall_oil_pipe_tex == null: wall_oil_pipe_tex = _load_wall_hazard_tex("res://art/wall_stone.jpg", 96, 124, "OIL_PIPE")
	wall_grate_ruptured_tex = _load_baked_pbr("wall_grate_ruptured", 0.56)
	if wall_grate_ruptured_tex == null: wall_grate_ruptured_tex = _load_wall_hazard_tex("res://art/wall_stone.jpg", 96, 124, "RUPTURED")
	wall_portcullis_tex = _load_baked_pbr("wall_portcullis", 0.74)
	if wall_portcullis_tex == null: wall_portcullis_tex = _load_wall_portcullis_tex("res://art/wall_stone.jpg", 96, 124)
	entry_stairs_tex = _load_baked_pbr("entry_stairs", 0.52)
	if entry_stairs_tex == null: entry_stairs_tex = _make_entry_stairs_tex(96)
	floor_grate_tex = _load_baked_pbr("floor_grate", 0.72)
	if floor_grate_tex == null: floor_grate_tex = _make_floor_grate_tex(96)
	decor_crate_tex = _load_baked_pbr("decor_crate", 0.48)
	if decor_crate_tex == null: decor_crate_tex = _make_decor_crate_tex(96)
	decor_rack_tex = _load_baked_pbr("decor_rack", 0.76)
	if decor_rack_tex == null: decor_rack_tex = _make_decor_rack_tex(96)
	decor_ore_cart_tex = _load_baked_pbr("decor_ore_cart", 0.62)
	if decor_ore_cart_tex == null: decor_ore_cart_tex = _make_decor_ore_cart_tex(96)
	decor_barrels_tex = _load_baked_pbr("decor_barrels", 0.54)
	if decor_barrels_tex == null: decor_barrels_tex = _make_decor_barrels_tex(96)
	weak_ledge_tex = _make_weak_ledge_tex(96, 96)
	pressure_plate_tex = _load_baked_pbr("pressure_plate", 0.72)
	if pressure_plate_tex == null: pressure_plate_tex = _make_pressure_plate_tex(96)
	cliff_moss_tex = _make_cliff_moss_tex(96, 72)
	bones_decal_tex = _make_bones_decal_tex(34)
	door_wood_tex = _load_baked_pbr("door_wood_closed", 0.58)
	if door_wood_tex == null: door_wood_tex = _load_door_sprite("res://art/door_wood.jpg", 96, 112, false, false)
	door_wood_open_tex = _load_baked_pbr("door_wood_open", 0.54)
	if door_wood_open_tex == null: door_wood_open_tex = _load_door_sprite("res://art/door_wood.jpg", 96, 112, false, true)
	door_iron_tex = _load_baked_pbr("door_iron_closed", 0.78)
	if door_iron_tex == null: door_iron_tex = _load_door_sprite("res://art/door_iron.jpg", 96, 112, true, false)
	door_iron_open_tex = _load_baked_pbr("door_iron_open", 0.74)
	if door_iron_open_tex == null: door_iron_open_tex = _load_door_sprite("res://art/door_iron.jpg", 96, 112, true, true)
	chasm_tex = _make_chasm_tex(96)
	chasm_strata_tex = _make_chasm_strata_tex(96, 76)
	wall_ao_tex = _make_ao_gradient_tex(48, 22)
	wall_ao_left_tex = _make_side_ao_tex(16, 48, true)
	wall_ao_right_tex = _make_side_ao_tex(16, 48, false)
	carpet_tex = _load_carpet_sprite("res://art/carpet_runner.jpg", 96)
	scorch_tex = _make_scorch_tex(64)
	ember_tex = _make_soft_dot_tex(16)
	rubble_tex = _make_rubble_tex(28)
	splinter_tex = _make_splinter_tex(28)
	bootprint_tex = _make_bootprint_tex(18)
	medallion_tex = _make_medallion_tex(54)
	arch_lintel_tex = _load_baked_pbr("arch_lintel", 0.50)
	if arch_lintel_tex == null: arch_lintel_tex = _make_arch_lintel_tex(104, 32)
	title_crest_tex = _load_raw_texture("res://art/title_crest.jpg", 560, 315)
	decal_textures = [
		_make_decal_tex(0), # Moss tuft
		_make_decal_tex(1), # Stone rubble
		_make_decal_tex(2), # Floor crack
	]

	hero_tex = _load_hd_sprite("res://art/hero_knight.jpg", 72, 2.2)
	goblin_tex = _load_hd_sprite("res://art/goblin_skirmisher.jpg", 62, 2.0)
	orc_tex = _load_hd_sprite("res://art/orc_captain.jpg", 78, 2.3)
	boss_tex = _load_hd_sprite("res://art/boss_warden.jpg", 98, 2.6)
	brazier_tex = _load_hd_sprite("res://art/brazier_prop.jpg", 64, 2.0)
	oil_cask_tex = _load_hd_sprite("res://art/oil_cask_prop.jpg", 58, 2.2)
	boulder_tex = _make_boulder_tex(54)
	ramp_tex = _load_baked_pbr("stone_ramp", 0.46)
	if ramp_tex == null: ramp_tex = _load_ramp_tile("res://art/stone_ramp.jpg", 96)
	ledge_lip_tex = _make_ledge_lip_tex(48, 26)
	cliff_south_tex = _load_baked_pbr("cliff_south", 0.42)
	if cliff_south_tex == null: cliff_south_tex = _load_stone_cliff_south("res://art/wall_stone.jpg", 96, 84)
	cliff_side_tex = _load_baked_pbr("cliff_side", 0.42)
	if cliff_side_tex == null: cliff_side_tex = _load_stone_cliff_side("res://art/wall_stone.jpg", 56, 96)
	bridge_plank_h_tex = _load_baked_pbr("bridge_plank_h", 0.44)
	if bridge_plank_h_tex == null: bridge_plank_h_tex = _make_bridge_plank_tex(96, true)
	bridge_plank_v_tex = _load_baked_pbr("bridge_plank_v", 0.44)
	if bridge_plank_v_tex == null: bridge_plank_v_tex = _make_bridge_plank_tex(96, false)
	soft_shadow_tex = _make_soft_shadow_tex(64, 40)
	anvil_tex = _load_hd_sprite("res://art/anvil_prop.jpg", 62, 2.3) if FileAccess.file_exists("res://art/anvil_prop.jpg") else _make_anvil_tex(54)
	prism_tex = _load_hd_sprite("res://art/prism_prop.jpg", 64, 2.4) if FileAccess.file_exists("res://art/prism_prop.jpg") else _make_prism_tex(54)
	stairs_tex = _load_baked_pbr("exit_stairs", 0.64)
	if stairs_tex == null: stairs_tex = _load_hd_sprite("res://art/stairs_tile.jpg", 56, 2.2) if FileAccess.file_exists("res://art/stairs_tile.jpg") else _make_stairs_tex(52)
	shrine_tex = _make_shrine_tex(56)
	crown_tex = _make_crown_tex(54)
	ally_tex = _make_ally_tex(62)

	surf_ice_tex = _make_white_tex(48)
	surf_oil_tex = _make_white_tex(48)
	surf_wet_tex = _make_white_tex(48)
	surf_fire_tex = _make_white_tex(48)

func _load_floor_quadrants(res_path: String, target_px: int, normal_strength: float) -> Array[CanvasTexture]:
	var out: Array[CanvasTexture] = []
	if FileAccess.file_exists(res_path):
		var loaded := Image.new()
		var abs_path := ProjectSettings.globalize_path(res_path)
		if loaded.load(abs_path) == OK:
			loaded.convert(Image.FORMAT_RGBA8)
			var qw: int = int(loaded.get_width() / 2)
			var qh: int = int(loaded.get_height() / 2)
			var rects: Array[Rect2i] = [
				Rect2i(0, 0, qw, qh),
				Rect2i(qw, 0, qw, qh),
				Rect2i(0, qh, qw, qh),
				Rect2i(qw, qh, qw, qh),
			]
			for r in rects:
				var sub: Image = loaded.get_region(r)
				sub.resize(target_px, target_px, Image.INTERPOLATE_LANCZOS)
				# Slightly deepen floor so 3/4 walls and HD-2D sprites pop in relief
				for py in range(target_px):
					for px in range(target_px):
						var fc: Color = sub.get_pixel(px, py)
						sub.set_pixel(px, py, fc.darkened(0.10))
				out.append(_wrap_with_normal_map(sub, normal_strength))
	if out.is_empty():
		out.append(_wrap_with_normal_map(_make_procedural_stone(target_px, false), normal_strength))
	return out

func _load_wall_tile(res_path: String, target_w: int, target_h: int, normal_strength: float) -> CanvasTexture:
	var img: Image = null
	if FileAccess.file_exists(res_path):
		var loaded := Image.new()
		var abs_path := ProjectSettings.globalize_path(res_path)
		if loaded.load(abs_path) == OK:
			loaded.convert(Image.FORMAT_RGBA8)
			loaded.resize(target_w, target_h, Image.INTERPOLATE_LANCZOS)
			# Crisp rim lift on upper wall masonry cap for strong 3/4 figure-ground contrast
			for py in range(target_h):
				var boost: float = 0.04 if py < int(target_h * 0.38) else -0.14
				for px in range(target_w):
					var wc: Color = loaded.get_pixel(px, py)
					wc = wc.lightened(boost) if boost >= 0.0 else wc.darkened(-boost)
					loaded.set_pixel(px, py, wc)
			img = loaded
	if img == null:
		img = _make_procedural_stone(target_w, true)
	return _wrap_with_normal_map(img, normal_strength)

func _load_hd_sprite(res_path: String, target_px: int, normal_strength: float) -> CanvasTexture:
	if not FileAccess.file_exists(res_path):
		return _wrap_with_normal_map(_make_procedural_stone(32, false), normal_strength)
	var loaded := Image.new()
	var abs_path := ProjectSettings.globalize_path(res_path)
	if loaded.load(abs_path) != OK:
		return _wrap_with_normal_map(_make_procedural_stone(32, false), normal_strength)

	loaded.convert(Image.FORMAT_RGBA8)
	# Downscale to 128x128 first for fast, crisp flood-fill chroma key
	loaded.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	var w: int = loaded.get_width()
	var h: int = loaded.get_height()

	# 1. Border flood-fill removal of #FF00FF magenta background
	var visited := PackedByteArray()
	visited.resize(w * h)
	var queue: Array[Vector2i] = []
	for x in range(w):
		queue.append(Vector2i(x, 0))
		queue.append(Vector2i(x, h - 1))
	for y in range(1, h - 1):
		queue.append(Vector2i(0, y))
		queue.append(Vector2i(w - 1, y))

	var head: int = 0
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		var idx: int = p.y * w + p.x
		if visited[idx] == 1:
			continue
		visited[idx] = 1
		var c: Color = loaded.get_pixel(p.x, p.y)
		if _is_magenta_bg(c):
			loaded.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
			if p.x > 0 and visited[idx - 1] == 0:
				queue.append(Vector2i(p.x - 1, p.y))
			if p.x < w - 1 and visited[idx + 1] == 0:
				queue.append(Vector2i(p.x + 1, p.y))
			if p.y > 0 and visited[idx - w] == 0:
				queue.append(Vector2i(p.x, p.y - 1))
			if p.y < h - 1 and visited[idx + w] == 0:
				queue.append(Vector2i(p.x, p.y + 1))

	# 1b. Also remove enclosed pure-magenta pockets (between legs, cloak gaps, brazier tripod)
	for y in range(h):
		for x in range(w):
			var c: Color = loaded.get_pixel(x, y)
			if c.a > 0.05 and c.r > 0.65 and c.b > 0.65 and c.g < 0.34:
				loaded.set_pixel(x, y, Color(0, 0, 0, 0))

	# 2. Edge despill & fringe cleanup (removes magenta halo around dark ink outlines)
	var to_clear: Array[Vector2i] = []
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var c: Color = loaded.get_pixel(x, y)
			if c.a < 0.05:
				continue
			var touches_bg: bool = (
				loaded.get_pixel(x - 1, y).a < 0.05 or
				loaded.get_pixel(x + 1, y).a < 0.05 or
				loaded.get_pixel(x, y - 1).a < 0.05 or
				loaded.get_pixel(x, y + 1).a < 0.05
			)
			if touches_bg:
				var magenta_amt: float = minf(c.r, c.b) - c.g
				if magenta_amt > 0.14:
					to_clear.append(Vector2i(x, y))
				elif magenta_amt > 0.04:
					# Pull fringe pixel toward dark ink outline
					var luma: float = (c.r + c.g + c.b) * 0.22
					loaded.set_pixel(x, y, Color(luma, luma, luma * 1.05, c.a * 0.85))
	for p in to_clear:
		loaded.set_pixel(p.x, p.y, Color(0, 0, 0, 0))

	# 3. Auto-crop tight bounding box and scale cleanly to target_px (bottom-aligned)
	var min_x: int = w
	var min_y: int = h
	var max_x: int = 0
	var max_y: int = 0
	for y in range(h):
		for x in range(w):
			if loaded.get_pixel(x, y).a > 0.15:
				if x < min_x: min_x = x
				if x > max_x: max_x = x
				if y < min_y: min_y = y
				if y > max_y: max_y = y

	var final_img := Image.create(target_px, target_px, false, Image.FORMAT_RGBA8)
	if max_x > min_x and max_y > min_y:
		var crop_rect := Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
		var cropped: Image = loaded.get_region(crop_rect)
		var cw: float = float(cropped.get_width())
		var ch: float = float(cropped.get_height())
		var scale_f: float = float(target_px - 4) / maxf(cw, ch)
		var nw: int = maxi(8, int(round(cw * scale_f)))
		var nh: int = maxi(8, int(round(ch * scale_f)))
		cropped.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
		var dst_x: int = int((target_px - nw) / 2)
		var dst_y: int = target_px - nh - 2
		final_img.blit_rect(cropped, Rect2i(0, 0, nw, nh), Vector2i(dst_x, dst_y))

	return _wrap_with_normal_map(final_img, normal_strength)

func _is_magenta_bg(c: Color) -> bool:
	# Pure/near magenta (#FF00FF): high R and high B, significantly lower G
	return (c.r > 0.48 and c.b > 0.48 and c.g < 0.46 and (c.r - c.g) > 0.16 and (c.b - c.g) > 0.16)

func _wrap_with_normal_map(diffuse_img: Image, strength: float, use_linear: bool = true) -> CanvasTexture:
	if diffuse_img.get_format() != Image.FORMAT_RGBA8:
		diffuse_img.convert(Image.FORMAT_RGBA8)
	var w: int = diffuse_img.get_width()
	var h: int = diffuse_img.get_height()
	var n_px: int = w * h
	var src: PackedByteArray = diffuse_img.get_data()
	var luma := PackedFloat32Array()
	luma.resize(n_px)
	const INV_SCALE := 1.0 / 65025.0
	for i in range(n_px):
		var b: int = i * 4
		luma[i] = (float(src[b]) * 0.299 + float(src[b + 1]) * 0.587 + float(src[b + 2]) * 0.114) * float(src[b + 3]) * INV_SCALE

	var norm_bytes := PackedByteArray()
	norm_bytes.resize(n_px * 4)
	for y in range(h):
		var row: int = y * w
		var row_u: int = maxi(0, y - 1) * w
		var row_d: int = mini(h - 1, y + 1) * w
		for x in range(w):
			var idx: int = row + x
			var b: int = idx * 4
			var alpha: int = src[b + 3]
			if alpha < 13:
				norm_bytes[b] = 128
				norm_bytes[b + 1] = 128
				norm_bytes[b + 2] = 255
				norm_bytes[b + 3] = 0
				continue
			var l: float = luma[row + maxi(0, x - 1)]
			var r: float = luma[row + mini(w - 1, x + 1)]
			var u: float = luma[row_u + x]
			var d: float = luma[row_d + x]
			var nx: float = (l - r) * strength
			var ny: float = (u - d) * strength
			var inv_len: float = 1.0 / sqrt(nx * nx + ny * ny + 1.0)
			norm_bytes[b] = clampi(int(round((nx * inv_len * 0.5 + 0.5) * 255.0)), 0, 255)
			norm_bytes[b + 1] = clampi(int(round((ny * inv_len * 0.5 + 0.5) * 255.0)), 0, 255)
			norm_bytes[b + 2] = clampi(int(round((inv_len * 0.5 + 0.5) * 255.0)), 0, 255)
			norm_bytes[b + 3] = alpha

	var norm_img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, norm_bytes)
	var ct := CanvasTexture.new()
	ct.diffuse_texture = ImageTexture.create_from_image(diffuse_img)
	ct.normal_texture = ImageTexture.create_from_image(norm_img)
	ct.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if use_linear else CanvasItem.TEXTURE_FILTER_NEAREST
	return ct

func _luma(c: Color) -> float:
	return (c.r * 0.299 + c.g * 0.587 + c.b * 0.114) * c.a

func _load_wall_tile_mossy(res_path: String, target_w: int, target_h: int, normal_strength: float) -> CanvasTexture:
	var img: Image = null
	if FileAccess.file_exists(res_path):
		var loaded := Image.new()
		var abs_path := ProjectSettings.globalize_path(res_path)
		if loaded.load(abs_path) == OK:
			loaded.convert(Image.FORMAT_RGBA8)
			loaded.resize(target_w, target_h, Image.INTERPOLATE_LANCZOS)
			var sx: float = 48.0 / float(maxi(1, target_w))
			var sy: float = 62.0 / float(maxi(1, target_h))
			for py in range(target_h):
				var ly: float = float(py) * sy
				var boost: float = 0.04 if py < int(target_h * 0.38) else -0.14
				for px in range(target_w):
					var lx: float = float(px) * sx
					var wc: Color = loaded.get_pixel(px, py)
					wc = wc.lightened(boost) if boost >= 0.0 else wc.darkened(-boost)
					# Organic hanging dungeon moss streaks draping from the masonry cap
					var vine: float = sin(lx * 0.42) * 0.5 + 0.5
					var tex_n: float = sin(lx * 1.15 + ly * 0.65) * 0.5 + 0.5
					if ly > 18.0 and ly < 35.0 + vine * 14.0 and tex_n > 0.54 and vine > 0.42:
						wc = wc.lerp(Color("#1a2e1b"), 0.50 * clampf((tex_n - 0.50) * 2.2, 0.25, 1.0))
					loaded.set_pixel(px, py, wc)
			img = loaded
	if img == null:
		img = _make_procedural_stone(target_w, true)
	return _wrap_with_normal_map(img, normal_strength)

func _load_wall_top_from_stone(res_path: String, w: int, h: int, normal_strength: float) -> CanvasTexture:
	# Seamless dark gothic stone roof cap (ZERO bright per-tile box grid lines!)
	if FileAccess.file_exists(res_path):
		var loaded := Image.new()
		var abs_path := ProjectSettings.globalize_path(res_path)
		if loaded.load(abs_path) == OK:
			loaded.convert(Image.FORMAT_RGBA8)
			var crop_h: int = int(loaded.get_height() * 0.52)
			var top_band: Image = loaded.get_region(Rect2i(0, 0, loaded.get_width(), crop_h))
			top_band.resize(w, h, Image.INTERPOLATE_LANCZOS)
			for y in range(h):
				for x in range(w):
					var c: Color = top_band.get_pixel(x, y).darkened(0.22)
					# Subtle carved inner-rim relief so East/West/South dungeon walls stay unmistakably readable!
					if x <= 2 or x >= w - 3 or y <= 2 or y >= h - 3:
						c = c.lightened(0.14)
					top_band.set_pixel(x, y, c)
			return _wrap_with_normal_map(top_band, normal_strength)
	return _make_wall_top_cap(w, h)

func _make_arched_door_tex(w: int, h: int, is_iron: bool, is_open: bool) -> CanvasTexture:
	# Carved stone archway frame + heavy plank oak / riveted iron door (or swung-open door leaf!)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w) * 0.5
	for y in range(h):
		for x in range(w):
			var dx: float = absf(float(x) - cx)
			var arch_y: float = 18.0 - sqrt(maxf(0.0, 17.0 * 17.0 - dx * dx)) * 0.72
			var in_opening: bool = (dx < 16.0 and float(y) > arch_y and y < h - 2)
			var in_frame: bool = (dx < 21.0 and float(y) > arch_y - 5.0)
			if not in_frame:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			if not in_opening:
				# Carved stone archway stones with voussoir mortar joints
				var angle: float = atan2(float(y) - 18.0, float(x) - cx)
				var stone := Color("#475569") if (y < 20) else Color("#334155")
				if int(absf(angle) * 6.0) % 2 == 0 and y < 22:
					stone = stone.lightened(0.10)
				if dx > 19.5 or float(y) < arch_y - 3.5:
					stone = stone.darkened(0.45)
				img.set_pixel(x, y, stone)
			elif is_open:
				# Open archway: dark depth + swung-open door edge tucked on the left jamb!
				if x >= 8 and x <= 13 and y > int(arch_y) + 2:
					var edge_c := Color("#64748b") if is_iron else Color("#92400e")
					img.set_pixel(x, y, edge_c)
				else:
					img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				# Closed Heavy Medieval Door: wood grain / iron bars + studs + brass ring!
				var n: float = float(((x * 19 + y * 43) ^ (x * 7)) % 17) / 17.0
				var col := Color("#3f4b5e").lightened((n - 0.5) * 0.14) if is_iron else Color("#5c2d16").lightened((n - 0.5) * 0.16)
				# Vertical plank seams or iron bars
				if x % 6 == 0:
					col = col.darkened(0.38)
				# Horizontal wrought-iron reinforcing straps with rivets
				if (y >= 20 and y <= 23) or (y >= 40 and y <= 43):
					col = Color("#1e293b") if ((x % 6) != 3) else Color("#94a3b8")
				# Golden brass door ring handle
				var ring_d: float = Vector2(float(x) - 32.0, float(y) - 32.0).length()
				if ring_d > 2.0 and ring_d < 4.2:
					col = Color("#fbbf24")
				img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 2.8)

func _dist_to_segment(pt: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq <= 0.0001:
		return pt.distance_to(a)
	var t: float = clampf((pt - a).dot(ab) / len_sq, 0.0, 1.0)
	return pt.distance_to(a + ab * t)

func _make_cracked_wall_tex(w: int, h: int) -> CanvasTexture:
	# Built directly over real painted wall_stone.jpg so Cracked Walls blend seamlessly into castle masonry!
	var img: Image = null
	if FileAccess.file_exists("res://art/wall_stone.jpg"):
		var loaded := Image.new()
		if loaded.load(ProjectSettings.globalize_path("res://art/wall_stone.jpg")) == OK:
			loaded.convert(Image.FORMAT_RGBA8)
			loaded.resize(w, h, Image.INTERPOLATE_LANCZOS)
			for py in range(h):
				var boost: float = 0.04 if py < int(h * 0.38) else -0.14
				for px in range(w):
					var wc: Color = loaded.get_pixel(px, py)
					wc = wc.lightened(boost) if boost >= 0.0 else wc.darkened(-boost)
					loaded.set_pixel(px, py, wc)
			img = loaded
	if img == null:
		img = _make_procedural_stone(w, true)
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)

	# Sharp angular piecewise-linear stone fracture segments + chipped mortar cavity!
	var segs: Array = [
		[Vector2(21.0, 4.0), Vector2(26.0, 17.0)],
		[Vector2(26.0, 17.0), Vector2(18.0, 31.0)],
		[Vector2(18.0, 31.0), Vector2(27.0, 44.0)],
		[Vector2(27.0, 44.0), Vector2(23.0, 58.0)],
		[Vector2(26.0, 17.0), Vector2(36.0, 24.0)],
		[Vector2(36.0, 24.0), Vector2(41.0, 34.0)],
		[Vector2(18.0, 31.0), Vector2(9.0, 38.0)],
		[Vector2(27.0, 44.0), Vector2(37.0, 51.0)],
	]
	var sx: float = 48.0 / float(maxi(1, w))
	var sy: float = 62.0 / float(maxi(1, h))
	for y in range(h):
		for x in range(w):
			var pt := Vector2(float(x) * sx, float(y) * sy)
			var col: Color = img.get_pixel(x, y)
			var min_d: float = 999.0
			for seg in segs:
				min_d = minf(min_d, _dist_to_segment(pt, seg[0], seg[1]))
			# Chipped missing brick corner hollow at fracture junction (18..24, 28..35)
			var chip_d: float = Vector2((pt.x - 21.0) * 0.85, (pt.y - 31.5) * 1.15).length()
			if min_d < 1.55 or chip_d < 3.8:
				col = Color("#08070a")
			elif min_d < 2.65:
				col = col.darkened(0.50)
			elif min_d < 4.25 and pt.y > 4.0:
				# Crisp pale-ochre freshly-chipped limestone bevel so destructible Cracked Walls read immediately!
				col = col.lerp(Color("#e2d4bc"), 0.56)
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 3.4)

func _make_door_tex(w: int, h: int, is_iron: bool) -> CanvasTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			if x < 4 or x >= w - 4 or y < 4:
				img.set_pixel(x, y, Color("#1e293b"))
			else:
				var base := Color("#475569") if is_iron else Color("#78350f")
				if x % 8 == 0:
					base = base.darkened(0.28)
				if y == 18 or y == 42:
					base = Color("#334155") # Iron cross-bands
				if x >= w - 12 and x <= w - 8 and y >= 28 and y <= 33:
					base = Color("#fbbf24") # Brass handle/ring!
				img.set_pixel(x, y, base)
	return _wrap_with_normal_map(img, 2.5)

func _make_boulder_tex(sz: int) -> CanvasTexture:
	# Sculpted 3D-shaded craggy warm-granite dungeon boulder with spherical lighting, mossy cracks & specular rim!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half: float = float(sz) * 0.5
	var light_dir := Vector3(-0.55, -0.62, 0.56).normalized()
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) - half) / (half * 0.84)
			var ny: float = (float(y) - half) / (half * 0.80)
			# Multi-octave organic rock silhouette wobble (craggy boulder, not a smooth bowling ball!)
			var w1: float = sin(atan2(ny, nx) * 5.0 + 0.8) * 0.055 + cos(atan2(ny, nx) * 9.0 - 1.2) * 0.035
			var grain: float = float(((x * 37 + y * 61) ^ (x * 17)) % 23) / 23.0 - 0.5
			var r2: float = nx * nx + ny * ny
			var rad: float = sqrt(r2) + w1
			if rad < 0.96:
				var nz: float = sqrt(maxf(0.02, 1.0 - minf(0.98, rad * rad)))
				# Faceted rock normal perturbation
				var facet_x: float = sin(nx * 7.5 + ny * 3.2) * 0.18 + grain * 0.14
				var facet_y: float = cos(ny * 6.8 - nx * 4.1) * 0.18 + grain * 0.14
				var norm := Vector3(nx + facet_x, ny + facet_y, nz).normalized()
				var ndotl: float = clampf(norm.dot(light_dir), 0.0, 1.0)
				var rim: float = pow(1.0 - clampf(nz, 0.0, 1.0), 2.5) * 0.28
				# Warm weathered dungeon granite matching our cobblestones (#7a6a57 -> #231e19)
				var col := Color("#26211c").lerp(Color("#7c6c58"), clampf(0.18 + ndotl * 0.82, 0.0, 1.0))
				col = col.lightened(rim * 0.45)
				# Organic branching crevice & subtle moss in deep shaded pockets
				var crack_f: float = absf(sin(nx * 5.2 + ny * 3.8 + sin(ny * 7.0) * 0.5))
				if crack_f < 0.065 and rad < 0.78:
					col = col.darkened(0.45)
				elif ndotl < 0.25 and grain > 0.18 and rad < 0.82:
					col = col.lerp(Color("#2d3b26"), 0.38) # Subtle damp dungeon moss
				if rad > 0.88:
					col = Color("#120e0b") # Crisp dark ink outline
				col = Color(clampf(col.r + grain * 0.06, 0.0, 1.0), clampf(col.g + grain * 0.05, 0.0, 1.0), clampf(col.b + grain * 0.04, 0.0, 1.0), 1.0)
				img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 3.6)

func _make_ramp_tex(sz: int) -> CanvasTexture:
	# Warm weathered gothic carved stone stairs (high at top y=0 -> low at bottom y=sz-1, rotated to match ramps[p]!)
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var step_h: int = 12
	for y in range(sz):
		var ty: float = float(y) / float(sz - 1)
		var local_y: int = y % step_h
		var step_idx: int = int(y / step_h)
		for x in range(sz):
			var grain: float = float(((x * 29 + y * 53) ^ (step_idx * 17)) % 17) / 17.0 - 0.5
			# Warm dungeon sandstone/cobble shading descending from high (lit) to low (shaded)
			var base := Color("#74634e").lerp(Color("#382f25"), ty * 0.72)
			var col := base
			if x < 4 or x >= sz - 4:
				# Carved side stone balustrade / curb
				col = Color("#4d4033").lerp(Color("#2a221a"), ty * 0.5)
				if x == 4 or x == sz - 5:
					col = col.darkened(0.35)
				elif x == 1 or x == sz - 2:
					col = col.lightened(0.14)
			else:
				if local_y == 0:
					# Bright lit nosing bevel on top edge of each stair tread
					col = base.lightened(0.24)
				elif local_y == 1:
					col = base.lightened(0.10)
				elif local_y >= step_h - 3:
					# Deep shadow under the stair overhang (riser)
					col = base.darkened(0.48 if local_y == step_h - 1 else 0.30)
				# Subtle vertical stone block joint per step
				var joint_x: int = (x + step_idx * 13) % 18
				if joint_x == 0 and local_y > 1 and local_y < step_h - 2:
					col = col.darkened(0.26)
			col = Color(
				clampf(col.r + grain * 0.06, 0.0, 1.0),
				clampf(col.g + grain * 0.05, 0.0, 1.0),
				clampf(col.b + grain * 0.04, 0.0, 1.0),
				1.0
			)
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 3.2)

func _make_ledge_lip_tex(w: int, h: int) -> Texture2D:
	# Chunky 3/4 weathered gothic stone retaining cliff wall (top 16px) + soft cast drop shadow onto lower floor (bottom 10px)!
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var wall_h: int = 16
	for y in range(h):
		for x in range(w):
			if y < wall_h:
				var grain: float = float(((x * 37 + y * 61) ^ (x * 11)) % 19) / 19.0 - 0.5
				var row_i: int = 0 if y < 8 else 1
				var mortar_x: int = (x + row_i * 8) % 16
				var col := Color("#5d4e3d").lerp(Color("#2d241b"), float(y) / float(wall_h))
				if y == 0:
					col = Color("#8c775e") # Warm lit cornice edge catching torchlight
				elif y == 1:
					col = Color("#73614c")
				elif y == 8 or mortar_x == 0:
					col = col.darkened(0.45) # Recessed stone block mortar joint
				elif y == wall_h - 1:
					col = Color("#120e0a") # Crisp base ambient occlusion crease
				col = Color(
					clampf(col.r + grain * 0.07, 0.0, 1.0),
					clampf(col.g + grain * 0.06, 0.0, 1.0),
					clampf(col.b + grain * 0.05, 0.0, 1.0),
					1.0
				)
				img.set_pixel(x, y, col)
			else:
				# Soft gradient drop shadow cast onto the lower floor below the cliff!
				var sh_t: float = float(y - wall_h) / float(h - wall_h)
				var a: float = pow(1.0 - sh_t, 1.8) * 0.68
				img.set_pixel(x, y, Color(0.02, 0.02, 0.04, a))
	return ImageTexture.create_from_image(img)

func _load_stone_cliff_south(res_path: String, w: int, h: int) -> CanvasTexture:
	# Supersampled 96x84 painted wall_stone.jpg retaining cliff (top 48px = 24 world px) + chiseled limestone coping cornice + deep 36px (18 world px) silky feathered cast shadow!
	var wall_h: int = int(round(float(h) * 0.571)) # 48px at h=84
	var src: Image = null
	if FileAccess.file_exists(res_path):
		var ld := Image.new()
		if ld.load(ProjectSettings.globalize_path(res_path)) == OK:
			ld.convert(Image.FORMAT_RGBA8)
			var crop_h: int = int(ld.get_height() * 0.55)
			src = ld.get_region(Rect2i(0, int(ld.get_height() * 0.22), ld.get_width(), crop_h))
			src.resize(w, wall_h, Image.INTERPOLATE_LANCZOS)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bevel_px: int = maxi(2, int(round(float(w) / 24.0))) # 4px at w=96
	for y in range(h):
		for x in range(w):
			if y < wall_h:
				var base: Color = src.get_pixel(x, y) if src != null else Color("#4a3e31")
				var depth_fade: float = float(y) / float(wall_h)
				var col: Color = base.darkened(0.06 + depth_fade * 0.36)
				# Chiseled coping cornice catching overhead & torch light
				if y < bevel_px / 2:
					col = base.lightened(0.36)
				elif y < bevel_px:
					col = base.lightened(0.16)
				elif y < bevel_px + 2:
					col = base.darkened(0.28) # Underside lip overhang shadow
				elif y >= wall_h - 2:
					col = Color(0.03, 0.025, 0.03, 1.0) # Ground-contact ambient occlusion seam
				elif y >= wall_h - 4:
					col = col.darkened(0.38)
				col.a = 1.0
				img.set_pixel(x, y, col)
			else:
				var st: float = float(y - wall_h) / float(maxi(1, h - wall_h))
				var a: float = pow(1.0 - st, 2.2) * 0.78
				img.set_pixel(x, y, Color(0.01, 0.012, 0.03, a))
	return _wrap_with_normal_map(img, 3.4)

func _load_stone_cliff_side(res_path: String, w: int, h: int) -> CanvasTexture:
	# Supersampled 56x96 painted wall_stone.jpg side cliff flank (left 24px = 12 world px) + chiseled coping edge + 32px silky feathered drop shadow!
	var face_w: int = int(round(float(w) * 0.428)) # 24px at w=56
	var src: Image = null
	if FileAccess.file_exists(res_path):
		var ld := Image.new()
		if ld.load(ProjectSettings.globalize_path(res_path)) == OK:
			ld.convert(Image.FORMAT_RGBA8)
			src = ld.get_region(Rect2i(0, 0, int(ld.get_width() * 0.35), ld.get_height()))
			src.resize(face_w, h, Image.INTERPOLATE_LANCZOS)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			if x < face_w:
				var base: Color = src.get_pixel(x, y) if src != null else Color("#3c3227")
				var col: Color = base.darkened(0.20 + (float(x) / float(face_w)) * 0.32)
				if x <= 1:
					col = base.lightened(0.34)
				elif x <= 3:
					col = base.lightened(0.14)
				elif x == 4:
					col = base.darkened(0.22)
				elif x >= face_w - 2:
					col = Color(0.03, 0.025, 0.03, 1.0)
				col.a = 1.0
				img.set_pixel(x, y, col)
			else:
				var st: float = float(x - face_w) / float(maxi(1, w - face_w))
				var a: float = pow(1.0 - st, 2.1) * 0.68
				img.set_pixel(x, y, Color(0.01, 0.012, 0.03, a))
	return _wrap_with_normal_map(img, 3.0)

func _load_tier_floor_quadrants(res_path: String, sz: int, is_high: bool) -> Array[CanvasTexture]:
	# 4 seamless supersampled 96x96 quadrants per elevation tier — ZERO stamped straight grid lines!
	# z=2 High Dais: warm sunlit honed ashlar; z=0 Sunken Basin: cool damp subterranean slate.
	var out: Array[CanvasTexture] = []
	if FileAccess.file_exists(res_path):
		var loaded := Image.new()
		if loaded.load(ProjectSettings.globalize_path(res_path)) == OK:
			loaded.convert(Image.FORMAT_RGBA8)
			var qw: int = int(loaded.get_width() / 2)
			var qh: int = int(loaded.get_height() / 2)
			var rects: Array[Rect2i] = [
				Rect2i(0, 0, qw, qh),
				Rect2i(qw, 0, qw, qh),
				Rect2i(0, qh, qw, qh),
				Rect2i(qw, qh, qw, qh),
			]
			for r in rects:
				var sub: Image = loaded.get_region(r)
				sub.resize(sz, sz, Image.INTERPOLATE_LANCZOS)
				var data: PackedByteArray = sub.get_data()
				var n_px: int = sz * sz
				if is_high:
					for i in range(n_px):
						var b: int = i * 4
						data[b] = clampi(int(float(data[b]) * 1.15 + 11.0), 0, 255)
						data[b + 1] = clampi(int(float(data[b + 1]) * 1.08 + 6.0), 0, 255)
						data[b + 2] = clampi(int(float(data[b + 2]) * 0.93), 0, 255)
						data[b + 3] = 255
				else:
					for i in range(n_px):
						var b: int = i * 4
						data[b] = clampi(int(float(data[b]) * 0.56), 0, 255)
						data[b + 1] = clampi(int(float(data[b + 1]) * 0.64), 0, 255)
						data[b + 2] = clampi(int(float(data[b + 2]) * 0.80 + 8.0), 0, 255)
						data[b + 3] = 255
				var tinted := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, data)
				out.append(_wrap_with_normal_map(tinted, 1.10 if is_high else 0.95))
	if out.is_empty():
		out.append(_load_tier_floor(res_path, sz, is_high))
	return out

func _load_tier_floor(res_path: String, sz: int, is_high: bool) -> CanvasTexture:
	# Fallback single seamless tier floor (also kept for API compatibility)
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	if FileAccess.file_exists(res_path):
		var ld := Image.new()
		if ld.load(ProjectSettings.globalize_path(res_path)) == OK:
			ld.convert(Image.FORMAT_RGBA8)
			var crop := ld.get_region(Rect2i(0, 0, int(ld.get_width() * 0.5), int(ld.get_height() * 0.5)))
			crop.resize(sz, sz, Image.INTERPOLATE_LANCZOS)
			img = crop
	for y in range(sz):
		for x in range(sz):
			var c: Color = img.get_pixel(x, y)
			if is_high:
				img.set_pixel(x, y, Color(minf(1.0, c.r * 1.15 + 0.04), minf(1.0, c.g * 1.08 + 0.02), minf(1.0, c.b * 0.93), 1.0))
			else:
				img.set_pixel(x, y, Color(c.r * 0.56, c.g * 0.64, minf(1.0, c.b * 0.80 + 0.03), 1.0))
	return _wrap_with_normal_map(img, 2.3 if is_high else 2.0)

func _make_chasm_tex(sz: int) -> Texture2D:
	# Supersampled jagged broken-stone abyssal cutout mask (fed into shaders/chasm_abyss.gdshader!)
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half: float = float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) - half) / half
			var ny: float = (float(y) - half) / half
			var wobble: float = sin(nx * 11.0 + ny * 7.0) * 0.045 + cos(nx * 19.0 - ny * 15.0) * 0.025
			var edge_d: float = maxf(absf(nx), absf(ny)) + wobble
			if edge_d > 0.97:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif edge_d > 0.84:
				var rim_t: float = clampf((0.97 - edge_d) / 0.13, 0.0, 1.0)
				var rim := Color("#363d4d").darkened((1.0 - rim_t) * 0.55)
				rim.a = smoothstep(0.97, 0.92, edge_d)
				img.set_pixel(x, y, rim)
			else:
				img.set_pixel(x, y, Color(0.01, 0.01, 0.025, 0.99))
	return ImageTexture.create_from_image(img)

func _make_wall_top_cap(w: int, h: int) -> CanvasTexture:
	# Readable carved dark-slate stone wall cap with crisp beveled rim (clearly frames all 4 room sides!)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var n: float = float(((x * 29 + y * 53) ^ (x * 11)) % 19) / 19.0
			var base := Color("#233044").lightened((n - 0.5) * 0.12)
			if x <= 2 or y <= 2:
				base = Color("#475569") # Crisp carved top-left bevel highlight
			elif x >= w - 2 or y >= h - 2:
				base = Color("#0f172a") # Deep bottom-right bevel shadow
			elif (x % 24 == 0) or (y % 24 == 0):
				base = base.darkened(0.32)
			img.set_pixel(x, y, base)
	return _wrap_with_normal_map(img, 2.2)

func _make_carpet_tex(sz: int) -> CanvasTexture:
	# Century-old torn & grime-weathered gothic cathedral runner (never looks like a fresh red ribbon!)
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var n: float = float(((x * 17 + y * 31) ^ (y * 7)) % 19) / 19.0
			var edge_d: int = mini(x, sz - 1 - x)
			var fray: int = 5 + (1 if int(n * 5.0) == 0 else 0)
			if edge_d < fray:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var col := Color("#2e0d12").lightened((n - 0.5) * 0.14)
			if edge_d == fray:
				col = Color("#120507")
			elif edge_d == fray + 1:
				col = Color("#6e4c23").lightened(n * 0.12) # Tarnished antique bronze trim
			elif ((x + y) % 8 == 0 or (x - y + sz) % 8 == 0) and edge_d > fray + 3:
				col = Color("#3d1218")
			# Subtle soot/grime weathering patches
			if n > 0.78:
				col = col.darkened(0.35)
			col.a = 0.74
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 1.5)

func _make_soft_dot_tex(sz: int) -> Texture2D:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half: float = float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var d: float = Vector2(x + 0.5 - half, y + 0.5 - half).length() / half
			var a: float = clampf(pow(1.0 - d, 1.9), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)

func _make_scorch_tex(sz: int) -> Texture2D:
	# Persistent radial blast crater & soot scorch mark
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half: float = float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var d: float = Vector2(x - half, y - half).length() / half
			var n: float = float(((x * 41 + y * 67) ^ (x * 13)) % 23) / 23.0
			var a: float = clampf((1.0 - (d + (n - 0.5) * 0.28)) * 0.72, 0.0, 0.72)
			if a > 0.03:
				img.set_pixel(x, y, Color(0.03, 0.02, 0.02, a))
	return ImageTexture.create_from_image(img)

func _make_side_ao_tex(w: int, h: int, fade_right: bool) -> Texture2D:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for x in range(w):
		var t: float = (1.0 - float(x) / float(maxi(1, w - 1))) if fade_right else (float(x) / float(maxi(1, w - 1)))
		var a: float = pow(t, 1.8) * 0.48
		for y in range(h):
			img.set_pixel(x, y, Color(0.01, 0.02, 0.05, a))
	return ImageTexture.create_from_image(img)

func _make_ao_gradient_tex(w: int, h: int) -> Texture2D:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var t: float = 1.0 - float(y) / float(maxi(1, h - 1))
		var a: float = pow(t, 1.7) * 0.62
		for x in range(w):
			img.set_pixel(x, y, Color(0.01, 0.02, 0.05, a))
	return ImageTexture.create_from_image(img)

func _make_white_tex(sz: int) -> Texture2D:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return ImageTexture.create_from_image(img)

func _make_decal_tex(kind: int) -> Texture2D:
	# Gritty dark-fantasy floor weathering: dark ash smudges, dried bloodstain, & deep stone cracks (no bright dots!)
	var sz: int = 20
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var n: float = float(((x * 37 + y * 73) ^ (x * 19)) % 23) / 23.0
			var d: float = Vector2(x - 10, y - 10).length() / 8.0
			if kind == 0:
				# Dark soot / ash smudge
				if d + n * 0.45 < 0.92:
					img.set_pixel(x, y, Color(0.03, 0.03, 0.04, clampf((1.0 - d) * 0.52, 0.0, 0.48)))
			elif kind == 1:
				# Subtle weathered dried crimson stain
				if d + n * 0.48 < 0.78:
					img.set_pixel(x, y, Color(0.18, 0.03, 0.03, clampf((1.0 - d) * 0.55, 0.0, 0.46)))
			else:
				# Deep gothic flagstone fracture
				if absi((x - 10) - int(sin(float(y) * 0.48) * 2.8)) == 0 and y > 2 and y < 18:
					img.set_pixel(x, y, Color(0.02, 0.02, 0.04, 0.78))
	return ImageTexture.create_from_image(img)

func _make_shrine_tex(sz: int) -> CanvasTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) / float(sz) - 0.5) * 2.0
			var ny: float = (float(y) / float(sz) - 0.5) * 2.0
			var obelisk: bool = (absf(nx) < 0.28 * (1.0 + ny * 0.4) and ny > -0.78 and ny < 0.65)
			var base: bool = (absf(nx) < 0.58 and ny >= 0.48 and ny < 0.78)
			if obelisk or base:
				var col := Color("#3b0764") if base else Color("#6b21a8")
				if absf(nx) < 0.09 and ny > -0.55 and ny < 0.35:
					col = Color("#e879f9") # Glowing Leyline rune
				img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 2.5)

func _make_crown_tex(sz: int) -> CanvasTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) / float(sz) - 0.5) * 2.0
			var ny: float = (float(y) / float(sz) - 0.5) * 2.0
			var band: bool = (absf(nx) < 0.56 and ny > -0.02 and ny < 0.36)
			var spikes: bool = (absf(nx) < 0.56 and ny <= -0.02 and ny > -0.42 + absf(sin(nx * 5.2)) * 0.36)
			if band or spikes:
				var col := Color("#fbbf24") if ny < 0.16 else Color("#b45309")
				if absf(nx) < 0.10 and ny > 0.05 and ny < 0.25:
					col = Color("#ef4444") # Crown ruby
				img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 2.6)

func _make_ally_tex(sz: int) -> CanvasTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) / float(sz) - 0.5) * 2.0
			var ny: float = (float(y) / float(sz) - 0.5) * 2.0
			var head: bool = Vector2(nx, ny + 0.42).length() < 0.22
			var body: bool = (absf(nx) < 0.34 and ny > -0.20 and ny < 0.52)
			var shield: bool = (nx > 0.22 and nx < 0.56 and ny > -0.15 and ny < 0.38)
			if head or body or shield:
				var col := Color("#38bdf8") if shield else Color("#0ea5e9").lerp(Color("#e0f2fe"), clampf(0.4 - ny * 0.4, 0.0, 1.0))
				col.a = 0.90
				img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 2.2)

func _make_stairs_tex(sz: int) -> CanvasTexture:
	# Recessed carved gothic stone descending stairwell with warm golden torchlight spilling up from below!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var grain: float = float(((x * 29 + y * 53) ^ (x * 13)) % 19) / 19.0 - 0.5
			var edge: bool = (x < 6 or x >= sz - 6 or y < 6 or y >= sz - 4)
			if edge:
				var stone := Color("#6b5a47") if (y < 6 or x < 6) else Color("#2f261e")
				if x == 5 or x == sz - 6 or y == 5:
					stone = stone.darkened(0.45)
				elif (x + y) % 10 == 0:
					stone = stone.darkened(0.25)
				stone = Color(clampf(stone.r + grain * 0.06, 0.0, 1.0), clampf(stone.g + grain * 0.05, 0.0, 1.0), clampf(stone.b + grain * 0.04, 0.0, 1.0), 1.0)
				img.set_pixel(x, y, stone)
			else:
				var ly: int = y - 6
				var step_i: int = int(ly / 7)
				var rem_y: int = ly % 7
				var depth_t: float = clampf(float(ly) / float(sz - 10), 0.0, 1.0)
				# Warm stone steps descending into glowing golden subterranean light!
				var step_col := Color("#78654e").lerp(Color("#f59e0b"), pow(depth_t, 1.2) * 0.82)
				if rem_y == 0:
					step_col = step_col.lightened(0.28) # Crisp lit stair nosing
				elif rem_y >= 5:
					step_col = step_col.darkened(0.52) # Deep step riser shadow
				# Subtle warm golden glow blooming from the bottom exit archway
				var cx: float = absf((float(x) / float(sz)) - 0.5) * 2.0
				var glow: float = clampf((1.0 - cx * 1.1) * pow(depth_t, 1.6), 0.0, 1.0)
				step_col = step_col.lerp(Color("#fef08a"), glow * 0.58)
				img.set_pixel(x, y, step_col)
	return _wrap_with_normal_map(img, 3.2)

func _make_anvil_tex(sz: int) -> CanvasTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) / float(sz) - 0.5) * 2.0
			var ny: float = (float(y) / float(sz) - 0.5) * 2.0
			var is_top: bool = (ny > -0.25 and ny < 0.08 and absf(nx) < 0.72)
			var is_horn: bool = (ny > -0.20 and ny < 0.02 and nx >= 0.55 and nx < 0.88 - absf(ny + 0.09) * 2.2)
			var is_waist: bool = (ny >= 0.08 and ny < 0.36 and absf(nx) < 0.34)
			var is_base: bool = (ny >= 0.36 and ny < 0.62 and absf(nx) < 0.62)
			if is_top or is_horn or is_waist or is_base:
				var col := Color("#475569")
				if ny < -0.14:
					col = Color("#94a3b8")
				elif ny > 0.48:
					col = Color("#1e293b")
				if absf(nx) < 0.18 and ny > -0.15 and ny < 0.02:
					col = Color("#f59e0b") # Glowing forge rune!
				img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 2.4)

func _make_prism_tex(sz: int) -> CanvasTexture:
	# Faceted arcane crystal obelisk hovering above a dark gothic iron tripod pedestal!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) / float(sz) - 0.5) * 2.0
			var ny: float = (float(y) / float(sz) - 0.5) * 2.0
			# 1) Upper hovering faceted crystal diamond
			var cy: float = ny + 0.14
			var diamond: float = absf(nx) * 1.45 + absf(cy) * 0.92
			if diamond < 0.72:
				var core: float = clampf(1.0 - diamond / 0.72, 0.0, 1.0)
				var col := Color("#0284c7").lerp(Color("#bae6fd"), pow(core, 0.75))
				# Sharp 3D crystal facet shading (bright left facet, deeper right facet, blazing white center ridge)
				if nx < -0.04 and cy < 0.0:
					col = col.lightened(0.28)
				elif nx > 0.06:
					col = col.darkened(0.32)
				if absf(nx) < 0.055:
					col = Color("#f0f9ff") # Razor specular crystal ridge!
				if diamond > 0.63:
					col = Color("#082f49") # Crisp dark sapphire outline
				img.set_pixel(x, y, col)
			# 2) Dark iron arcane tripod pedestal below crystal
			elif ny > 0.52 and ny < 0.84 and absf(nx) < (0.18 + (ny - 0.52) * 0.95):
				var pcol := Color("#334155") if nx < 0.0 else Color("#1e293b")
				if absf(ny - 0.56) < 0.05:
					pcol = Color("#38bdf8").darkened(0.25) # Glowing cyan collar rune
				elif ny > 0.78:
					pcol = Color("#090d16")
				img.set_pixel(x, y, pcol)
	return _wrap_with_normal_map(img, 3.2)

func _make_procedural_stone(sz: int, is_wall: bool) -> Image:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var base := Color("#334155") if is_wall else Color("#1e293b")
	for y in range(sz):
		for x in range(sz):
			var h: float = float(((x * 37 + y * 91) ^ (x * 13)) % 17) / 17.0
			var col := base.lightened((h - 0.5) * 0.16)
			if is_wall and y > int(sz * 0.65):
				col = col.darkened(0.28)
			if x == 0 or y == 0:
				col = col.darkened(0.35)
			img.set_pixel(x, y, col)
	return img

func _load_raw_texture(res_path: String, max_w: int, max_h: int) -> Texture2D:
	if not FileAccess.file_exists(res_path):
		return null
	var img := Image.new()
	if img.load(ProjectSettings.globalize_path(res_path)) != OK:
		return null
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() > max_w or img.get_height() > max_h:
		var sx: float = float(max_w) / float(maxi(1, img.get_width()))
		var sy: float = float(max_h) / float(maxi(1, img.get_height()))
		var sc: float = minf(sx, sy)
		img.resize(maxi(16, int(round(float(img.get_width()) * sc))), maxi(16, int(round(float(img.get_height()) * sc))), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)

func _load_ramp_tile(res_path: String, sz: int) -> CanvasTexture:
	if not FileAccess.file_exists(res_path):
		return _make_ramp_tex(sz)
	var loaded := Image.new()
	if loaded.load(ProjectSettings.globalize_path(res_path)) != OK:
		return _make_ramp_tex(sz)
	loaded.convert(Image.FORMAT_RGBA8)
	loaded.resize(sz, sz, Image.INTERPOLATE_LANCZOS)
	# Clear top-to-bottom elevation illumination gradient so high edge (y=0) -> low edge (y=sz-1) reads unmistakably!
	for y in range(sz):
		var ty: float = float(y) / float(maxi(1, sz - 1))
		for x in range(sz):
			var c: Color = loaded.get_pixel(x, y).lightened(0.14)
			if ty < 0.30:
				c = c.lightened((0.30 - ty) * 0.48)
			elif ty > 0.68:
				c = c.darkened((ty - 0.68) * 0.36)
			c.a = 1.0
			loaded.set_pixel(x, y, c)
	return _wrap_with_normal_map(loaded, 2.0)

func _load_door_sprite(res_path: String, w: int, h: int, is_iron: bool, is_open: bool) -> CanvasTexture:
	if not FileAccess.file_exists(res_path):
		return _make_arched_door_tex(w, h, is_iron, is_open)
	var loaded := Image.new()
	if loaded.load(ProjectSettings.globalize_path(res_path)) != OK:
		return _make_arched_door_tex(w, h, is_iron, is_open)
	loaded.convert(Image.FORMAT_RGBA8)
	loaded.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	var sw: int = loaded.get_width()
	var sh: int = loaded.get_height()
	# Border flood-fill magenta removal + interior fringe despill
	var visited := PackedByteArray()
	visited.resize(sw * sh)
	var queue: Array[Vector2i] = []
	for x in range(sw):
		queue.append(Vector2i(x, 0))
		queue.append(Vector2i(x, sh - 1))
	for y in range(1, sh - 1):
		queue.append(Vector2i(0, y))
		queue.append(Vector2i(sw - 1, y))
	var head: int = 0
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		var idx: int = p.y * sw + p.x
		if visited[idx] == 1:
			continue
		visited[idx] = 1
		if _is_magenta_bg(loaded.get_pixel(p.x, p.y)):
			loaded.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
			if p.x > 0 and visited[idx - 1] == 0: queue.append(Vector2i(p.x - 1, p.y))
			if p.x < sw - 1 and visited[idx + 1] == 0: queue.append(Vector2i(p.x + 1, p.y))
			if p.y > 0 and visited[idx - sw] == 0: queue.append(Vector2i(p.x, p.y - 1))
			if p.y < sh - 1 and visited[idx + sw] == 0: queue.append(Vector2i(p.x, p.y + 1))
	# Clean any enclosed pure magenta flecks + edge despill
	for y in range(1, sh - 1):
		for x in range(1, sw - 1):
			var c: Color = loaded.get_pixel(x, y)
			if c.a < 0.05:
				continue
			if c.r > 0.62 and c.b > 0.62 and c.g < 0.34:
				loaded.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var touches_bg: bool = (
				loaded.get_pixel(x - 1, y).a < 0.05 or loaded.get_pixel(x + 1, y).a < 0.05 or
				loaded.get_pixel(x, y - 1).a < 0.05 or loaded.get_pixel(x, y + 1).a < 0.05
			)
			if touches_bg:
				var mag: float = minf(c.r, c.b) - c.g
				if mag > 0.14:
					loaded.set_pixel(x, y, Color(0, 0, 0, 0))
				elif mag > 0.04:
					var luma: float = (c.r + c.g + c.b) * 0.24
					loaded.set_pixel(x, y, Color(luma, luma, luma * 1.04, c.a * 0.85))
	var min_x: int = sw
	var min_y: int = sh
	var max_x: int = 0
	var max_y: int = 0
	for y in range(sh):
		for x in range(sw):
			if loaded.get_pixel(x, y).a > 0.15:
				if x < min_x: min_x = x
				if x > max_x: max_x = x
				if y < min_y: min_y = y
				if y > max_y: max_y = y
	var out_img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	if max_x > min_x and max_y > min_y:
		var cropped: Image = loaded.get_region(Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1))
		cropped.resize(w, h, Image.INTERPOLATE_LANCZOS)
		out_img.blit_rect(cropped, Rect2i(0, 0, w, h), Vector2i.ZERO)
	if is_open:
		# Carve out the arched doorway opening while keeping the gorgeous painted gothic stone archway frame!
		var sx: float = 48.0 / float(maxi(1, w))
		var sy: float = 56.0 / float(maxi(1, h))
		for y in range(h):
			var ly: float = float(y) * sy
			for x in range(w):
				var lx: float = float(x) * sx
				var dx: float = absf(lx - 24.0)
				var arch_top: float = 19.0 - sqrt(maxf(0.0, 14.0 * 14.0 - minf(196.0, dx * dx))) * 0.68
				if dx < 13.5 and ly > arch_top and ly < 53.0:
					if lx >= 11.0 and lx <= 14.0 and ly > arch_top + 3.0:
						# Swung-open door leaf tucked into the left jamb
						var leaf_c := Color("#475569") if is_iron else Color("#6e3619")
						out_img.set_pixel(x, y, leaf_c)
					else:
						out_img.set_pixel(x, y, Color(0, 0, 0, 0))
	return _wrap_with_normal_map(out_img, 2.8)

func _load_carpet_sprite(res_path: String, sz: int) -> CanvasTexture:
	if not FileAccess.file_exists(res_path):
		return _make_carpet_tex(sz)
	var loaded := Image.new()
	if loaded.load(ProjectSettings.globalize_path(res_path)) != OK:
		return _make_carpet_tex(sz)
	loaded.convert(Image.FORMAT_RGBA8)
	loaded.resize(96, 96, Image.INTERPOLATE_LANCZOS)
	var sw: int = loaded.get_width()
	var sh: int = loaded.get_height()
	# Strip magenta flanks & fringe
	for y in range(sh):
		for x in range(sw):
			var c: Color = loaded.get_pixel(x, y)
			if _is_magenta_bg(c):
				loaded.set_pixel(x, y, Color(0, 0, 0, 0))
			elif minf(c.r, c.b) - c.g > 0.14:
				loaded.set_pixel(x, y, Color(0, 0, 0, 0))
	var min_x: int = sw
	var max_x: int = 0
	var min_y: int = sh
	var max_y: int = 0
	for y in range(sh):
		for x in range(sw):
			if loaded.get_pixel(x, y).a > 0.2:
				if x < min_x: min_x = x
				if x > max_x: max_x = x
				if y < min_y: min_y = y
				if y > max_y: max_y = y
	var out_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	if max_x > min_x and max_y > min_y:
		# Crop central vertical band so tiles connect seamlessly vertically along corridors/halls
		var crop_h: int = maxi(16, int(float(max_y - min_y + 1) * 0.80))
		var start_y: int = min_y + int(float(max_y - min_y + 1) * 0.10)
		var cropped: Image = loaded.get_region(Rect2i(min_x, start_y, max_x - min_x + 1, crop_h))
		var pad_x: int = maxi(4, int(round(float(sz) * 0.105)))
		var target_w: int = sz - pad_x * 2
		cropped.resize(target_w, sz, Image.INTERPOLATE_LANCZOS)
		for y in range(sz):
			for x in range(target_w):
				var pc: Color = cropped.get_pixel(x, y)
				if pc.a > 0.15:
					pc = pc.darkened(0.22)
					pc.a = minf(pc.a, 0.86)
					out_img.set_pixel(x + pad_x, y, pc)
	return _wrap_with_normal_map(out_img, 1.8)

func _make_chasm_strata_tex(w: int, h: int) -> Texture2D:
	# Supersampled receding dark basalt strata wall visible along the North edge of an abyssal chasm!
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var sx: float = 48.0 / float(maxi(1, w))
	var sy: float = 38.0 / float(maxi(1, h))
	for y in range(h):
		var ly: float = float(y) * sy
		var ty: float = float(y) / float(maxi(1, h - 1))
		for x in range(w):
			var lx: float = float(x) * sx
			var n: float = sin(lx * 1.9 + ly * 1.3) * 0.25 + cos(lx * 0.8 - ly * 2.1) * 0.25 + 0.5
			var ridge: float = sin(lx * 0.34 + float(int(ly / 11.0)) * 2.1) * 0.5 + 0.5
			var col: Color
			if ly < 3.0:
				# Jagged broken floor stone lip catching overhead dim light
				col = Color("#4a423a").darkened(ly * 0.16 + (n - 0.5) * 0.12)
			elif ly < 14.0:
				# Upper subterranean rock stratum
				col = Color("#1e1b26").lerp(Color("#12101a"), (ly - 3.0) / 11.0).lightened(ridge * 0.08)
				if ly >= 12.8:
					col = Color("#07060c")
			elif ly < 26.0:
				# Deeper recessed basalt shelf
				col = Color("#110e1a").lerp(Color("#070510"), (ly - 14.0) / 12.0).lightened(ridge * 0.05)
				if ly >= 24.8:
					col = Color("#030208")
			else:
				# Abyssal void fading smoothly into chasm_abyss.gdshader
				var haze: float = clampf((1.0 - (ty - 0.68) / 0.32), 0.0, 1.0)
				col = Color(0.025, 0.02, 0.06, haze * 0.85)
			if ly < 26.0:
				col.a = 0.98
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

func _make_arch_lintel_tex(w: int, h: int) -> CanvasTexture:
	# Carved gothic stone archway lintel & keystone framing open doorways (resolution-independent)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cx: float = float(w) * 0.5
	var sx: float = 52.0 / float(maxi(1, w))
	var sy: float = 16.0 / float(maxi(1, h))
	for y in range(h):
		var ly: float = float(y) * sy
		for x in range(w):
			var dx: float = absf(float(x) - cx)
			var ldx: float = dx * sx
			var arch_h: float = 4.0 + pow(dx / maxf(1.0, cx), 1.6) * 11.0
			if ly <= arch_h + 2.0:
				var n: float = sin(ldx * 1.7 + ly * 2.1) * 0.25 + 0.5
				var col := Color("#54493e").lerp(Color("#2b2520"), ly / 16.0).lightened((n - 0.5) * 0.14)
				if ldx < 5.0 and ly < 13.0:
					col = col.lightened(0.16) # Central carved keystone
				if ly < 2.0:
					col = col.lightened(0.22)
				elif absf(ly - arch_h) < 1.5:
					col = Color("#0c0a0d") # Deep underside arch shadow
				img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 2.8)

func _make_medallion_tex(sz: int) -> CanvasTexture:
	# Subtle weathered chiseled-stone & tarnished-bronze architectural floor inlay (blends naturally into flagstones!)
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half: float = float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var r: float = sqrt(dx * dx + dy * dy)
			var oct: float = maxf(maxf(absf(dx), absf(dy)), (absf(dx) + absf(dy)) * 0.7071)
			var ang: float = atan2(dy, dx)
			var col := Color(0, 0, 0, 0)
			if absf(oct - 0.86) < 0.055 or absf(r - 0.56) < 0.042:
				col = Color(0.46, 0.38, 0.26, 0.36) # Muted aged bronze inlay groove
			elif absf(oct - 0.78) < 0.045 or absf(r - 0.62) < 0.03:
				col = Color(0.04, 0.04, 0.06, 0.48) # Dark chiseled stone recess
			elif r < 0.52 and r > 0.16:
				var spoke: float = absf(sin(ang * 4.0))
				if spoke < 0.075:
					col = Color(0.36, 0.30, 0.22, 0.24)
			elif r <= 0.14:
				col = Color(0.56, 0.46, 0.28, 0.40)
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 1.8)

func _make_rubble_tex(sz: int) -> Texture2D:
	# Grounded, weathered angular granite chips matching dark dungeon cobblestones with soft ambient contact shadow!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var pebbles: Array = [
		[Vector2(9.5, 12.5), Vector2(4.4, 3.2), 0.35],
		[Vector2(18.5, 15.5), Vector2(3.8, 2.8), -0.42],
		[Vector2(14.0, 20.0), Vector2(3.2, 2.4), 0.18],
		[Vector2(20.5, 9.0), Vector2(2.6, 2.1), -0.60],
		[Vector2(7.5, 19.5), Vector2(2.3, 1.9), 0.50],
	]
	for y in range(sz):
		for x in range(sz):
			var n: float = float(((x * 31 + y * 59) ^ (x * 17)) % 19) / 19.0
			var hit_stone: bool = false
			var in_shadow: bool = false
			for pb in pebbles:
				var ctr: Vector2 = pb[0]
				var rad: Vector2 = pb[1]
				var ang: float = float(pb[2])
				var ca: float = cos(ang)
				var sa: float = sin(ang)
				var rel := Vector2(float(x) - ctr.x, float(y) - ctr.y)
				var rx: float = (rel.x * ca - rel.y * sa) / rad.x
				var ry: float = (rel.x * sa + rel.y * ca) / rad.y
				# Faceted diamond/octagon chip shape (angular fractured rock, never smooth round cookies!)
				var d: float = maxf(sqrt(rx * rx + ry * ry) * 0.78, (absf(rx) + absf(ry)) * 0.68) + (n - 0.5) * 0.16
				if d < 0.94:
					var shade: float = clampf(0.42 - rx * 0.30 - ry * 0.34, 0.0, 1.0)
					var col := Color("#1e1b18").lerp(Color("#544c43"), shade)
					if d > 0.78:
						col = col.darkened(0.42)
					col.a = 0.92
					img.set_pixel(x, y, col)
					hit_stone = true
					break
				# Soft contact shadow tucked 1.5px below-right of each chip
				var srel := Vector2(float(x) - (ctr.x + 1.4), float(y) - (ctr.y + 1.6))
				var srx: float = (srel.x * ca - srel.y * sa) / (rad.x * 1.12)
				var sry: float = (srel.x * sa + srel.y * ca) / (rad.y * 1.12)
				if sqrt(srx * srx + sry * sry) < 0.95:
					in_shadow = true
			if not hit_stone and in_shadow:
				img.set_pixel(x, y, Color(0.02, 0.02, 0.03, 0.36))
	return ImageTexture.create_from_image(img)

func _make_splinter_tex(sz: int) -> Texture2D:
	# Subtle dark charred oak & ash splinters left permanently after burning or smashing a wooden door!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var fx: float = float(x) - 14.0
			var fy: float = float(y) - 14.0
			var s1: bool = absf(fx * 0.36 + fy * 0.93) < 1.3 and absf(fx * 0.93 - fy * 0.36) < 9.5
			var s2: bool = absf(fx * 0.85 - fy * 0.52 - 3.5) < 1.1 and absf(fx * 0.52 + fy * 0.85) < 8.0
			var s3: bool = absf(fx * 0.15 - fy * 0.98 + 4.5) < 1.0 and absf(fx * 0.98 + fy * 0.15) < 6.5
			if s1 or s2 or s3:
				var char_t: float = clampf(sqrt(fx * fx + fy * fy) / 11.0, 0.0, 1.0)
				var col := Color("#2a1a12").lerp(Color("#0d0908"), char_t * 0.80)
				col.a = 0.82
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

func _make_bootprint_tex(sz: int) -> Texture2D:
	# Subtle damp sole & heel bootprint stamped onto dry stone after wading through water!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) - float(sz) * 0.5) / (float(sz) * 0.5)
			var ny: float = (float(y) - float(sz) * 0.5) / (float(sz) * 0.5)
			var sole: float = Vector2(nx * 1.45, (ny + 0.25) * 1.55).length()
			var heel: float = Vector2(nx * 1.65, (ny - 0.42) * 2.1).length()
			if sole < 0.72 or heel < 0.58:
				img.set_pixel(x, y, Color(0.06, 0.18, 0.28, 0.52))
	return ImageTexture.create_from_image(img)

func _load_wall_top_crumbled(res_path: String, w: int, h: int, normal_strength: float) -> CanvasTexture:
	# Organic eroded stone masonry roof cap with dark fracture seams & chipped rocky silhouette (breaks ruler-straight wall frames!)
	var img: Image = null
	if FileAccess.file_exists(res_path):
		var loaded := Image.new()
		if loaded.load(ProjectSettings.globalize_path(res_path)) == OK:
			loaded.convert(Image.FORMAT_RGBA8)
			var crop_h: int = int(loaded.get_height() * 0.54)
			var top_band: Image = loaded.get_region(Rect2i(0, 0, loaded.get_width(), crop_h))
			top_band.resize(w, h, Image.INTERPOLATE_LANCZOS)
			img = top_band
	if img == null:
		img = _make_procedural_stone(w, true)
	var sx: float = 48.0 / float(maxi(1, w))
	var sy: float = 48.0 / float(maxi(1, h))
	for y in range(h):
		var ly: float = float(y) * sy
		for x in range(w):
			var lx: float = float(x) * sx
			var n: float = sin(lx * 1.4 + ly * 1.9) * 0.25 + cos(lx * 0.9 - ly * 1.2) * 0.25 + 0.5
			var c: Color = img.get_pixel(x, y).darkened(0.24 + (n - 0.5) * 0.10)
			# Branching dark masonry fractures across the ancient wall crown
			var crack_a: bool = absf((lx - 19.0) - sin(ly * 0.24) * 5.0) <= 0.95 and ly > 6.0 and ly < 43.0
			var crack_b: bool = absf((ly - 26.0) - cos(lx * 0.28) * 4.0) <= 0.95 and lx > 8.0 and lx < 40.0
			if crack_a or crack_b:
				c = c.darkened(0.68)
			elif n > 0.78 and (sin(lx * 0.7 + ly * 1.1) > 0.45):
				# Subtle dry subterranean lichen/moss speck along eroded masonry
				c = c.lerp(Color("#26331e"), 0.42)
			# Ragged dark outer cornice crumble along the top edge facing void
			var edge_noise: float = sin(lx * 0.46) * 2.2 + cos(lx * 0.93) * 1.4 + 3.0
			if ly < edge_noise:
				c = Color(0.02, 0.02, 0.03, 0.0)
			elif ly < edge_noise + 1.2:
				c = c.darkened(0.42)
			img.set_pixel(x, y, c)
	return _wrap_with_normal_map(img, normal_strength)

func _load_wall_hazard_tex(res_path: String, w: int, h: int, kind: String) -> CanvasTexture:
	# Real wall_stone.jpg masonry embedded with an arched Aqueduct Water Grate, riveted Foundry Oil Pipe, or Ruptured Cavity!
	var img: Image = null
	if FileAccess.file_exists(res_path):
		var loaded := Image.new()
		if loaded.load(ProjectSettings.globalize_path(res_path)) == OK:
			loaded.convert(Image.FORMAT_RGBA8)
			loaded.resize(w, h, Image.INTERPOLATE_LANCZOS)
			for py in range(h):
				var boost: float = 0.04 if py < int(h * 0.38) else -0.14
				for px in range(w):
					var wc: Color = loaded.get_pixel(px, py)
					wc = wc.lightened(boost) if boost >= 0.0 else wc.darkened(-boost)
					loaded.set_pixel(px, py, wc)
			img = loaded
	if img == null:
		img = _make_procedural_stone(w, true)
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)

	var sx: float = 48.0 / float(maxi(1, w))
	var sy: float = 62.0 / float(maxi(1, h))
	var cx: float = 24.0
	for y in range(h):
		var ly: float = float(y) * sy
		for x in range(w):
			var lx: float = float(x) * sx
			var col: Color = img.get_pixel(x, y)
			var n: float = sin(lx * 1.6 + ly * 1.3) * 0.25 + 0.5
			if kind == "WATER_GRATE":
				var dx: float = absf(lx - cx)
				var arch_y: float = 34.0 - sqrt(maxf(0.0, 100.0 - minf(100.0, dx * dx))) * 0.85
				var in_hole: bool = (dx < 10.0 and ly >= arch_y and ly <= 50.0)
				var in_ring: bool = (dx < 13.0 and ly >= arch_y - 3.0 and ly <= 53.0)
				if in_hole:
					var depth_t: float = clampf((ly - arch_y) / 24.0, 0.0, 1.0)
					col = Color("#06131c").lerp(Color("#124e66"), depth_t * 0.82)
					if ly >= 46.0 and ly <= 49.0:
						col = Color("#2899b8").lerp(Color("#93e5f7"), clampf(sin(lx * 0.7) * 0.35 + 0.45, 0.0, 1.0))
					var is_bar: bool = (absf(lx - 18.0) <= 0.65 or absf(lx - 22.0) <= 0.65 or absf(lx - 26.0) <= 0.65 or absf(lx - 30.0) <= 0.65 or absf(ly - 40.0) <= 0.85)
					if is_bar:
						col = Color("#334155").lightened(0.16 if (int(lx) % 4 == 2) else -0.18)
				elif in_ring:
					col = col.darkened(0.32 if ly < arch_y else 0.18)
					if dx > 11.2 or ly >= 52.0:
						col = col.darkened(0.45)
				elif ly > 50.0 and dx < 12.5:
					var drip: float = sin(lx * 0.85) * 0.5 + 0.5
					if drip > 0.30:
						col = col.darkened(0.38).lerp(Color("#145369"), 0.44)
			elif kind == "OIL_PIPE":
				var d: float = Vector2(lx - cx, ly - 39.0).length()
				if d < 6.4:
					col = Color("#050406")
					if ly >= 41.0 and d < 5.6:
						col = Color("#1b1326").lerp(Color("#58397a"), clampf((ly - 40.0) * 0.25, 0.0, 0.7))
				elif d < 10.6:
					var ang: float = atan2(ly - 39.0, lx - cx)
					var shade: float = clampf(0.5 - cos(ang) * 0.3 - sin(ang) * 0.35, 0.0, 1.0)
					col = Color("#242a34").lerp(Color("#5c6778"), shade)
					if d > 9.4 or d < 7.2:
						col = col.darkened(0.42)
					if absf(d - 8.4) < 1.0 and absf(sin(ang * 3.0)) > 0.92:
						col = Color("#9a5b32")
				elif ly >= 44.0 and absf(lx - cx) < 7.5 + sin(ly * 0.35) * 2.0:
					var sheen: float = sin(lx * 0.55 + ly * 0.25) * 0.5 + 0.5
					var oil_c := Color("#0a080d").lerp(Color("#3a234d"), sheen * 0.45)
					if absf(lx - (cx - 2.0)) < 1.3 and ly < 56.0:
						oil_c = oil_c.lerp(Color("#a87b32"), 0.38)
					col = col.lerp(oil_c, 0.86)
			else:
				var ang: float = atan2(ly - 40.0, lx - cx)
				var jag: float = sin(ang * 5.0 + 0.7) * 2.1 + cos(ang * 8.0) * 1.3
				var d: float = Vector2(lx - cx, ly - 40.0).length() + jag
				if d < 10.5:
					col = Color("#050608").lerp(Color("#141922"), clampf(d / 12.0, 0.0, 1.0))
					if ly < 38.0 and (absf(lx - 19.0) <= 0.75 or absf(lx - 29.0) <= 0.75):
						col = Color("#475569")
				elif d < 14.5:
					col = col.darkened(0.45 + n * 0.18)
				else:
					var ray_f: float = absf(sin(ang * 3.5 + 0.4))
					if ray_f < 0.09 and d < 22.0:
						col = Color("#0b0a0c")
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 3.2)

func _make_weak_ledge_tex(w: int, h: int) -> Texture2D:
	# Organic supersampled ashlar stress fractures + subtle chipped-stone bevels + scattered cliff-edge pebbles (blends seamlessly into 96px flagstones!)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var sx: float = 48.0 / float(maxi(1, w))
	var sy: float = 48.0 / float(maxi(1, h))
	var main_fault: Array = [
		[Vector2(2.0, 38.0), Vector2(12.0, 35.0)],
		[Vector2(12.0, 35.0), Vector2(22.0, 40.0)],
		[Vector2(22.0, 40.0), Vector2(32.0, 34.0)],
		[Vector2(32.0, 34.0), Vector2(41.0, 39.0)],
		[Vector2(41.0, 39.0), Vector2(46.0, 36.0)],
	]
	var branches: Array = [
		[Vector2(12.0, 35.0), Vector2(15.5, 25.0)],
		[Vector2(15.5, 25.0), Vector2(11.0, 16.0)],
		[Vector2(22.0, 40.0), Vector2(25.0, 46.5)],
		[Vector2(32.0, 34.0), Vector2(29.0, 22.0)],
		[Vector2(29.0, 22.0), Vector2(35.0, 16.0)],
		[Vector2(32.0, 34.0), Vector2(35.5, 45.5)],
		[Vector2(41.0, 39.0), Vector2(43.0, 28.0)],
	]
	var pebbles: Array = [
		[Vector2(9.0, 41.0), 1.6],
		[Vector2(18.0, 35.5), 1.3],
		[Vector2(28.5, 41.5), 1.8],
		[Vector2(37.5, 36.5), 1.4],
	]
	for y in range(h):
		var ly: float = float(y) * sy
		for x in range(w):
			var lx: float = float(x) * sx
			var pt := Vector2(lx, ly)
			var d_main: float = 999.0
			for s in main_fault:
				d_main = minf(d_main, _dist_to_segment(pt, s[0], s[1]))
			var d_br: float = 999.0
			for s2 in branches:
				d_br = minf(d_br, _dist_to_segment(pt, s2[0], s2[1]))
			var d_all: float = minf(d_main, d_br)
			var core_w: float = 1.25 if d_main <= d_br else 0.85
			if d_all < core_w:
				var a: float = smoothstep(core_w, core_w * 0.20, d_all) * 0.94
				img.set_pixel(x, y, Color(0.02, 0.02, 0.03, a))
			elif d_all < core_w + 1.85:
				# Crisp pale-ochre broken ashlar lip highlight so collapsible Weak Ledges read immediately!
				var pt_up := Vector2(lx, ly + 1.35)
				var d_up: float = 999.0
				for s3 in main_fault:
					d_up = minf(d_up, _dist_to_segment(pt_up, s3[0], s3[1]))
				var edge_f: float = smoothstep(core_w + 1.85, core_w, d_all)
				if d_up < core_w + 0.35:
					img.set_pixel(x, y, Color(0.92, 0.82, 0.64, 0.72 * edge_f))
				else:
					img.set_pixel(x, y, Color(0.04, 0.035, 0.035, 0.42 * edge_f))
			else:
				var hit_peb: bool = false
				for pb in pebbles:
					var pd: float = pt.distance_to(pb[0])
					if pd < float(pb[1]):
						var sh: float = clampf(1.0 - pd / float(pb[1]), 0.2, 1.0)
						img.set_pixel(x, y, Color(0.42 * sh + 0.14, 0.38 * sh + 0.12, 0.32 * sh + 0.10, 0.72))
						hit_peb = true
						break
				if not hit_peb and ly >= 37.5 and lx >= 3.0 and lx <= 45.0:
					var sag_t: float = clampf((ly - 37.5) / 10.5, 0.0, 1.0)
					img.set_pixel(x, y, Color(0.03, 0.025, 0.03, 0.09 + sag_t * 0.14))
	return ImageTexture.create_from_image(img)

func _make_pressure_plate_tex(sz: int) -> CanvasTexture:
	# Ancient weathered sunken carved-stone pressure plate with recessed seam & tarnished bronze corner pins!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var s: float = 48.0 / float(maxi(1, sz))
	for y in range(sz):
		var ly: float = float(y) * s
		for x in range(sz):
			var lx: float = float(x) * s
			var dx: float = absf(lx - 24.0)
			var dy: float = absf(ly - 24.0)
			var box_d: float = maxf(dx, dy)
			if box_d > 19.0:
				continue
			var n: float = sin(lx * 1.7 + ly * 1.4) * 0.25 + 0.5
			var col: Color
			if box_d > 16.5:
				col = Color(0.03, 0.03, 0.04, 0.92)
			elif box_d > 15.0:
				col = Color("#7d6e5a") if (ly < 24.0 or lx < 24.0) else Color("#2f2820")
			else:
				col = Color("#574d40").lightened((n - 0.5) * 0.16)
				var r: float = sqrt(dx * dx + dy * dy)
				if absf(r - 9.2) < 1.25:
					col = Color("#8f6b36").lightened((n - 0.5) * 0.14)
				elif absf(r - 10.6) < 0.85:
					col = Color("#1c1712")
				elif (dx < 1.1 or dy < 1.1) and r > 3.5 and r < 14.0:
					col = col.darkened(0.35)
				elif r < 3.4:
					col = Color("#a87e3c")
				if absf(dx - 12.0) < 1.6 and absf(dy - 12.0) < 1.6:
					col = Color("#946e38")
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 2.8)

func _make_cliff_moss_tex(w: int, h: int) -> Texture2D:
	# Supersampled asymmetric ragged subterranean moss clumps & dark hanging roots
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var sx: float = 48.0 / float(maxi(1, w))
	var sy: float = 36.0 / float(maxi(1, h))
	var clumps: Array = [
		[11.0, 9.5, 13.0],
		[35.0, 8.5, 11.0],
	]
	for x in range(w):
		var fx: float = float(x) * sx
		var cover: float = 0.0
		var max_drop: float = 0.0
		for cl in clumps:
			var dx: float = absf(fx - float(cl[0])) / float(cl[1])
			if dx < 1.0:
				var arch: float = 1.0 - dx * dx
				cover = maxf(cover, arch)
				max_drop = maxf(max_drop, float(cl[2]) * arch)
		var top_y: float = 3.5 + (1.0 - cover) * 4.5 + sin(fx * 0.72) * 1.4
		var bot_y: float = top_y + max_drop + sin(fx * 0.55 + 0.9) * 2.6 + cos(fx * 1.1) * 1.5
		var is_root_col: bool = (absf(fx - 10.0) <= 0.65 or absf(fx - 15.0) <= 0.65 or absf(fx - 34.0) <= 0.65)
		var root_end: float = bot_y + 7.0 + sin(fx * 0.8) * 3.5
		for y in range(h):
			var fy: float = float(y) * sy
			var n: float = sin(fx * 1.8 + fy * 1.5) * 0.25 + cos(fx * 1.1 - fy * 1.9) * 0.25 + 0.5
			if cover > 0.08 and fy >= top_y and fy <= bot_y:
				var span: float = maxf(1.0, bot_y - top_y)
				var v_t: float = clampf((fy - top_y) / span, 0.0, 1.0)
				if (v_t > 0.74 or v_t < 0.14) and n < 0.36:
					continue
				var col := Color("#263820").lerp(Color("#0e180d"), v_t * 0.75 + (1.0 - n) * 0.25)
				var edge_a: float = clampf(cover * 1.35, 0.0, 1.0) * (1.0 - v_t * 0.32)
				col.a = clampf(edge_a * 0.84, 0.22, 0.84)
				img.set_pixel(x, y, col)
			elif is_root_col and fy > bot_y - 2.0 and fy < root_end:
				var rx_off: int = int(sin(fy * 0.45) * 1.6 / sx)
				var px: int = clampi(x + rx_off, 0, w - 1)
				var root_c := Color("#231b13").darkened((fy / maxf(1.0, root_end)) * 0.45)
				root_c.a = 0.64
				img.set_pixel(px, y, root_c)
	return ImageTexture.create_from_image(img)

func _make_bones_decal_tex(sz: int) -> Texture2D:
	# Weathered ancient adventurer bones & rusted sword shard (diegetic floor warning near traps & ambush chasms!)
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var fx: float = float(x)
			var fy: float = float(y)
			var col := Color(0, 0, 0, 0)
			# Small weathered cranium (top-left cluster)
			var skull_d: float = Vector2((fx - 10.5) * 1.05, (fy - 11.5) * 0.92).length()
			if skull_d < 4.6:
				var sh: float = clampf(1.0 - skull_d / 5.5, 0.25, 1.0)
				col = Color("#6e6556").lerp(Color("#b8ae99"), sh)
				# Hollow dark eye sockets
				if Vector2(fx - 9.2, fy - 12.0).length() < 1.15 or Vector2(fx - 12.1, fy - 12.2).length() < 1.15:
					col = Color("#14110f")
				elif skull_d > 3.9:
					col = Color("#1c1814")
			else:
				# Two crossed femur/rib bone shafts
				var b1: bool = absf((fx - 20.0) * 0.62 + (fy - 18.0) * 0.78) < 1.25 and absf((fx - 20.0) * 0.78 - (fy - 18.0) * 0.62) < 6.8
				var b2: bool = absf((fx - 18.0) * 0.85 - (fy - 23.0) * 0.52) < 1.05 and absf((fx - 18.0) * 0.52 + (fy - 23.0) * 0.85) < 5.5
				# Broken rusted iron blade fragment beside the bones
				var blade: bool = absf((fx - 24.5) * 0.30 - (fy - 10.5) * 0.95) < 1.35 and absf((fx - 24.5) * 0.95 + (fy - 10.5) * 0.30) < 5.2
				if b1 or b2:
					col = Color("#9c927f") if ((x + y) % 3 != 0) else Color("#6e6556")
				elif blade:
					col = Color("#5e4334") if ((x + y) % 2 == 0) else Color("#3c3b42")
			if col.a > 0.0:
				col.a = 0.86
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)

func _make_bridge_plank_tex(sz: int, span_ew: bool) -> CanvasTexture:
	# Supersampled 96x96 normal-mapped weathered oak timber bridge deck with wood grain, forged-iron straps, domed rivets & rope lashings!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var s: float = 96.0 / float(maxi(1, sz))
	for y in range(sz):
		for x in range(sz):
			var u: float = (float(x) if span_ew else float(y)) * s # Along bridge span (0..96)
			var v: float = (float(y) if span_ew else float(x)) * s # Across bridge width (0..96)
			var col := Color(0.0, 0.0, 0.0, 0.0)
			# Heavy side stringer rails with iron bracket studs & hemp lashings
			var in_top_rail: bool = (v >= 3.0 and v <= 15.0)
			var in_bot_rail: bool = (v >= 81.0 and v <= 93.0)
			if in_top_rail or in_bot_rail:
				var rv: float = (v - 3.0) / 12.0 if in_top_rail else (v - 81.0) / 12.0
				var grain: float = sin(u * 0.35 + sin(v * 0.9) * 1.4) * 0.5 + 0.5
				col = Color("#3e2414").lerp(Color("#5d381e"), grain * 0.55 + (1.0 - rv) * 0.35)
				if rv < 0.18:
					col = col.lightened(0.22) # Lit top beam bevel
				elif rv > 0.84:
					col = col.darkened(0.42) # Underside beam shadow
				# Twisted hemp rope lashing bands wrapping the side rail every 24px
				var rope_mod: float = fmod(u + 4.0, 24.0)
				if rope_mod < 5.5:
					var r_tw: float = sin((u + v) * 1.4) * 0.5 + 0.5
					col = Color("#8f7146").lerp(Color("#594326"), 1.0 - r_tw)
				col.a = 1.0
			elif v > 13.0 and v < 83.0:
				# 5 heavy weathered oak deck planks spanning across the stringers with dark gaps showing abyss beneath!
				var plank_w: float = 19.2
				var plank_idx: int = int(u / plank_w)
				var pu: float = fmod(u, plank_w)
				if pu >= 1.5 and pu <= plank_w - 1.5:
					var plank_seed: float = float((plank_idx * 17 + 7) % 11) * 0.14
					var wood_fiber: float = sin(v * 0.28 + plank_seed * 6.0 + sin(pu * 0.75) * 1.2) * 0.5 + 0.5
					var micro: float = sin(v * 1.4 + pu * 1.9 + plank_seed * 11.0) * 0.14
					var tone_shift: float = 0.08 if (plank_idx % 2 == 0) else -0.06
					col = Color("#5b371e").lerp(Color("#87562e"), clampf(wood_fiber * 0.65 + 0.22 + tone_shift + micro, 0.0, 1.0))
					# Directional bevel on plank edges (light from top-left, crisp recessed plank gap)
					if pu < 3.2:
						col = col.lightened(0.18)
					elif pu > plank_w - 3.0:
						col = col.darkened(0.36)
					# Subtle worn foot-traffic center sheen + damp darkened outer plank ends
					var center_wear: float = 1.0 - clampf(absf(v - 48.0) / 34.0, 0.0, 1.0)
					col = col.lightened(center_wear * 0.08)
					if v < 19.0 or v > 77.0:
						col = col.darkened(0.24)
					# Hand-forged wrought-iron tie-straps & domed rivets near plank ends
					var on_strap: bool = (absf(v - 20.0) < 3.2 or absf(v - 76.0) < 3.2)
					if on_strap:
						col = Color("#272e3a").lerp(Color("#4c5666"), 0.55 if (v < 20.0 or v < 76.0) else 0.22)
						var riv_d: float = Vector2(pu - plank_w * 0.5, (v - 20.0) if v < 48.0 else (v - 76.0)).length()
						if riv_d < 2.1:
							col = Color("#94a3b8") if riv_d < 1.1 else Color("#181e28")
					col.a = 1.0
				else:
					# Soft shadow right beside the narrow abyssal plank gap
					col = Color(0.01, 0.01, 0.02, 0.25)
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 3.2)

func _make_soft_shadow_tex(w: int, h: int) -> Texture2D:
	# Silky dual-layer elliptical contact shadow (tight dark foot umbra + feathered atmospheric penumbra!)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var hw: float = float(w) * 0.5
	var hh: float = float(h) * 0.5
	for y in range(h):
		var ny: float = (float(y) + 0.5 - hh) / hh
		for x in range(w):
			var nx: float = (float(x) + 0.5 - hw) / hw
			var r: float = sqrt(nx * nx + ny * ny)
			if r >= 1.0:
				continue
			var umbra: float = smoothstep(0.62, 0.14, r) * 0.44
			var penumbra: float = pow(1.0 - r, 2.0) * 0.34
			var a: float = clampf(umbra + penumbra, 0.0, 0.72)
			img.set_pixel(x, y, Color(0.01, 0.012, 0.025, a))
	return ImageTexture.create_from_image(img)

func _load_wall_portcullis_tex(res_path: String, w: int, h: int) -> CanvasTexture:
	# Supersampled 96x124 gothic stone archway with wrought-iron portcullis bars peering into a receding outer corridor!
	var img: Image = null
	if FileAccess.file_exists(res_path):
		var loaded := Image.new()
		if loaded.load(ProjectSettings.globalize_path(res_path)) == OK:
			loaded.convert(Image.FORMAT_RGBA8)
			loaded.resize(w, h, Image.INTERPOLATE_LANCZOS)
			for py in range(h):
				var boost: float = 0.04 if py < int(h * 0.38) else -0.14
				for px in range(w):
					var wc: Color = loaded.get_pixel(px, py)
					wc = wc.lightened(boost) if boost >= 0.0 else wc.darkened(-boost)
					loaded.set_pixel(px, py, wc)
			img = loaded
	if img == null:
		img = _make_procedural_stone(w, true)
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)

	var sx: float = 48.0 / float(maxi(1, w))
	var sy: float = 62.0 / float(maxi(1, h))
	var cx: float = 24.0
	for y in range(h):
		var ly: float = float(y) * sy
		for x in range(w):
			var lx: float = float(x) * sx
			var dx: float = absf(lx - cx)
			var col: Color = img.get_pixel(x, y)
			var arch_y: float = 28.0 - sqrt(maxf(0.0, 196.0 - minf(196.0, dx * dx))) * 0.76
			var in_arch: bool = (dx < 14.2 and ly >= arch_y and ly <= 60.5)
			var in_jamb: bool = (dx < 17.8 and ly >= arch_y - 3.6 and ly <= 61.5)
			if in_arch:
				# Deep receding unwalkable corridor perspective behind the bars (subtle stepped floor & side walls!)
				var depth_t: float = clampf((ly - arch_y) / 34.0, 0.0, 1.0)
				var hall_col := Color("#04060b").lerp(Color("#121a28"), depth_t * 0.65)
				if ly > 44.0 and dx < (4.5 + (ly - 44.0) * 0.52):
					hall_col = hall_col.lightened(0.08 + (ly - 44.0) * 0.008) # Distant hall floor
				elif dx > 9.5:
					hall_col = hall_col.darkened(0.28)
				col = hall_col
				# Heavy wrought-iron vertical portcullis spears + riveted horizontal crossbars
				var bar_dist: float = minf(minf(absf(lx - 14.0), absf(lx - 19.0)), minf(absf(lx - 24.0), minf(absf(lx - 29.0), absf(lx - 34.0))))
				var is_vbar: bool = (bar_dist <= 1.05 and ly <= 57.5)
				var is_spike: bool = (ly > 57.5 and ly <= 60.2 and bar_dist <= (1.05 * (60.2 - ly) / 2.7))
				var is_hbar: bool = (absf(ly - 30.0) <= 1.25 or absf(ly - 44.0) <= 1.25 or absf(ly - 55.0) <= 1.15)
				if is_vbar or is_spike or is_hbar:
					var metal := Color("#1e2531").lerp(Color("#546275"), 0.55 if (bar_dist < 0.45 or absf(ly - 29.3) < 0.55 or absf(ly - 43.3) < 0.55) else 0.15)
					if is_vbar and is_hbar:
						metal = Color("#6e7e94") # Forged iron cross-rivet highlight
					col = metal
			elif in_jamb:
				# Carved voussoir arch frame stones & keystone
				var v_ang: float = atan2(ly - 28.0, lx - cx)
				col = col.lightened(0.14 if (int(absf(v_ang) * 5.0) % 2 == 0 and ly < 32.0) else -0.18)
				if dx < 15.2 or dx > 16.8 or ly < arch_y - 2.4:
					col = col.darkened(0.42)
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 3.2)

func _make_entry_stairs_tex(sz: int) -> CanvasTexture:
	# Supersampled 96x96 ascending carved stone arrival gatehouse stairs with warm overhead rim & iron-studded curbs!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var s: float = 96.0 / float(maxi(1, sz))
	var step_h: float = 15.5
	for y in range(sz):
		var ly: float = float(y) * s
		var ty: float = clampf(ly / 96.0, 0.0, 1.0)
		var step_i: int = int(ly / step_h)
		var local_y: float = fmod(ly, step_h)
		for x in range(sz):
			var lx: float = float(x) * s
			var grain: float = sin(lx * 0.9 + ly * 1.1) * 0.12 + cos(lx * 0.4 - ly * 0.7) * 0.08
			var col: Color
			if lx < 12.0 or lx > 84.0:
				# Heavy carved limestone side parapets with forged iron corner bolts
				var side_d: float = lx if lx < 12.0 else (96.0 - lx)
				col = Color("#4a4138").lerp(Color("#2d2621"), ty * 0.45)
				if side_d < 3.0 or side_d > 9.5:
					col = col.darkened(0.38)
				elif side_d >= 3.0 and side_d <= 5.5:
					col = col.lightened(0.18)
				if absf(fmod(ly + 8.0, 28.0) - 14.0) < 2.5 and absf(side_d - 6.0) < 2.5:
					col = Color("#64748b") # Iron parapet stud
			else:
				# Ascending treads: warm upper daylight rim at top (y=0) descending into dungeon floor (y=96)
				var base := Color("#9c8666").lerp(Color("#473d33"), ty * 0.78)
				col = base
				if local_y < 2.4:
					col = base.lightened(0.28 * (1.0 - ty * 0.35)) # Lit carved step nosing
				elif local_y >= step_h - 3.6:
					col = base.darkened(0.52) # Crisp recessed tread shadow
				var joint_x: float = fmod(lx + float(step_i * 19), 26.0)
				if joint_x < 1.6 and local_y > 2.4 and local_y < step_h - 3.6:
					col = col.darkened(0.28)
				# Subtle worn center runner strip along steps
				var center_w: float = 1.0 - clampf(absf(lx - 48.0) / 28.0, 0.0, 1.0)
				col = col.lightened(center_w * 0.09)
				if ly < 16.0:
					# Warm upper-world arrival rim light streaming down top steps!
					col = col.lerp(Color("#fde68a"), (1.0 - ly / 16.0) * 0.24)
			col = Color(clampf(col.r + grain * 0.06, 0.0, 1.0), clampf(col.g + grain * 0.05, 0.0, 1.0), clampf(col.b + grain * 0.04, 0.0, 1.0), 1.0)
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 3.0)

func _make_floor_grate_tex(sz: int) -> CanvasTexture:
	# Supersampled 96x96 recessed forged-iron aqueduct/foundry drainage grate set in a chiseled stone collar!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var s: float = 96.0 / float(maxi(1, sz))
	for y in range(sz):
		var ly: float = float(y) * s
		for x in range(sz):
			var lx: float = float(x) * s
			var dx: float = absf(lx - 48.0)
			var dy: float = absf(ly - 48.0)
			var box: float = maxf(dx, dy)
			if box > 37.0:
				continue
			var n: float = sin(lx * 0.7 + ly * 0.9) * 0.5 + 0.5
			var col := Color(0, 0, 0, 0)
			if box > 31.0:
				# Chiseled outer stone curb collar with soft edge feather
				var curb_t: float = clampf((37.0 - box) / 6.0, 0.0, 1.0)
				col = Color("#4a4642").lerp(Color("#292726"), (1.0 - curb_t) * 0.55)
				if ly < 48.0 or lx < 48.0:
					col = col.lightened(0.10)
				col.a = smoothstep(37.0, 34.5, box)
			elif box > 27.5:
				# Forged dark-iron recessed flange with corner rivets
				col = Color("#242b36").lightened((n - 0.5) * 0.14)
				if absf(dx - 29.0) < 2.2 and absf(dy - 29.0) < 2.2:
					col = Color("#7d8b9e")
			else:
				# Deep dark subterranean drainage pit visible between iron grate bars
				var pit_d: float = clampf((dx * dx + dy * dy) / 900.0, 0.0, 1.0)
				col = Color("#04060b").lerp(Color("#0c141d"), pit_d * 0.6)
				var vbar: bool = (absf(fmod(lx - 21.0 + 96.0, 10.8) - 5.4) < 1.8)
				var hbar: bool = (absf(ly - 35.0) < 2.0 or absf(ly - 61.0) < 2.0)
				if vbar or hbar:
					col = Color("#2d3645").lerp(Color("#5b697c"), 0.55 if (vbar and hbar) else (0.35 if n > 0.5 else 0.12))
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 2.8)

func _make_decor_crate_tex(sz: int) -> CanvasTexture:
	# Supersampled 96x96 non-blocking corner oak supply crates & rope coil with soft feathered alpha edge!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var s: float = 96.0 / float(maxi(1, sz))
	for y in range(sz):
		var ly: float = float(y) * s
		for x in range(sz):
			var lx: float = float(x) * s
			var n: float = sin(lx * 0.8 + ly * 0.5) * 0.5 + 0.5
			var col := Color(0, 0, 0, 0)
			# Large rear oak crate (x: 16..62, y: 20..68)
			if lx >= 16.0 and lx <= 62.0 and ly >= 20.0 and ly <= 68.0:
				var top_face: bool = (ly < 36.0)
				col = Color("#6e4626").lerp(Color("#472b16"), 0.25 if top_face else 0.58)
				col = col.lightened((n - 0.5) * 0.12)
				# Crate wood frame border + diagonal brace
				var on_frame: bool = (lx < 21.0 or lx > 57.0 or ly < 25.0 or ly > 63.0 or absf(ly - 36.0) < 2.2)
				var on_diag: bool = (not top_face and absf((lx - 39.0) - (ly - 52.0) * 1.1) < 2.8)
				if on_frame or on_diag:
					col = col.lightened(0.14 if top_face else -0.06)
				if lx < 18.0 or lx > 60.0 or ly < 22.0 or ly > 66.0:
					col = Color("#18100a")
				# Corner iron brackets
				if (lx < 23.0 or lx > 55.0) and (ly < 27.0 or ly > 61.0):
					col = Color("#3a4454")
			# Smaller offset front crate (x: 46..80, y: 44..78)
			if lx >= 46.0 and lx <= 80.0 and ly >= 44.0 and ly <= 78.0:
				var top2: bool = (ly < 56.0)
				col = Color("#7c502b").lerp(Color("#4e3119"), 0.20 if top2 else 0.52)
				if lx < 49.5 or lx > 76.5 or ly < 47.5 or ly > 74.5 or absf(ly - 56.0) < 1.8:
					col = col.lightened(0.12 if top2 else -0.08)
				if lx < 47.5 or lx > 78.5 or ly < 45.5 or ly > 76.5:
					col = Color("#160e09")
			# Coiled hemp rope resting on rear crate top (ctr 35, 28)
			var rd: float = Vector2(lx - 35.0, (ly - 28.0) * 1.35).length()
			if rd > 4.0 and rd < 10.5:
				var tw: float = sin(atan2(ly - 28.0, lx - 35.0) * 10.0) * 0.5 + 0.5
				col = Color("#9b7d4c").lerp(Color("#634c2b"), 1.0 - tw)
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 2.6)

func _make_decor_rack_tex(sz: int) -> CanvasTexture:
	# Supersampled 96x96 barracks hardwood & iron weapon rack holding upright spears, halberds & heater shield!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var s: float = 96.0 / float(maxi(1, sz))
	for y in range(sz):
		var ly: float = float(y) * s
		for x in range(sz):
			var lx: float = float(x) * s
			var col := Color(0, 0, 0, 0)
			# Timber stand uprights + cross-rails
			var is_post: bool = ((absf(lx - 20.0) < 3.6 or absf(lx - 76.0) < 3.6) and ly >= 26.0 and ly <= 78.0)
			var is_rail: bool = (lx >= 17.0 and lx <= 79.0 and (absf(ly - 34.0) < 3.0 or absf(ly - 68.0) < 3.4))
			if is_post or is_rail:
				col = Color("#54341c").lerp(Color("#2e1b0e"), clampf((ly - 26.0) / 56.0, 0.0, 1.0))
				if absf(ly - 32.0) < 1.0 or absf(ly - 65.5) < 1.0:
					col = col.lightened(0.20)
			# 3 Upright polearm shafts & forged steel spear/halberd blades
			for sx_p in [32.0, 48.0, 64.0]:
				if absf(lx - sx_p) < 1.8 and ly >= 20.0 and ly <= 74.0:
					col = Color("#6e4726")
				# Gleaming steel spearhead / halberd head at top
				if ly >= 8.0 and ly <= 24.0:
					var tip_w: float = clampf((ly - 8.0) * 0.34, 0.0, 4.2) if ly < 19.0 else clampf((24.0 - ly) * 0.75, 0.0, 4.2)
					if absf(lx - sx_p) <= tip_w:
						col = Color("#94a3b8") if lx < sx_p else Color("#475569")
					if sx_p == 48.0 and ly >= 13.0 and ly <= 22.0 and lx >= 49.0 and lx <= 56.5:
						col = Color("#cbd5e1") # Halberd axe blade wing
			# Leaning iron-rimmed barracks shield on right side (ctr 66, 56)
			var sh_dx: float = (lx - 66.0) / 11.5
			var sh_dy: float = (ly - 56.0) / 14.5
			if sh_dx * sh_dx + sh_dy * sh_dy < 1.0 and ly < 69.0:
				var rim: bool = (sh_dx * sh_dx + sh_dy * sh_dy > 0.72)
				col = Color("#64748b") if rim else Color("#5a1d24")
				if absf(lx - 66.0) < 2.0 and not rim:
					col = Color("#b89146")
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 2.8)

func _make_decor_ore_cart_tex(sz: int) -> CanvasTexture:
	# Supersampled 96x96 iron-riveted foundry ore cart on short wooden rail ties filled with slag & glowing embers!
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var s: float = 96.0 / float(maxi(1, sz))
	for y in range(sz):
		var ly: float = float(y) * s
		for x in range(sz):
			var lx: float = float(x) * s
			var n: float = sin(lx * 1.1 + ly * 0.9) * 0.5 + 0.5
			var col := Color(0, 0, 0, 0)
			# Short rail ties & steel tracks beneath cart
			if ly >= 62.0 and ly <= 78.0 and lx >= 10.0 and lx <= 86.0:
				if fmod(lx, 14.0) < 4.5:
					col = Color("#3b2818")
				if absf(ly - 65.0) < 1.5 or absf(ly - 75.0) < 1.5:
					col = Color("#5a6575")
			# Iron wheels
			for wx in [28.0, 68.0]:
				var wd: float = Vector2(lx - wx, ly - 66.0).length()
				if wd < 8.5:
					col = Color("#1b212b") if wd > 4.5 else Color("#4b5563")
			# Riveted iron hopper body (x: 18..78, y: 30..64)
			var taper: float = clampf((ly - 30.0) / 34.0, 0.0, 1.0) * 5.0
			if ly >= 30.0 and ly <= 64.0 and lx >= (18.0 + taper) and lx <= (78.0 - taper):
				if ly < 42.0:
					# Heaped iron ore & subtle warm slag embers inside hopper
					col = Color("#272326").lerp(Color("#4c4242"), n)
					var glow_d: float = minf(Vector2(lx - 42.0, ly - 35.0).length(), Vector2(lx - 58.0, ly - 37.0).length())
					if glow_d < 5.5:
						col = col.lerp(Color("#ea580c"), (1.0 - glow_d / 5.5) * 0.85)
				else:
					col = Color("#323a46").lerp(Color("#1d232c"), (ly - 42.0) / 24.0)
					if absf(ly - 43.0) < 2.0 or absf(lx - 36.0) < 1.6 or absf(lx - 60.0) < 1.6:
						col = col.lightened(0.18)
					if absf(ly - 53.0) < 1.8 and (absf(lx - 28.0) < 1.8 or absf(lx - 48.0) < 1.8 or absf(lx - 68.0) < 1.8):
						col = Color("#94a3b8") # Domed iron rivets
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 3.0)

func _make_decor_barrels_tex(sz: int) -> CanvasTexture:
	# Supersampled 96x96 clustered weathered oak storage casks with forged iron hoops (distinct from volatile purple Oil Casks!)
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var s: float = 96.0 / float(maxi(1, sz))
	var casks: Array = [
		[Vector2(34.0, 44.0), 17.5, 22.0],
		[Vector2(62.0, 52.0), 16.0, 20.5],
	]
	for y in range(sz):
		var ly: float = float(y) * s
		for x in range(sz):
			var lx: float = float(x) * s
			var col := Color(0, 0, 0, 0)
			for ck in casks:
				var ctr: Vector2 = ck[0]
				var rx: float = float(ck[1])
				var ry: float = float(ck[2])
				var nx: float = (lx - ctr.x) / rx
				var ny: float = (ly - ctr.y) / ry
				# Slightly barrel-bulged cylinder profile
				var bulge: float = 1.0 - 0.16 * ny * ny
				if absf(nx) <= bulge and absf(ny) <= 1.0:
					var shade: float = clampf(0.55 - nx * 0.45, 0.15, 1.0)
					if ny < -0.52:
						# Top recessed oak barrel lid
						var lid_r: float = Vector2(nx / 0.88, (ny + 0.76) / 0.24).length()
						if lid_r <= 1.0:
							col = Color("#704929").lerp(Color("#4a2d18"), lid_r * 0.45)
							if int(lx) % 7 == 0:
								col = col.darkened(0.24)
							if lid_r > 0.82:
								col = Color("#2e3542")
					else:
						col = Color("#633e21").lerp(Color("#321e10"), 1.0 - shade)
						if int(absf(lx - ctr.x)) % 6 == 0:
							col = col.darkened(0.28)
						# Forged iron hoops
						if absf(ny + 0.18) < 0.13 or absf(ny - 0.54) < 0.13:
							col = Color("#262d38").lerp(Color("#606e82"), shade * 0.75)
						if absf(nx) > bulge - 0.10 or ny > 0.90:
							col = Color("#140d09")
			img.set_pixel(x, y, col)
	return _wrap_with_normal_map(img, 2.8)
