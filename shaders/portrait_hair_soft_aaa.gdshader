shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.1 — Beyond-AAA Marschner Dual-Lobe Cinema Hair Shader (Pass 2: Feathered Soft Wisps)
// When dual_pass_edge_only = true (next_pass on Pass 1), discards core pixels already rendered in Pass 1 ->
// ZERO double-layered over-brightening while rendering silky anti-aliased feathered tips & backlit flyaways!

uniform sampler2D hair_mask_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D hair_flow_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D hair_normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;

uniform vec3 root_color : source_color = vec3(0.03, 0.035, 0.06);
uniform vec3 tip_color : source_color = vec3(0.10, 0.12, 0.22);
uniform vec3 spec_tint : source_color = vec3(0.45, 0.56, 0.85);
uniform float spec_primary : hint_range(0.0, 2.0) = 0.65;
uniform float spec_secondary : hint_range(0.0, 2.0) = 0.72;
uniform float alpha_cut : hint_range(0.1, 0.9) = 0.34;
uniform bool dual_pass_edge_only = true;
uniform bool zero_root_fade = false;
uniform bool is_afro_puff = false;
uniform float root_fade_width : hint_range(0.02, 0.40) = 0.07;
uniform float ao_floor : hint_range(0.10, 0.95) = 0.50;
uniform float alpha_boost : hint_range(0.4, 1.6) = 1.05;
uniform float root_darken : hint_range(0.0, 0.8) = 0.36;
uniform float scatter_boost : hint_range(0.0, 1.0) = 0.36;
uniform vec3 u_multi_scatter_col : source_color = vec3(0.18, 0.12, 0.08);
uniform float u_multi_scatter_amt : hint_range(0.0, 1.0) = 0.32;
uniform vec3 u_world_bounce_col : source_color = vec3(0.0);
uniform vec3 u_spell_flash_col : source_color = vec3(0.0);
uniform float u_wet_level : hint_range(0.0, 1.0) = 0.0;
uniform float u_soot_level : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_hair_sway = vec3(0.0, 0.0, 0.0);
uniform float u_hair_gust : hint_range(0.0, 2.0) = 0.0;
uniform float u_hair_time = 0.0;

varying float v_ao;
varying vec3 v_tan_view;
varying vec3 v_bitan_view;
varying vec3 v_world_nrm;

