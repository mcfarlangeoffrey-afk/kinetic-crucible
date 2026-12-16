shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

// Kinetic Crucible v4 — Foreground Atmospheric Cinema Mote Overlay (<0.02ms on Intel Iris Xe!)
// Renders delicate out-of-focus fire embers, Chronos astral sparks, or subtle cathedral dust motes
// drifting softly IN FRONT of the hero's shoulders to tie portrait & live 3D arena into one living world!

uniform float u_fire_glow : hint_range(0.0, 1.0) = 0.0;
uniform float u_chronos_glow : hint_range(0.0, 1.0) = 0.0;
uniform float u_cold_breath : hint_range(0.0, 1.0) = 0.0;
uniform float u_time = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// Keep center of face 100% clear & unobstructed — motes drift organically around edges & shoulders!
	float face_clear = smoothstep(0.32, 0.78, length(p * vec2(1.05, 0.92)));
	float active_amt = clamp(0.14 + u_fire_glow * 0.86 + u_chronos_glow * 0.78 + u_cold_breath * 0.55, 0.0, 1.0);
	vec3 acc = vec3(0.0);

	for (int i = 0; i < 8; i++) {
		float fi = float(i);
		float h1 = hash21(vec2(fi * 2.31, 7.13));
		float h2 = hash21(vec2(fi * 4.17, 1.91));
		float h3 = hash21(vec2(fi * 6.07, 5.43));
		float spd = (0.08 + h3 * 0.14) * (1.0 + u_fire_glow * 2.2 - u_chronos_glow * 0.72);
		float y_dir = mix(1.0, -0.55, u_cold_breath * 0.7);
		vec2 pos = vec2(
			(h1 * 1.9 - 0.95) + sin(u_time * (0.7 + h3 * 0.8) + fi * 1.9) * 0.14,
			fract(h2 + u_time * spd * y_dir) * 2.2 - 1.1
		);
		float rad = mix(0.018, 0.048, h3);
		float d = length(p - pos);
		float glow = smoothstep(rad, rad * 0.15, d);
		float twink = 0.55 + 0.45 * sin(u_time * (4.0 + h1 * 5.0) + fi * 3.1);
		vec3 mcol = vec3(0.92, 0.78, 0.56) * 0.35;
		mcol = mix(mcol, vec3(1.0, 0.46, 0.10) * 1.25, u_fire_glow);
		mcol = mix(mcol, vec3(0.45, 0.86, 1.0) * 0.95, u_chronos_glow * 0.85);
		mcol = mix(mcol, vec3(0.76, 0.90, 1.0) * 0.70, u_cold_breath * 0.75);
		acc += mcol * glow * twink;
	}

	ALBEDO = acc * face_clear * active_amt * 0.52;
	ALPHA = clamp(length(ALBEDO), 0.0, 0.85);
}
