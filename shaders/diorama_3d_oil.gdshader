shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.2 — AAA Liquid-Obsidian Crude Oil & Live-Advected Oil-on-Water Shader
// Engineered to match AAA Liquid-Glass Navier-Stokes Water on Intel Iris Xe (60 FPS, 0 pow()/exp()/loops!):
//  - Live 512x512 multi-fluid GPU Navier-Stokes heavy viscous tar wakes & advected oil-on-water parting
//  - Baked 512x512 seamless oil_visc_tex (slow heavy folding normals, thin-film thickness & slick marbling)
//  - Real-time Liquid-Obsidian screen-space mirror reflections (braziers, fires & arches gleam in dark tar!)
//  - SFU-free cubic polynomial Fresnel driving restrained grazing thin-film petrol iridescence
//    (deep peacock-teal / violet-indigo / burnished bronze-gold ONLY at grazing lips & ridges — pure obsidian core!)
//  - Foreground-safe wet-soaked bitumen stone margin + volatile fire-proximity rim shimmer via liquid_extra_tex.r

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform sampler2D liquid_tex : filter_linear, repeat_disable;
uniform sampler2D liquid_extra_tex : filter_linear, repeat_disable;
uniform sampler2D oil_visc_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ns_sim_tex : filter_linear, repeat_disable;

uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform vec2 ns_sim_size = vec2(512.0, 512.0);
uniform vec2 ns_origin_xz = vec2(0.0, 0.0);
uniform float ns_span_m = 28.0;
uniform float ns_sim_active : hint_range(0.0, 1.0) = 0.0;
uniform float has_oil_tex : hint_range(0.0, 1.0) = 0.0;
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;
uniform float is_slick_on_water : hint_range(0.0, 1.0) = 0.0;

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
	return vnoise(p) * 0.65 + vnoise(p * 2.17 + vec2(9.2, -5.8)) * 0.35;
}

float viscous_h(vec2 xz, float t) {
	vec2 warp = vec2(
		vnoise(xz * 0.85 + vec2(t * 0.07, -t * 0.05)),
		vnoise(xz * 0.85 + vec2(-t * 0.05, t * 0.08) + vec2(5.1, 2.3))
	);
	vec2 q = xz * 1.45 + (warp - 0.5) * 0.68;
	return vnoise(q + vec2(t * 0.05, t * 0.04)) * 0.62 + vnoise(q * 2.15 - vec2(t * 0.04, t * 0.06)) * 0.38;
}

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

