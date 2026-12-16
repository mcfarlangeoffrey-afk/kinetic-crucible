shader_type canvas_item;

uniform float dissolve_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 burn_color : source_color = vec4(1.0, 0.45, 0.08, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.92, 0.45, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (tex.a < 0.05) {
		discard;
	}
	float n = noise2d(UV * 14.0) * 0.65 + noise2d(UV * 28.0) * 0.35;
	// Dissolve slightly faster from top to bottom like rising embers
	float val = n * 0.8 + (1.0 - UV.y) * 0.2;
	if (val < dissolve_amount) {
		discard;
	}
	float edge = 1.0 - smoothstep(dissolve_amount, dissolve_amount + 0.14, val);
	vec3 glow = mix(burn_color.rgb, core_color.rgb, smoothstep(0.45, 0.95, edge));
	vec3 final_rgb = mix(tex.rgb, glow * 1.8, edge);
	COLOR = vec4(final_rgb, tex.a);
}
