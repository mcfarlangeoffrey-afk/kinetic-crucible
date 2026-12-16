shader_type canvas_item;
render_mode blend_add, unshaded;

uniform vec4 ray_color : source_color = vec4(1.0, 0.84, 0.48, 0.28);
uniform float speed = 0.55;
uniform float angle_slant = 0.34;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise1d(float x) {
	float i = floor(x);
	float f = fract(x);
	float u = f * f * (3.0 - 2.0 * f);
	return mix(hash21(vec2(i, 1.0)), hash21(vec2(i + 1.0, 1.0)), u);
}

void fragment() {
	vec2 uv = UV;
	// Slanted diagonal cathedral light shaft from upper-left down onto the landmark
	float slant_x = uv.x - (1.0 - uv.y) * angle_slant;
	float edge_x = smoothstep(0.05, 0.32, slant_x) * (1.0 - smoothstep(0.62, 0.95, slant_x));
	float fade_y = smoothstep(0.0, 0.18, uv.y) * (1.0 - smoothstep(0.55, 1.0, uv.y));

	// Soft animated volumetric light streaks & drifting dust bands
	float t = TIME * speed;
	float r1 = noise1d(slant_x * 9.0 + t * 0.45);
	float r2 = noise1d(slant_x * 18.0 - t * 0.65);
	float streaks = smoothstep(0.22, 0.88, r1 * 0.65 + r2 * 0.35);

	float alpha = edge_x * fade_y * (0.38 + streaks * 0.62) * ray_color.a;
	COLOR = vec4(ray_color.rgb * alpha, alpha);
}
