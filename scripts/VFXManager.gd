extends RefCounted
class_name VFXManager

## Kinetic Crucible — Centralized Visual Effects, Shaders, Lighting, Decals & Animations
## Extracted from Main.gd as a clean subsystem controller bound to the host Main Node2D.

const TILE_SIZE := 48

var m: Node2D
var _shared_fire_mats: Dictionary = {}
var _vfx_flipbook_shader: Shader = null
var _vfx_flipbook_cache: Dictionary = {}
var _zoom_tween: Tween = null

func _get_vfx_flipbook_tex(kind: String) -> Texture2D:
	if _vfx_flipbook_cache.has(kind):
		return _vfx_flipbook_cache[kind] as Texture2D
	var fname: String = ""
	match kind:
		"EXPLOSION": fname = "res://art/vfx/vfx_explosion_4x4.png"
		"SPLASH": fname = "res://art/vfx/vfx_splash_4x4.png"
		"ACID": fname = "res://art/vfx/vfx_acid_4x4.png"
		"IMPACT": fname = "res://art/vfx/vfx_impact_4x4.png"
	var tex: Texture2D = null
	if fname != "" and FileAccess.file_exists(fname):
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(fname)) == OK:
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			tex = ImageTexture.create_from_image(img)
	_vfx_flipbook_cache[kind] = tex
	return tex

func spawn_vfx_flipbook(kind: String, world_pos: Vector2, size_px: float = 112.0, duration: float = 0.56, tint: Color = Color.WHITE, hdr: float = 1.28) -> void:
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_flipbook_3d(kind, world_pos, size_px, duration, tint, hdr)
	if m.fx_layer == null:
		return
	var tex: Texture2D = _get_vfx_flipbook_tex(kind)
	if tex == null:
		return
	if _vfx_flipbook_shader == null and ResourceLoader.exists("res://shaders/vfx_flipbook.gdshader"):
		_vfx_flipbook_shader = load("res://shaders/vfx_flipbook.gdshader") as Shader
	if _vfx_flipbook_shader == null:
		return
	var fx := Sprite2D.new()
	fx.texture = tex
	fx.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	fx.position = world_pos
	# Each cell in the 4x4 512x512 sheet is 128px -> scale relative to sheet width (512/4 = 128)!
	var cell_px: float = maxf(32.0, float(tex.get_width()) * 0.25)
	var sc: float = size_px / cell_px
	# Sprite2D quad size is full sheet (512px), shader samples 1/4 UV tile across full quad -> scale to size_px / tex_width!
	var quad_sc: float = size_px / maxf(64.0, float(tex.get_width()))
	fx.scale = Vector2(quad_sc, quad_sc)
	fx.rotation = m.rng.randf_range(-0.35, 0.35) if kind != "SPLASH" else m.rng.randf_range(-0.12, 0.12)
	fx.z_index = 25
	fx.light_mask = 0
	var fmat := ShaderMaterial.new()
	fmat.shader = _vfx_flipbook_shader
	fmat.set_shader_parameter("progress", 0.0)
	fmat.set_shader_parameter("grid_cols", 4.0)
	fmat.set_shader_parameter("grid_rows", 4.0)
	fmat.set_shader_parameter("hdr_boost", hdr)
	fmat.set_shader_parameter("tint", tint)
	fx.material = fmat
	m.fx_layer.add_child(fx)
	# Bind tween strictly to the owned FX node so floor transitions never leave orphaned lambdas!
	var tw := fx.create_tween()
	tw.tween_method(func(v: float):
		if is_instance_valid(fx) and fx.material == fmat:
			fmat.set_shader_parameter("progress", v)
	, 0.0, 1.0, duration)
	tw.tween_callback(fx.queue_free)
	# Keep compiler happy on helper var
	if sc < 0.0:
		fx.visible = false

func _init(host: Node2D) -> void:
	m = host

# ------------------------------------------------------------------------------
# Atmospheric & Volumetric Shader Sprite Builders
# ------------------------------------------------------------------------------

func make_godray_sprite(sz: Vector2, col: Color) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = m.art.surf_fire_tex
	s.scale = Vector2(sz.x / 48.0, sz.y / 48.0)
	s.z_index = 12
	s.light_mask = 0
	if m.godray_shader != null:
		var gmat := ShaderMaterial.new()
		gmat.shader = m.godray_shader
		gmat.set_shader_parameter("ray_color", col)
		s.material = gmat
	return s

func make_fire_flame_sprite(sz: Vector2, _seed_val: float, speed_val: float = 2.6, inten: float = 0.92) -> Sprite2D:
	var fs := Sprite2D.new()
	fs.texture = m.art.surf_fire_tex
	fs.scale = Vector2(sz.x / 48.0, sz.y / 48.0)
	fs.light_mask = 0
	if m.fire_shader != null:
		# Quantize into shared ShaderMaterials (realistic_fire.gdshader auto-seeds per world origin!) so 50+ flames batch into ~1-3 draw calls!
		var sp_q: int = int(round(clampf(speed_val, 2.0, 4.5) * 2.0))
		var in_q: int = int(round(clampf(inten, 0.3, 1.8) * 4.0))
		var fkey: String = "%d_%d" % [sp_q, in_q]
		var fmat: ShaderMaterial = _shared_fire_mats.get(fkey) as ShaderMaterial
		if fmat == null or fmat.shader != m.fire_shader:
			fmat = ShaderMaterial.new()
			fmat.shader = m.fire_shader
			fmat.set_shader_parameter("speed", float(sp_q) * 0.5)
			fmat.set_shader_parameter("intensity", float(in_q) * 0.25)
			fmat.set_shader_parameter("seed_offset", 0.0)
			fmat.set_shader_parameter("wind_lean", 0.0)
			fmat.set_shader_parameter("hdr_boost", 1.06)
			_shared_fire_mats[fkey] = fmat
		fs.material = fmat
	return fs

func make_heat_haze_sprite(sz: Vector2, seed_val: float, str_val: float = 0.0038) -> Sprite2D:
	var hs := Sprite2D.new()
	hs.texture = m.art.surf_fire_tex
	hs.scale = Vector2(sz.x / 48.0, sz.y / 48.0)
	hs.light_mask = 0
	# Keep heat haze strictly behind entity_layer (surface_layer=-5 + 2 = -3) so it never smears a box over characters!
	hs.z_index = 2
	if m.heat_haze_shader != null:
		var hmat := ShaderMaterial.new()
		hmat.shader = m.heat_haze_shader
		hmat.set_shader_parameter("strength", str_val)
		hmat.set_shader_parameter("speed", m.rng.randf_range(2.8, 3.8))
		hmat.set_shader_parameter("seed_offset", seed_val)
		hmat.set_shader_parameter("wind_lean", 0.0)
		hs.material = hmat
	return hs

func make_ember_gradient() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.96, 0.72, 1.0))
	g.add_point(0.35, Color(1.0, 0.56, 0.12, 0.92))
	g.add_point(0.75, Color(0.85, 0.18, 0.04, 0.55))
	g.set_color(g.get_point_count() - 1, Color(0.25, 0.05, 0.02, 0.0))
	return g

func make_smoke_gradient() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(0.18, 0.14, 0.14, 0.0))
	g.add_point(0.25, Color(0.14, 0.12, 0.14, 0.30))
	g.set_color(g.get_point_count() - 1, Color(0.08, 0.08, 0.10, 0.0))
	return g