void vertex() {
	// Identical Zero-Cost GPU Spring Hair/Beard Displacement so Pass 2 edges stay 100% locked to Pass 1 core!
	float flex_w = clamp(UV2.x, 0.0, 1.0);
	if (flex_w > 0.001) {
		float ph = UV2.y * 6.2831853;
		float flutter = sin(u_hair_time * 3.6 + ph) * (0.0009 + u_hair_gust * 0.0055);
		float flutter_z = cos(u_hair_time * 2.9 + ph * 1.37) * (0.0006 + u_hair_gust * 0.0040);
		vec3 disp = (u_hair_sway + vec3(flutter, abs(flutter) * 0.35 + u_hair_gust * 0.004, flutter_z)) * flex_w;
		float dlen = length(disp);
		if (dlen > 0.022) {
			disp *= (0.022 / dlen);
		}
		VERTEX += disp;
	}
	v_ao = clamp(COLOR.g, 0.32, 1.0);
	vec3 t_loc = length(TANGENT) > 0.001 ? TANGENT : vec3(1.0, 0.0, 0.0);
	vec3 b_loc = length(BINORMAL) > 0.001 ? BINORMAL : vec3(0.0, -1.0, 0.0);
	v_tan_view = normalize((MODELVIEW_MATRIX * vec4(t_loc, 0.0)).xyz);
	v_bitan_view = normalize((MODELVIEW_MATRIX * vec4(b_loc, 0.0)).xyz);
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 m = texture(hair_mask_tex, UV);
	float eff_a;
	if (is_afro_puff) {
		eff_a = m.a;
	} else if (zero_root_fade) {
		// Per-fiber staggered silky root-to-zero dissolution (crisp individual hairs emerging organically from skin!)
		float fiber_jit = (fract(m.g * 5.73 + m.r * 2.17) - 0.5) * root_fade_width * 0.48;
		float lo_f = clamp(1.0 - root_fade_width + fiber_jit, 0.48, 0.985);
		float hi_f = clamp(0.996 + fiber_jit * 0.25, lo_f + 0.02, 0.999);
		float rf_soft = 1.0 - smoothstep(lo_f, hi_f, m.b);
		eff_a = m.a * rf_soft;
	} else {
		float root_feather = 1.0 - smoothstep(0.93, 0.998, m.b);
		eff_a = m.a * mix(0.55, 1.0, root_feather);
	}
	if (dual_pass_edge_only && eff_a >= alpha_cut) {
		discard;
	}
	float a = clamp(eff_a * alpha_boost, 0.0, 1.0);
	if (a < 0.025) {
		discard;
	}
	float root_t = clamp(m.b, 0.0, 1.0);
	vec3 base_c = mix(tip_color, root_color, smoothstep(0.06, 0.92, root_t));
	float mel_var = (m.g - 0.5) * 0.28;
	base_c = base_c * (1.0 + vec3(mel_var * 0.88, mel_var * 0.72, mel_var * 0.54));
	// Crisp Nyx-matched per-fiber contrast & full-depth normal relief (zero blurry wash!)
	float strand_shade = mix(0.34, 1.24, m.r);
	float root_ao = is_afro_puff ? 1.0 : mix(1.0, 1.0 - root_darken, smoothstep(0.62, 1.0, root_t));
	float soft_ao = mix(ao_floor, 1.0, v_ao);
	vec3 alb = base_c * strand_shade * root_ao * soft_ao;
	if (u_wet_level > 0.01) {
		alb *= mix(1.0, 0.62, u_wet_level * 0.65);
	}
	if (u_soot_level > 0.01) {
		alb = mix(alb, vec3(0.04, 0.04, 0.048), u_soot_level * 0.26);
	}

	NORMAL_MAP = texture(hair_normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.94;

	// v9 Downward-only lower-tip ground bounce + grazing spell-flash rim coupling (zero neon crown tint!)
	vec3 hair_emit = vec3(0.0);
	float f_rim = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float f_rim3 = f_rim * f_rim * f_rim;
	if (dot(u_world_bounce_col, u_world_bounce_col) > 0.00001) {
		vec3 wn = FRONT_FACING ? v_world_nrm : -v_world_nrm;
		float down_b = clamp(-wn.y * 0.85 + 0.12, 0.0, 1.0) * 0.32;
		float tip_w = 1.0 - smoothstep(0.40, 0.90, root_t) * 0.70;
		hair_emit += u_world_bounce_col * down_b * tip_w * (0.40 + 0.60 * soft_ao);
	}
	if (dot(u_spell_flash_col, u_spell_flash_col) > 0.00001) {
		hair_emit += u_spell_flash_col * (0.18 + 0.68 * f_rim3) * (0.45 + 0.55 * strand_shade);
	}

	ALBEDO = clamp(alb, vec3(0.008), vec3(0.95));
	ALPHA = clamp(a * ((zero_root_fade || is_afro_puff) ? 0.95 : (dual_pass_edge_only ? 0.85 : 0.78)), 0.0, (zero_root_fade || is_afro_puff) ? 0.97 : 0.88);
	ROUGHNESS = mix(0.44, 0.20, u_wet_level * 0.72);
	METALLIC = 0.0;
	SPECULAR = 0.14;
	EMISSION = hair_emit;
}

void light() {
	float raw_ndl = dot(NORMAL, LIGHT);
	float diff_wrap = clamp((raw_ndl + 0.34) / 1.34, 0.0, 1.0);
	float bl_t = clamp(dot(-VIEW, LIGHT) * 0.65 + 0.35, 0.0, 1.0);
	float back_lit = bl_t * bl_t * bl_t * scatter_boost;
	vec3 light_rad = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += (ALBEDO * (diff_wrap * 0.90 + back_lit * 0.60) / 3.14159265) * light_rad;
	// v9 Dual-scattering multiple-scatter fill in deep shadowed hair folds (transmits diffused scatter through cast shadows; proportional to LIGHT_COLOR!)
	float ms_band = smoothstep(-1.0, 0.22, raw_ndl) * (1.0 - diff_wrap * 0.68);
	vec3 scatter_rad = LIGHT_COLOR * mix(0.32, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += (u_multi_scatter_col * u_multi_scatter_amt * ms_band * 0.46) * scatter_rad;

	// Bit-exact fast Marschner R + TRT + TT (preserves 4C spiral flow & strand AO while skipping back-facing lights & pow()!)
	if (raw_ndl > -0.04) {
		vec3 H = normalize(VIEW + LIGHT);
		vec4 fs = texture(hair_flow_tex, UV);
		float shift_n = (fs.b - 0.5) * 0.30;
		vec2 fl = fs.rg * 2.0 - 1.0;
		vec3 T = normalize(v_bitan_view * (-fl.y + 0.001) + v_tan_view * fl.x);
		vec3 T1 = normalize(T + NORMAL * (-0.22 + shift_n));
		vec3 T2 = normalize(T + NORMAL * (0.30 + shift_n * 1.18));
		float dot1 = clamp(dot(T1, H), -1.0, 1.0);
		float dot2 = clamp(dot(T2, H), -1.0, 1.0);
		float sin1_sq = max(0.0, 1.0 - dot1 * dot1);
		float sin2_sq = max(0.0, 1.0 - dot2 * dot2);
		// Exact sin1^128 (6 squarings) and sin2^36 (4 multiplies) — zero transcendental pow()!
		float r_p = sin1_sq * sin1_sq; r_p *= r_p; r_p *= r_p; r_p *= r_p; r_p *= r_p; r_p *= r_p;
		float t_4 = sin2_sq * sin2_sq; float t_12 = t_4 * t_4 * t_4; float t_p = t_12 * t_12 * t_12;

		float vis = smoothstep(-0.04, 0.54, raw_ndl) * (0.34 + 0.66 * fs.a);
		float lobe_r = r_p * spec_primary * 0.068;
		float lobe_trt = t_p * spec_secondary * 0.076;
		vec3 r_col = spec_tint;
		vec3 trt_col = max(ALBEDO * 1.75, spec_tint * 0.24);
		SPECULAR_LIGHT += (r_col * lobe_r + trt_col * lobe_trt) * vis * light_rad;
	}
}
