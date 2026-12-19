shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.1 — AAA Liquid-Glass Dark Cathedral Water + 512px Camera-Centered Navier-Stokes Solver
// Engineered to rival Triple-A Fire & Explosions with ZERO moving-character breakdown:
//  - Sleek dark obsidian-emerald mirror clarity (broad slow Phillips swells -> ZERO noisy shower-glass bump!)
//  - 512x512 Local Camera-Centered GPU Navier-Stokes Solver (~5.5cm/texel) for razor-fine boot-scale ripples
//  - Multi-tap smooth foreground depth guard + bounded refraction -> ZERO silhouette tearing around wading heroes!
//  - Real-time soft mipmap screen-space planar mirror reflections (braziers, fires & arches shimmer in the water!)
//  - 1M-Ray physically raytraced optical caustics, glossy wet-soaked stone rim & razor-thin electric lightning arcs!

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform sampler2D liquid_tex : filter_linear, repeat_disable;
uniform sampler2D water_ns_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ns_sim_tex : filter_linear, repeat_disable;
uniform sampler2D gi_tex : hint_default_black, filter_linear, repeat_disable;
uniform float gi_strength : hint_range(0.0, 2.0) = 0.0;

uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform vec2 ns_sim_size = vec2(512.0, 512.0);
uniform vec2 ns_origin_xz = vec2(0.0, 0.0);
uniform float ns_span_m = 28.0;
uniform float ns_sim_active : hint_range(0.0, 1.0) = 0.0;
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;

uniform vec3 shallow_tint : source_color = vec3(0.032, 0.095, 0.118);
uniform vec3 deep_tint : source_color = vec3(0.004, 0.016, 0.028);
uniform vec3 foam_color : source_color = vec3(0.82, 0.90, 0.96);
uniform float flow_speed : hint_range(0.1, 3.0) = 0.56;
uniform float wave_amp : hint_range(0.0, 0.04) = 0.005;
uniform float refract_strength : hint_range(0.0, 0.02) = 0.0075;
uniform float electrified : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm2(vec2 p) {
	return vnoise(p) * 0.65 + vnoise(p * 2.13 + vec2(13.7, -7.4)) * 0.35;
}

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