func make_radial_light_texture(sz: int) -> Texture2D:
	# Physically-plausible dual-lobe inverse-square torch falloff (hot core + silky endless fade, zero circle edge!)
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var center := Vector2(float(sz) * 0.5, float(sz) * 0.5)
	var rad: float = float(sz) * 0.5
	for y in range(sz):
		for x in range(sz):
			var d: float = clampf(Vector2(x + 0.5, y + 0.5).distance_to(center) / rad, 0.0, 1.0)
			var core: float = pow(1.0 - d, 3.4) * 0.65
			var halo: float = exp(-d * d * 4.8) * (1.0 - d * d) * 0.55
			var a: float = clampf(core + halo, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------------------------
# Fractal Lightning, Beams & Subsurface Electric Conduction VFX
# ------------------------------------------------------------------------------

func build_fractal_bolt(p0: Vector2, p1: Vector2, subdiv: int = 4, jitter: float = 14.0) -> PackedVector2Array:
	# Recursive midpoint-displacement fractal lightning polyline (endpoints locked dead-center!)
	var pts: Array[Vector2] = [p0, p1]
	var cur_j: float = jitter
	for _lvl in range(subdiv):
		var next_pts: Array[Vector2] = [pts[0]]
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var seg: Vector2 = b - a
			var slen: float = seg.length()
			var mid: Vector2 = (a + b) * 0.5
			if slen > 2.0:
				var perp := Vector2(-seg.y, seg.x) / slen
				# Taper displacement smoothly near outer endpoints so bolts connect crisply
				var t_mid: float = float(i * 2 + 1) / float((pts.size() - 1) * 2)
				var env: float = clampf(sin(t_mid * PI) * 1.15, 0.28, 1.0)
				mid += perp * m.rng.randf_range(-cur_j, cur_j) * env
			next_pts.append(mid)
			next_pts.append(b)
		pts = next_pts
		cur_j *= 0.54
	return PackedVector2Array(pts)

func make_lightning_line(pts: PackedVector2Array, width_px: float, col: Color = Color("#38bdf8"), hdr: float = 1.45) -> Line2D:
	var line := Line2D.new()
	line.points = pts
	line.width = width_px
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.light_mask = 0
	line.z_index = 22
	if m.art != null and m.art.surf_fire_tex != null:
		line.texture = m.art.surf_fire_tex
		line.texture_mode = Line2D.LINE_TEXTURE_TILE
	if m.lightning_shader != null:
		var lmat := ShaderMaterial.new()
		lmat.shader = m.lightning_shader
		var is_cool: bool = (col.b >= col.r * 0.9)
		var core_c: Color = Color(0.96, 0.99, 1.0, 1.0) if is_cool else Color(1.0, 0.98, 0.88, 1.0)
		var arc_c: Color = Color(0.24, 0.84, 1.0, 1.0) if is_cool else col.lightened(0.15)
		var corona_c: Color = Color(0.48, 0.24, 0.98, 1.0) if is_cool else Color(0.96, 0.34, 0.08, 1.0)
		lmat.set_shader_parameter("core_color", core_c)
		lmat.set_shader_parameter("arc_color", arc_c)
		lmat.set_shader_parameter("corona_color", corona_c)
		lmat.set_shader_parameter("hdr_boost", hdr)
		lmat.set_shader_parameter("life", 1.0)
		lmat.set_shader_parameter("seed", m.rng.randf_range(0.0, 90.0))
		line.material = lmat
	else:
		line.default_color = col
	return line

func spawn_prism_starburst(world_pos: Vector2, col: Color = Color("#38bdf8")) -> void:
	# Crystalline 8-ray starburst + ring flash when Lightning refracts 90° through an Arcane Prism!
	var burst := Node2D.new()
	burst.position = world_pos
	burst.z_index = 24
	for i in range(8):
		var ang: float = float(i) * (TAU / 8.0) + m.rng.randf_range(-0.08, 0.08)
		var ray_len: float = 26.0 if (i % 2 == 0) else 15.0
		var rline := make_lightning_line(PackedVector2Array([Vector2.ZERO, Vector2(cos(ang), sin(ang)) * ray_len]), 5.5 if (i % 2 == 0) else 3.5, col, 1.50)
		burst.add_child(rline)
	m.fx_layer.add_child(burst)
	var bfl := PointLight2D.new()
	bfl.position = world_pos
	bfl.texture = m.light_tex
	bfl.color = Color("#7dd3fc")
	bfl.energy = 1.5
	bfl.texture_scale = 2.4
	bfl.height = 42.0
	m.fx_layer.add_child(bfl)
	var tw := m.create_tween()
	tw.set_parallel(true)
	tw.tween_property(burst, "scale", Vector2(1.30, 1.30), 0.18).set_ease(Tween.EASE_OUT)
	tw.tween_property(burst, "modulate:a", 0.0, 0.22)
	tw.tween_property(bfl, "energy", 0.0, 0.22)
	tw.chain().tween_callback(func():
		if is_instance_valid(burst): burst.queue_free()
		if is_instance_valid(bfl): bfl.queue_free()
	)

func spawn_beam_vfx(grid_path: Array, col: Color) -> void:
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_beam_3d(grid_path, col)
	# AAA Multi-Layer Fractal Air Lightning Bolt:
	# - Recursive midpoint-displaced primary plasma bolt + 2-3 jagged branch forks
	# - Live 4-frame strobe re-jitter so electricity visibly crackles through open air
	# - Arcane Prism 90° refraction starbursts + dynamic travelling PointLight2D flash!
	if grid_path.size() < 2 or m.fx_layer == null:
		return
	var corners: Array[Vector2] = []
	var corner_grid: Array[Vector2i] = []
	for i in range(grid_path.size()):
		var gp: Vector2i = grid_path[i]
		var keep: bool = (i == 0 or i == grid_path.size() - 1)
		if not keep:
			var d_prev: Vector2i = gp - grid_path[i - 1]
			var d_next: Vector2i = grid_path[i + 1] - gp
			if d_prev != d_next:
				keep = true
		if keep:
			corners.append(m._grid_to_world(gp) + Vector2(0.0, m._elev_y_offset(m._get_elev(gp)) - 14.0))
			corner_grid.append(gp)
	if corners.size() < 2:
		return

	var seg_lines: Array[Line2D] = []
	var seg_ends: Array = []
	var forks: Array[Line2D] = []

	for si in range(corners.size() - 1):
		var a: Vector2 = corners[si]
		var b: Vector2 = corners[si + 1]
		var dist_px: float = a.distance_to(b)
		var subdiv: int = clampi(int(dist_px / 44.0) + 2, 3, 5)
		var bolt_pts: PackedVector2Array = build_fractal_bolt(a, b, subdiv, clampf(dist_px * 0.070, 7.0, 15.0))
		var main_bolt := make_lightning_line(bolt_pts, 13.0, col, 1.50)
		m.fx_layer.add_child(main_bolt)
		seg_lines.append(main_bolt)
		seg_ends.append([a, b, subdiv, clampf(dist_px * 0.070, 7.0, 15.0)])

		var fork_cnt: int = mini(2, maxi(1, int(dist_px / 135.0) + 1))
		for _fi in range(fork_cnt):
			if bolt_pts.size() < 4:
				break
			var f_idx: int = m.rng.randi_range(1, bolt_pts.size() - 3)
			var f_orig: Vector2 = bolt_pts[f_idx]
			var seg_dir: Vector2 = (b - a).normalized()
			var branch_ang: float = m.rng.randf_range(0.38, 0.92) * (1.0 if m.rng.randf() < 0.5 else -1.0)
			var f_dir: Vector2 = seg_dir.rotated(branch_ang)
			var f_end: Vector2 = f_orig + f_dir * m.rng.randf_range(22.0, 44.0)
			var f_pts: PackedVector2Array = build_fractal_bolt(f_orig, f_end, 3, 7.0)
			var f_line := make_lightning_line(f_pts, 6.2, col, 1.30)
			m.fx_layer.add_child(f_line)
			forks.append(f_line)

		if si > 0:
			spawn_prism_starburst(a, col)

	var flash := PointLight2D.new()
	flash.position = corners[0]
	flash.texture = m.light_tex
	flash.color = Color("#38bdf8") if (col.b >= col.r * 0.9) else col
	flash.energy = 1.60
	flash.texture_scale = 3.0
	flash.height = 42.0
	m.fx_layer.add_child(flash)

	var end_gp: Vector2i = corner_grid[corner_grid.size() - 1]
	spawn_hit_sparks(end_gp, Color("#bae6fd") if (col.b >= col.r * 0.9) else col, 9)

	var bolt_tw := flash.create_tween()
	bolt_tw.set_parallel(true)
	bolt_tw.tween_property(flash, "position", corners[corners.size() - 1], 0.14).set_ease(Tween.EASE_OUT)
	bolt_tw.tween_property(flash, "energy", 0.0, 0.34).set_ease(Tween.EASE_OUT)
	for j_step in range(1, 4):
		bolt_tw.tween_callback(func():
			for idx in range(seg_lines.size()):
				var ln: Line2D = seg_lines[idx]
				if is_instance_valid(ln):
					var ed: Array = seg_ends[idx]
					ln.points = build_fractal_bolt(ed[0], ed[1], int(ed[2]), float(ed[3]) * 0.92)
		).set_delay(float(j_step) * 0.072)
	bolt_tw.tween_method(func(v: float):
		for ln in seg_lines:
			if is_instance_valid(ln) and ln.material is ShaderMaterial:
				(ln.material as ShaderMaterial).set_shader_parameter("life", v)
		for fk in forks:
			if is_instance_valid(fk) and fk.material is ShaderMaterial:
				(fk.material as ShaderMaterial).set_shader_parameter("life", maxf(0.0, v * 1.15 - 0.15))
	, 1.0, 0.0, 0.36).set_ease(Tween.EASE_IN)
	bolt_tw.chain().tween_callback(func():
		for ln in seg_lines:
			if is_instance_valid(ln): ln.queue_free()
		for fk in forks:
			if is_instance_valid(fk): fk.queue_free()
		if is_instance_valid(flash): flash.queue_free()
	)

func pulse_water_shock_tile(p: Vector2i, dur: float = 0.72) -> void:
	# Drives live subsurface Voronoi electric plasma webs on BOTH bulk WET pools & thin wet_film!
	var raw_sn: Variant = m.surface_nodes.get(p) if m.surface_nodes.has(p) else m.film_nodes.get(p)
	if not is_instance_valid(raw_sn):
		return
	var sn: Node = raw_sn
	if sn is Sprite2D:
		var mat := (sn as Sprite2D).material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("shock_charge", 1.0)
			var tw := sn.create_tween()
			tw.tween_method(func(v: float):
				if is_instance_valid(sn) and mat != null:
					mat.set_shader_parameter("shock_charge", v)
			, 1.0, 0.0, dur).set_ease(Tween.EASE_OUT)

func electrify_waterfalls_for_tiles(wet_set: Dictionary) -> void:
	# Pulse 3D water surface conduction arcs & Navier-Stokes shock wave!
	if m.diorama_3d != null and m.diorama_3d.active:
		var first_gp := Vector2i(-1, -1)
		for wk in wet_set.keys():
			if wk is Vector2i:
				first_gp = wk
				break
		m.diorama_3d.pulse_water_electrified_3d(0.85, first_gp)
	# Lights up any active pouring Waterfall connected to conducted water with vertical plasma arcs!
	for wf_k in m.waterfall_nodes.keys():
		var winfo: Dictionary = m.waterfall_nodes[wf_k]
		if str(winfo.get("kind", "")) != "WET":
			continue
		var hp_wf: Vector2i = winfo["high_p"]
		var lp_wf: Vector2i = winfo["low_p"]
		if wet_set.has(hp_wf) or wet_set.has(lp_wf):
			var wmat: ShaderMaterial = winfo.get("mat")
			var raw_wn: Variant = winfo.get("node")
			if wmat != null and is_instance_valid(raw_wn):
				var wnode: Node2D = raw_wn
				wmat.set_shader_parameter("electrified", 1.0)
				var wtw := wnode.create_tween()
				wtw.tween_method(func(v: float):
					if is_instance_valid(wnode) and wmat != null:
						wmat.set_shader_parameter("electrified", v)
				, 1.0, 0.0, 0.80).set_ease(Tween.EASE_OUT)

func spawn_ozone_hiss(world_pos: Vector2) -> void:
	var oz := CPUParticles2D.new()
	oz.position = world_pos
	oz.texture = m.art.ember_tex
	oz.one_shot = true
	oz.explosiveness = 0.75
	oz.amount = 6
	oz.lifetime = 0.52
	oz.direction = Vector2(0.0, -1.0)
	oz.spread = 45.0
	oz.initial_velocity_min = 14.0
	oz.initial_velocity_max = 36.0
	oz.gravity = Vector2(0.0, -14.0)
	oz.scale_amount_min = 0.55
	oz.scale_amount_max = 1.25
	oz.color = Color(0.76, 0.94, 1.0, 0.52)
	m.fx_layer.add_child(oz)
	oz.emitting = true
	m.get_tree().create_timer(0.62).timeout.connect(oz.queue_free)

# ------------------------------------------------------------------------------
# Temporary Cascading Waterfalls, Oil-Falls & Wind Flame Response
# ------------------------------------------------------------------------------

func spawn_waterfall_fx(high_p: Vector2i, low_p: Vector2i, kind: String, flow_amt: int = 2, burst_turns: int = 0, to_chasm: bool = false) -> void:
	# Spawns or updates a temporary animated waterfall / oil-fall ribbon whose thickness & spray scale with real flow!
	if m.waterfall_shader == null:
		return
	var key: String = "%d,%d_%d,%d_%s" % [high_p.x, high_p.y, low_p.x, low_p.y, kind]
	var flow_str: float = clampf(0.38 + float(flow_amt) * 0.28, 0.42, 1.0)
	if m.waterfall_nodes.has(key) and is_instance_valid(m.waterfall_nodes[key]["node"]):
		var existing: Dictionary = m.waterfall_nodes[key]
		existing["burst_turns"] = burst_turns if burst_turns > 0 else 0
		var emat: ShaderMaterial = existing.get("mat")
		if emat != null:
			emat.set_shader_parameter("flow_strength", flow_str)
		var raw_ef: Variant = existing.get("foam")
		if is_instance_valid(raw_ef):
			(raw_ef as CPUParticles2D).emitting = true
		if not m.explored_tiles.is_empty():
			var enode: Node2D = existing["node"]
			enode.visible = m.explored_tiles.has(high_p) or m.explored_tiles.has(low_p)
			enode.modulate = Color.WHITE if (m.visible_tiles.has(high_p) or m.visible_tiles.has(low_p)) else Color(0.28, 0.32, 0.44, 1.0)
		m.active_waterfall_edges[key] = true
		return

	var h_elev: int = m._get_elev(high_p)
	var l_elev: int = -1 if to_chasm else m._get_elev(low_p)
	var drop_px: float = maxf(24.0, (44.0 if to_chasm else ((m._elev_y_offset(l_elev) - m._elev_y_offset(h_elev)) + 16.0)))
	var high_w: Vector2 = m._grid_to_world(high_p) + Vector2(0.0, m._elev_y_offset(h_elev))
	var low_w: Vector2 = m._grid_to_world(low_p) + Vector2(0.0, 22.0 if to_chasm else m._elev_y_offset(l_elev))

	var root := Node2D.new()
	# z_index = 4 inside surface_layer (-5) -> global -1: ABOVE floor/cliffs/water AND STRICTLY BEHIND Entities (0)!
	root.z_index = 4
	var spr := Sprite2D.new()
	spr.texture = m.art.surf_wet_tex
	var mat := ShaderMaterial.new()
	mat.shader = m.waterfall_shader
	mat.set_shader_parameter("liquid_mode", 0 if kind == "WET" else 1)
	mat.set_shader_parameter("speed", m.rng.randf_range(2.4, 3.1) if kind == "WET" else m.rng.randf_range(2.1, 2.6))
	mat.set_shader_parameter("seed_offset", m.rng.randf_range(0.0, 50.0))
	mat.set_shader_parameter("flow_strength", flow_str)
	mat.set_shader_parameter("side_connect", Vector2.ZERO)
	mat.set_shader_parameter("electrified", 0.0)
	mat.set_shader_parameter("ignited", 0.0)
	spr.material = mat
	var dir_v: Vector2i = low_p - high_p
	if dir_v.y > 0:
		root.position = Vector2(high_w.x, high_w.y + float(TILE_SIZE) * 0.45 + drop_px * 0.45)
		spr.scale = Vector2(1.0, drop_px / 48.0)
	elif dir_v.y < 0:
		root.position = high_w.lerp(low_w, 0.5) + Vector2(0.0, 2.0)
		spr.scale = Vector2(0.92, (drop_px * 0.78) / 48.0)
	else:
		var mid_p: Vector2 = high_w.lerp(low_w, 0.5)
		root.position = mid_p + Vector2(0.0, 4.0)
		spr.scale = Vector2(0.68, (drop_px + 10.0) / 48.0)
		spr.rotation_degrees = -24.0 if dir_v.x > 0 else 24.0
	root.add_child(spr)

	var foam := CPUParticles2D.new()
	var plunge_pos: Vector2
	if dir_v.y > 0:
		plunge_pos = Vector2(0.0, drop_px * 0.42)
	elif dir_v.y < 0:
		plunge_pos = Vector2(0.0, -drop_px * 0.34)
	else:
		plunge_pos = Vector2(float(dir_v.x) * 14.0, drop_px * 0.36)
	foam.position = plunge_pos
	foam.texture = m.art.ember_tex
	foam.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	foam.emission_rect_extents = Vector2(22.0, 2.5) if dir_v.y != 0 else Vector2(4.0, 14.0)
	if kind == "WET":
		foam.amount = 14 if not to_chasm else 6
		foam.lifetime = 0.64
		foam.direction = Vector2(0.0, -1.0)
		foam.spread = 64.0
		foam.initial_velocity_min = 10.0
		foam.initial_velocity_max = 26.0
		foam.gravity = Vector2(0.0, 52.0)
		foam.scale_amount_min = 0.24
		foam.scale_amount_max = 0.64
		foam.color = Color(0.80, 0.94, 1.0, 0.36)
	else:
		foam.amount = 8 if not to_chasm else 4
		foam.lifetime = 0.48
		foam.direction = Vector2(0.0, -1.0)
		foam.spread = 52.0
		foam.initial_velocity_min = 16.0
		foam.initial_velocity_max = 36.0
		foam.gravity = Vector2(0.0, 128.0)
		foam.scale_amount_min = 0.24
		foam.scale_amount_max = 0.55
		foam.color = Color(0.18, 0.12, 0.26, 0.85)
	root.add_child(foam)

	m.surface_layer.add_child(root)
	if not m.explored_tiles.is_empty():
		root.visible = m.explored_tiles.has(high_p) or m.explored_tiles.has(low_p)
		root.modulate = Color.WHITE if (m.visible_tiles.has(high_p) or m.visible_tiles.has(low_p)) else Color(0.28, 0.32, 0.44, 1.0)
	m.waterfall_nodes[key] = {
		"node": root,
		"high_p": high_p,
		"low_p": low_p,
		"kind": kind,
		"mat": mat,
		"foam": foam,
		"burst_turns": burst_turns,
		"to_chasm": to_chasm,
	}
	m.active_waterfall_edges[key] = true
	sync_waterfall_connections()

func sync_waterfall_connections() -> void:
	# Connects adjacent South/North cliff waterfalls of the same liquid into ONE sweeping unbroken curtain!
	for wf_k in m.waterfall_nodes.keys():
		var wi: Dictionary = m.waterfall_nodes[wf_k]
		var wmat: ShaderMaterial = wi.get("mat")
		if wmat == null:
			continue
		var hp: Vector2i = wi["high_p"]
		var lp: Vector2i = wi["low_p"]
		var kd: String = str(wi["kind"])
		var dv: Vector2i = lp - hp
		if dv.y != 0:
			var left_k: String = "%d,%d_%d,%d_%s" % [hp.x - 1, hp.y, lp.x - 1, lp.y, kd]
			var right_k: String = "%d,%d_%d,%d_%s" % [hp.x + 1, hp.y, lp.x + 1, lp.y, kd]
			wmat.set_shader_parameter("side_connect", Vector2(1.0 if m.waterfall_nodes.has(left_k) else 0.0, 1.0 if m.waterfall_nodes.has(right_k) else 0.0))
		else:
			wmat.set_shader_parameter("side_connect", Vector2.ZERO)

func fade_out_waterfall(wf_k: String) -> void:
	m.active_waterfall_edges.erase(wf_k)
	if not m.waterfall_nodes.has(wf_k):
		return
	var winfo: Dictionary = m.waterfall_nodes[wf_k]
	m.waterfall_nodes.erase(wf_k)
	sync_waterfall_connections()
	var raw_node: Variant = winfo.get("node")
	var raw_foam: Variant = winfo.get("foam")
	if is_instance_valid(raw_foam):
		(raw_foam as CPUParticles2D).emitting = false
	if is_instance_valid(raw_node):
		var node: Node2D = raw_node
		var tw := m.create_tween()
		tw.tween_property(node, "modulate:a", 0.0, 0.42).set_ease(Tween.EASE_IN)
		tw.tween_callback(node.queue_free)

func fade_waterfalls_from(p: Vector2i, only_kind: String = "") -> void:
	for wf_k in m.waterfall_nodes.keys().duplicate():
		var wi: Dictionary = m.waterfall_nodes[wf_k]
		if wi.get("high_p") == p and (only_kind == "" or str(wi.get("kind", "")) == only_kind):
			fade_out_waterfall(wf_k)

func ignite_oil_fall_from(p: Vector2i) -> void:
	# Turns any active Oil-Fall pouring from tile `p` into a blazing CASCADING NAPALM FIRE-FALL!
	for wf_k in m.waterfall_nodes.keys().duplicate():
		var wi: Dictionary = m.waterfall_nodes[wf_k]
		if wi.get("high_p") != p or str(wi.get("kind", "")) != "OIL":
			continue
		m.active_waterfall_edges.erase(wf_k)
		m.waterfall_nodes.erase(wf_k)
		var raw_node: Variant = wi.get("node")
		var mat: ShaderMaterial = wi.get("mat")
		var raw_foam: Variant = wi.get("foam")
		if not is_instance_valid(raw_node):
			continue
		var node: Node2D = raw_node
		if mat != null:
			mat.set_shader_parameter("ignited", 1.0)
		if is_instance_valid(raw_foam):
			var foam: CPUParticles2D = raw_foam
			foam.color = Color(1.0, 0.56, 0.12, 0.92)
			foam.gravity = Vector2(0.0, -24.0)
			foam.amount = 14
		var nf := make_fire_flame_sprite(Vector2(44.0, 54.0), m.rng.randf_range(0.0, 70.0), 4.2, 1.15)
		nf.position = Vector2(0.0, -6.0)
		nf.z_index = 4
		node.add_child(nf)
		var fl := PointLight2D.new()
		fl.texture = m.light_tex
		fl.color = Color("#ff7818")
		fl.energy = 2.0
		fl.texture_scale = 2.8
		fl.height = 36.0
		node.add_child(fl)
		var tw := m.create_tween()
		tw.tween_interval(0.72)
		tw.tween_property(fl, "energy", 0.0, 0.45)
		tw.parallel().tween_property(node, "modulate:a", 0.0, 0.48).set_ease(Tween.EASE_IN)
		tw.tween_callback(node.queue_free)

func pulse_nearby_flames_wind(center: Vector2i, wind_dir: Vector2i) -> void:
	# Dynamically leans nearby sconce, brazier, & burning floor flames downwind during Gale Thrust!
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.pulse_flames_wind_3d(wind_dir)
	var lean_val: float = clampf(float(wind_dir.x) * 1.15 + (0.45 if wind_dir.x == 0 else 0.0), -1.25, 1.25)
	var mats: Array[ShaderMaterial] = []
	var seen_mats: Dictionary = {}
	var add_mat := func(sm: ShaderMaterial) -> void:
		var mid: int = sm.get_instance_id()
		if not seen_mats.has(mid):
			seen_mats[mid] = true
			mats.append(sm)
	for sc in m.wall_sconces:
		var sp: Vector2i = sc["pos"]
		if maxi(absi(sp.x - center.x), absi(sp.y - center.y)) <= 6:
			var raw_fl: Variant = sc.get("flame")
			if is_instance_valid(raw_fl) and (raw_fl as Sprite2D).material is ShaderMaterial:
				add_mat.call((raw_fl as Sprite2D).material as ShaderMaterial)
	for e in m.entities:
		if str(e.get("prop_kind", "")) == "BRAZIER":
			var ep: Vector2i = e["pos"]
			if maxi(absi(ep.x - center.x), absi(ep.y - center.y)) <= 6:
				for fk in ["fire_flame", "fire_haze"]:
					var raw_fs: Variant = e.get(fk)
					if is_instance_valid(raw_fs) and (raw_fs as Sprite2D).material is ShaderMaterial:
						add_mat.call((raw_fs as Sprite2D).material as ShaderMaterial)
	for fp in m.surface_nodes.keys():
		if str(m.surfaces.get(fp, "")) == "BURNING" and maxi(absi(fp.x - center.x), absi(fp.y - center.y)) <= 5:
			var raw_sn: Variant = m.surface_nodes[fp]
			if is_instance_valid(raw_sn):
				for ch in (raw_sn as Node).get_children():
					if ch is Sprite2D and (ch as Sprite2D).material is ShaderMaterial:
						add_mat.call((ch as Sprite2D).material as ShaderMaterial)
	if mats.is_empty():
		return
	var tw := m.create_tween()
	tw.tween_method(func(v: float):
		for sm in mats:
			if is_instance_valid(sm):
				sm.set_shader_parameter("wind_lean", v)
	, 0.0, lean_val, 0.10).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float):
		for sm in mats:
			if is_instance_valid(sm):
				sm.set_shader_parameter("wind_lean", v)
	, lean_val, 0.0, 0.55).set_ease(Tween.EASE_OUT)

