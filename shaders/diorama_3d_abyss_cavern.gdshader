shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded, fog_disabled;

// Kinetic Crucible — Enclosing Subterranean Foundry Caldera / Cavern Shell Shader
// Renders foundry_cavern_shell.glb (r = 112..148 m, y = -26..+52 m, inward-facing normals,
// slots ["basalt", "furnace_arch"]). Strictly early-Z opaque, zero cutout, zero light loop
// (saves Forward+ clustered lighting across massive horizon-filling pixels on Iris Xe).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_albedo_tex = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal_tex = false;
uniform float normal_scale : hint_range(0.0, 2.5) = 1.65;
uniform float uv_scale = 0.045;

// Calibrated tint: cliff_basalt albedo is already dark, restrained to moody volcanic charcoal
uniform vec3 rock_color : source_color = vec3(0.68, 0.68, 0.72);
uniform vec3 magma_glow_color : source_color = vec3(0.88, 0.24, 0.04);
uniform float magma_glow_strength : hint_range(0.0, 12.0) = 3.8;
uniform float lava_y = -18.5;
uniform float underlight_height = 60.0;

// Optional recessed giant subterranean furnace-arch slot glow ("furnace_arch" surface)
uniform bool is_furnace_arch = false;
uniform sampler2D emission_tex : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_emission_tex = false;
uniform vec3 arch_glow_color : source_color = vec3(1.0, 0.28, 0.03);
uniform float arch_glow_energy : hint_range(0.0, 6.0) = 1.25;

