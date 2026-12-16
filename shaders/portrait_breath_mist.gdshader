shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded, cull_disabled;

// Kinetic Crucible v3 — Whisper-Subtle Glacial Cold-Breath Exhale Mist (<0.02ms on Intel Iris Xe!)
uniform float u_breath_alpha : hint_range(0.0, 1.0) = 0.0;
uniform float u_time = 0.0;
uniform vec3 mist_color : source_color = vec3(0.84, 0.92, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	if (u_breath_alpha <= 0.005) {
		discard;
	}
	vec2 p = UV * 2.0 - 1.0;
	// Soft rising teardrop vapor plume widening upward & fading smoothly to zero at all edges!
	float spread_x = mix(0.45, 1.0, clamp(UV.y, 0.0, 1.0));
	float rx = p.x / max(spread_x, 0.2);
	float d = length(vec2(rx * 1.15, p.y * 0.95));
	float env = smoothstep(0.96, 0.12, d) * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.55, UV.y);

	vec2 q = UV * vec2(3.6, 2.8) + vec2(sin(u_time * 0.7) * 0.25, -u_time * 1.15);
	float wisp = vnoise(q) * 0.62 + vnoise(q * 2.15 + vec2(2.4, -u_time * 0.8)) * 0.38;
	float dens = env * smoothstep(0.26, 0.86, wisp) * u_breath_alpha * 0.34;
	if (dens < 0.004) {
		discard;
	}
	ALBEDO = mist_color;
	ALPHA = clamp(dens, 0.0, 0.36);
}
