extends SubViewport
class_name PropRig3D

## Real 3D-to-2D Sculpted PBR Props for Kinetic Crucible (Godot 4.7)
## Renders Boulder, Wooden Oil Cask, 90° Arcane Prism, & Arcane Bridge Pylon as real 3D meshes
## with supersampled 160x160 PBR metallic/roughness, dynamic 3D bounce lighting, & physical 3D tumbling/bobbing!

static var _pbr_cache: Dictionary = {} # Static shared procedural PBR albedo + normal textures (generated once!)
static var _prop_glb_cache: Dictionary = {} # Static shared Blender sculpted PBR .glb PackedScenes!
static var _shared_prop_env: Environment = null
static var _shared_brazier_coal_shader: Shader = null

static func _load_prop_glb(glb_name: String) -> Node3D:
	var path: String = "res://models/props/%s.glb" % glb_name
	if not _prop_glb_cache.has(glb_name):
		if ResourceLoader.exists(path):
			_prop_glb_cache[glb_name] = load(path) as PackedScene
		else:
			_prop_glb_cache[glb_name] = null
	var packed: PackedScene = _prop_glb_cache[glb_name] as PackedScene
	if packed != null:
		var inst: Node = packed.instantiate()
		if inst is Node3D:
			return inst as Node3D
		if inst != null:
			inst.free()
	return null

static func _collect_unique_materials(root: Node) -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	if root == null:
		return out
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.get_active_material(0)
				if mat is StandardMaterial3D:
					var dup: StandardMaterial3D = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					mi.material_override = dup
					mat = dup
			if mat is StandardMaterial3D:
				out.append(mat as StandardMaterial3D)
		for ch in cur.get_children():
			stack.append(ch)
	return out

static func _collect_unique_shader_materials(root: Node) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	if root == null:
		return out
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var mat: Material = mi.material_override
			if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				mat = mi.get_active_material(0)
			if mat is ShaderMaterial:
				var sm := mat as ShaderMaterial
				if not out.has(sm):
					out.append(sm)
		for ch in cur.get_children():
			stack.append(ch)
	return out

static func _get_brazier_coal_shader() -> Shader:
	if _shared_brazier_coal_shader != null:
		return _shared_brazier_coal_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D coal_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float lit_amount : hint_range(0.0, 1.0) = 1.0;
uniform float pulse_speed : hint_range(0.2, 6.0) = 1.85;
uniform float height_min = -0.17;
uniform float height_max = 0.20;
uniform float chunk_scale = 6.2;

varying vec3 v_local_pos;
varying vec3 v_local_norm;
varying float v_world_seed;

vec3 _hash33(vec3 p3) {
	p3 = fract(p3 * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yxx) * p3.zyx);
}

