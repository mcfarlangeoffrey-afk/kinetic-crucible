shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v5 — MetaHuman-Grade Dual-Surface Optical Eye Shader (Native Vulkan 1.3 HDRI PBR!)
// Outer Cornea: Glass-smooth spherical clearcoat (ROUGHNESS=0.015, CLEARCOAT=1.0) reflecting real
//               cathedral_hdri_1k.hdr + razor-crisp arched Gothic lancet window catchlight!
// Inner Iris:   Snell-refracted (n=1.336) 1024px fibrous collagen stroma normal-lit analytically inside
//               the concave iris bowl with deep limbal ring, opposite-side caustics & pupil dilation!
// Living Sclera: Delicate organic peripheral pink capillary micro-veins + warm curved corner SSS depth!

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_iris_normal = false;
uniform sampler2D iris_normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform float u_iris_relief : hint_range(0.0, 1.5) = 0.96;
uniform float u_iris_radius : hint_range(0.08, 0.18) = 0.110;
uniform float u_catchlight_size : hint_range(0.6, 2.4) = 1.0;
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float u_pupil_dilate : hint_range(-0.45, 0.55) = 0.0;
uniform float u_cornea_depth : hint_range(0.0, 0.08) = 0.025;
uniform float u_caustic_strength : hint_range(0.0, 1.8) = 1.08;
uniform float u_eyelid_shadow : hint_range(0.0, 0.85) = 0.52;
uniform float u_catchlight_strength : hint_range(0.0, 2.0) = 1.28;
uniform float u_chronos_spark : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_key_dir_view = vec3(0.56, 0.46, 0.68);

// v9 Live World-Coupled Corneal Catchlights, Fire Reflection & Spell-Flash Sparkle
uniform float u_use_world_catchlight : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_world_catch_dir = vec3(0.32, 0.36, 0.88);
uniform vec3 u_world_catch_col : source_color = vec3(1.0, 0.96, 0.90);
uniform float u_fire_catchlight : hint_range(0.0, 1.5) = 0.0;
uniform vec3 u_spell_flash_col : source_color = vec3(0.0);

varying vec3 v_obj_nrm;
varying vec3 v_view_nrm;
varying vec3 v_view_tan;
varying vec3 v_view_bitan;