# ------------------------------------------------------------------------------
# Entity Motion, Directional Shadows, Bounce Light & Ground Decals
# ------------------------------------------------------------------------------

func lunge_entity(ent: Dictionary, dir: Vector2i) -> void:
	if ent.get("rig3d") != null and is_instance_valid(ent["rig3d"]):
		var rig: CharacterRig3D = ent["rig3d"]
		rig.play_attack(dir)
	if ent.get("sprite") == null or not is_instance_valid(ent["sprite"]):
		return
	var spr: Sprite2D = ent["sprite"]
	var base_pos := Vector2(0.0, 15.0)
	var lunge_off := Vector2(float(dir.x) * 14.0, float(dir.y) * 10.0)
	var tw := m.create_tween()
	tw.tween_property(spr, "position", base_pos + lunge_off, 0.06).set_ease(Tween.EASE_OUT)
	tw.tween_property(spr, "position", base_pos, 0.10).set_ease(Tween.EASE_IN_OUT)

func tween_entity_pos(ent: Dictionary, prev_elev: int = -99, next_elev: int = -99) -> void:
	if not is_instance_valid(ent.get("node")):
		return
	var old_world: Vector2 = ent["node"].position
	var sz_t: int = int(ent.get("size_tiles", 1))
	var new_world: Vector2 = m._entity_world_center(ent["pos"], sz_t)
	var move_vec: Vector2 = new_world - old_world
	var move_dir := Vector2i(signi(int(round(move_vec.x))), signi(int(round(move_vec.y))))
	var elev_diff: int = absi(next_elev - prev_elev) if (prev_elev != -99 and next_elev != -99) else 0
	var is_ramp_step: bool = m.ramps.has(ent["pos"])
	var do_jump: bool = (elev_diff >= 1 and not is_ramp_step and ent.get("kind") in ["PLAYER", "MONSTER", "ALLY"])

	var dur: float = 0.24 if elev_diff >= 2 else (0.19 if do_jump else 0.15)
	if ent.get("rig3d") != null and is_instance_valid(ent["rig3d"]) and move_vec.length() > 1.0:
		var rig: CharacterRig3D = ent["rig3d"]
		if do_jump:
			rig.play_jump(move_dir)
		else:
			rig.play_walk(move_dir)

	var tw := m.create_tween()
	tw.set_parallel(true)
	var raw_vis_t: Variant = ent.get("vis_root")
	var dest_e: int = m._get_elev(ent["pos"])
	if is_instance_valid(raw_vis_t):
		var ground_w := Vector2(new_world.x, new_world.y - m._elev_y_offset(dest_e))
		tw.tween_property(ent["node"], "position", ground_w, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(raw_vis_t, "position:y", m._elev_y_offset(dest_e), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		tw.tween_property(ent["node"], "position", new_world, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var depth_sc: float = 1.05 if dest_e >= 2 else (0.94 if dest_e <= 0 else 1.0)
	tw.tween_property(ent["node"], "scale", Vector2(depth_sc, depth_sc), dur).set_ease(Tween.EASE_OUT)
	sync_entity_elevation_light(ent)

	var dest_is_wet: bool = (str(m.surfaces.get(ent["pos"], "")) == "WET")
	if do_jump and ent.get("sprite") != null and is_instance_valid(ent["sprite"]):
		var spr: Sprite2D = ent["sprite"]
		var sh_mult: float = 1.9 if sz_t >= 2 else 1.0
		var base_y: float = 15.0 * sh_mult
		var apex_h: float = 28.0 if elev_diff >= 2 else 16.0
		var jtw := m.create_tween()
		jtw.tween_property(spr, "position:y", base_y - apex_h, dur * 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		jtw.tween_property(spr, "position:y", base_y, dur * 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		if ent.get("shadow_poly") != null and is_instance_valid(ent["shadow_poly"]):
			var sh_p: Node2D = ent["shadow_poly"]
			var base_sc: Vector2 = sh_p.get_meta("base_scale", Vector2.ONE)
			var stw := m.create_tween()
			stw.tween_property(sh_p, "scale", base_sc * 0.58, dur * 0.48).set_ease(Tween.EASE_OUT)
			stw.tween_property(sh_p, "scale", base_sc, dur * 0.52).set_ease(Tween.EASE_IN)
		jtw.tween_callback(func():
			if dest_is_wet:
				spawn_water_splash(new_world + Vector2(0.0, 14.0), elev_diff >= 2)
			else:
				spawn_footstep_dust(new_world + Vector2(0.0, 14.0))
			if elev_diff >= 2:
				m.shake_strength = maxf(m.shake_strength, 3.5)
				m.sfx.play("step", -6.0)
		)
	elif ent.get("kind") in ["PLAYER", "MONSTER", "ALLY"]:
		if dest_is_wet:
			tw.tween_callback(func(): spawn_water_splash(new_world + Vector2(0.0, 14.0), false))
		else:
			spawn_footstep_dust(old_world + Vector2(0.0, 13.0))

func collect_directional_light_sources() -> Array:
	var sources: Array = []
	for other in m.entities:
		if not other.has("light_color"):
			continue
		if other.get("kind") == "PLAYER" and not m.lantern_lit:
			continue
		if other.get("kind") == "PROP" and str(other.get("prop_kind", "")) == "SNUFFED_BRAZIER":
			continue
		var raw_on: Variant = other.get("node")
		if is_instance_valid(raw_on):
			sources.append({"ent": other, "pos": (raw_on as Node2D).position})
	return sources

func update_directional_shadow(ent: Dictionary, delta: float, cached_lights: Array = []) -> void:
	# Smoothly swings & stretches the entity's cast floor shadow AWAY from the nearest live Brazier/Lantern/Prism!
	var raw_csh: Variant = ent.get("cast_shadow")
	var raw_en: Variant = ent.get("node")
	if not is_instance_valid(raw_csh) or not is_instance_valid(raw_en):
		return
	var csh: Polygon2D = raw_csh
	var ent_node: Node2D = raw_en
	var my_w: Vector2 = ent_node.position
	var best_dist_sq: float = 280.0 * 280.0
	var light_w := Vector2.ZERO
	var found: bool = false
	var sources: Array = cached_lights if not cached_lights.is_empty() else collect_directional_light_sources()
	for src in sources:
		if src["ent"] == ent:
			continue
		var lpos: Vector2 = src["pos"]
		var dsq: float = my_w.distance_squared_to(lpos)
		if dsq > 64.0 and dsq < best_dist_sq:
			best_dist_sq = dsq
			light_w = lpos
			found = true
	if found:
		var best_dist: float = sqrt(best_dist_sq)
		var away: Vector2 = my_w - light_w
		var target_a: float = away.angle()
		csh.rotation = lerp_angle(csh.rotation, target_a, minf(1.0, delta * 10.0))
		var len_sc: float = clampf(1.42 - (best_dist / 280.0) * 0.72, 0.65, 1.42)
		csh.scale.x = lerpf(csh.scale.x, len_sc, minf(1.0, delta * 8.0))
		csh.modulate.a = lerpf(csh.modulate.a, clampf(1.1 - best_dist / 300.0, 0.18, 0.85), minf(1.0, delta * 8.0))
	else:
		csh.modulate.a = lerpf(csh.modulate.a, 0.12, minf(1.0, delta * 6.0))

func sample_bounce_light(gp: Vector2i) -> Dictionary:
	# Samples nearest live Fire, Brazier, Arcane Prism, or Pylon to paint real-time bounce light onto 3D characters!
	var best_col := Color(0, 0, 0, 0)
	var best_str: float = 0.0
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var tp := Vector2i(gp.x + dx, gp.y + dy)
			if str(m.surfaces.get(tp, "")) == "BURNING":
				var d: int = maxi(absi(dx), absi(dy))
				var s: float = 1.0 if d == 0 else (0.72 if d == 1 else 0.38)
				if s > best_str:
					best_str = s
					best_col = Color("#ff7b1c")
	for e in m.entities:
		if e.get("kind") == "PROP" and e.has("light_color"):
			var ep: Vector2i = e["pos"]
			var d: int = maxi(absi(ep.x - gp.x), absi(ep.y - gp.y))
			if d <= 3:
				var s: float = clampf(1.0 - float(d) * 0.28, 0.25, 0.92)
				if s > best_str:
					best_str = s
					best_col = e["light_color"]
	return {"col": best_col, "str": best_str}

func sync_entity_elevation_light(ent: Dictionary) -> void:
	# Torchlight pours farther from High Dais (z=2) and dims/narrows down inside Sunken Basins (z=0)!
	if ent.get("light") == null or not is_instance_valid(ent["light"]):
		return
	var pl: PointLight2D = ent["light"]
	var elev: int = m._get_elev(ent["pos"])
	var base_sc: float = float(ent.get("base_light_scale", pl.texture_scale))
	var target_h: float = 74.0 if elev >= 2 else (22.0 if elev <= 0 else 44.0)
	var target_sc: float = base_sc * (1.18 if elev >= 2 else (0.82 if elev <= 0 else 1.0))
	var tw := m.create_tween()
	tw.set_parallel(true)
	tw.tween_property(pl, "height", target_h, 0.22).set_ease(Tween.EASE_OUT)
	tw.tween_property(pl, "texture_scale", target_sc, 0.22).set_ease(Tween.EASE_OUT)

func spawn_water_splash(world_pos: Vector2, big: bool = false, play_sfx: bool = true) -> void:
	var sz_var: float = m.rng.randf_range(0.75, 1.32)
	var jitter := Vector2(m.rng.randf_range(-4.0, 4.0), m.rng.randf_range(-2.0, 2.0))
	var ring := Line2D.new()
	ring.position = world_pos + jitter
	ring.width = (2.1 if big else 1.5) * m.rng.randf_range(0.85, 1.18)
	ring.default_color = Color(0.62, 0.88, 1.0, m.rng.randf_range(0.58, 0.78))
	var pts := PackedVector2Array()
	var rx: float = (14.0 if big else 10.0) * sz_var
	var ry: float = (7.0 if big else 5.0) * sz_var
	for i in range(17):
		var a: float = (TAU * float(i)) / 16.0
		pts.append(Vector2(cos(a) * rx, sin(a) * ry))
	ring.points = pts
	ring.scale = Vector2(0.35, 0.35)
	m.fx_layer.add_child(ring)
	var end_sc: float = (1.65 if big else 1.25) * m.rng.randf_range(0.88, 1.16)
	var dur_r: float = m.rng.randf_range(0.34, 0.46)
	var rtw := m.create_tween()
	rtw.set_parallel(true)
	rtw.tween_property(ring, "scale", Vector2(end_sc, end_sc), dur_r).set_ease(Tween.EASE_OUT)
	rtw.tween_property(ring, "modulate:a", 0.0, dur_r).set_ease(Tween.EASE_IN)
	rtw.chain().tween_callback(ring.queue_free)

	var drops := CPUParticles2D.new()
	drops.position = world_pos + jitter
	drops.one_shot = true
	drops.explosiveness = 0.92
	drops.amount = m.rng.randi_range(11, 16) if big else m.rng.randi_range(4, 8)
	drops.lifetime = m.rng.randf_range(0.24, 0.36) if not big else m.rng.randf_range(0.32, 0.44)
	drops.direction = Vector2(0, -1)
	drops.spread = m.rng.randf_range(58.0, 78.0)
	drops.initial_velocity_min = (30.0 if big else 16.0) * sz_var
	drops.initial_velocity_max = (68.0 if big else 40.0) * sz_var
	drops.gravity = Vector2(0, 185)
	drops.scale_amount_min = 1.4
	drops.scale_amount_max = (3.2 if big else 2.4) * m.rng.randf_range(0.85, 1.2)
	drops.color = Color(0.72, 0.92, 1.0, 0.78)
	m.fx_layer.add_child(drops)
	drops.emitting = true
	m.get_tree().create_timer(0.55).timeout.connect(drops.queue_free)
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_water_splash_3d(world_pos, big)
	elif big:
		spawn_vfx_flipbook("SPLASH", world_pos + Vector2(0.0, -8.0), 88.0, 0.44, Color(0.95, 1.0, 1.0, 0.92), 1.18)
	if play_sfx:
		m.sfx.play("splash", -6.0 if big else m.rng.randf_range(-11.0, -8.5))

func spawn_scorch_scar(p: Vector2i, base_scale: float = 1.0) -> void:
	if m.diorama_3d != null and m.diorama_3d.active and base_scale >= 0.85:
		m.diorama_3d.spawn_scorch_3d(p, base_scale, 0.65)
	var scorch := Sprite2D.new()
	scorch.texture = m.art.scorch_tex
	scorch.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var jit := Vector2(m.rng.randf_range(-11.0, 11.0), m.rng.randf_range(-9.0, 9.0))
	scorch.position = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(m._get_elev(p))) + jit
	scorch.rotation = m.rng.randf_range(0.0, TAU)
	var sx: float = base_scale * m.rng.randf_range(0.88, 1.34)
	var sy: float = base_scale * m.rng.randf_range(0.76, 1.22)
	scorch.scale = Vector2(sx, sy)
	scorch.modulate = Color(1.0, 1.0, 1.0, m.rng.randf_range(0.55, 0.86))
	scorch.z_index = 3 if m._get_elev(p) >= 2 else (1 if m._get_elev(p) == 1 else -1)
	m.floor_layer.add_child(scorch)

func spawn_acid_etch_scar(p: Vector2i, base_scale: float = 1.0) -> void:
	# Subtle persistent corrosive emerald mineral etch left on stonework by Vitriol Splash!
	if m.art.scorch_tex == null or m.floor_layer == null:
		return
	var etch := Sprite2D.new()
	etch.texture = m.art.scorch_tex
	etch.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var jit := Vector2(m.rng.randf_range(-8.0, 8.0), m.rng.randf_range(-6.0, 6.0))
	etch.position = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(m._get_elev(p))) + jit
	etch.rotation = m.rng.randf_range(0.0, TAU)
	etch.scale = Vector2(base_scale * 0.95, base_scale * 0.82)
	etch.modulate = Color(0.45, 0.88, 0.22, 0.42)
	etch.z_index = 3 if m._get_elev(p) >= 2 else (1 if m._get_elev(p) == 1 else -1)
	m.floor_layer.add_child(etch)
	spawn_vfx_flipbook("ACID", m._grid_to_world(p) + Vector2(0.0, -10.0 + m._elev_y_offset(m._get_elev(p))), 94.0, 0.50, Color(0.92, 1.0, 0.85, 0.92), 1.24)

func spawn_shockwave(grid_pos: Vector2i, radius_px: float = 140.0, rim_col: Color = Color(1.0, 0.82, 0.48, 0.42), str_val: float = 0.016) -> void:
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_shockwave_3d(grid_pos, radius_px, rim_col)
	if m.shockwave_shader == null or m.fx_layer == null:
		return
	var sw := Sprite2D.new()
	sw.texture = m.art.surf_fire_tex
	sw.position = m._grid_to_world(grid_pos) + Vector2(0.0, m._elev_y_offset(m._get_elev(grid_pos)))
	var sc: float = radius_px / 24.0
	sw.scale = Vector2(sc, sc)
	sw.z_index = 26
	sw.light_mask = 0
	var smat := ShaderMaterial.new()
	smat.shader = m.shockwave_shader
	smat.set_shader_parameter("progress", 0.0)
	smat.set_shader_parameter("strength", minf(str_val, 0.020))
	smat.set_shader_parameter("ring_width", 0.13)
	smat.set_shader_parameter("rim_color", rim_col)
	sw.material = smat
	m.fx_layer.add_child(sw)
	var tw := sw.create_tween()
	tw.tween_method(func(v: float):
		if is_instance_valid(sw):
			smat.set_shader_parameter("progress", v), 0.0, 1.0, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(sw.queue_free)

func spawn_rubble_debris(p: Vector2i, count: int = 4) -> void:
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_debris_3d(p, "STONE", clampi(count * 3, 10, 16))
	if m.art.rubble_tex == null or m.floor_layer == null:
		return
	var el: int = m._get_elev(p)
	var base_w: Vector2 = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(el))
	for _i in range(count):
		var rb := Sprite2D.new()
		rb.texture = m.art.rubble_tex
		rb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rb.position = base_w + Vector2(m.rng.randf_range(-16.0, 16.0), m.rng.randf_range(-12.0, 14.0))
		rb.rotation = m.rng.randf_range(0.0, TAU)
		var sc: float = m.rng.randf_range(0.65, 1.08)
		rb.scale = Vector2(sc, sc)
		rb.z_index = 3 if el >= 2 else (1 if el == 1 else -1)
		m.floor_layer.add_child(rb)

func spawn_wood_splinters(p: Vector2i) -> void:
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_debris_3d(p, "WOOD", 12)
	if m.art.splinter_tex == null or m.floor_layer == null:
		return
	var el: int = m._get_elev(p)
	var base_w: Vector2 = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(el))
	for _i in range(2):
		var sp := Sprite2D.new()
		sp.texture = m.art.splinter_tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.position = base_w + Vector2(m.rng.randf_range(-12.0, 12.0), m.rng.randf_range(-8.0, 10.0))
		sp.rotation = m.rng.randf_range(0.0, TAU)
		var sc: float = m.rng.randf_range(0.65, 0.90)
		sp.scale = Vector2(sc, sc)
		sp.z_index = 3 if el >= 2 else (1 if el == 1 else -1)
		m.floor_layer.add_child(sp)

func spawn_bootprint(p: Vector2i, dir: Vector2i, alpha_mult: float) -> void:
	if m.art.bootprint_tex == null or m.floor_layer == null:
		return
	var el: int = m._get_elev(p)
	var bp := Sprite2D.new()
	bp.texture = m.art.bootprint_tex
	bp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var perp := Vector2(-float(dir.y), float(dir.x)) * (4.5 if (m.wet_boot_steps % 2 == 0) else -4.5)
	bp.position = m._grid_to_world(p) + Vector2(0.0, 10.0 + m._elev_y_offset(el)) + perp
	bp.rotation = atan2(float(dir.y), float(dir.x)) + PI * 0.5
	bp.scale = Vector2(0.75, 0.75)
	bp.modulate = Color(1.0, 1.0, 1.0, clampf(alpha_mult * 0.72, 0.18, 0.72))
	bp.z_index = 3 if el >= 2 else (1 if el == 1 else -1)
	m.floor_layer.add_child(bp)
	var tw := m.create_tween()
	tw.tween_property(bp, "modulate:a", 0.0, 10.0).set_delay(2.5)
	tw.tween_callback(bp.queue_free)

func spawn_footstep_dust(world_pos: Vector2) -> void:
	var dust := CPUParticles2D.new()
	dust.position = world_pos
	dust.one_shot = true
	dust.explosiveness = 0.9
	dust.amount = 4
	dust.lifetime = 0.28
	dust.direction = Vector2(0, -1)
	dust.spread = 70.0
	dust.initial_velocity_min = 8.0
	dust.initial_velocity_max = 22.0
	dust.gravity = Vector2(0, 18)
	dust.scale_amount_min = 1.6
	dust.scale_amount_max = 3.0
	dust.color = Color(0.62, 0.58, 0.52, 0.42)
	m.fx_layer.add_child(dust)
	dust.emitting = true
	m.get_tree().create_timer(0.4).timeout.connect(dust.queue_free)

# ------------------------------------------------------------------------------
# Tactical Labels, Telegraphs, Combat Hitstop, Camera & Elemental Impact FX
# ------------------------------------------------------------------------------

func style_outlined_label(lbl: Label, out_size: int = 4) -> void:
	lbl.add_theme_color_override("font_outline_color", Color("#090d16"))
	lbl.add_theme_constant_override("outline_size", out_size)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)

func apply_telegraph_mat(line: Line2D, glow_col: Color, speed_val: float = 2.6, windup_progress: float = 0.0, threat_kind: float = 0.0, high_vis: bool = false) -> void:
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	if m.art != null and m.art.surf_fire_tex != null:
		line.texture = m.art.surf_fire_tex
		line.texture_mode = Line2D.LINE_TEXTURE_TILE
	if m.telegraph_shader != null:
		var tmat := ShaderMaterial.new()
		tmat.shader = m.telegraph_shader
		tmat.set_shader_parameter("glow_color", glow_col)
		tmat.set_shader_parameter("core_color", Color(1.0, 0.97, 0.84, 1.0))
		tmat.set_shader_parameter("flow_speed", speed_val)
		tmat.set_shader_parameter("chevron_freq", 4.5)
		tmat.set_shader_parameter("windup_progress", clampf(windup_progress, 0.0, 1.0))
		tmat.set_shader_parameter("threat_kind", clampf(threat_kind, 0.0, 1.0))
		tmat.set_shader_parameter("high_vis", 1.0 if high_vis else 0.0)
		line.material = tmat

func spawn_popup(grid_pos: Vector2i, text: String, color: Color) -> void:
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_popup_3d(grid_pos, text, color)
	var lbl := Label.new()
	lbl.text = text
	lbl.position = m._grid_to_world(grid_pos) + Vector2(-46, -42 + m._elev_y_offset(m._get_elev(grid_pos)))
	lbl.pivot_offset = Vector2(46.0, 10.0)
	lbl.scale = Vector2(1.28, 1.28)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_font_size_override("font_size", 14)
	style_outlined_label(lbl, 4)
	m.fx_layer.add_child(lbl)
	var tw := m.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "scale", Vector2(1.0, 1.0), 0.14).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(lbl, "position:y", lbl.position.y - 30.0, 0.88).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.88).set_delay(0.28)
	tw.chain().tween_callback(lbl.queue_free)

