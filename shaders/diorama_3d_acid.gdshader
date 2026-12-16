shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.2 — AAA Corrosive Alchemical Vitriol Acid Shader (Richer & Faster!)
// Engineered for Intel Iris Xe 60 FPS with ZERO nested Voronoi loops and ZERO pow()/sqrt()/exp() SFU stalls:
//  - Dual-scale counter-advected + phase-pulsing acid_vitriol_tex (blister dome normals, glowing veins, lacy fizz)
//  - Live 512x512 multi-fluid GPU Navier-Stokes ripples & glowing chartreuse sizzling boot wakes (ns_foam)
//  - Foreground-safe 2-tap depth-guarded refraction + Beer-Lambert depth absorption over darkened acid-etched stone
//  - Subtle cathedral fire/arch reflections & AgX-calibrated bioluminescent glow (zero neon-white blowout!)

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform sampler2D liquid_tex : filter_linear, repeat_disable;
uniform sampler2D acid_vitriol_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ns_sim_tex : filter_linear, repeat_disable;

uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform vec2 ns_sim_size = vec2(512.0, 512.0);
uniform vec2 ns_origin_xz = vec2(0.0, 0.0);
uniform float ns_span_m = 28.0;
uniform float ns_sim_active : hint_range(0.0, 1.0) = 0.0;
uniform float has_acid_tex : hint_range(0.0, 1.0) = 0.0;
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;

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
	return vnoise(p) * 0.65 + vnoise(p * 2.19 + vec2(-6.3, 11.4)) * 0.35;
}

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float churn = sin(wp.x * 2.2 + TIME * 1.6) * cos(wp.z * 2.0 - TIME * 1.4);
	VERTEX.y += churn * 0.006;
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

	float field_d = texture(liquid_tex, grid_uv).b;
	if (field_d < 0.10) {
		discard;
	}

	float vis_mult = mix(0.26, 1.0, smoothstep(0.05, 0.65, vis));
	float d_org = field_d;
	if (field_d < 0.76) {
		float edge_n = fbm2(v_world_pos.xz * 1.45 + vec2(2.7, -4.9)) - 0.5;
		d_org = field_d + edge_n * 0.24;
		if (d_org < 0.22) {
			discard;
		}
	}

	// Darkened scorched acid-eaten stone halo (0.22..0.38) -> sizzling chartreuse rim (0.36..0.58) -> vitriol pool
	float etch_mask = smoothstep(0.22, 0.38, d_org);
	float body_mask = smoothstep(0.39, 0.52, d_org);
	float rim_band = smoothstep(0.36, 0.45, d_org) * (1.0 - smoothstep(0.46, 0.59, d_org));

	// 1. Sample 512x512 Camera-Centered LIVE GPU Navier-Stokes State (3-tap smooth forward diff -> -2 RGBA16F taps!)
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
			ns_grad = vec2(h_r - h_c, h_d - h_c) * 3.08 * ns_win;
		}
	}

	// 2. Dual-Scale Counter-Advected + Phase-Pulsing acid_vitriol_tex (ZERO Voronoi loops, ZERO pow()/sqrt()!)
	float t = TIME;
	vec2 flow_off = -ns_vel * 0.26;
	vec2 acid_slope = vec2(0.0);
	float vein_base = 0.5;
	float dome = 0.0;
	float blister_crest = 0.0;
	float fizz_lace = 0.5;

	if (has_acid_tex > 0.5) {
		vec2 uv_a1 = v_world_pos.xz * 0.175 + vec2(t * 0.022, -t * 0.017) + flow_off;
		vec2 uv_a2 = v_world_pos.xz * 0.310 + vec2(-t * 0.026, t * 0.021) + flow_off * 1.35 + vec2(0.39, 0.63);
		vec4 a1 = texture(acid_vitriol_tex, uv_a1);
		vec4 a2 = texture(acid_vitriol_tex, uv_a2);

		// Cross-modulated asynchronous phase pulses -> each blister cluster swells, crests & subsides independently!
		float pulse1 = 0.5 + 0.5 * sin(t * 2.35 + a2.b * 6.28318 + v_world_pos.x * 1.15 - v_world_pos.z * 0.95);
		float pulse2 = 0.5 + 0.5 * sin(t * 3.15 - a1.b * 6.28318 - v_world_pos.x * 1.55 + v_world_pos.z * 1.30);

		vein_base = a1.b * 0.58 + a2.b * 0.42;
		float blister1 = smoothstep(0.56, 0.90, a1.b) * (0.45 + 0.55 * pulse1);
		float blister2 = smoothstep(0.60, 0.92, a2.b) * (0.40 + 0.60 * pulse2);
		dome = clamp(max(blister1, blister2 * 0.88), 0.0, 1.0) * body_mask;

		// Single fast non-looping blister crest highlight right as blisters reach peak inflation!
		float crest_w1 = smoothstep(0.72, 0.96, a1.b) * smoothstep(0.55, 0.98, pulse1);
		float crest_w2 = smoothstep(0.74, 0.96, a2.b) * smoothstep(0.58, 0.98, pulse2);
		blister_crest = clamp(crest_w1 + crest_w2 * 0.85, 0.0, 1.0) * body_mask;

		acid_slope = ((a1.rg * 2.0 - 1.0) * (0.52 + 0.32 * pulse1)
		            + (a2.rg * 2.0 - 1.0) * (0.36 + 0.26 * pulse2)) * 0.42;
		fizz_lace = clamp(a1.a * 0.58 + a2.a * 0.52, 0.0, 1.0);
	} else {
		vec2 w_uv = v_world_pos.xz * 1.35 + vec2(t * 0.16, -t * 0.12) + flow_off * 3.2;
		vec2 warp = vec2(vnoise(w_uv * 1.2), vnoise(w_uv * 1.2 + vec2(7.3, -3.1)));
		float sw1 = fbm2(v_world_pos.xz * 1.95 + (warp - 0.5) * 1.15 + vec2(-t * 0.14, t * 0.18));
		float sw2 = vnoise(v_world_pos.xz * 3.6 + vec2(t * 0.28, -t * 0.22));
		float p_fb = 0.5 + 0.5 * sin(t * 2.6 + sw2 * 6.28318);
		vein_base = sw1;
		dome = smoothstep(0.62, 0.92, sw2) * (0.45 + 0.55 * p_fb) * body_mask;
		blister_crest = smoothstep(0.76, 0.96, sw2) * smoothstep(0.60, 0.98, p_fb) * body_mask;
		acid_slope = (warp - 0.5) * 0.55;
		fizz_lace = vnoise(v_world_pos.xz * 7.2 + vec2(t * 1.6, -t * 1.3));
	}

	// 3. Analytical Meniscus (gated to rim_band > 0.005 -> skips 4 taps on 80% interior!) + Blister + Live NS Normal
	vec2 meniscus_slope = vec2(0.0);
	if (rim_band > 0.005) {
		vec2 duv_x = vec2(1.0 / max(map_size_3d.x, 1.0), 0.0) * 0.70;
		vec2 duv_z = vec2(0.0, 1.0 / max(map_size_3d.y, 1.0)) * 0.70;
		float gx = texture(liquid_tex, grid_uv + duv_x).b - texture(liquid_tex, grid_uv - duv_x).b;
		float gz = texture(liquid_tex, grid_uv + duv_z).b - texture(liquid_tex, grid_uv - duv_z).b;
		meniscus_slope = vec2(-gx, -gz) * (rim_band * 0.85);
	}

	vec2 raw_slope = acid_slope + ns_grad + meniscus_slope;
	vec2 total_slope = raw_slope / (1.0 + dot(raw_slope, raw_slope) * 0.40);
	vec3 n_world = normalize(vec3(total_slope.x, 1.0, total_slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	// 4. Foreground-Safe 2-Tap Depth-Guarded Refracted Etched Stone (skips extra depth taps in deep opaque sludge!)
	float frag_lin = -VERTEX.z;
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float scene_lin = linearize_depth(raw_d, SCREEN_UV, INV_PROJECTION_MATRIX);
	float obj_depth = max(0.0, scene_lin - frag_lin);

	float pool_thick = smoothstep(0.40, 0.92, field_d);
	float depth_refract = smoothstep(0.015, 0.24, obj_depth);
	float refract_need = depth_refract * body_mask * (1.0 - smoothstep(0.84, 0.97, pool_thick));
	vec2 safe_ref_uv = SCREEN_UV;
	if (refract_need > 0.01) {
		vec2 ref_off = clamp(total_slope * 0.0085 * refract_need, vec2(-0.011), vec2(0.011));
		vec2 cand_uv = clamp(SCREEN_UV + ref_off, vec2(0.002), vec2(0.998));
		vec2 mid_uv = mix(SCREEN_UV, cand_uv, 0.5);
		float ref_lin = linearize_depth(texture(depth_tex, cand_uv).r, cand_uv, INV_PROJECTION_MATRIX);
		float mid_lin = linearize_depth(texture(depth_tex, mid_uv).r, mid_uv, INV_PROJECTION_MATRIX);
		float fg_safe = smoothstep(0.015, 0.14, ref_lin - frag_lin) * smoothstep(0.015, 0.14, mid_lin - frag_lin);
		safe_ref_uv = mix(SCREEN_UV, cand_uv, fg_safe);
	}
	vec3 bg_col = texture(screen_tex, safe_ref_uv).rgb;

	// 5. SFU-Free Beer-Lambert Depth Absorption (translucent olive-emerald etched rim -> churning obsidian-jade sludge!)
	float opt_depth = clamp(pool_thick * 1.45 + clamp(obj_depth - 0.04, 0.0, 1.1) * 1.10, 0.0, 2.8);
	vec3 abs_k = opt_depth * vec3(3.15, 1.42, 3.80);
	vec3 transmittance = vec3(1.0) / (vec3(1.0) + abs_k + 0.5 * abs_k * abs_k);

	vec3 etched_floor = bg_col * vec3(0.42, 0.54, 0.30);
	vec3 sub_col = etched_floor * transmittance;

	vec3 deep_sludge = vec3(0.012, 0.048, 0.016);
	vec3 mid_vitriol = vec3(0.075, 0.310, 0.042);
	vec3 hot_chartreuse = vec3(0.56, 0.88, 0.16);

	float vein_glow = smoothstep(0.32, 0.82, vein_base);
	vec3 sludge_col = mix(deep_sludge, mid_vitriol, vein_glow);
	float opacity_depth = clamp(1.0 - transmittance.g * 0.78, 0.32, 0.94);
	vec3 acid_col = mix(sub_col, sludge_col * vis_mult, opacity_depth);

	// 6. Subtle Cathedral Arch/Fire Reflections + Glossy Blister Specular (SFU-free polynomial Fresnel & spec!)
	vec3 V = normalize(VIEW);
	vec3 N = normalize(NORMAL);
	float ndv = clamp(dot(N, V), 0.0, 1.0);
	float f1 = 1.0 - ndv;
	float fres = f1 * f1 * f1;

	vec3 V_world = normalize((INV_VIEW_MATRIX * vec4(V, 0.0)).xyz);
	vec3 R_world = reflect(-V_world, n_world);
	float arch_band = smoothstep(0.45, 0.86, R_world.y) * (0.68 + 0.32 * sin(R_world.x * 7.0 + v_world_pos.x * 0.12));
	vec3 vault_refl = mix(vec3(0.010, 0.026, 0.016), vec3(0.075, 0.145, 0.088), arch_band);

	vec2 mir_uv = clamp(SCREEN_UV + vec2(total_slope.x * 0.026, -0.044 - total_slope.y * 0.028), vec2(0.015), vec2(0.985));
	vec3 scene_mir = textureLod(screen_tex, mir_uv, 2.5).rgb;
	float mir_peak = max(scene_mir.r, max(scene_mir.g, scene_mir.b));
	float lum_refl_mask = smoothstep(0.75, 1.50, mir_peak);

	vec3 key_dir = normalize(vec3(-0.14, 0.88, -0.45));
	float k_dot = max(0.0, dot(R_world, key_dir));
	float k2 = k_dot * k_dot; k2 *= k2; k2 *= k2; k2 *= k2; k2 *= k2;
	float vitriol_spec = k2 * k2; // ^64

	float ns_trough = smoothstep(0.05, 0.36, -ns_h) * 0.22;
	float ns_crest = clamp(dot(ns_grad, ns_grad) * 0.75, 0.0, 1.0) * (0.25 + 0.75 * clamp(ns_h * 2.4 + 0.5, 0.0, 1.0));

	acid_col *= (1.0 - ns_trough);
	acid_col = mix(acid_col, vault_refl * vis_mult, clamp(fres * 0.42, 0.0, 0.30));
	acid_col += scene_mir * lum_refl_mask * (0.20 + fres * 0.36) * vis_mult;
	acid_col += vec3(0.68, 0.96, 0.44) * vitriol_spec * (0.34 + dome * 0.52) * vis_mult;
	acid_col += vec3(0.45, 0.82, 0.16) * ns_crest * 0.24 * vis_mult;

	// 7. Sizzling Chartreuse Rim, Boot-Contact Fizz (obj_depth < 0.07m) & Live NS Wake Fizz (ns_foam)
	float obj_fizz = (1.0 - smoothstep(0.006, 0.070, obj_depth)) * step(0.002, obj_depth) * body_mask;
	float wake_env = smoothstep(0.10, 0.72, ns_foam);
	float wake_fizz = wake_env * smoothstep(0.24, 0.82, fizz_lace * 0.95 + wake_env * 0.22) * 0.88 * body_mask;
	float rim_fizz = rim_band * smoothstep(0.22, 0.78, fizz_lace * 0.92 + 0.16) * 0.76;
	float contact_fizz = obj_fizz * smoothstep(0.18, 0.76, fizz_lace * 0.95 + 0.28) * 0.92;
	float sizzle_foam = clamp(rim_fizz + contact_fizz + wake_fizz + blister_crest * 0.72, 0.0, 1.0);

	acid_col = mix(acid_col, hot_chartreuse * vis_mult, clamp(dome * 0.36 + blister_crest * 0.48 + sizzle_foam * 0.74, 0.0, 0.92));

	// Darkened scorched acid-eaten stone perimeter stain seamlessly transitioning into refracted vitriol
	vec3 etch_col = bg_col * vec3(0.32, 0.40, 0.24);
	vec3 final_col = mix(etch_col, acid_col, body_mask);

	// 8. AgX-Calibrated Bioluminescent Glow (rich venomous chartreuse-emerald, ZERO neon-white blowout!)
	float vein_emit = smoothstep(0.56, 0.90, vein_base) * 0.32;
	float blister_emit = dome * 0.30 + blister_crest * 0.52;
	float fizz_emit = sizzle_foam * 0.68 + ns_crest * 0.22;
	float glow_mask = clamp(vein_emit + blister_emit + fizz_emit, 0.0, 1.0) * body_mask;
	vec3 emit_col = mix(vec3(0.12, 0.54, 0.06), vec3(0.56, 0.94, 0.16), clamp(blister_crest * 0.85 + sizzle_foam * 0.75, 0.0, 1.0));
	vec3 emit = emit_col * glow_mask * 0.86 * vis_mult;

	ALBEDO = final_col;
	ROUGHNESS = clamp(mix(0.38, 0.075, body_mask) - dome * 0.035 + sizzle_foam * 0.24, 0.04, 0.55);
	METALLIC = 0.05;
	SPECULAR = 0.95;
	EMISSION = emit;
	ALPHA = clamp(max(etch_mask * 0.72, body_mask * 0.95), 0.0, 0.96) * smoothstep(0.04, 0.30, expl);
}
