shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible — AAA Forged Hammered-Iron & Tarnished-Bronze PBR Shader (Intel Iris Xe Tuned)
// Replaces flat untextured StandardMaterial3D metals across girders, pillars, braziers, grates, doors & foundry rigs:
//  - Tangent-free world-space hammered micro-normal perturbation via shared 256px noise_lut (works on any Box/Cylinder/SurfaceTool!)
//  - Oxidized cavity patina, burnished convex/upward edge-wear & SFU-free grazing Fresnel sheen
//  - 5-tier + explicit ao_floor_y height-aware base grime/soot contact grounding
//  - Ignores vertex COLOR so uncolored architectural & landmark meshes render identically

uniform vec3 base_tint : source_color = vec3(0.20, 0.22, 0.26);
uniform vec3 edge_tint : source_color = vec3(0.42, 0.46, 0.54);
uniform vec3 soot_tint : source_color = vec3(0.055, 0.052, 0.058);
uniform float roughness_base : hint_range(0.05, 1.0) = 0.38;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.85;
uniform float foundry_mode : hint_range(0.0, 1.0) = 0.0;
uniform float ao_floor_y = 0.0;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 v_world_pos;
varying vec3 v_world_norm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 nw = normalize(v_world_norm);
	vec3 an = abs(nw);

	// 1. Dominant-axis planar world-space projection + tangent-free world basis for hammered normal relief
	vec2 p_uv;
	vec3 t_w;
	vec3 b_w;
	if (an.y >= an.x && an.y >= an.z) {
		p_uv = v_world_pos.xz;
		t_w = vec3(1.0, 0.0, 0.0);
		b_w = vec3(0.0, 0.0, 1.0);
	} else if (an.x >= an.z) {
		p_uv = vec2(v_world_pos.z, -v_world_pos.y);
		t_w = vec3(0.0, 0.0, 1.0);
		b_w = vec3(0.0, -1.0, 0.0);
	} else {
		p_uv = vec2(v_world_pos.x, -v_world_pos.y);
		t_w = vec3(1.0, 0.0, 0.0);
		b_w = vec3(0.0, -1.0, 0.0);
	}

	// 2. Macro oxidation patina + hammered dimple relief + high-frequency 1P micro-grain (fast LUT taps)
	vec2 uv_m = p_uv * 0.18;
	vec4 s_main = texture(noise_lut, uv_m);
	float gd = texture(noise_lut, uv_m + vec2(0.014, 0.011)).g - s_main.g;
	vec2 uv_f = p_uv * 1.45;
	vec4 s_fine = texture(noise_lut, uv_f);
	float gd_fine = texture(noise_lut, uv_f + vec2(0.032, 0.025)).g - s_fine.g;

	// Subtle forged hammering + fine cast-metal pitting for 0.8m 1P close-ups (safely 0.0 if noise_lut falls back to hint_default_white)
	float bump_str = 0.85 + foundry_mode * 0.22;
	vec3 n_perturbed = normalize(nw - (t_w + b_w * 0.78) * ((gd + gd_fine * 0.55) * bump_str));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_perturbed, 0.0)).xyz);

	// 3. Multi-tier + explicit ao_floor_y grounding grime via 1-op periodic wrap
	float wy = v_world_pos.y;
	float d_tiers = (wy < 0.0) ? -wy : ((wy > 4.60) ? (wy - 4.60) : abs(fract(wy * 0.869565 + 0.5) - 0.5) * 1.15);
	float d_base = min(d_tiers, abs(wy - ao_floor_y));

	float grime_h = (0.48 + s_main.r * 0.34) * (1.0 + foundry_mode * 0.25);
	float base_grime = (1.0 - smoothstep(0.0, max(0.08, grime_h), d_base)) * (1.0 - smoothstep(0.55, 0.92, nw.y) * 0.55);

	// 4. Oxidized cavities, forged dimple ridges, burnished upward bevels & SFU-free grazing Fresnel edge wear
	float grain_blend = s_main.r * 0.38 + s_main.g * 0.30 + s_fine.g * 0.32;
	float cavity = clamp(1.0 - smoothstep(0.18, 0.62, grain_blend), 0.0, 1.0);
	float ridge_hi = smoothstep(0.54, 0.88, s_main.g * 0.55 + s_fine.g * 0.45) * (0.45 + 0.55 * s_main.r);
	float up_catch = smoothstep(0.32, 0.88, nw.y);

	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float f1 = 1.0 - ndv;
	float fres = f1 * f1 * f1;

	float wear_mask = clamp(ridge_hi * 0.62 + up_catch * 0.28 + fres * 0.42, 0.0, 1.0) * (1.0 - base_grime * 0.72);
	float patina_mask = clamp(cavity * 0.56 + base_grime * 0.68, 0.0, 0.88);

	// Warm forge-scale / cool slate micro-tint variation breaks up uniform metallic blocks
	vec3 temper_shift = mix(vec3(0.92, 0.95, 1.05), vec3(1.06, 0.98, 0.90), s_main.r);
	vec3 alb = base_tint * temper_shift * mix(0.80, 1.18, s_main.g * 0.52 + s_fine.g * 0.48);
	alb = mix(alb, edge_tint, wear_mask * (0.62 + foundry_mode * 0.08 * ridge_hi));
	alb = mix(alb, soot_tint, patina_mask * (0.58 + foundry_mode * 0.16));

	// Oxidized cavity roughness breakup (stays cleanly in >= 0.26 Foundry / 0.20..0.84 metallic-to-soot PBR range)
	float r_min = (foundry_mode > 0.01) ? 0.26 : 0.18;
	float rough = clamp(
		roughness_base + cavity * 0.24 - ridge_hi * (0.11 + foundry_mode * 0.04) - up_catch * 0.05 + base_grime * 0.24 + foundry_mode * 0.04 + (s_fine.r - 0.5) * 0.08,
		r_min,
		0.84
	);
	float metal = clamp(metallic_val * (1.0 - cavity * 0.20 - base_grime * 0.42), 0.24, 0.98);
	float ao = clamp(1.0 - cavity * 0.28 - base_grime * 0.46, 0.26, 1.0);

	// Subtle molten under-bounce kissing lower foundry ironwork (zero emission in Abbey!)
	vec3 emit = vec3(0.0);
	if (foundry_mode > 0.01) {
		float under_w = clamp(-nw.y * 0.65 + 0.35, 0.0, 1.0) * (1.0 - smoothstep(0.0, 1.65, d_base));
		emit = vec3(0.36, 0.11, 0.022) * (under_w * 0.32 + fres * 0.14 * (1.0 - base_grime)) * foundry_mode * (0.65 + 0.35 * s_main.r);
	}

	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = mix(0.45, 0.92, 1.0 - patina_mask * 0.7);
	AO = ao;
	AO_LIGHT_AFFECT = 0.80;
	EMISSION = emit;
}