func spawn_slash_arc(grid_pos: Vector2i, col: Color) -> void:
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_slash_arc_3d(grid_pos, col)
	var arc := Line2D.new()
	arc.position = m._grid_to_world(grid_pos) + Vector2(0, -14)
	arc.width = 5.5
	arc.default_color = col
	var pts := PackedVector2Array()
	for i in range(9):
		var a: float = lerpf(-1.1, 1.1, float(i) / 8.0)
		pts.append(Vector2(cos(a) * 26.0 - 8.0, sin(a) * 26.0))
	arc.points = pts
	m.fx_layer.add_child(arc)
	var tw := m.create_tween()
	tw.set_parallel(true)
	tw.tween_property(arc, "scale", Vector2(1.35, 1.35), 0.16).set_ease(Tween.EASE_OUT)
	tw.tween_property(arc, "modulate:a", 0.0, 0.18)
	tw.chain().tween_callback(arc.queue_free)

func play_death_dissolve(ent: Dictionary) -> void:
	var raw_dead: Variant = ent.get("node")
	ent["node"] = null
	if not is_instance_valid(raw_dead):
		return
	var node_dead: Node2D = raw_dead
	var raw_spr: Variant = ent.get("sprite")
	if not is_instance_valid(raw_spr) or m.dissolve_shader == null or not m.is_inside_tree():
		node_dead.queue_free()
		return
	var spr: Sprite2D = raw_spr
	if ent.get("rig3d") != null and is_instance_valid(ent["rig3d"]):
		(ent["rig3d"] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	var raw_vis_d: Variant = ent.get("vis_root")
	var hide_parent: Node = raw_vis_d if is_instance_valid(raw_vis_d) else node_dead
	for ch in hide_parent.get_children():
		if ch != spr and ch is CanvasItem:
			(ch as CanvasItem).visible = false
	var dmat := ShaderMaterial.new()
	dmat.shader = m.dissolve_shader
	dmat.set_shader_parameter("dissolve_amount", 0.0)
	spr.material = dmat
	spawn_hit_sparks(ent["pos"], Color("#fb923c"), 18)
	var tw := node_dead.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_method(func(v: float):
		if is_instance_valid(spr) and spr.material == dmat:
			dmat.set_shader_parameter("dissolve_amount", v)
	, 0.0, 1.0, 0.48).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		if is_instance_valid(node_dead):
			node_dead.queue_free()
	)

