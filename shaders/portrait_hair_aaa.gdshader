shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v4 — Single-Pass ALPHA_HASH Marschner Dual-Lobe Cinema Hair Shader (TAA-Converged!)
// Replaces harsh ALPHA_SCISSOR + sorting-prone transparent next_pass with a single depth-sorted
// ALPHA_HASH_SCALE pass that TAA resolves into gossamer-silky anti-aliased sub-pixel hair strands!
// Preserves Marschner R + TRT + TT (backlit rim) anisotropic silk lighting & GPU 2nd-order spring physics.

uniform sampler2D hair_mask_tex : filter_linear_mipmap, repeat_disable;       // R=StrandShade, G=MelaninID, B=RootToTip, A=Alpha
uniform sampler2D hair_flow_tex : filter_linear_mipmap, repeat_disable;       // R=FlowX, G=FlowY, B=SpecShiftNoise, A=StrandAO
uniform sampler2D hair_normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;

uniform vec3 root_color : source_color = vec3(0.02, 0.022, 0.030);
uniform vec3 tip_color : source_color = vec3(0.06, 0.072, 0.105);
uniform vec3 spec_tint : source_color = vec3(0.45, 0.56, 0.82);
uniform float spec_primary : hint_range(0.0, 2.0) = 0.72;
uniform float spec_secondary : hint_range(0.0, 2.0) = 0.82;
uniform float alpha_cut : hint_range(0.1, 1.2) = 0.68;  // ALPHA_HASH_SCALE (v4) or ALPHA_SCISSOR_THRESHOLD (v7 solid core!)
uniform float root_feather_start : hint_range(0.75, 0.995) = 0.86;  // 0.86 for v4; 0.968 for v7 Nyx crown locks so top 6cm stays lush & silky!
uniform bool use_crisp_scissor = false;
uniform bool use_opaque_core = false;  // True for sculpted solid coiffed hair core (ZERO background bleed!)
uniform float ao_floor : hint_range(0.08, 0.90) = 0.80;  // 0.80 preserves v4 heroes; 0.22 unlocks deep Cycles interior shadows on v7 Nyx!
uniform float root_darken : hint_range(0.0, 0.85) = 0.42;
uniform float scatter_boost : hint_range(0.0, 1.2) = 0.36;

// v9 Dual-Scattering Multiple-Scatter & World Bounce/Spell Rim Coupling
uniform vec3 u_multi_scatter_col : source_color = vec3(0.18, 0.12, 0.08);
uniform float u_multi_scatter_amt : hint_range(0.0, 1.0) = 0.32;
uniform vec3 u_world_bounce_col : source_color = vec3(0.0);
uniform vec3 u_spell_flash_col : source_color = vec3(0.0);

// Live arena coupling + Zero-Cost GPU 2nd-Order Spring Hair & Beard Physics
uniform float u_fire_glow : hint_range(0.0, 1.0) = 0.0;
uniform float u_chronos_glow : hint_range(0.0, 1.0) = 0.0;
uniform float u_soot_level : hint_range(0.0, 1.0) = 0.0;
uniform float u_wet_level : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_hair_sway = vec3(0.0, 0.0, 0.0);
uniform float u_hair_gust : hint_range(0.0, 2.0) = 0.0;
uniform float u_hair_time = 0.0;

varying float v_ao;
varying vec3 v_tan_view;
varying vec3 v_bitan_view;
varying vec3 v_world_nrm;

