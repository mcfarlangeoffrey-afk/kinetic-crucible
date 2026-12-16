shader_type canvas_item;
render_mode blend_add, unshaded;

// AAA High-Voltage Plasma Lightning Shader for Fractal Air Bolts & Water Conduction Crawlers (OpenGL 3.3)
// Renders a blazing HDR white-hot spine wrapped in an electric cyan sheath and violet-sapphire ionization corona!

uniform vec4 core_color : source_color = vec4(0.96, 0.99, 1.0, 1.0);
uniform vec4 arc_color : source_color = vec4(0.24, 0.82, 1.0, 1.0);
uniform vec4 corona_color : source_color = vec4(0.48, 0.24, 0.98, 1.0);
uniform float hdr_boost : hint_range(1.0, 3.0) = 1.95;
uniform float life : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

float hash12(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void fragment() {
	// UV.x runs along bolt length; UV.y runs 0..1 across quad width (0.5 = razor spine)
	float cy = abs(UV.y - 0.5) * 2.0;

	// High-frequency stepped longitudinal plasma crackle
	float seg = floor(UV.x * 22.0 + TIME * 38.0);
	float n = hash12(vec2(seg, seed * 7.3));
	float width_mod = 0.78 + n * 0.42;

	// Triple concentric plasma energy layers: HDR white core -> electric cyan sheath -> ionized violet corona
	float core = 1.0 - smoothstep(0.0, 0.22 * width_mod, cy);
	float sheath = 1.0 - smoothstep(0.08, 0.54 * width_mod, cy);
	float corona = 1.0 - smoothstep(0.18, 1.0, cy);

	// Crisp flash strobe modulated by remaining bolt life
	float strobe = 0.78 + 0.22 * sin(TIME * 54.0 + seed * 11.0);
	vec3 rgb = corona_color.rgb * corona * 0.58 + arc_color.rgb * sheath * 1.12 + core_color.rgb * core * hdr_boost;
	float alpha = clamp((corona * 0.42 + sheath * 0.72 + core) * life * strobe * v_modulate.a, 0.0, 1.0);
	COLOR = vec4(rgb * v_modulate.rgb * alpha, alpha);
}
