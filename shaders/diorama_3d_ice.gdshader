shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible — Vulkan 1.3 Forward+ Crystalline Frost & Ice Sheet Shader
// Features:
//  - Live 44x28 GPU liquid_tex.a field + sharp crystalline jagged frost rim (zero square ice stickers!)
//  - Parallax-offset dual-layer subsurface ice fracture lines
//  - Sparkling frost micro-facets + glacier specular sheen

uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform sampler2D liquid_tex : filter_linear, repeat_disable;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;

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

	float vis_mult = mix(0.30, 1.0, smoothstep(0.05, 0.65, vis));
	float field_d = texture(liquid_tex, grid_uv).a;

	// Sharp angular crystalline rime fingers via cached 256px noise_lut (0 Voronoi loops, 0 pow() SFU!)
	vec2 wp = v_world_pos.xz;
	vec4 s_rime = texture(noise_lut, wp * 0.14);
	float lut_ok = step(s_rime.r + s_rime.b, 1.98);
	float cryst_n = ((s_rime.r * 0.55 + s_rime.g * 0.45) - 0.5) * lut_ok;
	float d_org = field_d + cryst_n * 0.28;
	if (d_org < 0.28) {
		discard;
	}

	float rime_rim = smoothstep(0.28, 0.44, d_org);
	float ice_body = smoothstep(0.41, 0.54, d_org);
	float frost_edge = smoothstep(0.35, 0.45, d_org) * (1.0 - smoothstep(0.47, 0.60, d_org));

	// Domain-warped jagged glacier stress fractures + parallax subsurface cracks from Voronoi LUT.b
	vec3 v_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 cr_warp = (vec2(s_rime.r, s_rime.g) - 0.5) * 0.065 * lut_ok;
	vec2 para_uv = wp - v_world.xz * 0.14;
	vec4 s_top = texture(noise_lut, wp * 0.182 + cr_warp);
	vec4 s_deep = texture(noise_lut, para_uv * 0.150 + cr_warp * 0.72 + vec2(0.43, -0.29));
	float crack_top = (1.0 - smoothstep(0.0, 0.095, s_top.b)) * smoothstep(0.30, 0.72, s_rime.r) * lut_ok;
	float crack_deep = (1.0 - smoothstep(0.0, 0.105, s_deep.b)) * 0.48 * lut_ok;
	float snow_grain = mix(0.5, s_top.g, lut_ok);
	float sparkle = smoothstep(0.84, 0.96, texture(noise_lut, wp * 0.36 + v_world.xz * 0.08).a) * lut_ok;

	// Faceted crystalline micro-normal perturbation (2 fast LUT taps, zero procedural vnoise!)
	vec2 n_uv = wp * 0.24;
	float n0 = texture(noise_lut, n_uv).g;
	float nx = (texture(noise_lut, n_uv + vec2(0.012, 0.0)).g - n0) * lut_ok;
	float nz = (texture(noise_lut, n_uv + vec2(0.0, 0.012)).g - n0) * lut_ok;
	vec3 n_world = normalize(vec3(-nx * 1.65, 1.0, -nz * 1.65));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	float f1 = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fres = f1 * f1 * f1;
	vec3 deep_glacier = vec3(0.24, 0.52, 0.70);
	vec3 pale_ice = vec3(0.68, 0.88, 0.96);
	vec3 col = mix(deep_glacier, pale_ice, clamp(fres * 0.55 + crack_deep * 0.5 + snow_grain * 0.25, 0.0, 1.0));
	col = mix(col, vec3(0.92, 0.98, 1.0), clamp(crack_top * 0.72 + frost_edge * 0.78 + sparkle * 0.85, 0.0, 1.0));

	ALBEDO = col * vis_mult;
	ROUGHNESS = mix(0.42, 0.075, ice_body) + frost_edge * 0.28 + crack_top * 0.18;
	METALLIC = 0.08;
	SPECULAR = 0.92;
	EMISSION = vec3(0.16, 0.36, 0.52) * (0.18 + crack_top * 0.45 + sparkle * 0.65) * ice_body * vis_mult;
	ALPHA = clamp(mix(rime_rim * 0.52, 0.82, ice_body) + frost_edge * 0.18, 0.0, 0.92) * smoothstep(0.04, 0.30, expl);
}