void vertex() {
	// Zero-Cost GPU Spring Hair/Beard Displacement (UV2.x = root->tip flex weight [0..1], UV2.y = strand phase)
	float flex_w = clamp(UV2.x, 0.0, 1.0);
	if (flex_w > 0.001) {
		float ph = UV2.y * 6.2831853;
		float flutter = sin(u_hair_time * 3.6 + ph) * (0.0008 + u_hair_gust * 0.0052);
		float flutter_z = cos(u_hair_time * 2.9 + ph * 1.37) * (0.0005 + u_hair_gust * 0.0038);
		vec3 disp = (u_hair_sway + vec3(flutter, abs(flutter) * 0.32 + u_hair_gust * 0.0038, flutter_z)) * flex_w;
		float dlen = length(disp);
		if (dlen > 0.022) {
			disp *= (0.022 / dlen);
		}
		VERTEX += disp;
	}
	v_ao = clamp(COLOR.g, 0.14, 1.0);
	vec3 t_loc = length(TANGENT) > 0.001 ? TANGENT : vec3(1.0, 0.0, 0.0);
	vec3 b_loc = length(BINORMAL) > 0.001 ? BINORMAL : vec3(0.0, -1.0, 0.0);
	v_tan_view = normalize((MODELVIEW_MATRIX * vec4(t_loc, 0.0)).xyz);
	v_bitan_view = normalize((MODELVIEW_MATRIX * vec4(b_loc, 0.0)).xyz);
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 m = texture(hair_mask_tex, UV);
	// Tight 2.2% root-to-zero feathering matched cleanly to v_start=0.875 (dissolves blunt shingle edge
	// strictly along the 2mm center part cleft without opening any forehead gap!)
	float root_feather = use_opaque_core ? 1.0 : (1.0 - smoothstep(root_feather_start, min(0.999, root_feather_start + 0.022), m.b));
	float eff_a = use_opaque_core ? 1.0 : clamp(m.a * root_feather, 0.0, 1.0);

	vec4 fs = texture(hair_flow_tex, UV);

	// Physically calibrated root-to-tip melanin gradient + per-fiber natural melanin warmth/value variation
	float root_t = clamp(m.b, 0.0, 1.0);
	vec3 base_c = mix(tip_color, root_color, smoothstep(0.06, 0.92, root_t));
	float mel_var = (m.g - 0.5) * 0.28;
	base_c *= (1.0 + vec3(mel_var * 0.88, mel_var * 0.72, mel_var * 0.54));

	// Deep volumetric strand-valley occlusion + true baked Cycles interior shadow contrast (ao_floor=0.22 on v7 Nyx!)
	float strand_shade = mix(0.46, 1.16, m.r);
	float root_ao = mix(1.0, 1.0 - root_darken, smoothstep(0.62, 1.0, root_t));
	float soft_ao = mix(ao_floor, 1.0, v_ao);
	vec3 alb = base_c * strand_shade * root_ao * soft_ao;

	if (u_wet_level > 0.01) {
		alb *= mix(1.0, 0.58, u_wet_level * 0.72);
	}
	if (u_soot_level > 0.01) {
		alb = mix(alb, vec3(0.036, 0.036, 0.042), u_soot_level * 0.30);
	}

	NORMAL_MAP = texture(hair_normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.92;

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

	ALBEDO = clamp(alb, vec3(0.005), vec3(0.94));
	ROUGHNESS = mix(0.44, 0.20, u_wet_level * 0.75);
	METALLIC = 0.0;
	SPECULAR = mix(0.16, 0.32, u_wet_level);
	AO = mix(1.0, soft_ao * fs.a, 0.68);
	AO_LIGHT_AFFECT = 0.58;
	EMISSION = hair_emit;
	if (!use_opaque_core) {
		ALPHA = eff_a;
		if (use_crisp_scissor) {
			ALPHA_SCISSOR_THRESHOLD = clamp(alpha_cut, 0.18, 0.72);
		} else {
			ALPHA_HASH_SCALE = clamp(alpha_cut, 0.35, 1.0);
		}
	}
}

void light() {
	float raw_ndl = dot(NORMAL, LIGHT);
	float diff_wrap = clamp((raw_ndl + 0.32) / 1.32, 0.0, 1.0);
	// Marschner TT backlit rim glow (makes outer gossamer locks glow warmly under cathedral rim light!)
	float bl_t = clamp(dot(-VIEW, LIGHT) * 0.65 + 0.35, 0.0, 1.0);
	float back_tt = bl_t * bl_t * bl_t * scatter_boost;
	vec3 light_rad = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += (ALBEDO * (diff_wrap * 0.90 + back_tt * 0.58) / 3.14159265) * light_rad;
	// v9 Dual-scattering multiple-scatter fill in deep shadowed hair folds (transmits diffused scatter through cast shadows; proportional to LIGHT_COLOR!)
	float ms_band = smoothstep(-1.0, 0.22, raw_ndl) * (1.0 - diff_wrap * 0.68);
	vec3 scatter_rad = LIGHT_COLOR * mix(0.32, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += (u_multi_scatter_col * u_multi_scatter_amt * ms_band * 0.46) * scatter_rad;

	// Bit-exact fast Marschner R + TRT dual-lobe specular (skips back-facing lights, zero sqrt()/pow() SFU stalls!)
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
		// Exact sin1^128 (6 squarings; tightens toward sin1^256 when wet) and exact sin2^36 — zero SFU pow/sqrt!
		float r_p = sin1_sq * sin1_sq; r_p *= r_p; r_p *= r_p; r_p *= r_p; r_p *= r_p; r_p *= r_p;
		if (u_wet_level > 0.01) {
			r_p = mix(r_p, r_p * r_p, u_wet_level * 0.68);
		}
		float t_4 = sin2_sq * sin2_sq; float t_12 = t_4 * t_4 * t_4; float t_p = t_12 * t_12 * t_12;

		float vis = smoothstep(-0.04, 0.54, raw_ndl) * (0.32 + 0.68 * fs.a);
		float lobe_r = r_p * spec_primary * 0.068;
		float lobe_trt = t_p * spec_secondary * 0.076;
		vec3 r_col = spec_tint;
		vec3 trt_col = max(ALBEDO * 1.75, spec_tint * 0.24);
		SPECULAR_LIGHT += (r_col * lobe_r + trt_col * lobe_trt) * vis * light_rad;
	}
}