// Distance, lava-line & upper caldera volcanic-smoke haze (matches diorama_3d_abyss.gdshader)
uniform vec2 cavern_center_xz = vec2(50.0, 32.0);
uniform float cavern_fade_start = 42.0;
uniform float cavern_fade_end = 128.0;
uniform vec3 cavern_haze_color : source_color = vec3(0.085, 0.078, 0.082);
uniform float haze_strength : hint_range(0.0, 1.0) = 0.52;
uniform float roof_fade_start = 18.0;
uniform float roof_fade_end = 52.0;
uniform vec3 roof_rock_color : source_color = vec3(0.14, 0.15, 0.19);
uniform float ceiling_fissure_strength : hint_range(0.0, 2.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying float v_vcol_ao;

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

vec3 decode_normal_xy(vec2 rg, float scale) {
	vec2 xy = (rg * 2.0 - 1.0) * scale;
	float z = sqrt(max(0.0, 1.0 - clamp(dot(xy, xy), 0.0, 0.999)));
	return vec3(xy, z);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Static GLB COLOR_0 stores baked AO in R (defaults to 1.0 on uncolored meshes)
	v_vcol_ao = COLOR.r;
}

void fragment() {
	vec3 n_base = normalize(v_world_nrm);
	vec3 an = abs(n_base);
	vec3 tri_w = an * an;
	tri_w *= tri_w;
	tri_w /= max(tri_w.x + tri_w.y + tri_w.z, 0.0001);

	vec2 uv_x = vec2(v_world_pos.z, -v_world_pos.y) * uv_scale;
	vec2 uv_y = v_world_pos.xz * uv_scale;
	vec2 uv_z = vec2(v_world_pos.x, -v_world_pos.y) * uv_scale;

	// Macro world-space variation breaks up tiling across colossal 112-148 m caldera cliffs
	float macro_n = vnoise(v_world_pos.xz * 0.018 + vec2(v_world_pos.y * 0.024, -v_world_pos.y * 0.016));
	float strata_n = vnoise(vec2(v_world_pos.y * 0.14 + macro_n * 1.8, (v_world_pos.x + v_world_pos.z) * 0.012));

	vec3 base_alb = vec3(0.048, 0.050, 0.056) * rock_color;
	if (has_albedo_tex) {
		base_alb = (texture(albedo_tex, uv_x) * tri_w.x + texture(albedo_tex, uv_y) * tri_w.y + texture(albedo_tex, uv_z) * tri_w.z).rgb * rock_color;
	}
	// Keep caldera rock desaturated cool obsidian-charcoal so warm magma under-light pops without muddy brown saturation
	float ba_l = dot(base_alb, vec3(0.2126, 0.7152, 0.0722));
	base_alb = mix(vec3(ba_l) * vec3(0.92, 0.96, 1.06), base_alb, 0.45);
	base_alb *= mix(0.78, 1.48, macro_n * 0.56 + strata_n * 0.44);

	vec3 wn = n_base;
	if (has_normal_tex) {
		vec3 nx = decode_normal_xy(texture(normal_tex, uv_x).rg, normal_scale);
		vec3 ny = decode_normal_xy(texture(normal_tex, uv_y).rg, normal_scale);
		vec3 nz = decode_normal_xy(texture(normal_tex, uv_z).rg, normal_scale);
		vec3 wn_x = vec3(n_base.x, n_base.y + nx.y, n_base.z + nx.x);
		vec3 wn_y = vec3(n_base.x + ny.x, n_base.y, n_base.z - ny.y);
		vec3 wn_z = vec3(n_base.x + nz.x, n_base.y + nz.y, n_base.z);
		wn = normalize(wn_x * tri_w.x + wn_y * tri_w.y + wn_z * tri_w.z);
	}

	float ao = mix(0.42, 1.0, clamp(v_vcol_ao, 0.0, 1.0));
	float h_above = max(0.0, v_world_pos.y - lava_y);
	float h_norm = clamp(h_above / max(underlight_height, 1.0), 0.0, 1.0);
	float h_inv = 1.0 - h_norm;
	float under_env = h_inv * h_inv * (0.42 + 0.58 * h_inv);

	// Keep recessed vent bezel iron/stone deep dark so glowing ember interiors read brighter than their frames
	if (is_furnace_arch) {
		base_alb *= 0.42;
	}

	// Strong warm molten-magma under-lighting from y = lava_y with subtle slow convective flicker
	float flicker = 0.88 + 0.12 * sin(TIME * 1.35 + v_world_pos.x * 0.042 - v_world_pos.z * 0.036 + v_world_pos.y * 0.085);
	float down_face = clamp(-wn.y * 0.72 + 0.54, 0.18, 1.0);
	vec3 under_lit = base_alb * magma_glow_color * magma_glow_strength * under_env * down_face * flicker * ao;

	// Brooding cool dark charcoal-slate caldera ambient + oblique facet rake so cliff crags & buttresses read clearly
	float up_face = clamp(wn.y * 0.55 + 0.48, 0.18, 1.0);
	float side_rake = clamp(dot(wn, normalize(vec3(-0.48, 0.36, 0.80))) * 0.5 + 0.5, 0.0, 1.0);
	vec3 cool_amb = mix(base_alb * 0.82, roof_rock_color, 0.42) * (0.48 + 0.52 * up_face) * (0.72 + 0.56 * side_rake) * ao;

	// Textured cubic-grazing Fresnel crag rims (multiplied by base_alb so buttresses/vent frames never wash flat pale-salmon!)
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float graze = 1.0 - clamp(abs(dot(wn, view_dir)), 0.0, 1.0);
	float g3 = graze * graze * graze;
	vec3 rim_warm = base_alb * magma_glow_color * g3 * (0.025 + 0.065 * under_env) * flicker * ao;
	vec3 rim_cool = base_alb * vec3(0.65, 0.78, 1.05) * g3 * (0.14 + 0.28 * h_norm) * ao;

	vec3 col = cool_amb + under_lit + rim_warm + rim_cool;

	// Distant recessed subterranean furnace-arch glow: modulated unevenly per-bay (some nearly sealed dark,
	// some dim smoldering cherry, some pulsing hotter ember — never identical uniform bright windows!)
	if (is_furnace_arch || has_emission_tex) {
		float arch_mask = 0.0;
		if (has_emission_tex) {
			float raw_e = clamp(texture(emission_tex, UV).r, 0.0, 1.0);
			arch_mask = sqrt(raw_e);
		} else {
			vec2 ap = UV * 2.0 - 1.0;
			float arch_r = length(vec2(ap.x * 1.18, max(-ap.y, 0.0) * 1.25));
			float arch_shape = 1.0 - smoothstep(0.52, 0.94, arch_r);
			float arch_base = 1.0 - smoothstep(0.76, 0.98, ap.y);
			float bars = smoothstep(0.16, 0.40, abs(fract(UV.x * 5.0) - 0.5));
			float heat_grad = smoothstep(-0.75, 0.65, ap.y);
			arch_mask = arch_shape * arch_base * (0.30 + 0.70 * bars) * (0.55 + 0.45 * heat_grad);
		}
		if (arch_mask > 0.005) {
			vec2 rel = v_world_pos.xz - cavern_center_xz;
			vec2 rdir = rel / max(length(rel), 0.001);
			float bay_n1 = vnoise(rdir * 5.5 + vec2(3.7, -8.2));
			float bay_n2 = vnoise(v_world_pos.xz * 0.022 + vec2(0.0, v_world_pos.y * 0.018));
			float bay_raw = bay_n1 * 0.68 + bay_n2 * 0.32;
			float bay_heat = mix(0.08, 1.35, smoothstep(0.24, 0.80, bay_raw));
			float arch_smoke = 0.38 + 0.62 * vnoise(v_world_pos.xz * 0.065 + vec2(v_world_pos.y * 0.09, TIME * 0.08));
			float arch_h_fade = 0.30 + 0.70 * (1.0 - smoothstep(-6.0, 22.0, v_world_pos.y + (bay_n2 - 0.5) * 8.0));
			float a_flick = 0.84 + 0.16 * sin(TIME * (1.2 + bay_n1 * 1.6) + bay_n1 * 12.5 + v_world_pos.y * 0.08);
			vec3 c_deep = vec3(0.42, 0.032, 0.006);
			vec3 a_col = mix(c_deep, arch_glow_color, smoothstep(0.18, 0.88, arch_mask * (0.55 + 0.45 * bay_heat)));
			col += a_col * smoothstep(0.015, 0.18, arch_mask) * bay_heat * arch_smoke * arch_h_fade * arch_glow_energy * a_flick;
		}
	}

	if (ceiling_fissure_strength > 0.01) {
		float apex_fade = smoothstep(66.0, 48.0, v_world_pos.y);
		float dome_y_w = smoothstep(74.0, 28.0, v_world_pos.y) * apex_fade;
		vec2 warp_p = v_world_pos.xz * 0.022 + vec2(v_world_pos.y * 0.018, -v_world_pos.y * 0.014);
		float w1 = vnoise(warp_p);
		float w2 = vnoise(warp_p * 1.9 + vec2(4.3, -2.7));
		vec2 q_p = v_world_pos.xz * 0.036 + vec2(w1 * 1.85 - w2 * 0.95, w2 * 1.65 + w1 * 0.85);
		float f_raw = abs(vnoise(q_p) * 2.0 - 1.0);
		float vein_a = 1.0 - smoothstep(0.018, 0.095, f_raw);
		float f_fine = abs(vnoise(q_p * 2.3 + vec2(-3.1, 5.4)) * 2.0 - 1.0);
		float vein_b = (1.0 - smoothstep(0.014, 0.070, f_fine)) * 0.52;
		float vein_m = clamp(vein_a + vein_b, 0.0, 1.0);
		float v_pulse = 0.78 + 0.22 * sin(TIME * 0.85 + w1 * 6.2 + v_world_pos.x * 0.03 - v_world_pos.z * 0.025);
		vec3 fissure_col = mix(vec3(0.58, 0.09, 0.012), vec3(0.98, 0.34, 0.045), vein_a);
		col += fissure_col * vein_m * dome_y_w * ceiling_fissure_strength * v_pulse * (0.48 + 0.52 * ao);
		// Subtle cool slate-mist caldera crown boost above y > 46 m so the vaulted silhouette reads cleanly
		float crown_t = smoothstep(46.0, 68.0, v_world_pos.y) * (0.55 + 0.45 * macro_n);
		col += vec3(0.024, 0.032, 0.048) * crown_t * ceiling_fissure_strength;
	}

	// Fade high upper caldera rock into brooding dark charcoal roof smoke (y = +18..+52 m)
	float roof_t = smoothstep(roof_fade_start, max(roof_fade_end, roof_fade_start + 1.0), v_world_pos.y + (macro_n - 0.5) * 6.0);
	col = mix(col, roof_rock_color, roof_t * 0.72);

	// Distance & widened 12.5 m organic lava-line volcanic-smoke haze matching diorama_3d_abyss.gdshader (zero harsh shoreline curve!)
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	float dist_haze = smoothstep(cavern_fade_start, max(cavern_fade_end * 1.75, cavern_fade_start + 1.0), cam_dist) * haze_strength;
	float base_seam = 1.0 - smoothstep(-1.5, 12.5, (v_world_pos.y - lava_y) + (macro_n - 0.5) * 3.8);
	float seam_mix = clamp(max(dist_haze, base_seam * 0.86), 0.0, 0.94);
	col = mix(col, cavern_haze_color, seam_mix);

	// Strictly clamped vs blown white under AgX
	ALBEDO = min(col, vec3(1.05, 0.42, 0.09));
}