func do_hitstop(duration: float, slow_scale: float = 0.08) -> void:
	Engine.time_scale = minf(Engine.time_scale, slow_scale)
	m.get_tree().create_timer(duration, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

func play_electrocute_fx(ent: Dictionary, intensity: int = 1) -> void:
	if ent.get("node") == null or not is_instance_valid(ent["node"]):
		return
	var node: Node2D = ent["node"]
	var world_p: Vector2 = node.position + Vector2(0.0, -16.0)
	var inten: int = clampi(intensity, 1, 3)

	if inten >= 3:
		do_hitstop(0.045, 0.28)
		do_camera_zoom_punch(m.target_zoom + 0.04)
	m.shake_strength = maxf(m.shake_strength, 2.8 + float(inten) * 1.4)

	if ent.get("sprite") != null and is_instance_valid(ent["sprite"]):
		var spr: Sprite2D = ent["sprite"]
		var base_p: Vector2 = spr.position
		var tw := m.create_tween()
		var cycles: int = 2 + inten
		for ci in range(cycles):
			var col_f := Color(1.55, 2.05, 2.35, 1.0) if (ci % 2 == 0) else Color(0.62, 0.80, 0.98, 1.0)
			var jx: float = (3.5 + float(inten) * 1.2) * (1.0 if (ci % 2 == 0) else -1.0)
			var jy: float = m.rng.randf_range(-2.2, 2.2)
			tw.tween_property(spr, "modulate", col_f, 0.04)
			tw.parallel().tween_property(spr, "position", base_p + Vector2(jx, jy), 0.04)
		tw.tween_property(spr, "modulate", Color.WHITE, 0.09)
		tw.parallel().tween_property(spr, "position", base_p, 0.09)

	var arc_cnt: int = 1 + inten
	for _a in range(arc_cnt):
		var a0 := world_p + Vector2(m.rng.randf_range(-16.0, 16.0), m.rng.randf_range(-26.0, 6.0))
		var a1 := world_p + Vector2(m.rng.randf_range(-18.0, 18.0), m.rng.randf_range(-22.0, 12.0))
		var arc := make_lightning_line(build_fractal_bolt(a0, a1, 3, 7.5), 6.5 + float(inten) * 1.2, Color("#38bdf8"), 1.45)
		m.fx_layer.add_child(arc)
		var atw := arc.create_tween()
		atw.tween_callback(func():
			if is_instance_valid(arc):
				arc.points = build_fractal_bolt(a0, a1, 3, 7.0)
		).set_delay(0.08)
		atw.tween_method(func(v: float):
			if is_instance_valid(arc) and arc.material is ShaderMaterial:
				(arc.material as ShaderMaterial).set_shader_parameter("life", v)
		, 1.0, 0.0, 0.22 + float(inten) * 0.05).set_delay(m.rng.randf_range(0.02, 0.08))
		atw.tween_callback(arc.queue_free)

	var fl := PointLight2D.new()
	fl.position = world_p
	fl.texture = m.light_tex
	fl.color = Color("#38bdf8")
	fl.energy = 1.35 + float(inten) * 0.35
	fl.texture_scale = 2.4 + float(inten) * 0.6
	fl.height = 42.0
	m.fx_layer.add_child(fl)
	var ltw := fl.create_tween()
	ltw.tween_property(fl, "energy", 0.0, 0.26 + float(inten) * 0.05)
	ltw.tween_callback(fl.queue_free)
	spawn_hit_sparks(ent["pos"], Color("#7dd3fc"), 6 + inten * 4)

func play_fire_engulf_fx(ent: Dictionary, intensity: int = 1) -> void:
	if ent.get("node") == null or not is_instance_valid(ent["node"]):
		return
	var node: Node2D = ent["node"]
	var inten: int = clampi(intensity, 1, 3)

	if inten >= 3:
		do_hitstop(0.04, 0.30)
		do_camera_zoom_punch(m.target_zoom + 0.04)
	m.shake_strength = maxf(m.shake_strength, 2.5 + float(inten) * 1.2)

	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_fire_engulf_3d(ent["pos"], inten)
		spawn_hit_sparks(ent["pos"], Color("#fb923c"), 6 + inten * 4)
		return

	if ent.get("sprite") != null and is_instance_valid(ent["sprite"]):
		var spr: Sprite2D = ent["sprite"]
		var tw := m.create_tween()
		tw.tween_property(spr, "modulate", Color(1.85, 1.22, 0.58, 1.0), 0.06)
		tw.parallel().tween_property(spr, "rotation_degrees", m.rng.randf_range(-8.0, 8.0), 0.07)
		tw.tween_property(spr, "modulate", Color(1.32, 0.92, 0.68, 1.0), 0.16)
		tw.parallel().tween_property(spr, "rotation_degrees", 0.0, 0.16)
		tw.tween_property(spr, "modulate", Color.WHITE, 0.18)

	var f_w: float = 34.0 + float(inten) * 8.0
	var f_h: float = 40.0 + float(inten) * 10.0
	var engulf := make_fire_flame_sprite(Vector2(f_w, f_h), m.rng.randf_range(0.0, 80.0), 3.6, 0.74)
	engulf.position = Vector2(0.0, -20.0 - float(inten) * 3.0)
	engulf.z_index = 12
	node.add_child(engulf)
	var ftw := m.create_tween()
	ftw.tween_property(engulf, "scale", engulf.scale * 1.12, 0.14).set_ease(Tween.EASE_OUT)
	ftw.tween_property(engulf, "modulate:a", 0.0, 0.32 + float(inten) * 0.08).set_delay(0.12)
	ftw.tween_callback(engulf.queue_free)

	if inten >= 2:
		spawn_vfx_flipbook("EXPLOSION", node.position + Vector2(0.0, -16.0), 86.0 + float(inten) * 16.0, 0.48, Color(1.0, 0.94, 0.82, 0.92), 1.26)
	spawn_hit_sparks(ent["pos"], Color("#fb923c"), 6 + inten * 4)
	var fl := PointLight2D.new()
	fl.position = node.position + Vector2(0.0, -16.0)
	fl.texture = m.light_tex
	fl.color = Color("#ff8a1f")
	fl.energy = 1.25 + float(inten) * 0.35
	fl.texture_scale = 2.4 + float(inten) * 0.6
	fl.height = 42.0
	m.fx_layer.add_child(fl)
	var ltw := fl.create_tween()
	ltw.tween_property(fl, "energy", 0.0, 0.32 + float(inten) * 0.06)
	ltw.tween_callback(fl.queue_free)

func play_boulder_slam_fx(ent: Dictionary, slam_dir: Vector2i, intensity: int = 1) -> void:
	if ent.get("node") == null or not is_instance_valid(ent["node"]):
		return
	var node: Node2D = ent["node"]
	var inten: int = clampi(intensity, 1, 3)

	do_hitstop(0.038 + float(inten) * 0.012, 0.22)
	do_camera_zoom_punch(m.target_zoom + 0.03 + float(inten) * 0.01)
	m.shake_strength = maxf(m.shake_strength, 4.8 + float(inten) * 1.6)

	if ent.get("sprite") != null and is_instance_valid(ent["sprite"]):
		var spr: Sprite2D = ent["sprite"]
		var orig_sc: Vector2 = spr.scale
		var horiz: bool = absi(slam_dir.x) >= absi(slam_dir.y)
		var squash := Vector2(orig_sc.x * 0.66, orig_sc.y * 1.28) if horiz else Vector2(orig_sc.x * 1.30, orig_sc.y * 0.66)
		var tilt: float = (16.0 if slam_dir.x >= 0 else -16.0) * (1.0 + float(inten - 1) * 0.18)
		var tw := m.create_tween()
		tw.tween_property(spr, "scale", squash, 0.05).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(spr, "rotation_degrees", tilt, 0.05)
		tw.tween_property(spr, "scale", orig_sc * Vector2(1.09, 0.94), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(spr, "rotation_degrees", -tilt * 0.22, 0.10)
		tw.tween_property(spr, "scale", orig_sc, 0.11).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(spr, "rotation_degrees", 0.0, 0.11)

	var ring := Line2D.new()
	ring.position = node.position + Vector2(0.0, 4.0)
	ring.width = 3.2 + float(inten) * 1.0
	ring.default_color = Color(0.95, 0.82, 0.55, 0.72)
	var pts := PackedVector2Array()
	for i in range(21):
		var a: float = (TAU * float(i)) / 20.0
		pts.append(Vector2(cos(a) * 15.0, sin(a) * 10.0))
	ring.points = pts
	ring.scale = Vector2(0.3, 0.3)
	m.fx_layer.add_child(ring)
	var rtw := m.create_tween()
	rtw.set_parallel(true)
	rtw.tween_property(ring, "scale", Vector2(2.1 + float(inten) * 0.45, 2.1 + float(inten) * 0.45), 0.26).set_ease(Tween.EASE_OUT)
	rtw.tween_property(ring, "modulate:a", 0.0, 0.26).set_ease(Tween.EASE_IN)
	rtw.chain().tween_callback(ring.queue_free)

	spawn_vfx_flipbook("IMPACT", node.position + Vector2(0.0, -6.0), 84.0 + float(inten) * 18.0, 0.42, Color(1.0, 0.95, 0.88, 0.90), 1.16)
	spawn_hit_sparks(ent["pos"], Color("#d6c2a3"), 9 + inten * 4)

func apply_camera_zoom() -> void:
	if _zoom_tween != null and is_instance_valid(_zoom_tween):
		_zoom_tween.kill()
		_zoom_tween = null
	if m.realtime_mode:
		return
	var tw := m.create_tween()
	var dur: float = 0.08 if bool(m.get("reduced_motion_enabled")) else 0.36
	tw.tween_property(m.cam, "zoom", Vector2(m.target_zoom, m.target_zoom), dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_zoom_tween = tw

func do_camera_zoom_punch(peak_zoom: float) -> void:
	var punch: float = clampf(peak_zoom, m.target_zoom + 0.025, m.target_zoom + 0.055)
	var tw := m.create_tween()
	tw.tween_property(m.cam, "zoom", Vector2(punch, punch), 0.06).set_ease(Tween.EASE_OUT)
	tw.tween_property(m.cam, "zoom", Vector2(m.target_zoom, m.target_zoom), 0.16).set_ease(Tween.EASE_IN_OUT)

func spawn_hit_sparks(grid_pos: Vector2i, col: Color, amt: int) -> void:
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_hit_sparks_3d(grid_pos, col, amt)
		return
	var p := CPUParticles2D.new()
	p.position = m._grid_to_world(grid_pos) + Vector2(0, -10)
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amt
	p.lifetime = 0.32
	p.spread = 180.0
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 115.0
	p.gravity = Vector2(0, 140)
	p.scale_amount_min = 1.8
	p.scale_amount_max = 3.6
	p.color = col
	m.fx_layer.add_child(p)
	p.emitting = true
	m.get_tree().create_timer(0.50).timeout.connect(p.queue_free)

func spawn_spell_cast_flash(grid_pos: Vector2i, col: Color) -> void:
	if m.diorama_3d != null and m.diorama_3d.active:
		var p3 := Vector3((float(grid_pos.x) + 0.5) * 2.0, m.diorama_3d.sample_height_3d(m._grid_to_world(grid_pos)) + 1.25, (float(grid_pos.y) + 0.5) * 2.0)
		m.diorama_3d.spawn_flash_light_3d(p3, col, 4.2, 0.28)
		return
	var fl := PointLight2D.new()
	fl.position = m._grid_to_world(grid_pos)
	fl.texture = m.light_tex
	fl.color = col
	fl.energy = 1.45
	fl.texture_scale = 2.6
	fl.height = 38.0
	m.fx_layer.add_child(fl)
	var tw := m.create_tween()
	tw.tween_property(fl, "energy", 0.0, 0.26).set_ease(Tween.EASE_OUT)
	tw.tween_callback(fl.queue_free)
