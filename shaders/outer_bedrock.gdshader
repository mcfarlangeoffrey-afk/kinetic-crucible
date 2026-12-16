shader_type canvas_item;

// Single-Pass World-Space Subterranean Bedrock Backdrop Shader (OpenGL 3.3 / gl_compatibility)
// Grounds the entire compound inside massive carved subterranean rock strata, ashlar perimeter backing,
// subtle biome mineral/moisture veins, and soft distance falloff — replacing flat black void with 1 GPU quad!

uniform vec3 bedrock_tint : source_color = vec3(0.14, 0.16, 0.21);
uniform vec3 vein_tint : source_color = vec3(0.16, 0.34, 0.42);
uniform vec4 compound_bounds = vec4(96.0, 96.0, 2016.0, 1248.0);
uniform float strata_scale = 0.011;

varying vec2 world_p;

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
}

void fragment() {
	// Distance outside the playable compound bounding box (0 inside, grows outward into subterranean earth)
	vec2 clamped = clamp(world_p, compound_bounds.xy, compound_bounds.zw);
	float dist_out = length(world_p - clamped);

	// 1. Layered diagonal cyclopean rock strata & fractured subterranean relief
	vec2 sp = world_p * strata_scale;
	float n1 = vnoise(sp + vec2(3.7, -2.1));
	float n2 = vnoise(sp * 2.4 + vec2(-9.3, 14.2));
	float n3 = vnoise(sp * 5.2 + vec2(17.1, -11.4));
	float strata_band = sin(world_p.y * 0.036 + world_p.x * 0.014 + n1 * 3.6) * 0.5 + 0.5;
	float ridge = abs(vnoise(sp * 1.9 + vec2(n1 * 1.4, -n2 * 1.2)) - 0.5) * 2.0;
	// Break up continuous contour loops with high-frequency fracture modulation so cracks read as natural rock!
	float fissure = (1.0 - smoothstep(0.0, 0.11, ridge)) * smoothstep(0.32, 0.78, n3);

	// 2. Subtle carved cyclopean masonry courses hugging the compound walls (fades into raw bedrock beyond 280px)
	float near_fortress = 1.0 - smoothstep(36.0, 290.0, dist_out);
	vec2 block_uv = world_p / vec2(64.0, 36.0);
	float row_id = floor(block_uv.y);
	block_uv.x += mod(row_id, 2.0) * 0.5;
	vec2 bf = fract(block_uv);
	float mortar_x = 1.0 - smoothstep(0.0, 0.055, min(bf.x, 1.0 - bf.x));
	float mortar_y = 1.0 - smoothstep(0.0, 0.085, min(bf.y, 1.0 - bf.y));
	float masonry_seam = max(mortar_x, mortar_y) * near_fortress * 0.48;
	float block_tone = (hash21(floor(block_uv)) - 0.5) * 0.16 * near_fortress;

	// 3. Subtle mineral / groundwater / magma-heat veins threading deep through the rock
	float vein_f = abs(vnoise(world_p * 0.017 + vec2(n2 * 1.35, -n1 * 1.15)) - 0.5) * 2.0;
	float vein_mask = (1.0 - smoothstep(0.0, 0.068, vein_f)) * smoothstep(0.40, 0.86, n1) * (1.0 - near_fortress * 0.45);
	float vein_pulse = 0.72 + 0.28 * sin(TIME * 0.85 + world_p.x * 0.008 - world_p.y * 0.006);

	// 4. Soft subterranean darkness falloff far from the fortress footprint (never flat #000000!)
	float falloff = mix(1.0, 0.30, smoothstep(60.0, 560.0, dist_out));
	float rock_shade = (0.68 + strata_band * 0.22 + n2 * 0.18 + block_tone);
	vec3 col = bedrock_tint * rock_shade;
	col *= (1.0 - fissure * (0.36 * (1.0 - near_fortress * 0.65)));
	col *= (1.0 - masonry_seam * 0.48);
	col += vein_tint * (vein_mask * vein_pulse * (0.28 + 0.18 * near_fortress));
	col *= falloff;

	// Preserve faint geological floor so even deep outer margins read as carved stone rather than empty void
	col = max(col, bedrock_tint * 0.16);
	COLOR = vec4(col, 1.0);
}
