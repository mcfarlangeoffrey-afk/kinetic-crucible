shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible v2.1 — Razor-Thin Supersonic Shockwave & Vacuum-Implosion Crest Shader (Pass 2)
// Tight crisp shock front with rich saturated molten/arcane chroma (zero thick creamy rubber bands!)

uniform vec3 ring_color : source_color = vec3(1.0, 0.42, 0.06);
uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float hdr_boost : hint_range(0.3, 4.0) = 1.72;
uniform float implode_mode : hint_range(0.0, 1.0) = 0.0;
uniform float dust_wave_mode : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);

	float t_dir = mix(progress, 1.0 - progress, implode_mode);
	float rad = mix(0.10, 0.95, 1.0 - pow(1.0 - t_dir, 2.5));
	float thickness = mix(0.038, 0.011, t_dir);
	if (dust_wave_mode > 0.5) {
		// Realistic atmospheric pressure-front: delicate broken condensation crest + soft trailing dust mist!
		thickness = mix(0.062, 0.022, t_dir);
	}

	float n1 = sin(ang * 7.0 + progress * 4.8) * 0.42 + sin(ang * 15.0 - progress * 6.4) * 0.32 + sin(ang * 27.0 + r * 13.0) * 0.26;
	float r_jit = r + n1 * mix(0.014, 0.036, dust_wave_mode) * (1.0 - t_dir * 0.45);
	float d = abs(r_jit - rad);

	float streak = 0.72 + 0.52 * pow(0.5 + 0.5 * sin(ang * 21.0 - r * 14.0 + progress * 9.0), 2.2);
	float broken = mix(1.0, smoothstep(0.12, 0.85, 0.5 + 0.35 * sin(ang * 9.0 + 1.4) + 0.28 * cos(ang * 17.0 - progress * 4.0)), dust_wave_mode);
	float outer_crest = smoothstep(thickness, 0.0, d) * streak * broken;
	float razor_edge = smoothstep(thickness * 0.28, 0.0, d) * broken;
	float wake = smoothstep(rad - thickness * mix(3.8, 5.2, dust_wave_mode), rad, r_jit) * (1.0 - smoothstep(rad, rad + 0.018, r_jit)) * mix(0.24, 0.36, dust_wave_mode) * streak * broken;
	float inner_echo = smoothstep(0.014, 0.0, abs(r - rad * 0.72)) * 0.20 * (1.0 - t_dir) * (1.0 - dust_wave_mode);

	float fade = (1.0 - smoothstep(0.32, 1.0, progress)) * smoothstep(1.0, 0.86, r);
	if (implode_mode > 0.5) {
		fade = smoothstep(0.0, 0.14, progress) * (1.0 - smoothstep(0.75, 1.0, progress)) * smoothstep(1.0, 0.88, r);
	}
	float alpha = clamp((outer_crest * mix(0.88, 0.52, dust_wave_mode) + wake + inner_echo) * fade, 0.0, 1.0);
	if (alpha < 0.01) {
		discard;
	}
	vec3 col = mix(ring_color, vec3(1.0, 0.88, 0.52), clamp(razor_edge * mix(0.58, 0.32, dust_wave_mode), 0.0, 1.0));
	if (dust_wave_mode > 0.5) {
		// Atmospheric compressed air & kicked-up limestone dust tint (subtle, cinematic, zero neon orange hoop!)
		col = mix(vec3(0.46, 0.42, 0.38), ring_color, clamp(razor_edge * 0.52 * (1.0 - progress), 0.0, 0.55));
	}

	ALBEDO = col * hdr_boost;
	ALPHA = alpha * mix(0.78, 0.58, dust_wave_mode);
}
