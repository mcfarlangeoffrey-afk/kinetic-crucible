shader_type canvas_item;

uniform float speed = 0.035;
uniform float density = 0.14;
uniform vec4 mist_color : source_color = vec4(0.42, 0.54, 0.74, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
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
	vec2 uv = UV * 6.0;
	float t = TIME * speed;
	float n1 = noise2d(uv + vec2(t * 1.4, -t * 0.6));
	float n2 = noise2d(uv * 2.1 + vec2(-t * 0.9, t * 1.1));
	float cloud = smoothstep(0.32, 0.86, n1 * 0.62 + n2 * 0.38);
	COLOR = vec4(mist_color.rgb, cloud * density);
}
