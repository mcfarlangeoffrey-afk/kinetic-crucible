shader_type canvas_item;

// Seamless World-Space Subterranean Abyssal Chasm Shader (OpenGL 3.3 / gl_compatibility)
// Replaces flat black pit tiles with receding dark basalt depth, parallax subterranean arches & piers,
// pulsing underground rivers / molten slag veins far below, and drifting abyssal haze.

uniform vec3 abyss_mist_tint : source_color = vec3(0.16, 0.12, 0.30);
uniform vec3 abyss_core_tint : source_color = vec3(0.012, 0.011, 0.026);
uniform vec3 abyss_glow_tint : source_color = vec3(0.08, 0.36, 0.46);
uniform float mist_density : hint_range(0.0, 1.0) = 0.58;
uniform float abyss_arch_strength : hint_range(0.0, 1.0) = 0.58;
// Per-edge stone rim mask: x=Left, y=Right, z=Top, w=Bottom (1.0 = borders solid floor/wall, 0.0 = adjacent chasm!)
uniform vec4 rim_mask = vec4(1.0, 1.0, 1.0, 1.0);

varying vec2 world_p;
varying vec4 v_modulate;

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

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	v_modulate = COLOR;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	// Preserve jagged broken stone rim ONLY on outer edges bordering solid ground (ZERO waffle grid or 1px seams across multi-tile pits!)
	float edge_l = rim_mask.x * (1.0 - smoothstep(0.07, 0.21, UV.x));
	float edge_r = rim_mask.y * smoothstep(0.79, 0.93, UV.x);
	float edge_t = rim_mask.z * (1.0 - smoothstep(0.07, 0.21, UV.y));
	float edge_b = rim_mask.w * smoothstep(0.79, 0.93, UV.y);
	float outer_edge = max(max(edge_l, edge_r), max(edge_t, edge_b));
	if (outer_edge > 0.01 && base.a < 0.02) {
		discard;
	}
	float rim_luma = dot(base.rgb, vec3(0.299, 0.587, 0.114));
	float is_rim = smoothstep(0.06, 0.22, rim_luma) * outer_edge;

	// True 2.5D Screen-Space Depth Parallax! Far-below viaduct arches, chains & magma river lag behind camera motion!
	vec2 cam_par = (SCREEN_UV - vec2(0.5)) * vec2(1.0, 0.72);
	vec2 world_mid = world_p - cam_par * 58.0;
	vec2 world_deep = world_p - cam_par * 116.0;

	// Two parallax drifting subterranean mist layers (seamless across adjacent pit tiles!)
	float t = TIME;
	float m1 = vnoise(world_mid * 0.018 + vec2(t * 0.18, -t * 0.12));
	float m2 = vnoise(world_p * 0.042 + vec2(-t * 0.24 + 13.7, t * 0.15 - 6.3));
	float deep_strata = vnoise(world_mid * 0.065 + vec2(4.2, 9.1));

	float wisp = smoothstep(0.32, 0.86, m1 * 0.62 + m2 * 0.38);
	// Seamless world-space abyssal depth gradient (ZERO per-tile UV.y banding seams across multi-tile chasms!)
	float depth_grad = clamp(0.48 + 0.28 * sin(world_mid.y * 0.009 + world_mid.x * 0.004) + (deep_strata - 0.5) * 0.34, 0.15, 1.0);

	// Mid-depth subterranean vista (upright ∩-shaped gothic viaduct arches + sturdy piers with 2.5D parallax!)
	vec2 vista_p = world_mid * 0.0115;
	float arch_cell_x = fract(vista_p.x * 1.12) - 0.5;
	float arch_cell_y = fract(vista_p.y * 0.82);
	float pier = smoothstep(0.34, 0.45, abs(arch_cell_x));
	float vault_curve = sqrt(max(0.0, 0.18 - arch_cell_x * arch_cell_x));
	// In Godot 2D +Y is downward: keystone sits HIGHER (smaller Y) at center and springs DOWN onto the piers!
	float arch_y_line = 0.56 - vault_curve * 0.52;
	float arch_rib = 1.0 - smoothstep(0.0, 0.075, abs(arch_cell_y - arch_y_line));
	float spandrel = (1.0 - smoothstep(arch_y_line - 0.03, arch_y_line + 0.04, arch_cell_y)) * smoothstep(0.06, 0.34, arch_cell_y);
	float pier_body = pier * smoothstep(0.24, 0.46, arch_cell_y);
	float deep_arch = clamp(max(max(pier_body, arch_rib), spandrel * 0.65) * (1.0 - smoothstep(0.84, 0.99, arch_cell_y)), 0.0, 1.0);
	float arch_tex = vnoise(world_mid * 0.052 + vec2(7.3, -4.1));
	vec3 arch_col = mix(abyss_core_tint * 2.4, abyss_mist_tint * 0.68 + vec3(0.08, 0.09, 0.13), arch_tex * 0.62 + 0.38);
	arch_col += vec3(0.06, 0.07, 0.09) * arch_rib;

	// Swaying dark wrought-iron foundry chains suspended down into the subterranean gulf (parallax mid-plane!)
	float chain_col_id = floor(world_mid.x * 0.0145);
	float chain_seed = hash21(vec2(chain_col_id, 7.13));
	float chain_sway = sin(t * 0.85 + chain_seed * 6.283 + world_mid.y * 0.008) * 0.035;
	float chain_cx = fract(world_mid.x * 0.0145) - 0.5 + chain_sway;
	float chain_exists = step(0.46, chain_seed);
	float link_wave = abs(sin(world_mid.y * 0.24 + chain_seed * 12.0));
	float chain_w = mix(0.024, 0.048, link_wave);
	float chain_mask = chain_exists * (1.0 - smoothstep(chain_w * 0.55, chain_w, abs(chain_cx))) * (1.0 - deep_arch * 0.65);
	vec3 chain_col = mix(abyss_core_tint * 1.8, abyss_glow_tint * 0.38 + vec3(0.14, 0.16, 0.20), link_wave * 0.72);

	// Deep flowing subterranean river / molten slag channel pulsing far below the arches (deep parallax plane!)
	float river_warp = vnoise(world_deep * 0.010 + vec2(t * 0.07, -t * 0.16));
	float river_band = abs(fract(world_deep.x * 0.0055 + river_warp * 0.65) - 0.5);
	float river_core = (1.0 - smoothstep(0.03, 0.23, river_band));
	float river_ripples = vnoise(world_deep * 0.036 + vec2(-t * 0.22, t * 0.44 + river_warp * 2.4));
	float river_pulse = (0.72 + 0.28 * sin(t * 1.35 + world_deep.y * 0.018)) * smoothstep(0.26, 0.86, river_ripples);
	float deep_glow_mask = river_core * (0.46 + 0.54 * river_pulse) * (1.0 - deep_arch * 0.62);

	// Distant drifting subterranean sparks / glowing mineral motes rising from the gulf!
	vec2 spark_cell = floor((world_deep + vec2(0.0, t * 18.0)) * 0.045);
	vec2 spark_f = fract((world_deep + vec2(0.0, t * 18.0)) * 0.045) - vec2(0.5);
	float spark_rnd = hash21(spark_cell);
	float spark_dot = step(0.935, spark_rnd) * (1.0 - smoothstep(0.04, 0.16, length(spark_f))) * (0.45 + 0.55 * sin(t * 3.2 + spark_rnd * 20.0));

	// Deep obsidian core -> receding subterranean aqueduct arches -> swaying chains -> glowing river/magma -> drifting abyssal mist
	vec3 pit_col = mix(abyss_core_tint * 1.45, abyss_core_tint, depth_grad);
	pit_col = mix(pit_col, arch_col, deep_arch * abyss_arch_strength * 0.50);
	pit_col = mix(pit_col, chain_col, chain_mask * abyss_arch_strength * 0.62);
	pit_col += abyss_glow_tint * (deep_glow_mask * (0.48 + 0.28 * depth_grad) + spark_dot * 0.55);
	pit_col += abyss_mist_tint * (deep_strata * 0.10);
	pit_col += abyss_mist_tint * (wisp * mist_density * (0.40 + 0.36 * depth_grad));

	// Subtle broken-stone rim shading along pit edges
	vec3 rim_col = base.rgb * mix(0.85, 1.12, deep_strata);
	vec3 out_rgb = mix(pit_col, rim_col, is_rim);

	float out_alpha = mix(1.0, base.a, outer_edge);
	COLOR = vec4(out_rgb * v_modulate.rgb, out_alpha * v_modulate.a);
}
