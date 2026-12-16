shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.1 — Tier 1 Rising Wall-Sconce Soot Smoke Streaks (1 Draw Call, 0 Lights!)
// Placed flush on stone walls directly above lit torch sconces so flames physically char masonry.

uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying float v_seed;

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
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_seed = COLOR.r * 31.0;
}

void fragment() {
	vec2 fov_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 fov_s = texture(fov_tex, fov_uv).rgb;
	float vis = max(fov_s.r, max(fov_s.g * 0.65, pan_reveal));
	if (vis < 0.05) {
		discard;
	}

	// UV.x in 0..1 across width (center=0.5), UV.y in 0..1 top->bottom (1.0=flame base, 0.0=high wall)
	float rise = 1.0 - UV.y; // 0.0 at sconce flame -> 1.0 rising up wall
	float n1 = vnoise(vec2(UV.x * 5.2 + v_seed, rise * 3.8));
	float n2 = vnoise(vec2(UV.x * 11.5 - v_seed * 0.7, rise * 8.0 + n1 * 1.4));
	float sway = (n1 - 0.5) * 0.24 * rise;
	// Plume narrows slightly right at the flame, widens gracefully upward into soft wispy tongues
	float half_w = mix(0.16, 0.44, pow(rise, 0.65));
	float dx = abs((UV.x - 0.5) + sway) / max(half_w, 0.05);
	float horiz = 1.0 - smoothstep(0.28, 1.02, dx + (n2 - 0.5) * 0.42);
	float vert = smoothstep(0.0, 0.14, rise) * (1.0 - smoothstep(0.45, 0.98, rise + (n1 - 0.5) * 0.22));
	float core = (1.0 - smoothstep(0.0, 0.55, dx)) * smoothstep(0.02, 0.22, rise) * (1.0 - smoothstep(0.25, 0.80, rise));
	float alpha = clamp((horiz * vert * (0.48 + 0.36 * n2) + core * 0.42) * vis, 0.0, 0.84);
	if (alpha < 0.02) {
		discard;
	}

	// Dense dead-matte charcoal soot core transitioning to dusty smoky edges
	ALBEDO = mix(vec3(0.055, 0.050, 0.052), vec3(0.012, 0.011, 0.014), clamp(core * 1.4, 0.0, 1.0));
	ROUGHNESS = 0.98;
	METALLIC = 0.0;
	ALPHA = alpha;
}