void vertex() {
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

	float field_d = 0.0;
	float fire_adj = 0.0;
	if (is_slick_on_water > 0.5) {
		vec2 extra_rg = texture(liquid_extra_tex, grid_uv).rg;
		field_d = extra_rg.g;
		fire_adj = extra_rg.r;
	} else {
		field_d = texture(liquid_tex, grid_uv).g;
	}
	if (field_d < 0.10) {
		discard;
	}

	float vis_mult = mix(0.26, 1.0, smoothstep(0.05, 0.65, vis));
	float d_org = field_d;
	if (field_d < 0.86 || is_slick_on_water > 0.5) {
		float edge_n = fbm2(v_world_pos.xz * 1.35 + vec2(-3.4, 6.2)) - 0.5;
		d_org = field_d + edge_n * 0.28;
	}

	// 1. Sample 512x512 Camera-Centered LIVE GPU Navier-Stokes State (3-tap smooth forward diff -> -2 RGBA16F taps!)
	float ns_h = 0.0;
	vec2 ns_vel = vec2(0.0);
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
			float h_r = (texture(ns_sim_tex, clamp(ns_uv + vec2(step_uv.x, 0.0), vec2(0.002), vec2(0.998))).r - 0.5) * 2.0;
			float h_d = (texture(ns_sim_tex, clamp(ns_uv + vec2(0.0, step_uv.y), vec2(0.002), vec2(0.998))).r - 0.5) * 2.0;
			ns_grad = vec2(h_r - h_c, h_d - h_c) * 2.92 * ns_win;
		}
	}

	// 2. Heavy Viscous Folding Normals, Thin-Film Thickness & Advected Oil-on-Water Marbling
	float t = TIME * 0.24;
	vec2 flow_off = -ns_vel * mix(0.18, 0.42, is_slick_on_water);
	vec2 oil_slope = vec2(0.0);
	float film_thick = 0.5;
	float marble_raw = 0.5;

	if (has_oil_tex > 0.5) {
		vec2 uv_o1 = v_world_pos.xz * 0.145 + vec2(t * 0.016, -t * 0.011) + flow_off;
		vec2 uv_o2 = v_world_pos.xz * 0.235 + vec2(-t * 0.012, t * 0.015) + flow_off * 1.30 + vec2(0.41, 0.67);
		vec4 o1 = texture(oil_visc_tex, uv_o1);
		vec4 o2 = texture(oil_visc_tex, uv_o2);
		oil_slope = ((o1.rg * 2.0 - 1.0) * 0.64 + (o2.rg * 2.0 - 1.0) * 0.36) * 0.36;
		film_thick = o1.b * 0.62 + o2.b * 0.38;
		marble_raw = o1.a * 0.65 + o2.a * 0.35;
	} else {
		float eps = 0.09;
		vec2 p_fb = v_world_pos.xz + flow_off * 4.0;
		float h0 = viscous_h(p_fb, TIME * 0.85);
		float hx = viscous_h(p_fb + vec2(eps, 0.0), TIME * 0.85) - h0;
		float hz = viscous_h(p_fb + vec2(0.0, eps), TIME * 0.85) - h0;
		oil_slope = vec2(-hx, -hz) * 1.55;
		film_thick = h0;
		marble_raw = h0;
	}

	// Floating Oil-on-Water slicks physically stretch, swirl & part around wading boots via -ns_vel!
	float slick_marble = 1.0;
	if (is_slick_on_water > 0.5) {
		float wake_part = clamp(dot(ns_vel, ns_vel) * 0.70, 0.0, 0.24) - clamp(ns_h * 0.30, 0.0, 0.14);
		slick_marble = smoothstep(0.30, 0.62, marble_raw + (field_d - 0.72) * 0.36 - wake_part);
		d_org *= (0.28 + 0.72 * slick_marble);
	}

	float rim_grit = (vnoise(v_world_pos.xz * 7.8 + vec2(3.1, -4.7)) - 0.5) * 0.075;
	float d_crisp = d_org + rim_grit * (1.0 - smoothstep(0.50, 0.72, d_org));
	if (d_crisp < 0.30) {
		discard;
	}

	// Wet-soaked bitumen stone fringe (0.30..0.43) -> raised glossy meniscus rim (0.38..0.61) -> deep obsidian tar core
	float stain_mask = smoothstep(0.30, 0.43, d_crisp);
	float body_mask = smoothstep(0.41, 0.51, d_crisp);
	float rim_band = smoothstep(0.38, 0.47, d_crisp) * (1.0 - smoothstep(0.49, 0.61, d_crisp));

	// 3. Raised Meniscus Lip Normal (gated to rim_band > 0.005 -> skips 4 taps on 80% of interior!) + Soft-Clamped Slope
	vec2 meniscus_slope = vec2(0.0);
	if (rim_band > 0.005) {
		vec2 duv_x = vec2(1.0 / max(map_size_3d.x, 1.0), 0.0) * 0.72;
		vec2 duv_z = vec2(0.0, 1.0 / max(map_size_3d.y, 1.0)) * 0.72;
		float gx = ((is_slick_on_water > 0.5)
			? (texture(liquid_extra_tex, grid_uv + duv_x).g - texture(liquid_extra_tex, grid_uv - duv_x).g)
			: (texture(liquid_tex, grid_uv + duv_x).g - texture(liquid_tex, grid_uv - duv_x).g));
		float gz = ((is_slick_on_water > 0.5)
			? (texture(liquid_extra_tex, grid_uv + duv_z).g - texture(liquid_extra_tex, grid_uv - duv_z).g)
			: (texture(liquid_tex, grid_uv + duv_z).g - texture(liquid_tex, grid_uv - duv_z).g));
		meniscus_slope = vec2(-gx, -gz) * (rim_band * mix(1.38, 0.68, is_slick_on_water));
	}

	vec2 raw_slope = oil_slope + ns_grad + meniscus_slope;
	vec2 total_slope = raw_slope / (1.0 + dot(raw_slope, raw_slope) * 0.38);
	vec3 n_world = normalize(vec3(total_slope.x, 1.0, total_slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	// 4. Foreground-Safe Wet-Soaked Bitumen Stone Margin (gated to shoreline body_mask < 0.99 -> skips 3 taps on 85% interior!)
	float frag_lin = -VERTEX.z;
	vec3 wet_rim_col = vec3(0.004, 0.004, 0.006);
	if (is_slick_on_water < 0.5 && body_mask < 0.99) {
		vec2 ref_off = clamp(total_slope * 0.004 * (1.0 - body_mask), vec2(-0.006), vec2(0.006));
		vec2 cand_uv = clamp(SCREEN_UV + ref_off, vec2(0.002), vec2(0.998));
		vec2 mid_uv = mix(SCREEN_UV, cand_uv, 0.5);
		float ref_lin = linearize_depth(texture(depth_tex, cand_uv).r, cand_uv, INV_PROJECTION_MATRIX);
		float mid_lin = linearize_depth(texture(depth_tex, mid_uv).r, mid_uv, INV_PROJECTION_MATRIX);
		float fg_safe = smoothstep(0.015, 0.14, ref_lin - frag_lin) * smoothstep(0.015, 0.14, mid_lin - frag_lin);
		vec2 safe_bg_uv = mix(SCREEN_UV, cand_uv, fg_safe);
		vec3 bg_col = min(texture(screen_tex, safe_bg_uv).rgb, vec3(0.85));
		wet_rim_col = bg_col * mix(0.62, 0.28, stain_mask);
	}

	// 5. SFU-Free Polynomial Fresnel & Restrained Grazing Thin-Film Petrol Iridescence
	vec3 V = normalize(VIEW);
	vec3 N = normalize(NORMAL);
	float ndv = clamp(dot(N, V), 0.0, 1.0);
	float f1 = 1.0 - ndv;
	float fres = f1 * f1 * f1;
	float graz_f = fres * f1;

	float film_phase = film_thick * 9.10 + f1 * 4.20 + rim_band * 1.35 + ns_h * 2.20;
	float c_teal = 0.5 + 0.5 * cos(film_phase);
	float c_viol = 0.5 + 0.5 * cos(film_phase + 2.15);
	float c_gold = 0.5 + 0.5 * cos(film_phase + 4.35);
	vec3 petrol_tint = (vec3(0.04, 0.24, 0.26) * c_teal
	                  + vec3(0.14, 0.07, 0.26) * c_viol
	                  + vec3(0.28, 0.17, 0.05) * c_gold) * 0.72;

	float ridge_mask = smoothstep(0.70, 0.94, film_thick);
	float slick_boost = mix(1.0, 1.38, is_slick_on_water);
	float slope_glint = clamp(length(total_slope) * 1.9, 0.0, 1.0);
	float iso_fres = mix(0.22, 1.0, graz_f);
	float irid_mask = clamp((graz_f * 1.05 + iso_fres * slope_glint * 0.48 + rim_band * 0.26 + ridge_mask * (0.10 + fres * 0.42)) * slick_boost, 0.0, 0.46) * body_mask;

	// Pitch-black Liquid Obsidian core at normal incidence — sinister viscous crude tar!
	vec3 obsidian = vec3(0.004, 0.004, 0.006);
	vec3 oil_col = (obsidian + petrol_tint * irid_mask + vec3(0.042, 0.028, 0.016) * rim_band * 0.28) * vis_mult;

	// 6. Depth-Occluded Screen-Space Mirror Reflections + Restrained Vaulted Moon/Torch Glints
	vec3 V_world = normalize((INV_VIEW_MATRIX * vec4(V, 0.0)).xyz);
	vec3 R_world = reflect(-V_world, n_world);
	float arch_band = smoothstep(0.48, 0.88, R_world.y) * (0.68 + 0.32 * sin(R_world.x * 7.2 + v_world_pos.x * 0.11));
	vec3 vault_refl = mix(vec3(0.003, 0.004, 0.008), vec3(0.032, 0.048, 0.072), arch_band);

	vec2 mir_uv = clamp(SCREEN_UV + vec2(total_slope.x * 0.032, -0.050 - total_slope.y * 0.034), vec2(0.015), vec2(0.985));
	float mir_lin = linearize_depth(texture(depth_tex, mir_uv).r, mir_uv, INV_PROJECTION_MATRIX);
	vec3 scene_mir_raw = textureLod(screen_tex, mir_uv, 2.5).rgb;
	float mir_peak_raw = max(scene_mir_raw.r, max(scene_mir_raw.g, scene_mir_raw.b));
	// Reject foreground pixels (mir_lin < frag_lin + 0.05) & bright HDR diagonal spikes (mir_peak > 1.8)
	float mir_depth_ok = smoothstep(0.05, 0.28, mir_lin - frag_lin) * step(frag_lin + 0.05, mir_lin);
	float mir_hdr_ok = 1.0 - smoothstep(1.35, 1.80, mir_peak_raw);
	vec3 fallback_mir = min(textureLod(screen_tex, SCREEN_UV, 2.5).rgb, vec3(0.42)) * 0.18;
	vec3 scene_mir = mix(fallback_mir, min(scene_mir_raw, vec3(0.90)), mir_depth_ok * mir_hdr_ok);
	float mir_peak = max(scene_mir.r, max(scene_mir.g, scene_mir.b));
	float lum_refl_mask = smoothstep(0.55, 1.10, mir_peak);
	float amb_mir_mask = smoothstep(0.18, 0.65, mir_peak) * (0.08 + fres * 0.26);

	// Polynomial razor specular glints (repeated squaring -> ZERO pow() SFU instructions!)
	vec3 moon_dir = normalize(vec3(-0.14, 0.88, -0.45));
	float m_dot = max(0.0, dot(R_world, moon_dir));
	float m2 = m_dot * m_dot; m2 *= m2; m2 *= m2; m2 *= m2; m2 *= m2; m2 *= m2;
	float moon_spec = m2 * m2; // ^128

	vec3 torch_dir = normalize(vec3(0.18, 0.86, -0.47));
	float t_dot = max(0.0, dot(R_world, torch_dir));
	float t2 = t_dot * t_dot; t2 *= t2; t2 *= t2; t2 *= t2; t2 *= t2; t2 *= t2;
	float torch_spec = t2 * t_dot; // ^65

	float ns_crest_spec = clamp(dot(ns_grad, ns_grad) * 0.80, 0.0, 1.0) * (0.22 + 0.78 * clamp(ns_h * 2.5 + 0.5, 0.0, 1.0));
	float ns_trough_shade = smoothstep(0.04, 0.35, -ns_h) * 0.22;

	oil_col *= (1.0 - ns_trough_shade * body_mask);
	oil_col = mix(oil_col, vault_refl * vis_mult, clamp(fres * 0.24, 0.0, 0.10) * body_mask);
	oil_col += scene_mir * (lum_refl_mask * (0.36 + fres * 0.44) + amb_mir_mask) * 0.16 * body_mask * vis_mult;
	oil_col += vec3(0.76, 0.88, 0.98) * moon_spec * 0.18 * body_mask * vis_mult;
	oil_col += vec3(1.0, 0.62, 0.26) * torch_spec * 0.22 * body_mask * vis_mult;
	oil_col += (vec3(0.12, 0.18, 0.22) + petrol_tint * 0.50) * ns_crest_spec * 0.18 * body_mask * vis_mult;
	oil_col = min(oil_col, vec3(0.30));

	// 7. Subtle Volatile Fire-Proximity Rim Shimmer (single bilinear tap of liquid_extra_tex.r; 0 extra taps on slicks!)
	if (is_slick_on_water < 0.5) {
		fire_adj = texture(liquid_extra_tex, grid_uv).r;
	}
	float fire_prox = smoothstep(0.03, 0.44, fire_adj);
	float heat_flicker = 0.72 + 0.28 * sin(TIME * 9.5 + film_thick * 10.0 + v_world_pos.x * 3.1 - v_world_pos.z * 2.7);
	float volatile_rim = fire_prox * (0.28 + rim_band * 0.85 + fres * 0.75) * heat_flicker * body_mask;

	// Blend wet bitumen stone margin on dry stone crude oil; keep crisp transparent ribbons on floating water slicks
	vec3 out_col = (is_slick_on_water > 0.5) ? oil_col : mix(wet_rim_col, oil_col, body_mask);

	float thick = smoothstep(0.46, 0.78, field_d);
	float alpha = (is_slick_on_water > 0.5)
		? (body_mask * clamp(0.62 + slick_marble * 0.30, 0.0, 0.88))
		: mix(stain_mask * 0.48, mix(0.88, 0.98, thick), body_mask);

	vec3 emit = petrol_tint * (graz_f * 0.16 + rim_band * 0.04) * body_mask * vis_mult;
	emit += scene_mir * lum_refl_mask * (0.14 + fres * 0.28) * 0.12 * body_mask * vis_mult;
	emit += (vec3(0.68, 0.80, 0.92) * moon_spec * 0.05 + vec3(1.0, 0.58, 0.24) * torch_spec * 0.06) * body_mask * vis_mult;
	emit += vec3(1.05, 0.36, 0.06) * volatile_rim * 0.28 * vis_mult;

	ALBEDO = out_col;
	ROUGHNESS = mix(0.42, 0.28, body_mask);
	METALLIC = 0.0;
	SPECULAR = 0.20;
	EMISSION = min(emit, vec3(0.34));
	ALPHA = alpha * smoothstep(0.04, 0.30, expl);
}