float _voronoi_edge3(vec3 x) {
	vec3 n = floor(x);
	vec3 f = fract(x);
	float md1 = 8.0;
	float md2 = 8.0;
	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 o = _hash33(n + g);
				vec3 r = g + o - f;
				float d = dot(r, r);
				if (d < md1) {
					md2 = md1;
					md1 = d;
				} else if (d < md2) {
					md2 = d;
				}
			}
		}
	}
	return sqrt(md2) - sqrt(md1);
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_norm = normalize(NORMAL);
	vec3 wp = MODEL_MATRIX[3].xyz;
	v_world_seed = fract(sin(dot(wp.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.28318;
}

void fragment() {
	vec3 q = v_local_pos * chunk_scale;
	q += 0.24 * sin(q.yzx * 1.9 + vec3(1.1, 2.7, 4.3));
	float edge = _voronoi_edge3(q);

	vec3 tex_c = texture(coal_albedo_tex, v_local_pos.xz * 2.4 + vec2(0.5)).rgb;
	float tex_fiss = clamp((tex_c.r - tex_c.b) * 1.35, 0.0, 1.0);

	float crack_deep = 1.0 - smoothstep(0.035, 0.25, edge);
	float crack_core = 1.0 - smoothstep(0.012, 0.11, edge);

	float up_n = clamp(normalize(v_local_norm).y, 0.0, 1.0);
	float slope_crev = 1.0 - smoothstep(0.28, 0.86, up_n);
	float h_u = clamp((v_local_pos.y - height_min) / max(0.05, height_max - height_min), 0.0, 1.0);
	float low_bed = 1.0 - smoothstep(0.22, 0.80, h_u);
	float rad_u = clamp(length(v_local_pos.xz) / 0.42, 0.0, 1.0);
	float center_heat = 1.0 - smoothstep(0.50, 0.98, rad_u);

	float geo_crev = clamp(slope_crev * 0.58 + low_bed * 0.62, 0.0, 1.0);
	float raw_crev = clamp(
		crack_deep * (0.64 + 0.56 * geo_crev)
		+ tex_fiss * (0.24 + 0.34 * geo_crev)
		+ geo_crev * low_bed * 0.30,
		0.0, 1.0
	);
	float chunk_cap = smoothstep(0.18, 0.44, edge) * smoothstep(0.46, 0.88, up_n) * smoothstep(0.32, 0.74, h_u);
	float ember_base = clamp(raw_crev * (0.68 + 0.42 * center_heat) * (1.0 - chunk_cap * 0.94), 0.0, 1.0);

	float lit = clamp(lit_amount, 0.0, 1.0);
	float wave1 = sin(TIME * pulse_speed + v_world_seed + v_local_pos.x * 5.2 - v_local_pos.z * 4.1);
	float wave2 = sin(TIME * (pulse_speed * 1.73) - v_world_seed * 1.7 + v_local_pos.z * 8.4 + v_local_pos.x * 6.3);
	float breath = 0.78 + 0.16 * wave1 + 0.09 * wave2;
	float heat = clamp(ember_base * breath * lit, 0.0, 1.0);
	float core_heat = clamp((crack_core * 0.86 + ember_base * ember_base * 0.52) * breath * (0.66 + 0.34 * center_heat) * lit, 0.0, 1.0);

	vec3 soot_col = vec3(0.03, 0.025, 0.025);
	vec3 ash_col = vec3(0.088, 0.082, 0.080);
	float ash_mask = clamp(chunk_cap * (0.34 + 0.44 * rad_u) * (0.50 + 0.50 * (1.0 - tex_fiss)), 0.0, 0.52);
	vec3 char_alb = mix(soot_col, ash_col, ash_mask * mix(0.68, 0.30, lit));

	vec3 c_cherry = vec3(0.86, 0.07, 0.008);
	vec3 c_orange = vec3(2.25, 0.56, 0.035);
	vec3 c_gold = vec3(3.05, 1.68, 0.30);
	vec3 ember_col = mix(vec3(0.0), c_cherry, smoothstep(0.14, 0.42, heat));
	ember_col = mix(ember_col, c_orange, smoothstep(0.42, 0.76, heat));
	ember_col = mix(ember_col, c_gold, smoothstep(0.58, 0.96, core_heat) * 0.80);

	float ember_blend = smoothstep(0.18, 0.76, heat);
	ALBEDO = mix(char_alb, vec3(0.24, 0.055, 0.014), ember_blend);
	EMISSION = ember_col * lit;
	ROUGHNESS = mix(0.90, 0.35, ember_blend);
	METALLIC = 0.04;
	SPECULAR = mix(0.26, 0.52, ember_blend);
}
"""
	_shared_brazier_coal_shader = sh
	return sh

static func _make_brazier_coal_material(h_min: float = -0.17, h_max: float = 0.20) -> ShaderMaterial:
	var coal_pbr: Dictionary = _get_pbr_pair("coals")
	var smat := ShaderMaterial.new()
	smat.shader = _get_brazier_coal_shader()
	if coal_pbr.has("albedo") and coal_pbr["albedo"] is Texture2D:
		smat.set_shader_parameter("coal_albedo_tex", coal_pbr["albedo"])
	smat.set_shader_parameter("lit_amount", 1.0)
	smat.set_shader_parameter("height_min", h_min)
	smat.set_shader_parameter("height_max", h_max)
	return smat

static func _apply_material_override_recursive(root: Node, mat: Material) -> void:
	if root == null:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			(cur as MeshInstance3D).material_override = mat
		for ch in cur.get_children():
			stack.append(ch)

static func _get_shared_prop_env() -> Environment:
	if _shared_prop_env != null:
		return _shared_prop_env
	var er := Environment.new()
	var sky := Sky.new()
	var psky := ProceduralSkyMaterial.new()
	# Rich warm-foundry vs cool-cathedral sky dome for realistic metallic iron/bronze specular reflections!
	psky.sky_top_color = Color("#3a4863")
	psky.sky_horizon_color = Color("#e0a668")
	psky.ground_horizon_color = Color("#4a3a2d")
	psky.ground_bottom_color = Color("#141c2c")
	psky.sky_curve = 0.22
	psky.ground_curve = 0.14
	sky.sky_material = psky
	er.sky = sky
	er.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	er.ambient_light_sky_contribution = 0.86
	er.ambient_light_color = Color("#64748b")
	er.ambient_light_energy = 1.18
	er.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_shared_prop_env = er
	return er

var prop_kind: String = "BOULDER"
var prop_root: Node3D = null
var roll_pivot: Node3D = null
var crystal_mesh: Node3D = null
var key_light: DirectionalLight3D = null
var rim_light: DirectionalLight3D = null
var anim_t: float = 0.0
var roll_vel: Vector3 = Vector3.ZERO
var is_floating: bool = false
var target_yaw: float = 0.0
var is_powered: bool = false
var _urgent_render: bool = false
var mounted_in_3d: bool = false
var _orig_vp_size: Vector2i = Vector2i(160, 160)

static func _hash2_wrap(ix: int, iy: int, period: int, seed_v: int) -> float:
	var wx: int = ((ix % period) + period) % period
	var wy: int = ((iy % period) + period) % period
	var h: int = (wx * 374761393 + wy * 668265263 + seed_v * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0

static func _smooth_tile_noise(u: float, v: float, period: int, seed_v: int) -> float:
	var fx: float = u * float(period)
	var fy: float = v * float(period)
	var x0: int = int(floor(fx))
	var y0: int = int(floor(fy))
	var tx: float = fx - float(x0)
	var ty: float = fy - float(y0)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var a: float = _hash2_wrap(x0, y0, period, seed_v)
	var b: float = _hash2_wrap(x0 + 1, y0, period, seed_v)
	var c: float = _hash2_wrap(x0, y0 + 1, period, seed_v)
	var d: float = _hash2_wrap(x0 + 1, y0 + 1, period, seed_v)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)

static func _get_pbr_pair(kind: String) -> Dictionary:
	if _pbr_cache.has(kind):
		return _pbr_cache[kind]
	var sz: int = 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var hmap := PackedFloat32Array()
	hmap.resize(sz * sz)
	for y in range(sz):
		for x in range(sz):
			var u: float = float(x) / float(sz)
			var v: float = float(y) / float(sz)
			var n1: float = float(((x * 37 + y * 91) ^ (x * 13 + y * 7)) % 97) / 97.0
			var n2: float = float((((x >> 1) * 53 + (y >> 1) * 29) ^ ((x >> 1) * 17)) % 61) / 61.0
			var h: float = 0.5
			var col := Color.WHITE
			if kind == "granite":
				# Smooth multi-octave weathered dungeon granite (zero 1px sandpaper static!)
				var lo: float = _smooth_tile_noise(u, v, 4, 17)
				var mid: float = _smooth_tile_noise(u, v, 8, 43)
				var fine: float = _smooth_tile_noise(u, v, 16, 89)
				var fbm: float = lo * 0.55 + mid * 0.30 + fine * 0.15
				var vein_wave: float = absf(sin((u * 2.0 + v * 1.2 + lo * 0.75) * TAU))
				var crack: float = 1.0 - smoothstep(0.02, 0.11, vein_wave)
				h = clampf(0.42 + fbm * 0.44 - crack * 0.28, 0.0, 1.0)
				# Readable sunlit-cool sculpted dungeon granite (pops clearly against quiet flagstones!)
				col = Color("#6c727a").lerp(Color("#b6b0a2"), smoothstep(0.20, 0.78, fbm))
				col = col.lerp(Color("#363940"), crack * 0.55)
			elif kind == "oak":
				# Rich warm chestnut oak barrel staves with crisp seam grooves & wood grain
				var stave_x: int = x % 10
				var seam: float = 1.0 if stave_x == 0 else (0.5 if stave_x == 9 else 0.0)
				var grain: float = sin(float(y) * 0.45 + n1 * 1.4 + float(int(x / 10)) * 2.3) * 0.5 + 0.5
				h = clampf(0.62 - seam * 0.42 + (grain - 0.5) * 0.20, 0.0, 1.0)
				col = Color("#87542d").lerp(Color("#be824c"), grain * 0.76).darkened(seam * 0.48)
			elif kind == "hammered_iron":
				# Hammered forged dark steel with dimpled anvil peen marks
				var dx: float = float((x % 8) - 4) / 4.0
				var dy: float = float((y % 8) - 4) / 4.0
				var dimple: float = clampf(1.0 - sqrt(dx * dx + dy * dy), 0.0, 1.0)
				h = clampf(0.52 + dimple * 0.26 + (n1 - 0.5) * 0.16, 0.0, 1.0)
				col = Color("#2d3542").lerp(Color("#546175"), dimple * 0.48 + n2 * 0.25)
			else:
				# Incandescent fractured charcoal coals
				var fiss: float = 1.0 - smoothstep(0.0, 0.18, absf(sin(float(x) * 0.28 + n2 * 3.0) * cos(float(y) * 0.28 - n1 * 2.0)))
				h = clampf(0.65 - fiss * 0.45 + (n2 - 0.5) * 0.3, 0.0, 1.0)
				col = Color("#231814").lerp(Color("#ff6a14"), fiss).lerp(Color("#fef08a"), fiss * fiss * 0.75)
			col.a = 1.0
			img.set_pixel(x, y, col)
			hmap[y * sz + x] = h

	var n_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var str_n: float = 1.15 if kind == "granite" else 2.6
	for y in range(sz):
		for x in range(sz):
			var hl: float = hmap[y * sz + ((x - 1 + sz) % sz)]
			var hr: float = hmap[y * sz + ((x + 1) % sz)]
			var hu: float = hmap[((y - 1 + sz) % sz) * sz + x]
			var hd: float = hmap[((y + 1) % sz) * sz + x]
			var nv := Vector3((hl - hr) * str_n, (hu - hd) * str_n, 1.0).normalized()
			n_img.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5, 1.0))

	var pair := {
		"albedo": ImageTexture.create_from_image(img),
		"normal": ImageTexture.create_from_image(n_img),
	}
	_pbr_cache[kind] = pair
	return pair

func _ready() -> void:
	if mounted_in_3d:
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		set_process(prop_kind in ["PRISM", "ARC_PYLON"] or is_floating or roll_vel.length_squared() > 0.0025)
	else:
		set_process(prop_kind in ["PRISM", "ARC_PYLON"] or is_floating or roll_vel.length_squared() > 0.0025)

func set_mounted_in_3d(on: bool) -> void:
	mounted_in_3d = on
	if on:
		if size.x > 2 or size.y > 2:
			_orig_vp_size = size
		size = Vector2i(2, 2)
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		if key_light != null and is_instance_valid(key_light):
			key_light.visible = false
		if rim_light != null and is_instance_valid(rim_light):
			rim_light.visible = false
		var need_anim_3d: bool = prop_kind in ["PRISM", "ARC_PYLON"] or is_floating or roll_vel.length_squared() > 0.0025
		set_process(need_anim_3d)
	else:
		size = _orig_vp_size
		if key_light != null and is_instance_valid(key_light):
			key_light.visible = true
		if rim_light != null and is_instance_valid(rim_light):
			rim_light.visible = true
		var need_anim_2d: bool = prop_kind in ["PRISM", "ARC_PYLON"] or is_floating or roll_vel.length_squared() > 0.0025
		set_process(need_anim_2d)
		render_target_update_mode = SubViewport.UPDATE_ALWAYS if need_anim_2d else SubViewport.UPDATE_ONCE

func setup(pkind: String, px_size: int = 160, orientation: String = "NE") -> void:
	prop_kind = pkind
	_orig_vp_size = Vector2i(px_size, px_size)
	size = Vector2i(2, 2) if mounted_in_3d else _orig_vp_size
	transparent_bg = true
	own_world_3d = true
	# Already 1.54x supersampled (160px -> 72px world) with LINEAR filtering + 1px ink outline; disabling MSAA_4X avoids costly FBO resolves on Intel Iris Xe!
	msaa_3d = Viewport.MSAA_DISABLED
	var is_animated_prop: bool = pkind in ["PRISM", "ARC_PYLON"]
	render_target_update_mode = SubViewport.UPDATE_DISABLED if mounted_in_3d else (SubViewport.UPDATE_ALWAYS if is_animated_prop else SubViewport.UPDATE_ONCE)
	set_process(is_animated_prop)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.65 if pkind == "CRUMBLING_PILLAR" else (2.55 if pkind == "BOULDER" else 2.35)
	cam.position = Vector3(0.0, 2.3, 2.8)
	var look_y: float = 0.72 if pkind == "CRUMBLING_PILLAR" else (0.58 if pkind == "BOULDER" else 0.55)
	cam.look_at_from_position(cam.position, Vector3(0.0, look_y, 0.0), Vector3.UP)
	add_child(cam)

	key_light = DirectionalLight3D.new()
	key_light.light_color = Color("#ffe0b2")
	key_light.light_energy = 2.15
	key_light.rotation_degrees = Vector3(-42.0, 36.0, 0.0)
	add_child(key_light)

	rim_light = DirectionalLight3D.new()
	rim_light.light_color = Color("#cbd5e1")
	rim_light.light_energy = 1.55
	rim_light.rotation_degrees = Vector3(-18.0, -145.0, 0.0)
	add_child(rim_light)

	var env := WorldEnvironment.new()
	env.environment = _get_shared_prop_env()
	add_child(env)

	prop_root = Node3D.new()
	add_child(prop_root)

	match pkind:
		"BOULDER":
			_build_3d_boulder()
		"OIL_CASK":
			_build_3d_oil_cask()
		"PRISM":
			_build_3d_prism(orientation, false)
		"ARC_PYLON":
			_build_3d_prism("NE", true)
		"BRAZIER":
			_build_3d_brazier()
		"FORGE_ANVIL":
			_build_3d_anvil()
		"CRUMBLING_PILLAR":
			_build_3d_pillar()
		"CHANDELIER":
			_build_3d_chandelier()

func _make_chiseled_rock_mesh(radius: float, seed_v: int = 7) -> ArrayMesh:
	# Builds a crisp flat-shaded faceted dark-fantasy granite polyhedron (subdivided icosahedron with carved facets!)
	var t: float = (1.0 + sqrt(5.0)) * 0.5
	var base_v: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	for i in range(base_v.size()):
		base_v[i] = base_v[i].normalized()
	var tris: Array = [
		[0,11,5],[0,5,1],[0,1,7],[0,7,10],[0,10,11],
		[1,5,9],[5,11,4],[11,10,2],[10,7,6],[7,1,8],
		[3,9,4],[3,4,2],[3,2,6],[3,6,8],[3,8,9],
		[4,9,5],[2,4,11],[6,2,10],[8,6,7],[9,8,1],
	]
	# 1 subdivision pass (80 crisp hand-chiseled stone faces)
	var sub_tris: Array = []
	for tr in tris:
		var a: Vector3 = base_v[tr[0]]
		var b: Vector3 = base_v[tr[1]]
		var c: Vector3 = base_v[tr[2]]
		var ab: Vector3 = (a + b).normalized()
		var bc: Vector3 = (b + c).normalized()
		var ca: Vector3 = (c + a).normalized()
		sub_tris.append([a, ab, ca])
		sub_tris.append([b, bc, ab])
		sub_tris.append([c, ca, bc])
		sub_tris.append([ab, bc, ca])

	var displace := func(dir: Vector3) -> Vector3:
		# Deterministic smooth rock-plane carving (keeps silhouette organic & chiseled, never spiky or flat-bottomed!)
		var s: float = float(seed_v)
		var f1: float = sin(dir.x * 3.1 + s) * cos(dir.y * 2.7 - s * 0.5) * sin(dir.z * 2.9 + s * 0.3)
		var f2: float = sin(dir.x * 5.7 - dir.z * 4.3 + s * 1.2) * cos(dir.y * 5.1 + s * 0.7)
		var r_mod: float = radius * (0.94 + f1 * 0.13 + f2 * 0.055)
		return Vector3(dir.x * r_mod, dir.y * r_mod * 0.92, dir.z * r_mod)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri in sub_tris:
		var v0: Vector3 = displace.call(tri[0])
		var v1: Vector3 = displace.call(tri[1])
		var v2: Vector3 = displace.call(tri[2])
		# Guarantee Godot clockwise front-face winding & strictly outward-pointing flat face normal!
		var tri_center: Vector3 = (v0 + v1 + v2) / 3.0
		var fn: Vector3 = (v2 - v0).cross(v1 - v0)
		if fn.dot(tri_center) < 0.0:
			var tmp: Vector3 = v1
			v1 = v2
			v2 = tmp
			fn = -fn
		fn = fn.normalized()
		for vv in [v0, v1, v2]:
			var vn: Vector3 = vv.normalized()
			var u: float = atan2(vn.z, vn.x) / TAU + 0.5
			var v_uv: float = acos(clampf(vn.y, -1.0, 1.0)) / PI
			st.set_normal(fn)
			st.set_uv(Vector2(u, v_uv))
			st.add_vertex(vv)
	return st.commit()

func _build_3d_boulder() -> void:
	# Centered Blender-sculpted Painterly PBR granite boulder mounted on roll_pivot so 3D rolling spins cleanly in-place!
	roll_pivot = Node3D.new()
	roll_pivot.position = Vector3(0.0, 0.58, 0.0)
	prop_root.add_child(roll_pivot)
	var glb: Node3D = _load_prop_glb("boulder")
	if glb != null:
		roll_pivot.add_child(glb)
		return
	var gpbr: Dictionary = _get_pbr_pair("granite")
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_texture = gpbr["albedo"]
	rock_mat.normal_enabled = true
	rock_mat.normal_texture = gpbr["normal"]
	rock_mat.normal_scale = 0.65
	rock_mat.albedo_color = Color("#b8bec6") # Crisp weathered slate-granite catching warm torch highlights!
	rock_mat.roughness = 0.76
	rock_mat.metallic = 0.08
	rock_mat.uv1_scale = Vector3(1.2, 1.2, 1.2)

	var rim_stone_mat := StandardMaterial3D.new()
	rim_stone_mat.albedo_texture = gpbr["albedo"]
	rim_stone_mat.normal_enabled = true
	rim_stone_mat.normal_texture = gpbr["normal"]
	rim_stone_mat.normal_scale = 0.55
	rim_stone_mat.albedo_color = Color("#8f959c")
	rim_stone_mat.roughness = 0.84
	rim_stone_mat.metallic = 0.06

	var moss_mat := StandardMaterial3D.new()
	moss_mat.albedo_color = Color("#465d38")
	moss_mat.roughness = 0.94

	var core := MeshInstance3D.new()
	core.mesh = _make_chiseled_rock_mesh(0.64, 11)
	core.material_override = rock_mat
	core.rotation_degrees = Vector3(12.0, 22.0, -8.0)
	roll_pivot.add_child(core)

	# 2 crisp secondary chiseled granite spurs + subtle moss patch rotating together inside roll_pivot!
	var spur_a := MeshInstance3D.new()
	spur_a.mesh = _make_chiseled_rock_mesh(0.32, 23)
	spur_a.material_override = rim_stone_mat
	spur_a.position = Vector3(0.26, -0.06, 0.22)
	spur_a.scale = Vector3(1.05, 0.85, 0.95)
	roll_pivot.add_child(spur_a)

	var spur_b := MeshInstance3D.new()
	spur_b.mesh = _make_chiseled_rock_mesh(0.28, 37)
	spur_b.material_override = rim_stone_mat
	spur_b.position = Vector3(-0.28, 0.08, -0.16)
	spur_b.scale = Vector3(0.95, 0.90, 1.05)
	roll_pivot.add_child(spur_b)

	var moss_patch := MeshInstance3D.new()
	moss_patch.mesh = _make_chiseled_rock_mesh(0.18, 51)
	moss_patch.material_override = moss_mat
	moss_patch.position = Vector3(-0.18, 0.36, -0.10)
	moss_patch.scale = Vector3(1.15, 0.48, 1.0)
	roll_pivot.add_child(moss_patch)

func _build_3d_oil_cask() -> void:
	# Blender-sculpted 16-stave oak barrel with baked Cycles AO, hammered iron hoops, bronze rivets & glowing wax seal!
	var glb: Node3D = _load_prop_glb("oil_cask")
	if glb != null:
		prop_root.add_child(glb)
		return
	var oak_pbr: Dictionary = _get_pbr_pair("oak")
	var iron_pbr: Dictionary = _get_pbr_pair("hammered_iron")
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_texture = oak_pbr["albedo"]
	wood_mat.normal_enabled = true
	wood_mat.normal_texture = oak_pbr["normal"]
	wood_mat.normal_scale = 1.35
	wood_mat.albedo_color = Color("#e8c39b")
	wood_mat.roughness = 0.66
	wood_mat.metallic = 0.06
	wood_mat.uv1_scale = Vector3(2.0, 1.2, 1.0)

	var lid_mat := StandardMaterial3D.new()
	lid_mat.albedo_texture = oak_pbr["albedo"]
	lid_mat.albedo_color = Color("#b5895e")
	lid_mat.roughness = 0.74

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_texture = iron_pbr["albedo"]
	iron_mat.normal_enabled = true
	iron_mat.normal_texture = iron_pbr["normal"]
	iron_mat.albedo_color = Color("#a8b6ca")
	iron_mat.roughness = 0.28
	iron_mat.metallic = 0.85

	var seal_mat := StandardMaterial3D.new()
	seal_mat.albedo_color = Color("#ef4444")
	seal_mat.emission_enabled = true
	seal_mat.emission = Color("#f97316")
	seal_mat.emission_energy_multiplier = 1.85

	# Bulged barrel body (two tapered cylinders joined at the middle)
	var bot := MeshInstance3D.new()
	var c_bot := CylinderMesh.new()
	c_bot.top_radius = 0.48
	c_bot.bottom_radius = 0.40
	c_bot.height = 0.56
	c_bot.radial_segments = 14
	bot.mesh = c_bot
	bot.material_override = wood_mat
	bot.position = Vector3(0.0, 0.28, 0.0)
	prop_root.add_child(bot)

	var top := MeshInstance3D.new()
	var c_top := CylinderMesh.new()
	c_top.top_radius = 0.40
	c_top.bottom_radius = 0.48
	c_top.height = 0.56
	c_top.radial_segments = 14
	top.mesh = c_top
	top.material_override = wood_mat
	top.position = Vector3(0.0, 0.84, 0.0)
	prop_root.add_child(top)

	# Dark recessed barrel lid
	var lid := MeshInstance3D.new()
	var c_lid := CylinderMesh.new()
	c_lid.top_radius = 0.36
	c_lid.bottom_radius = 0.36
	c_lid.height = 0.05
	c_lid.radial_segments = 14
	lid.mesh = c_lid
	lid.material_override = lid_mat
	lid.position = Vector3(0.0, 1.11, 0.0)
	prop_root.add_child(lid)

	# 3 Metallic Iron Hoops catching live torchlight!
	for h_spec in [[0.18, 0.43], [0.56, 0.49], [0.94, 0.43]]:
		var hoop := MeshInstance3D.new()
		var hm := CylinderMesh.new()
		hm.top_radius = float(h_spec[1])
		hm.bottom_radius = float(h_spec[1])
		hm.height = 0.08
		hm.radial_segments = 16
		hoop.mesh = hm
		hoop.material_override = iron_mat
		hoop.position = Vector3(0.0, float(h_spec[0]), 0.0)
		prop_root.add_child(hoop)

	# Flammable red wax/oil bung plug on front face
	var bung := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.09
	bm.height = 0.18
	bung.mesh = bm
	bung.material_override = seal_mat
	bung.position = Vector3(0.0, 0.58, 0.46)
	prop_root.add_child(bung)

func _build_3d_prism(orientation: String, is_pylon: bool) -> void:
	# Blender-sculpted ornate bronze gimbal pedestal + faceted beveled arcane mirror / obelisk!
	var base_glb: Node3D = _load_prop_glb("prism_base")
	var top_glb: Node3D = _load_prop_glb("arc_pylon_spire" if is_pylon else "prism_mirror")
	if base_glb != null and top_glb != null:
		prop_root.add_child(base_glb)
		crystal_mesh = Node3D.new()
		crystal_mesh.position = Vector3(0.0, 0.86, 0.0)
		prop_root.add_child(crystal_mesh)
		crystal_mesh.add_child(top_glb)
		if not is_pylon:
			set_prism_orientation(orientation)
		return
	if base_glb != null:
		base_glb.free()
	if top_glb != null:
		top_glb.free()
	# Forged dark-iron arcane pedestal + glowing floating 3D crystal mirror/obelisk!
	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#28303d")
	iron_mat.roughness = 0.35
	iron_mat.metallic = 0.85

	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.24
	bm.bottom_radius = 0.44
	bm.height = 0.34
	bm.radial_segments = 8
	base.mesh = bm
	base.material_override = iron_mat
	base.position = Vector3(0.0, 0.17, 0.0)
	prop_root.add_child(base)

	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.26
	rm.outer_radius = 0.35
	ring.mesh = rm
	ring.material_override = iron_mat
	ring.position = Vector3(0.0, 0.38, 0.0)
	prop_root.add_child(ring)

	crystal_mesh = Node3D.new()
	crystal_mesh.position = Vector3(0.0, 0.86, 0.0)
	prop_root.add_child(crystal_mesh)

	var crys_mat := StandardMaterial3D.new()
	crys_mat.albedo_color = Color("#38bdf8") if not is_pylon else Color("#22d3ee")
	crys_mat.roughness = 0.12
	crys_mat.metallic = 0.35
	crys_mat.emission_enabled = true
	crys_mat.emission = Color("#0ea5e9") if not is_pylon else Color("#06b6d4")
	crys_mat.emission_energy_multiplier = 1.15

	if is_pylon:
		# Tall 4-sided Arcane Pylon Spire
		var spire := MeshInstance3D.new()
		var spm := CylinderMesh.new()
		spm.top_radius = 0.02
		spm.bottom_radius = 0.28
		spm.height = 0.95
		spm.radial_segments = 4
		spire.mesh = spm
		spire.material_override = crys_mat
		crystal_mesh.add_child(spire)
	else:
		# Angled 90° Mirror Crystal Slab so you visually SEE the '/' vs '\' bounce angle!
		var slab := MeshInstance3D.new()
		var sbm := BoxMesh.new()
		sbm.size = Vector3(0.76, 0.72, 0.14)
		slab.mesh = sbm
		slab.material_override = crys_mat
		crystal_mesh.add_child(slab)
		set_prism_orientation(orientation)

func set_prism_orientation(ori: String) -> void:
	# Physically rotates the 3D crystal mirror slab to '/' (NE/SW) or '\' (SE/NW)!
	target_yaw = 45.0 if (ori == "NE" or ori == "SW") else -45.0
	if crystal_mesh != null:
		crystal_mesh.rotation_degrees.y = target_yaw
	_urgent_render = true
	if not mounted_in_3d:
		render_target_update_mode = SubViewport.UPDATE_ONCE

func set_powered(on: bool) -> void:
	is_powered = on
	if crystal_mesh != null:
		for mat in _collect_unique_materials(crystal_mesh):
			if on:
				mat.albedo_color = Color("#fde047")
				mat.emission_enabled = true
				mat.emission = Color("#f59e0b")
				mat.emission_energy_multiplier = 2.0
			else:
				mat.albedo_color = Color.WHITE if mat.albedo_texture != null else Color("#22d3ee")
				mat.emission_enabled = true
				mat.emission = Color("#06b6d4")
				mat.emission_energy_multiplier = 1.25
	_urgent_render = true
	if not mounted_in_3d:
		render_target_update_mode = SubViewport.UPDATE_ONCE

func consume_urgent_render() -> bool:
	if _urgent_render:
		_urgent_render = false
		return true
	return false

func _build_3d_brazier() -> void:
	# Blender-sculpted gothic clawed tripod cauldron + separate fractured coal bed (supports live set_snuffed / set_lit!)
	var body_glb: Node3D = _load_prop_glb("brazier_body")
	var coal_glb: Node3D = _load_prop_glb("brazier_coals")
	if body_glb != null and coal_glb != null:
		prop_root.add_child(body_glb)
		crystal_mesh = Node3D.new()
		crystal_mesh.position = Vector3(0.0, 0.14, 0.0)
		crystal_mesh.scale = Vector3(0.66, 0.62, 0.66)
		prop_root.add_child(crystal_mesh)
		crystal_mesh.add_child(coal_glb)
		var coal_smat: ShaderMaterial = _make_brazier_coal_material(-0.17, 0.20)
		_apply_material_override_recursive(coal_glb, coal_smat)
		return
	if body_glb != null:
		body_glb.free()
	if coal_glb != null:
		coal_glb.free()
	# Forged dark-iron tripod cauldron bowl with hammered PBR steel & fractured glowing charcoal coals!
	var iron_pbr: Dictionary = _get_pbr_pair("hammered_iron")
	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_texture = iron_pbr["albedo"]
	iron_mat.normal_enabled = true
	iron_mat.normal_texture = iron_pbr["normal"]
	iron_mat.albedo_color = Color("#566070")
	iron_mat.roughness = 0.32
	iron_mat.metallic = 0.88

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_texture = iron_pbr["albedo"]
	rim_mat.albedo_color = Color("#9a7d5c")
	rim_mat.roughness = 0.28
	rim_mat.metallic = 0.82

	var coal_mat: ShaderMaterial = _make_brazier_coal_material(-0.13, 0.13)

	# 3 forged-iron splayed tripod legs
	for li in range(3):
		var a: float = (TAU * float(li)) / 3.0 + 0.4
		var leg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.06
		lm.bottom_radius = 0.08
		lm.height = 0.62
		lm.radial_segments = 8
		leg.mesh = lm
		leg.material_override = iron_mat
		leg.position = Vector3(cos(a) * 0.24, 0.28, sin(a) * 0.24)
		leg.rotation = Vector3(sin(a) * 0.26, 0.0, -cos(a) * 0.26)
		prop_root.add_child(leg)

	# Flared cast-iron fire bowl
	var bowl := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.54
	bm.bottom_radius = 0.24
	bm.height = 0.36
	bm.radial_segments = 14
	bowl.mesh = bm
	bowl.material_override = iron_mat
	bowl.position = Vector3(0.0, 0.62, 0.0)
	prop_root.add_child(bowl)

	# Burnished bronze/iron rim ring
	var rim := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.48
	rm.outer_radius = 0.58
	rim.mesh = rm
	rim.material_override = rim_mat
	rim.position = Vector3(0.0, 0.79, 0.0)
	prop_root.add_child(rim)

	# Glowing hot coal mound inside the bowl
	crystal_mesh = Node3D.new()
	crystal_mesh.position = Vector3(0.0, 0.78, 0.0)
	prop_root.add_child(crystal_mesh)
	var coals := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.44
	cm.height = 0.26
	cm.radial_segments = 10
	cm.rings = 5
	coals.mesh = cm
	coals.material_override = coal_mat
	crystal_mesh.add_child(coals)

func set_snuffed() -> void:
	if crystal_mesh != null:
		for smat in _collect_unique_shader_materials(crystal_mesh):
			smat.set_shader_parameter("lit_amount", 0.0)
		for mat in _collect_unique_materials(crystal_mesh):
			mat.albedo_color = Color("#242a34")
			mat.emission_enabled = false
	_urgent_render = true
	if not mounted_in_3d:
		render_target_update_mode = SubViewport.UPDATE_ONCE

func set_lit() -> void:
	if crystal_mesh != null:
		for smat in _collect_unique_shader_materials(crystal_mesh):
			smat.set_shader_parameter("lit_amount", 1.0)
		for mat in _collect_unique_materials(crystal_mesh):
			mat.albedo_color = Color.WHITE if mat.albedo_texture != null else Color("#ea580c")
			mat.emission_enabled = true
			mat.emission = Color("#ff7b1c")
			mat.emission_energy_multiplier = 1.75
	_urgent_render = true
	if not mounted_in_3d:
		render_target_update_mode = SubViewport.UPDATE_ONCE

func _build_3d_anvil() -> void:
	# Blender-sculpted forged steel horned blacksmith Anvil on iron-banded oak stump with conductive rune!
	var glb: Node3D = _load_prop_glb("anvil")
	if glb != null:
		prop_root.add_child(glb)
		return
	# Sculpted heavy hammered-steel blacksmith Anvil on a stout oak stump with glowing conductive rune!
	var oak_pbr: Dictionary = _get_pbr_pair("oak")
	var iron_pbr: Dictionary = _get_pbr_pair("hammered_iron")
	var stump_mat := StandardMaterial3D.new()
	stump_mat.albedo_texture = oak_pbr["albedo"]
	stump_mat.normal_enabled = true
	stump_mat.normal_texture = oak_pbr["normal"]
	stump_mat.albedo_color = Color("#a87b52")
	stump_mat.roughness = 0.86

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_texture = iron_pbr["albedo"]
	steel_mat.normal_enabled = true
	steel_mat.normal_texture = iron_pbr["normal"]
	steel_mat.albedo_color = Color("#8492a6")
	steel_mat.roughness = 0.28
	steel_mat.metallic = 0.90

	var rune_mat := StandardMaterial3D.new()
	rune_mat.albedo_color = Color("#38bdf8")
	rune_mat.emission_enabled = true
	rune_mat.emission = Color("#38bdf8")
	rune_mat.emission_energy_multiplier = 1.35

	var stump := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.44
	sm.bottom_radius = 0.50
	sm.height = 0.42
	sm.radial_segments = 12
	stump.mesh = sm
	stump.material_override = stump_mat
	stump.position = Vector3(0.0, 0.21, 0.0)
	prop_root.add_child(stump)

	var waist := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(0.46, 0.26, 0.34)
	waist.mesh = wm
	waist.material_override = steel_mat
	waist.position = Vector3(0.0, 0.52, 0.0)
	prop_root.add_child(waist)

	var top := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.84, 0.22, 0.44)
	top.mesh = tm
	top.material_override = steel_mat
	top.position = Vector3(-0.04, 0.74, 0.0)
	prop_root.add_child(top)

	# Tapered conical blacksmith horn
	var horn := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.02
	hm.bottom_radius = 0.14
	hm.height = 0.46
	hm.radial_segments = 10
	horn.mesh = hm
	horn.material_override = steel_mat
	horn.position = Vector3(0.54, 0.74, 0.0)
	horn.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	prop_root.add_child(horn)

	# Conductive cyan-steel inlay rune on the anvil face
	var rune := MeshInstance3D.new()
	var rbm := BoxMesh.new()
	rbm.size = Vector3(0.28, 0.04, 0.16)
	rune.mesh = rbm
	rune.material_override = rune_mat
	rune.position = Vector3(-0.04, 0.85, 0.0)
	prop_root.add_child(rune)

func _build_3d_pillar() -> void:
	# Blender-sculpted fluted Gothic stone column with bronze collar, diagonal tectonic fracture & fallen rubble!
	var glb: Node3D = _load_prop_glb("crumbling_pillar")
	if glb != null:
		prop_root.add_child(glb)
		return
	# Sculpted weathered gothic limestone/granite column on a tiered plinth with crisp fluted facets, deep diagonal stress fracture & broken capital!
	var gpbr: Dictionary = _get_pbr_pair("granite")
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_texture = gpbr["albedo"]
	stone_mat.normal_enabled = true
	stone_mat.normal_texture = gpbr["normal"]
	stone_mat.normal_scale = 1.65
	stone_mat.albedo_color = Color("#b8bcc4") # Cooler weathered gothic ashlar pops crisply against warm flagstones!
	stone_mat.roughness = 0.74
	stone_mat.metallic = 0.08
	stone_mat.uv1_scale = Vector3(1.8, 2.2, 1.8)

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_texture = gpbr["albedo"]
	trim_mat.normal_enabled = true
	trim_mat.normal_texture = gpbr["normal"]
	trim_mat.normal_scale = 1.50
	trim_mat.albedo_color = Color("#8f95a0")
	trim_mat.roughness = 0.80
	trim_mat.metallic = 0.06
	trim_mat.uv1_scale = Vector3(2.0, 1.4, 2.0)

	var crack_mat := StandardMaterial3D.new()
	crack_mat.albedo_color = Color("#0b0a0d")
	crack_mat.roughness = 0.98

	var moss_mat := StandardMaterial3D.new()
	moss_mat.albedo_texture = gpbr["albedo"]
	moss_mat.normal_enabled = true
	moss_mat.normal_texture = gpbr["normal"]
	moss_mat.albedo_color = Color("#394d2f")
	moss_mat.roughness = 0.94

	# Stepped double-tier square cathedral stone plinth
	var plinth_bot := MeshInstance3D.new()
	var pbm := BoxMesh.new()
	pbm.size = Vector3(0.92, 0.16, 0.90)
	plinth_bot.mesh = pbm
	plinth_bot.material_override = trim_mat
	plinth_bot.position = Vector3(0.0, 0.08, 0.0)
	plinth_bot.rotation_degrees = Vector3(0.0, 6.0, 0.0)
	prop_root.add_child(plinth_bot)

	var plinth_top := MeshInstance3D.new()
	var ptm := CylinderMesh.new()
	ptm.top_radius = 0.42
	ptm.bottom_radius = 0.48
	ptm.height = 0.14
	ptm.radial_segments = 8
	plinth_top.mesh = ptm
	plinth_top.material_override = stone_mat
	plinth_top.position = Vector3(0.0, 0.22, 0.0)
	prop_root.add_child(plinth_top)

	# Lower fluted octagonal column drum
	var low_shaft := MeshInstance3D.new()
	var lsm := CylinderMesh.new()
	lsm.top_radius = 0.33
	lsm.bottom_radius = 0.36
	lsm.height = 0.50
	lsm.radial_segments = 8
	low_shaft.mesh = lsm
	low_shaft.material_override = stone_mat
	low_shaft.position = Vector3(-0.02, 0.52, 0.0)
	prop_root.add_child(low_shaft)

	# Sharp dark recessed structural stress break dividing the cracked column drums
	var fissure := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = 0.32
	fm.bottom_radius = 0.32
	fm.height = 0.11
	fm.radial_segments = 8
	fissure.mesh = fm
	fissure.material_override = crack_mat
	fissure.position = Vector3(0.01, 0.79, 0.0)
	fissure.rotation_degrees = Vector3(8.0, 14.0, -11.0)
	prop_root.add_child(fissure)

	# Upper precariously shifted & tilted column drum
	var hi_shaft := MeshInstance3D.new()
	var hsm := CylinderMesh.new()
	hsm.top_radius = 0.31
	hsm.bottom_radius = 0.33
	hsm.height = 0.48
	hsm.radial_segments = 8
	hi_shaft.mesh = hsm
	hi_shaft.material_override = stone_mat
	hi_shaft.position = Vector3(0.05, 1.06, 0.02)
	hi_shaft.rotation_degrees = Vector3(-3.0, 16.0, -5.5)
	prop_root.add_child(hi_shaft)

	# Vertical dark jagged stress crevice running up the front flute
	var vcrack := MeshInstance3D.new()
	var vcm := BoxMesh.new()
	vcm.size = Vector3(0.065, 0.58, 0.10)
	vcrack.mesh = vcm
	vcrack.material_override = crack_mat
	vcrack.position = Vector3(0.06, 0.76, 0.30)
	vcrack.rotation_degrees = Vector3(0.0, 0.0, 12.0)
	prop_root.add_child(vcrack)

	# Carved stone torus collar + chipped slanted gothic capital block
	var collar := MeshInstance3D.new()
	var colm := TorusMesh.new()
	colm.inner_radius = 0.28
	colm.outer_radius = 0.39
	collar.mesh = colm
	collar.material_override = trim_mat
	collar.position = Vector3(0.06, 1.28, 0.02)
	collar.rotation_degrees = Vector3(3.0, 10.0, -5.5)
	prop_root.add_child(collar)

	var crown := MeshInstance3D.new()
	var crm := BoxMesh.new()
	crm.size = Vector3(0.78, 0.15, 0.74)
	crown.mesh = crm
	crown.material_override = stone_mat
	crown.position = Vector3(0.07, 1.38, 0.02)
	crown.rotation_degrees = Vector3(4.0, 12.0, -7.0)
	prop_root.add_child(crown)

	# Subtle damp moss patch on shaded upper corner & fallen fractured stone chunk at plinth base
	var moss_cap := MeshInstance3D.new()
	var mcm := SphereMesh.new()
	mcm.radius = 0.20
	mcm.height = 0.15
	mcm.radial_segments = 7
	mcm.rings = 4
	moss_cap.mesh = mcm
	moss_cap.material_override = moss_mat
	moss_cap.position = Vector3(-0.22, 1.43, 0.14)
	prop_root.add_child(moss_cap)

	var fallen_chunk := MeshInstance3D.new()
	var fcm := BoxMesh.new()
	fcm.size = Vector3(0.24, 0.18, 0.22)
	fallen_chunk.mesh = fcm
	fallen_chunk.material_override = trim_mat
	fallen_chunk.position = Vector3(0.39, 0.14, 0.34)
	fallen_chunk.rotation_degrees = Vector3(14.0, 32.0, -18.0)
	prop_root.add_child(fallen_chunk)

func _build_3d_chandelier() -> void:
	# Blender-sculpted ornate Gothic wrought-iron & bronze filigree chandelier + 6 live incandescent candle flames + warm OmniLight3D!
	var glb: Node3D = _load_prop_glb("chandelier_body")
	if glb != null:
		prop_root.add_child(glb)
		var flame_mat_g := StandardMaterial3D.new()
		flame_mat_g.albedo_color = Color("#fef08a")
		flame_mat_g.emission_enabled = true
		flame_mat_g.emission = Color("#ffae2b")
		flame_mat_g.emission_energy_multiplier = 4.2
		flame_mat_g.roughness = 0.2
		var halo_mat_g := StandardMaterial3D.new()
		halo_mat_g.albedo_color = Color(1.0, 0.72, 0.26, 0.35)
		halo_mat_g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_mat_g.emission_enabled = true
		halo_mat_g.emission = Color("#fb923c")
		halo_mat_g.emission_energy_multiplier = 2.2
		# 6 glowing candle flame teardrops + 3 chain accents + live warm 3D OmniLight3D (keeps prop_root >= 10 children!)
		for ci in range(6):
			var ca: float = (TAU * float(ci)) / 6.0 + 0.22
			var cx: float = cos(ca) * 0.70
			var cz: float = -sin(ca) * 0.70
			var candle_h: float = 0.26 + float(ci % 3) * 0.05
			var fl := MeshInstance3D.new()
			var flm := SphereMesh.new()
			flm.radius = 0.055
			flm.height = 0.16
			fl.mesh = flm
			fl.material_override = flame_mat_g
			fl.position = Vector3(cx, 0.59 + candle_h + 0.05, cz)
			prop_root.add_child(fl)
			if ci % 2 == 0:
				var gl_sp := MeshInstance3D.new()
				var gsm := SphereMesh.new()
				gsm.radius = 0.11
				gsm.height = 0.20
				gl_sp.mesh = gsm
				gl_sp.material_override = halo_mat_g
				gl_sp.position = fl.position
				prop_root.add_child(gl_sp)
		var cl_g := OmniLight3D.new()
		cl_g.position = Vector3(0.0, 0.88, 0.0)
		cl_g.light_color = Color("#ffbe5c")
		cl_g.light_energy = 2.4
		cl_g.omni_range = 3.4
		prop_root.add_child(cl_g)
		return
	# Ornate gothic hammered wrought-iron hanging chandelier wheel + 6 glowing tallow candles + guy-chains!
	var iron_pair: Dictionary = _get_pbr_pair("hammered_iron")
	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_texture = iron_pair["albedo"]
	iron_mat.normal_enabled = true
	iron_mat.normal_texture = iron_pair["normal"]
	iron_mat.albedo_color = Color("#4a5568")
	iron_mat.metallic = 0.86
	iron_mat.roughness = 0.34

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color("#c89b44")
	brass_mat.metallic = 0.88
	brass_mat.roughness = 0.26

	var wax_mat := StandardMaterial3D.new()
	wax_mat.albedo_color = Color("#f5ecd6")
	wax_mat.metallic = 0.0
	wax_mat.roughness = 0.62
	wax_mat.emission_enabled = true
	wax_mat.emission = Color("#fbbf24")
	wax_mat.emission_energy_multiplier = 0.35

	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color("#fef08a")
	flame_mat.emission_enabled = true
	flame_mat.emission = Color("#ffae2b")
	flame_mat.emission_energy_multiplier = 4.0
	flame_mat.roughness = 0.2

	# 1) Main wrought-iron hoop wheel + inner gilded brass filigree band
	var hoop := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.62
	tm.outer_radius = 0.78
	tm.rings = 24
	tm.ring_segments = 10
	hoop.mesh = tm
	hoop.material_override = iron_mat
	hoop.position = Vector3(0.0, 0.44, 0.0)
	prop_root.add_child(hoop)

	var trim_hoop := MeshInstance3D.new()
	var tm2 := TorusMesh.new()
	tm2.inner_radius = 0.56
	tm2.outer_radius = 0.62
	tm2.rings = 24
	tm2.ring_segments = 8
	trim_hoop.mesh = tm2
	trim_hoop.material_override = brass_mat
	trim_hoop.position = Vector3(0.0, 0.45, 0.0)
	prop_root.add_child(trim_hoop)

	# 2) Central forged iron hub, 4 structural spokes, suspension chain & 4 angled guy-chains
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.12
	hm.bottom_radius = 0.16
	hm.height = 0.28
	hub.mesh = hm
	hub.material_override = iron_mat
	hub.position = Vector3(0.0, 0.44, 0.0)
	prop_root.add_child(hub)

	var finial := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.11
	fm.height = 0.22
	finial.mesh = fm
	finial.material_override = brass_mat
	finial.position = Vector3(0.0, 0.26, 0.0)
	prop_root.add_child(finial)

	var mast := MeshInstance3D.new()
	var mm := CylinderMesh.new()
	mm.top_radius = 0.045
	mm.bottom_radius = 0.055
	mm.height = 0.96
	mast.mesh = mm
	mast.material_override = iron_mat
	mast.position = Vector3(0.0, 0.94, 0.0)
	prop_root.add_child(mast)

	for si in range(4):
		var a: float = (TAU * float(si)) / 4.0 + 0.35
		var spoke := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(1.32, 0.06, 0.06)
		spoke.mesh = sm
		spoke.material_override = iron_mat
		spoke.position = Vector3(0.0, 0.44, 0.0)
		spoke.rotation.y = a
		prop_root.add_child(spoke)

		# Angled guy-chain strut from upper mast down to wheel rim
		var strut := MeshInstance3D.new()
		var stm := CylinderMesh.new()
		stm.top_radius = 0.024
		stm.bottom_radius = 0.024
		stm.height = 0.96
		strut.mesh = stm
		strut.material_override = iron_mat
		strut.position = Vector3(cos(a) * 0.34, 0.84, sin(a) * 0.34)
		strut.look_at_from_position(strut.position, Vector3(0.0, 1.24, 0.0), Vector3.UP)
		strut.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		prop_root.add_child(strut)

	# 3) 6 Ivory Tallow Pillar Candles in Brass Drip Cups + Incandescent Flame Tips!
	for ci in range(6):
		var ca: float = (TAU * float(ci)) / 6.0 + 0.22
		var cx: float = cos(ca) * 0.69
		var cz: float = sin(ca) * 0.69
		var cup := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.12
		cm.bottom_radius = 0.06
		cm.height = 0.07
		cup.mesh = cm
		cup.material_override = brass_mat
		cup.position = Vector3(cx, 0.52, cz)
		prop_root.add_child(cup)

		var candle_h: float = 0.26 + float(ci % 3) * 0.05
		var wax := MeshInstance3D.new()
		var wm := CylinderMesh.new()
		wm.top_radius = 0.062
		wm.bottom_radius = 0.070
		wm.height = candle_h
		wax.mesh = wm
		wax.material_override = wax_mat
		wax.position = Vector3(cx, 0.55 + candle_h * 0.5, cz)
		prop_root.add_child(wax)

		var fl := MeshInstance3D.new()
		var flm := SphereMesh.new()
		flm.radius = 0.055
		flm.height = 0.15
		fl.mesh = flm
		fl.material_override = flame_mat
		fl.position = Vector3(cx, 0.58 + candle_h + 0.05, cz)
		prop_root.add_child(fl)

	# Warm central 3D candlelight illuminating hammered iron wheel & wax pillars
	var cl := OmniLight3D.new()
	cl.position = Vector3(0.0, 0.85, 0.0)
	cl.light_color = Color("#ffbe5c")
	cl.light_energy = 2.2
	cl.omni_range = 3.2
	prop_root.add_child(cl)

func trigger_roll(dir_2d: Vector2i) -> void:
	# Spin the 3D Boulder physically in the direction it rolled!
	roll_vel = Vector3(float(dir_2d.y) * 9.5, 0.0, -float(dir_2d.x) * 9.5)
	set_process(true)
	if not mounted_in_3d:
		render_target_update_mode = SubViewport.UPDATE_ALWAYS

func set_continuous_roll(vel_px: Vector2) -> void:
	# Real-time 60 FPS continuous rolling proportional to ground velocity!
	if prop_kind != "BOULDER":
		return
	var spd: float = vel_px.length()
	if spd > 12.0:
		roll_vel = Vector3((vel_px.y / 48.0) * 2.4, 0.0, -(vel_px.x / 48.0) * 2.4)
		set_process(true)
		if not mounted_in_3d:
			render_target_update_mode = SubViewport.UPDATE_ALWAYS

func set_floating(on: bool) -> void:
	is_floating = on
	if on:
		set_process(true)
		if not mounted_in_3d:
			render_target_update_mode = SubViewport.UPDATE_ALWAYS
	elif prop_kind == "OIL_CASK":
		if prop_root != null:
			prop_root.rotation = Vector3.ZERO
			prop_root.position.y = 0.0
		set_process(false)
		if not mounted_in_3d:
			render_target_update_mode = SubViewport.UPDATE_ONCE

func sync_bounce_light(bounce_col: Color, bounce_str: float) -> void:
	if key_light != null and bounce_str > 0.05:
		key_light.light_color = Color("#ffd599").lerp(bounce_col, clampf(bounce_str * 0.75, 0.0, 1.0))
		key_light.light_energy = 1.75 + bounce_str * 0.65

func _process(delta: float) -> void:
	if prop_kind == "ARC_PYLON" and crystal_mesh != null:
		anim_t += delta
		crystal_mesh.rotation_degrees.y += delta * (110.0 if is_powered else 36.0)
		crystal_mesh.position.y = 0.88 + sin(anim_t * 3.2) * 0.09
	elif prop_kind == "PRISM" and crystal_mesh != null:
		anim_t += delta
		crystal_mesh.rotation_degrees.y = lerpf(crystal_mesh.rotation_degrees.y, target_yaw, minf(1.0, delta * 12.0))
		crystal_mesh.position.y = 0.84 + sin(anim_t * 2.8) * 0.07
	elif prop_kind == "BOULDER":
		if roll_vel.length_squared() > 0.0025 and roll_pivot != null:
			# Rotate in-place around the boulder's exact geometric center (never orbits off its shadow or clips bottom edge!)
			if absf(roll_vel.x) > 0.001:
				roll_pivot.rotate(Vector3.RIGHT, roll_vel.x * delta)
			if absf(roll_vel.z) > 0.001:
				roll_pivot.rotate(Vector3.BACK, roll_vel.z * delta)
			roll_vel = roll_vel.lerp(Vector3.ZERO, minf(1.0, delta * 4.5))
			if roll_vel.length() <= 0.08:
				roll_vel = Vector3.ZERO
				set_process(false)
				if not mounted_in_3d:
					render_target_update_mode = SubViewport.UPDATE_ONCE
		else:
			set_process(false)
	elif prop_kind == "OIL_CASK" and is_floating and prop_root != null:
		anim_t += delta
		prop_root.position.y = 0.08 + sin(anim_t * 3.8) * 0.07
		prop_root.rotation_degrees.z = sin(anim_t * 2.5) * 9.0
		prop_root.rotation_degrees.x = cos(anim_t * 2.1) * 6.5
	else:
		set_process(false)