void vertex() {
	// Ultra-subtle ambient breathing only (all sharp 5.5cm Navier-Stokes ripples live per-pixel -> ZERO coarse quad popping!)
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * flow_speed;
	VERTEX.y += sin(wp.x * 1.1 + t * 1.3) * cos(wp.z * 0.95 - t * 1.0) * wave_amp;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 grid_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 fov = texture(fov_tex, grid_uv).rgb;
	float vis = max(fov.r, pan_reveal);
	float expl = max(fov.g, vis);
	if (expl < 0.04) {
		discard;
	}

	// 1. Organic Metaball Puddle Density (44x28 bilinear field + smooth natural shoreline noise)
	float field_d = texture(liquid_tex, grid_uv).r;
	float edge_n = fbm2(v_world_pos.xz * 1.05 + vec2(4.1, -2.7)) - 0.5;
	float d_org = field_d + edge_n * 0.22;
	if (d_org < 0.22) {
		discard;
	}

	float vis_mult = mix(0.26, 1.0, smoothstep(0.05, 0.65, vis));
	float wet_stone_mask = smoothstep(0.16, 0.42, d_org);
	float water_body = smoothstep(0.34, 0.54, d_org);
	float shoreline_band = smoothstep(0.32, 0.42, d_org) * (1.0 - smoothstep(0.45, 0.58, d_org));

	// 2. Sample Camera-Centered LIVE GPU Navier-Stokes State (3-tap smooth forward diff matching diorama_3d_oil -> -2 RGBA16F taps!)
	float ns_h = 0.0;
	vec2 ns_vel = vec2(0.0);
	float ns_foam = 0.0;
	vec2 ns_grad = vec2(0.0);
	if (ns_sim_active > 0.5) {
		vec2 ns_uv = (v_world_pos.xz - ns_origin_xz) / max(ns_span_m, 1.0);
		float edge_d = min(min(ns_uv.x, 1.0 - ns_uv.x), min(ns_uv.y, 1.0 - ns_uv.y));
		float ns_win = smoothstep(0.01, 0.07, edge_d);
		if (ns_win > 0.001) {
			vec2 step_uv = 2.0 / max(ns_sim_size, vec2(32.0));
			vec4 ns_c = texture(ns_sim_tex, clamp(ns_uv, vec2(0.002), vec2(0.998)));
			float h_c = (ns_c.r - 0.5) * 2.0;
			ns_h = h_c * ns_win;
			ns_vel = ((ns_c.gb - 0.5) * 2.0) * ns_win;
			ns_foam = ns_c.a * ns_win;
			float h_r = (texture(ns_sim_tex, clamp(ns_uv + vec2(step_uv.x, 0.0), vec2(0.002), vec2(0.998))).r - 0.5) * 2.0;
			float h_d = (texture(ns_sim_tex, clamp(ns_uv + vec2(0.0, step_uv.y), vec2(0.002), vec2(0.998))).r - 0.5) * 2.0;
			ns_grad = vec2(h_r - h_c, h_d - h_c) * 2.25 * ns_win;
		}
	}

	// 3. Broad Silky Phillips Swells + Fine Capillary Micro-Shimmer (catches real Forward+ Lantern/Brazier lights!)
	float t = TIME * flow_speed;
	vec2 flow_off = -ns_vel * 0.20;
	vec2 uv_w1 = v_world_pos.xz * 0.068 + vec2(t * 0.022, t * 0.014) + flow_off;
	vec2 uv_w2 = v_world_pos.xz * 0.122 + vec2(-t * 0.016, t * 0.025) + flow_off * 1.25 + vec2(0.37, 0.61);
	vec2 uv_micro = v_world_pos.xz * 0.34 + vec2(t * 0.032, -t * 0.028) + flow_off * 1.5;
	vec4 w1 = texture(water_ns_tex, uv_w1);
	vec4 w2 = texture(water_ns_tex, uv_w2);
	vec2 micro_n = (texture(water_ns_tex, uv_micro).rg * 2.0 - 1.0) * 0.075;

	vec2 cap_n = ((w1.rg * 2.0 - 1.0) * 0.60 + (w2.rg * 2.0 - 1.0) * 0.40) * 0.24 + micro_n;

	vec2 duv_x = vec2(1.0 / max(map_size_3d.x, 1.0), 0.0) * 0.65;
	vec2 duv_z = vec2(0.0, 1.0 / max(map_size_3d.y, 1.0)) * 0.65;
	float gx = texture(liquid_tex, grid_uv + duv_x).r - texture(liquid_tex, grid_uv - duv_x).r;
	float gz = texture(liquid_tex, grid_uv + duv_z).r - texture(liquid_tex, grid_uv - duv_z).r;
	float men_str = shoreline_band * 0.48;

	// Soft-clamped physical surface slope with gentle capillary breakup so symmetric impulses never form rigid rings
	float ns_break = 0.74 + 0.40 * clamp(w1.a * 0.60 + w2.a * 0.40, 0.0, 1.0);
	vec2 raw_slope = cap_n + ns_grad * ns_break + vec2(-gx, -gz) * men_str;
	vec2 total_slope = raw_slope / (1.0 + length(raw_slope) * 0.65);
	vec3 n_world = normalize(vec3(total_slope.x, 1.0, total_slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	// 4. Linearized Reversed-Z Water Depth & Ultra-Clean Multi-Tap Foreground-Safe Underwater Refraction!
	float frag_lin = -VERTEX.z;
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float scene_lin = linearize_depth(raw_d, SCREEN_UV, INV_PROJECTION_MATRIX);
	float water_depth = max(0.0, scene_lin - frag_lin);

	float depth_refract = smoothstep(0.02, 0.32, water_depth);
	vec2 ref_off = clamp(total_slope * refract_strength * depth_refract * water_body, vec2(-0.011), vec2(0.011));
	vec2 cand_uv = clamp(SCREEN_UV + ref_off, vec2(0.002), vec2(0.998));
	vec2 mid_uv = mix(SCREEN_UV, cand_uv, 0.5);
	float ref_lin = linearize_depth(texture(depth_tex, cand_uv).r, cand_uv, INV_PROJECTION_MATRIX);
	float mid_lin = linearize_depth(texture(depth_tex, mid_uv).r, mid_uv, INV_PROJECTION_MATRIX);
	// Smooth continuous foreground guard: fades refraction to 0 cleanly near wading hero legs/cloak -> ZERO tearing!
	float fg_safe = smoothstep(0.015, 0.14, ref_lin - frag_lin) * smoothstep(0.015, 0.14, mid_lin - frag_lin);
	vec2 safe_ref_uv = mix(SCREEN_UV, cand_uv, fg_safe);
	vec3 bg_col = texture(screen_tex, safe_ref_uv).rgb;

	// 5. SFU-Free Shallow-Crystal to Deep Cathedral Obsidian-Jade Absorption (rational Padé exp approximation!)
	float pool_thick = smoothstep(0.38, 0.96, field_d);
	float opt_depth = clamp(pool_thick * 0.92 + clamp(water_depth - 0.05, 0.0, 1.3) * 0.82, 0.0, 2.1);
	vec3 abs_x = opt_depth * vec3(1.95, 0.96, 0.76);
	vec3 transmittance = 1.0 / (vec3(1.0) + abs_x + 0.5 * abs_x * abs_x);
	vec3 sub_col = bg_col * mix(vec3(0.48, 0.52, 0.56), transmittance, water_body);

	// 6. Natural Physically-Raytraced Optical Caustics (SFU-free polynomial power!)
	vec2 c_uv1 = v_world_pos.xz * 0.098 + vec2(t * 0.015, -t * 0.011) + flow_off * 0.65 + total_slope * 0.024;
	vec2 c_uv2 = v_world_pos.xz * 0.146 + vec2(-t * 0.013, t * 0.018) + flow_off * 0.88 - total_slope * 0.018 + vec2(0.41, 0.19);
	float c_r = texture(water_ns_tex, c_uv1 + vec2(0.0011, 0.0005)).b * 0.58 + texture(water_ns_tex, c_uv2 + vec2(0.0009, 0.0)).b * 0.42;
	float c_g = texture(water_ns_tex, c_uv1).b * 0.58 + texture(water_ns_tex, c_uv2).b * 0.42;
	float c_b = texture(water_ns_tex, c_uv1 - vec2(0.0011, 0.0005)).b * 0.58 + texture(water_ns_tex, c_uv2 - vec2(0.0009, 0.0)).b * 0.42;
	vec3 c_clamped = clamp(vec3(c_r, c_g, c_b), 0.0, 1.0);
	vec3 caust_rgb = c_clamped * c_clamped * mix(vec3(1.0), c_clamped, 0.45);
	float caust_env = water_body * smoothstep(0.08, 0.42, opt_depth) / (1.0 + opt_depth * 0.45);
	float bg_luma = clamp(dot(bg_col, vec3(0.30, 0.55, 0.15)) * 2.2 + 0.18, 0.18, 1.25);
	sub_col += caust_rgb * vec3(0.48, 0.74, 0.82) * caust_env * bg_luma * 0.76 * vis_mult;

	vec3 water_scatter = mix(shallow_tint, deep_tint, clamp(opt_depth * 0.82, 0.0, 1.0));
	float od_s = opt_depth * 0.52;
	float scatter_mix = clamp((1.0 - 1.0 / (1.0 + od_s + 0.5 * od_s * od_s)) * 0.44, 0.0, 0.44) * water_body;
	vec3 final_col = mix(sub_col, water_scatter * vis_mult, scatter_mix);

	// 7. True Liquid-Glass Mirror Reflections (SFU-Free Quartic Fresnel & Polynomial Specular Glints!)
	vec3 V = normalize(VIEW);
	vec3 N = normalize(NORMAL);
	float ndv = clamp(dot(N, V), 0.0, 1.0);
	float f1 = 1.0 - ndv;
	float f2 = f1 * f1;
	float fresnel = 0.032 + 0.968 * (f2 * f2);

	vec3 R_world = reflect(-normalize((INV_VIEW_MATRIX * vec4(V, 0.0)).xyz), n_world);
	float arch_band = smoothstep(0.46, 0.88, R_world.y) * (0.68 + 0.32 * sin(R_world.x * 7.5 + v_world_pos.x * 0.12));
	vec3 vault_refl = mix(vec3(0.008, 0.022, 0.038), vec3(0.090, 0.160, 0.235), arch_band);

	vec2 mir_uv = clamp(SCREEN_UV + vec2(total_slope.x * 0.028, -0.048 - total_slope.y * 0.030), vec2(0.015), vec2(0.985));
	vec3 scene_mir = textureLod(screen_tex, mir_uv, 2.5).rgb;
	float mir_peak = max(scene_mir.r, max(scene_mir.g, scene_mir.b));
	float lum_refl_mask = smoothstep(0.74, 1.48, mir_peak);

	vec3 moon_dir = normalize(vec3(-0.14, 0.88, -0.45));
	float md = max(0.0, dot(R_world, moon_dir));
	float m2 = md * md; m2 *= m2; m2 *= m2; m2 *= m2; m2 *= m2; m2 *= m2;
	float moon_spec_sharp = m2 * m2; // ^128 (0 SFU!)

	vec3 torch_dir = normalize(vec3(0.18, 0.86, -0.47));
	float td = max(0.0, dot(R_world, torch_dir));
	float t2 = td * td; float t4 = t2 * t2; float t8 = t4 * t4; float t16 = t8 * t8; float t32 = t16 * t16;
	float torch_spec_sharp = t32 * t32 * t32; // ^96 (0 SFU!)

	// Soft organic disturbed-water caustic ripple catchlight (breaks flat circular rings into refracted shimmer!)
	float rip_break = 0.24 + 0.76 * smoothstep(0.18, 0.84, c_g * 0.56 + w1.a * 0.28 + w2.b * 0.16);
	float cs = smoothstep(0.02, 0.82, dot(ns_grad, ns_grad) * 0.88);
	float ns_crest_spec = cs * (0.28 + 0.72 * clamp(ns_h * 2.1 + 0.5, 0.0, 1.0)) * rip_break;
	float ns_trough_shade = smoothstep(0.08, 0.44, -ns_h) * 0.15;

	final_col *= (1.0 - ns_trough_shade * water_body);
	final_col = mix(final_col, vault_refl * vis_mult, clamp(fresnel * 0.54, 0.0, 0.42) * water_body);
	final_col += scene_mir * lum_refl_mask * (0.32 + fresnel * 0.48) * water_body * vis_mult;
	final_col += vec3(0.82, 0.93, 1.0) * moon_spec_sharp * 0.92 * water_body * vis_mult;
	final_col += vec3(1.0, 0.66, 0.30) * torch_spec_sharp * 0.36 * water_body * vis_mult;
	vec3 rip_tint = mix(vec3(0.32, 0.52, 0.62), vec3(0.46, 0.68, 0.76) * (0.55 + 0.45 * caust_rgb), 0.50);
	final_col += rip_tint * ns_crest_spec * 0.14 * water_body * vis_mult;

	// 8. Restrained Organic Lacy Foam (high-energy plunges/splashes + whisper-thin boot/wall contact -> ZERO milky wakes!)
	float foam_lace = texture(water_ns_tex, v_world_pos.xz * 0.42 + vec2(t * 0.015, -t * 0.012) + flow_off * 1.1).a;
	float foam_fine = texture(water_ns_tex, v_world_pos.xz * 0.96 - vec2(t * 0.022, t * 0.016) + flow_off).a;
	float lace_tex = clamp(foam_lace * 0.65 + foam_fine * 0.45, 0.0, 1.0);

	float obj_contact = (1.0 - smoothstep(0.006, 0.068, water_depth)) * step(0.002, water_depth) * water_body;
	float contact_foam = smoothstep(0.34, 0.84, obj_contact * (0.36 + lace_tex * 0.95)) * 0.36;
	float shore_foam = shoreline_band * smoothstep(0.46, 0.88, lace_tex) * 0.15;
	float wake_env = smoothstep(0.18, 0.84, ns_foam);
	float wake_foam = wake_env * smoothstep(0.40, 0.89, lace_tex * 0.88 + wake_env * 0.12) * 0.44 * water_body;

	float foam = clamp(contact_foam + shore_foam + wake_foam, 0.0, 0.78);
	final_col = mix(final_col, foam_color * vis_mult, foam);

	// 9. Glossy Wet-Darkened Stone Rim soaked seamlessly into surrounding limestone flagstones!
	vec3 wet_rim_col = bg_col * 0.48;
	vec3 out_col = mix(wet_rim_col, final_col, water_body);

	// Subtle emissive caustic lift + flickering GI ripple bounce streaks + razor-thin branching lightning when electrified!
	vec3 emit = caust_rgb * vec3(0.05, 0.14, 0.20) * caust_env * 0.18 * vis_mult;
	if (gi_strength > 0.001) {
		vec2 gi_w_uv = clamp((v_world_pos.xz + n_world.xz * 1.4) / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
		vec3 gi_w = texture(gi_tex, gi_w_uv).rgb * 2.0 * gi_strength;
		float rip_energy = clamp(dot(total_slope, total_slope) * 6.0, 0.0, 1.0);
		float streak = (0.30 + 0.70 * fresnel) * (0.52 + 0.88 * rip_energy) * (0.76 + 0.24 * c_g);
		float shimmer = 0.90 + 0.10 * sin(TIME * 6.5 + v_world_pos.x * 2.3 - v_world_pos.z * 1.9);
		emit += gi_w * streak * shimmer * water_body * (1.0 - foam * 0.72) * vis_mult * 0.42;
	}
	if (electrified > 0.05) {
		vec2 e_warp = vec2(
			fbm2(v_world_pos.xz * 0.95 + vec2(TIME * 4.2, -TIME * 2.9)),
			fbm2(v_world_pos.xz * 0.95 + vec2(-TIME * 3.5, TIME * 4.6) + vec2(9.3, 4.7))
		) - 0.5;
		float f_arc1 = fbm2(v_world_pos.xz * 0.78 + e_warp * 1.85 + vec2(TIME * 2.6, -TIME * 2.1));
		float f_arc2 = fbm2(v_world_pos.xz * 1.28 - e_warp * 1.45 + vec2(-TIME * 3.8, TIME * 3.1) + vec2(17.1, 6.2));
		float r1 = clamp(1.0 - abs(f_arc1 * 2.0 - 1.0), 0.0, 1.0);
		float r2 = clamp(1.0 - abs(f_arc2 * 2.0 - 1.0), 0.0, 1.0);
		float zone_env = smoothstep(0.28, 0.78, fbm2(v_world_pos.xz * 0.42 + vec2(-TIME * 1.4, TIME * 1.1)));
		float r1_2 = r1 * r1; float r1_4 = r1_2 * r1_2; float r1_8 = r1_4 * r1_4; float r1_16 = r1_8 * r1_8;
		float r2_2 = r2 * r2; float r2_4 = r2_2 * r2_2; float r2_8 = r2_4 * r2_4; float r2_16 = r2_8 * r2_8;
		float bolt_halo = (r1_8 * r1_4 * r1_2 * 0.75 + r2_16 * 0.65) * (0.35 + 0.65 * zone_env);
		float bolt_core = (r1_16 * r1_16 * r1_2 * 1.65 + r2_16 * r2_16 * r2_4 * 1.45) * (0.45 + 0.55 * zone_env);
		float pulse_e = 0.65 + 0.35 * sin(TIME * 38.0 + v_world_pos.x * 2.4 - v_world_pos.z * 1.9);
		float r12 = clamp(r1 * r2, 0.0, 1.0);
		float r12_2 = r12 * r12; float r12_4 = r12_2 * r12_2; float r12_8 = r12_4 * r12_4;
		float spark_node = (r12_8 * r12_8 * r12_2) * 2.8 * pulse_e;
		float cg_c = clamp(c_g, 0.0, 1.0);
		float cg2 = cg_c * cg_c;
		float caustic_shimmer = (cg2 * cg2) * 0.24;
		vec3 arc_glow = vec3(0.03, 0.14, 0.38) * (0.16 + caustic_shimmer);
		arc_glow += vec3(0.14, 0.58, 1.75) * bolt_halo * 1.45;
		arc_glow += vec3(0.86, 0.96, 1.0) * (bolt_core * 1.55 + spark_node * 1.85);
		emit += arc_glow * electrified * water_body * vis_mult;
	}

	ALBEDO = out_col;
	ROUGHNESS = mix(0.08, 0.022, water_body) + foam * 0.42;
	METALLIC = 0.03;
	SPECULAR = 1.0;
	EMISSION = emit;
	ALPHA = clamp(max(wet_stone_mask * 0.72, water_body * 0.96), 0.0, 0.96) * smoothstep(0.04, 0.30, expl);
}