void vertex() {
	v_obj_nrm = normalize(NORMAL);
	v_view_nrm = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_view_tan = normalize((MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz);
	v_view_bitan = normalize((MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz);
}

// Analytical Soft Diffused Arched Gothic Cathedral-Window Catchlight (large painterly softbox wrap!)
float cathedral_window_catchlight(vec3 R, vec3 win_dir, float sz) {
	vec3 w_z = normalize(win_dir);
	vec3 w_x = normalize(cross(vec3(0.0, 1.0, 0.0), w_z));
	vec3 w_y = cross(w_z, w_x);
	float rz = dot(R, w_z);
	if (rz <= 0.55) {
		return 0.0;
	}
	float px = dot(R, w_x) / max(rz, 0.25);
	float py = dot(R, w_y) / max(rz, 0.25);
	float half_w = 0.082 * sz;
	float bot_y = -0.086 * sz;
	float arch_start = 0.024 * sz;
	float rect_x = 1.0 - smoothstep(half_w - 0.028 * sz, half_w + 0.022 * sz, abs(px));
	float rect_bot = smoothstep(bot_y - 0.024 * sz, bot_y + 0.020 * sz, py);
	float arch_top = 1.0;
	if (py > arch_start) {
		float d_arch = length(vec2(px / half_w, (py - arch_start) / (0.092 * sz)));
		arch_top = 1.0 - smoothstep(0.78, 1.18, d_arch);
	}
	float mullion_v = smoothstep(0.005 * sz, 0.018 * sz, abs(px));
	float mullion_h = smoothstep(0.006 * sz, 0.020 * sz, abs(py - 0.006 * sz));
	float mullion = mix(0.68, 1.0, mullion_v * mullion_h);
	return clamp(rect_x * rect_bot * arch_top * mullion, 0.0, 1.0);
}

// Organic Soft Circular / Warped Live-World Corneal Reflection (returns vec2(soft_disc, hot_core))
vec2 world_organic_catchlight(vec3 R, vec3 c_dir, float sz) {
	vec3 w_z = normalize(c_dir);
	vec3 up_ref = (abs(w_z.y) > 0.95) ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 w_x = normalize(cross(up_ref, w_z));
	vec3 w_y = cross(w_z, w_x);
	float rz = dot(R, w_z);
	if (rz <= 0.55) {
		return vec2(0.0);
	}
	float px = dot(R, w_x) / max(rz, 0.25);
	float py = dot(R, w_y) / max(rz, 0.25);
	vec2 q = vec2(px / (0.092 * sz), (py - 0.008 * sz) / (0.108 * sz));
	// Gentle corneal organic warp so live dungeon world reflections feel spherical & living, never CAD-flat!
	q.x += sin(q.y * 2.2) * 0.07;
	float d = length(q);
	float soft_disc = 1.0 - smoothstep(0.50, 1.12, d);
	float hot_core = 1.0 - smoothstep(0.08, 0.40, length(q - vec2(-0.06, 0.08)));
	return vec2(soft_disc, hot_core);
}

void fragment() {
	vec2 c_a = vec2(0.295, 0.705);
	vec2 c_b = vec2(0.703, 0.297);
	vec2 d_a = UV - c_a;
	vec2 d_b = UV - c_b;
	vec2 iris_c = (dot(d_a, d_a) < dot(d_b, d_b)) ? c_a : c_b;
	vec2 delta = UV - iris_c;
	float r_uv = length(delta);

	float iris_rad = u_iris_radius;
	float r_norm = r_uv / iris_rad;
	// Softened outer 8%+ corneal limbus transition so iris sits beneath a curved translucent corneal dome
	float in_iris = 1.0 - smoothstep(0.85, 1.06, r_norm);
	float in_cornea = 1.0 - smoothstep(1.02, 1.24, r_norm);

	// 1) True Snell Optical Cornea Refraction (n_air / n_cornea = 1.0 / 1.336) + Subtle Anterior-Chamber Dome Magnification!
	vec3 V = normalize(VIEW);
	vec3 Nt = normalize(v_view_nrm);
	vec3 Tt = normalize(v_view_tan);
	vec3 Bt = normalize(v_view_bitan);
	vec3 refr = refract(-V, Nt, 1.0 / 1.336);
	vec2 refr_uv = vec2(dot(refr, Tt), dot(refr, Bt));
	float dome_h = clamp(1.0 - r_norm * r_norm, 0.0, 1.0);
	float mag_amt = clamp((u_cornea_depth - 0.024) * 2.2, 0.0, 0.055);
	vec2 uv_p = UV + refr_uv * (u_cornea_depth * dome_h * in_iris) - delta * (mag_amt * dome_h * in_iris);

	// 2) Live Physiological Pupil Dilation / Constriction
	vec2 d_p = uv_p - iris_c;
	float rp = length(d_p);
	float rp_n = rp / iris_rad;
	if (rp_n < 0.98 && rp > 0.0001 && abs(u_pupil_dilate) > 0.001) {
		float base_p = 0.34;
		float new_p = clamp(base_p + u_pupil_dilate * 0.20, 0.16, 0.56);
		float mapped_n = rp_n;
		if (rp_n <= new_p) {
			mapped_n = (rp_n / max(new_p, 0.05)) * base_p;
		} else {
			mapped_n = base_p + ((rp_n - new_p) / max(0.05, 0.98 - new_p)) * (0.98 - base_p);
		}
		uv_p = iris_c + (d_p / rp) * (mapped_n * iris_rad);
	}

	vec3 alb = texture(albedo_tex, uv_p).rgb * albedo_color.rgb;

	// 3) Dual-Surface Optical Concave Fibrous Iris Stroma + Opposite-Side Caustics!
	vec3 L_key = normalize(u_key_dir_view);
	vec3 iris_caustic_emit = vec3(0.0);
	if (in_iris > 0.01) {
		vec3 ir_ts = has_iris_normal ? (texture(iris_normal_tex, uv_p).rgb * 2.0 - 1.0) : vec3(0.0, 0.0, 1.0);
		vec2 rad_dir = (rp > 0.0001) ? (d_p / rp) : vec2(0.0);
		vec3 concave_ts = normalize(vec3(
			ir_ts.x * u_iris_relief - rad_dir.x * 0.28 * rp_n,
			ir_ts.y * u_iris_relief - rad_dir.y * 0.28 * rp_n,
			max(0.22, ir_ts.z)
		));
		vec3 N_iris = normalize(Tt * concave_ts.x + Bt * concave_ts.y + Nt * concave_ts.z);
		float fib_lit = clamp(dot(N_iris, L_key) * 0.80 + 0.38, 0.30, 1.46);
		alb *= mix(1.0, fib_lit, in_iris * 0.84);
		// Slight rich jewel contrast inside the iris while keeping pupils pitch obsidian
		float pupil_m = 1.0 - smoothstep(0.26, 0.38, rp_n);
		alb *= mix(1.0, 0.22, pupil_m);

		vec2 l_proj = vec2(dot(L_key, Tt), dot(L_key, Bt));
		float l_len = length(l_proj);
		if (l_len > 0.02) {
			vec2 opp_dir = -l_proj / l_len;
			float opp_align = clamp(dot(rad_dir, opp_dir), 0.0, 1.0);
			float ring_m = smoothstep(0.32, 0.56, rp_n) * (1.0 - smoothstep(0.80, 0.98, rp_n));
			float fiber_spark = clamp(0.65 + 0.62 * dot(N_iris, L_key), 0.32, 1.42);
			float c_glow = (opp_align * opp_align * (1.42 - 0.42 * opp_align)) * ring_m * u_caustic_strength * fiber_spark;
			iris_caustic_emit = alb * (c_glow * 0.72) * in_iris;
		}
	}

	// 4) Feathered Dark Youthful Limbal Ring (C2 cubic bell — zero SFU transcendental stalls!)
	float d_lim = (r_norm - 0.95) * 8.3333;
	float f_lim = max(0.0, 1.0 - d_lim * d_lim * 0.34);
	float limbal = f_lim * f_lim * f_lim;
	alb *= mix(vec3(1.0), vec3(0.42, 0.45, 0.56), limbal * 0.46);

	// 5) Biological Living Sclera: Warm curved translucent ivory + orbital corner shadowing + delicate capillaries!
	float sclera_mask = 1.0 - in_iris;
	if (sclera_mask > 0.01) {
		// Real human sclera is warm translucent ivory-grey recessed inside a shadowed orbital socket (NEVER flat digital white!)
		alb *= mix(vec3(1.0), vec3(0.92, 0.895, 0.880), sclera_mask);
		// Organic hair-thin pink peripheral capillaries fading cleanly before the iris limbus
		float ang_s = atan(delta.y, delta.x);
		float periph = smoothstep(1.18, 2.05, r_norm);
		float c_ang = abs(delta.x) / max(r_uv, 0.0001);
		float horiz_bias = c_ang * c_ang * (1.58 - 0.58 * c_ang);
		float s_v1 = sin(ang_s * 11.0 + sin(r_norm * 14.0) * 1.4);
		float f_v1 = max(0.0, 1.0 - s_v1 * s_v1 * 52.0 * 0.34);
		float v1 = f_v1 * f_v1 * f_v1;
		float s_v2 = sin(ang_s * 19.0 - cos(r_norm * 22.0) * 1.2 + 1.1);
		float f_v2 = max(0.0, 1.0 - s_v2 * s_v2 * 76.0 * 0.34);
		float v2 = f_v2 * f_v2 * f_v2;
		float vein = clamp((v1 * 0.55 + v2 * 0.45) * periph * (0.35 + 0.65 * horiz_bias), 0.0, 1.0);
		alb = mix(alb, vec3(0.76, 0.42, 0.44), vein * sclera_mask * 0.28);
		// Strong curved medial/lateral orbital socket AO + warm pink conjunctival corner depth!
		float corner_ao = smoothstep(0.24, 0.86, abs(v_obj_nrm.x));
		float edge_curve = smoothstep(0.42, 0.92, 1.0 - abs(v_obj_nrm.z));
		alb *= mix(vec3(1.0), vec3(0.62, 0.49, 0.52), clamp(corner_ao * 0.62 + edge_curve * 0.52, 0.0, 0.86) * sclera_mask);
	}

	// 6) Deep Sculptural Upper-Lid & Warm Lower-Socket Contact AO Curtains (reinforced by 3D BustEyeOcclusion shell!)
	float top_curtain = smoothstep(-0.08, 0.44, v_obj_nrm.y);
	alb *= mix(vec3(1.0), vec3(0.36, 0.30, 0.35), top_curtain * u_eyelid_shadow);
	float bot_curtain = 1.0 - smoothstep(-0.44, 0.06, v_obj_nrm.y);
	alb *= mix(vec3(1.0), vec3(0.76, 0.66, 0.68), bot_curtain * 0.42 * sclera_mask);

	// 7) Studio Gothic Lancet OR Live World-Coupled Corneal Catchlight + Flickering Fire Reflection + Spell Sparkle!
	vec3 R = reflect(-V, Nt);
	float lid_vis = 1.0 - smoothstep(0.22, 0.50, v_obj_nrm.y) * 0.76;
	vec3 cath_primary = vec3(0.0);
	if (u_use_world_catchlight < 0.99) {
		float win_main = cathedral_window_catchlight(R, normalize(vec3(0.32, 0.36, 0.88)), u_catchlight_size);
		// Razor-crisp bright pinpoint core inside the primary window reflection (fast squaring ^384, zero pow()!)
		float pd = max(dot(R, normalize(vec3(0.31, 0.37, 0.87))), 0.0);
		float p2 = pd * pd; float p4 = p2 * p2; float p8 = p4 * p4; float p16 = p8 * p8;
		float p32 = p16 * p16; float p64 = p32 * p32; float p128 = p64 * p64;
		float pin_main = p128 * p128 * p128;
		cath_primary = vec3(1.0, 0.975, 0.94) * (win_main * 0.56 + pin_main * 1.15);
	}
	vec3 w_dir = (dot(u_world_catch_dir, u_world_catch_dir) > 0.0001)
		? normalize(u_world_catch_dir)
		: normalize(vec3(0.32, 0.36, 0.88));
	vec3 world_primary = vec3(0.0);
	if (u_use_world_catchlight > 0.01) {
		vec2 wc = world_organic_catchlight(R, w_dir, u_catchlight_size);
		world_primary = u_world_catch_col * (wc.x * 0.62 + wc.y * 1.22);
	}
	vec3 primary_refl = mix(cath_primary, world_primary, u_use_world_catchlight) * (0.68 + 0.62 * in_cornea);

	// Soft, broad, warm lower corneal bounce (s32 at restrained 0.22..0.10 energy — soulful, never a glassy marble bead!)
	vec3 w2_dir = normalize(vec3(-0.32, -0.20, 0.92));
	float sd2 = max(dot(R, w2_dir), 0.0);
	float s2 = sd2 * sd2; float s4 = s2 * s2; float s8 = s4 * s4; float s16 = s8 * s8;
	float win_sec = s16 * s16;
	vec3 sec_refl = vec3(1.0, 0.78, 0.56) * win_sec * mix(0.22, 0.10, u_use_world_catchlight);

	// Lively flickering warm dungeon fire/brazier corneal reflection
	vec3 fire_refl = vec3(0.0);
	if (u_fire_catchlight > 0.01) {
		float f_flick = 0.78 + 0.22 * sin(TIME * 14.3) * cos(TIME * 7.1 + 0.8);
		float f_jx = sin(TIME * 11.7) * 0.016;
		float f_jy = cos(TIME * 15.9) * 0.018;
		vec3 fire_dir = normalize(vec3(
			clamp(w_dir.x * 0.85 + f_jx, -0.58, 0.58),
			clamp(w_dir.y - 0.18 + f_jy, -0.34, 0.34),
			max(0.78, w_dir.z)
		));
		float fd = max(dot(R, fire_dir), 0.0);
		float fd2 = fd * fd; float fd4 = fd2 * fd2; float fd8 = fd4 * fd4; float fd16 = fd8 * fd8;
		float fd64 = fd16 * fd16 * fd16 * fd16;
		float fd256 = fd64 * fd64 * fd64 * fd64;
		fire_refl = (vec3(1.0, 0.44, 0.08) * fd64 * 0.55 + vec3(1.0, 0.84, 0.42) * fd256 * 1.15)
			* u_fire_catchlight * f_flick * (0.55 + 0.75 * in_cornea);
	}

	// Transient combat spell-flash corneal sparkle & subtle iris glint
	vec3 spell_refl = vec3(0.0);
	if (dot(u_spell_flash_col, u_spell_flash_col) > 0.00001) {
		float sp_d = max(dot(R, normalize(vec3(0.08, 0.18, 0.98))), 0.0);
		float sp2 = sp_d * sp_d; float sp4 = sp2 * sp2; float sp8 = sp4 * sp4; float sp16 = sp8 * sp8;
		float sp32 = sp16 * sp16; float sp128 = sp32 * sp32 * sp32 * sp32;
		spell_refl = u_spell_flash_col * (sp128 * 1.35 * (0.60 + 0.65 * in_cornea) + sp16 * 0.24 * in_iris);
	}

	vec3 catchlight_col = ((primary_refl + sec_refl) * u_catchlight_strength + fire_refl + spell_refl) * lid_vis;

	vec3 chronos_emit = vec3(0.0);
	if (u_chronos_spark > 0.01) {
		float d_sp = (r_norm - 0.62) / 0.15;
		float f_sp = max(0.0, 1.0 - d_sp * d_sp * 0.34);
		float spark_ring = (f_sp * f_sp * f_sp) * in_iris;
		chronos_emit = mix(vec3(0.38, 0.76, 1.0), vec3(1.0, 0.84, 0.44), smoothstep(0.50, 0.80, r_norm)) * spark_ring * u_chronos_spark * 0.24;
	}

	ALBEDO = alb;
	ROUGHNESS = mix(0.065, 0.015, in_cornea);
	METALLIC = 0.0;
	SPECULAR = mix(0.52, 0.78, in_cornea);
	CLEARCOAT = mix(0.78, 1.0, in_cornea);
	CLEARCOAT_ROUGHNESS = mix(0.048, 0.012, in_cornea);
	EMISSION = catchlight_col + iris_caustic_emit + chronos_emit;
}
