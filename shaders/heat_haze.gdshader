shader_type canvas_item;
render_mode unshaded;

// Subtle Rising Thermal Air Refraction (Heat Haze) above Lit Braziers, Roaring Fires, & Ignited Oil-Falls!
// Single screen_tex tap — ultra-cheap on Intel Iris Xe (OpenGL 3.3 / gl_compatibility).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float strength : hint_range(0.0, 0.012) = 0.0038;
uniform float speed = 3.2;
uniform float seed_offset = 0.0;
uniform float wind_lean : hint_range(-1.5, 1.5) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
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
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float rad = length(centered * vec2(1.15, 1.0));
	// Soft radial & vertical envelope so zero quad edges ever show
	float mask = (1.0 - smoothstep(0.25, 0.96, rad)) * smoothstep(0.04, 0.32, UV.y) * (1.0 - smoothstep(0.76, 0.98, UV.y));
	if (mask < 0.01) {
		discard;
	}
	float t = TIME * speed + seed_offset;
	float y_rise = 1.0 - UV.y;
	vec2 sample_p = vec2(UV.x * 5.5 - wind_lean * y_rise * 1.4, UV.y * 4.5 + t * 1.6);
	float nx = noise2d(sample_p) - 0.5;
	float ny = noise2d(sample_p + vec2(17.3, -9.1)) - 0.5;
	vec2 off = vec2(nx, ny * 0.65) * strength * mask;
	vec3 bg = texture(screen_tex, clamp(SCREEN_UV + off, vec2(0.002), vec2(0.998))).rgb;
	COLOR = vec4(bg, clamp(mask * 0.95, 0.0, 1.0));
}
