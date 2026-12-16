shader_type canvas_item;

// High-Performance Non-Refractive Elemental Surface Shader (OpenGL 3.3 / gl_compatibility)
// Handles ICE (0), OIL (1), BURNING (3), STEAM (4), SMOKE (5), ACID (6), SCALDING_STEAM (7),
// EXPLOSIVE_GAS (8), and OIL_FILM (10) with IDENTICAL visuals to surface_element.gdshader
// but ZERO screen-texture backbuffer sampling — eliminating dozens of full-screen backbuffer copies per frame!

uniform int surface_mode : hint_range(0, 10) = 0;
uniform float seed_offset = 0.0;
uniform float liquid_depth : hint_range(0.2, 1.0) = 1.0;
uniform vec4 neighbor_mask = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec2 flow_dir = vec2(0.0, 0.0);
uniform float shock_charge : hint_range(0.0, 1.0) = 0.0;
uniform float fire_danger : hint_range(0.0, 1.0) = 0.0;
uniform float oil_slick_amt : hint_range(0.0, 1.0) = 0.0;
uniform float oil_burn_amt : hint_range(0.0, 1.0) = 0.0;
uniform float film_strength : hint_range(0.0, 1.0) = 1.0;

varying vec2 world_pos;
varying vec4 v_modulate;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	v_modulate = COLOR;
}

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float voronoi_edge(vec2 p, float anim_t) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 nb = vec2(float(x), float(y));
			vec2 rnd = hash22(i + nb);
			vec2 pt = nb + 0.5 + 0.40 * sin(anim_t + 6.28318 * rnd) - f;
			float d = dot(pt, pt);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return sqrt(f2) - sqrt(f1);
}

float wave_height(vec2 wp, float t) {
	float h = 0.0;
	h += sin(wp.x * 3.1 + wp.y * 1.5 + t * 1.6) * 0.34;
	h += cos(wp.x * 2.1 - wp.y * 3.5 + t * 1.3) * 0.28;
	h += (noise2d(wp * 2.6 + vec2(t * 0.36, t * 0.28)) - 0.5) * 0.48;
	h += (noise2d(wp * 5.8 + vec2(-t * 0.52, t * 0.44)) - 0.5) * 0.18;
	return h;
}

float seamless_mask(vec2 uv, float wobble, float feather) {
	vec2 p = (uv - vec2(0.5)) * 1.34;
	float dx = 0.0;
	if (p.x < 0.0) {
		dx = (neighbor_mask.x > 0.5) ? 0.0 : max(0.0, -p.x - 0.14);
	} else {
		dx = (neighbor_mask.y > 0.5) ? 0.0 : max(0.0, p.x - 0.14);
	}
	float dy = 0.0;
	if (p.y < 0.0) {
		dy = (neighbor_mask.z > 0.5) ? 0.0 : max(0.0, -p.y - 0.14);
	} else {
		dy = (neighbor_mask.w > 0.5) ? 0.0 : max(0.0, p.y - 0.14);
	}
	float dist = length(vec2(dx, dy));
	float quad_safe = 1.0;
	if (neighbor_mask.x < 0.5) quad_safe *= 1.0 - smoothstep(0.41, 0.495, max(0.0, 0.5 - uv.x));
	if (neighbor_mask.y < 0.5) quad_safe *= 1.0 - smoothstep(0.41, 0.495, max(0.0, uv.x - 0.5));
	if (neighbor_mask.z < 0.5) quad_safe *= 1.0 - smoothstep(0.41, 0.495, max(0.0, 0.5 - uv.y));
	if (neighbor_mask.w < 0.5) quad_safe *= 1.0 - smoothstep(0.41, 0.495, max(0.0, uv.y - 0.5));

	float radius = 0.36 + wobble;
	float r_lo = max(0.0, radius - feather * 0.65);
	float r_hi = max(r_lo + 0.01, radius + feather * 0.55);
	return (1.0 - smoothstep(r_lo, r_hi, dist)) * quad_safe;
}

void fragment() {
	vec2 uv = UV;
	vec2 tp = (uv - vec2(0.5)) * 1.34;
	if (neighbor_mask.x > 0.5 && tp.x < -0.5) discard;
	if (neighbor_mask.y > 0.5 && tp.x >= 0.5) discard;
	if (neighbor_mask.z > 0.5 && tp.y < -0.5) discard;
	if (neighbor_mask.w > 0.5 && tp.y >= 0.5) discard;

	vec2 wp = world_pos * 0.032;
	float t = TIME;
	float n1 = noise2d(wp * 1.9);
	float n2 = noise2d(wp * 4.4 + vec2(1.7, -2.3));
	float n3 = noise2d(wp * 8.6 + vec2(-3.1, 2.4));
	float wobble = (n1 - 0.5) * 0.30 + (n2 - 0.5) * 0.14 + (n3 - 0.5) * 0.05;

	if (surface_mode == 0) {
		float mask = seamless_mask(uv, wobble * 0.72, 0.14);
		if (mask < 0.01) discard;
		float edge_d = voronoi_edge(wp * 2.2, 0.0);
		float crack = 1.0 - smoothstep(0.015, 0.09, edge_d);
		float glint_pos = fract(t * 0.16);
		float glint = (1.0 - smoothstep(0.0, 0.16, abs(fract(wp.x * 0.28 + wp.y * 0.14) - glint_pos))) * 0.45;
		vec3 col = mix(vec3(0.20, 0.54, 0.76), vec3(0.72, 0.92, 1.0), crack * 0.50 + n2 * 0.22);
		col += vec3(0.88, 0.98, 1.0) * glint;
		COLOR = vec4(col * v_modulate.rgb, mask * 0.64 * v_modulate.a);

	} else if (surface_mode == 1) {
		float mask = seamless_mask(uv, wobble * 1.05, 0.16);
		if (mask < 0.01) discard;
		float inner = smoothstep(0.16, 0.48, mask);

		vec2 oil_wp = wp + vec2(t * 0.028, t * 0.036);
		float eps = 0.05;
		float h0 = wave_height(oil_wp * 0.52, t * 0.16);
		float hx = wave_height((oil_wp + vec2(eps, 0.0)) * 0.52, t * 0.16);
		float hy = wave_height((oil_wp + vec2(0.0, eps)) * 0.52, t * 0.16);
		vec2 oil_slope = vec2(h0 - hx, h0 - hy) * 3.6;
		vec3 oil_n = normalize(vec3(oil_slope.x, oil_slope.y, 1.0));
		NORMAL = oil_n;

		float warp_a = noise2d(oil_wp * 2.4 + vec2(t * 0.08, -t * 0.06));
		float warp_b = noise2d(oil_wp * 4.8 + vec2(warp_a * 2.0, -warp_a * 1.6) + vec2(-t * 0.06, t * 0.09));
		float film_t = warp_a * 0.65 + warp_b * 0.45 + length(oil_slope) * 0.30;
		vec3 spectrum = 0.5 + 0.5 * cos(6.28318 * (film_t * 1.40 + vec3(0.08, 0.38, 0.72)));
		vec3 irid = spectrum * vec3(0.64, 0.84, 1.02) * mix(0.38, 0.86, smoothstep(0.34, 0.86, warp_b));

		vec3 key_dir = normalize(vec3(-0.42, -0.58, 0.70));
		float spec = pow(max(0.0, dot(oil_n, normalize(key_dir + vec3(0.0, 0.0, 1.0)))), 30.0);
		float meniscus = smoothstep(0.10, 0.32, mask) * (1.0 - smoothstep(0.32, 0.58, mask));

		vec3 pitch_black = mix(vec3(0.04, 0.036, 0.058), vec3(0.012, 0.012, 0.022), liquid_depth);
		float irid_mask = smoothstep(0.42, 0.84, warp_a * 0.55 + warp_b * 0.45) * inner * mix(0.34, 0.56, liquid_depth);
		vec3 col = mix(pitch_black, irid, irid_mask);
		col += mix(vec3(0.76, 0.84, 0.96), irid + vec3(0.20), 0.55) * (spec * 0.78 + meniscus * 0.28);

		if (fire_danger > 0.01) {
			float pulse = 0.55 + 0.45 * sin(t * 7.5 + warp_a * 9.0);
			col += vec3(1.0, 0.46, 0.10) * (spec * 0.65 + meniscus * 0.48) * fire_danger * pulse;
		}

		float alpha = smoothstep(0.05, 0.26, mask) * mix(0.76, 0.96, liquid_depth) * v_modulate.a;
		COLOR = vec4(col * v_modulate.rgb, alpha);

	} else if (surface_mode == 3) {
		float mask = seamless_mask(uv, wobble * 1.15, 0.26);
		if (mask < 0.01) discard;
		float inner = smoothstep(0.16, 0.60, mask);

		vec2 f_uv = wp * 2.5 + vec2(sin(t * 1.3 + wp.y * 2.1) * 0.20, t * 1.55);
		float warp_x = noise2d(f_uv * 1.3 + vec2(4.1, -2.7)) - 0.5;
		float warp_y = noise2d(f_uv * 1.6 + vec2(-3.3, 5.2) + vec2(0.0, t * 0.85)) - 0.5;
		float f1 = noise2d(f_uv + vec2(warp_x * 1.35, warp_y * 1.15));
		float f2 = noise2d(f_uv * 2.2 + vec2(-warp_y * 1.05, t * 1.25 + warp_x * 0.85));
		float flicker = 0.88 + 0.12 * sin(t * 6.5 + n1 * 7.5);
		float flame_bed = clamp((f1 * 0.58 + f2 * 0.42) * flicker, 0.0, 1.0);

		vec3 soot = vec3(0.04, 0.02, 0.018);
		vec3 fire_glow = mix(vec3(0.36, 0.04, 0.006), vec3(0.84, 0.22, 0.015), smoothstep(0.28, 0.66, flame_bed));
		fire_glow = mix(fire_glow, vec3(1.0, 0.56, 0.08), smoothstep(0.64, 0.92, flame_bed));
		vec3 col = mix(soot, fire_glow, smoothstep(0.14, 0.68, flame_bed * inner + inner * 0.20));

		float alpha = smoothstep(0.04, 0.36, mask) * mix(0.28, 0.56, flame_bed * inner) * v_modulate.a;
		COLOR = vec4(col * v_modulate.rgb, alpha);

	} else if (surface_mode == 4) {
		float mask = seamless_mask(uv, wobble * 1.1, 0.26);
		if (mask < 0.01) discard;
		float s1 = noise2d(wp * 2.8 + vec2(t * 0.38, -t * 0.62));
		float s2 = noise2d(wp * 5.8 + vec2(-t * 0.48, -t * 0.92));
		float cloud = smoothstep(0.22, 0.86, s1 * 0.58 + s2 * 0.42);
		vec3 col = mix(vec3(0.70, 0.78, 0.86), vec3(0.95, 0.98, 1.0), cloud);
		COLOR = vec4(col * v_modulate.rgb, mask * (0.30 + cloud * 0.38) * v_modulate.a);

	} else if (surface_mode == 5) {
		float mask = seamless_mask(uv, wobble * 1.1, 0.28);
		if (mask < 0.01) discard;
		float k1 = noise2d(wp * 3.0 + vec2(t * 0.26, -t * 0.46));
		float k2 = noise2d(wp * 6.4 + vec2(-t * 0.38, -t * 0.68));
		float wisp = smoothstep(0.26, 0.88, k1 * 0.58 + k2 * 0.42);
		vec3 col = mix(vec3(0.12, 0.12, 0.15), vec3(0.30, 0.31, 0.35), wisp);
		COLOR = vec4(col * v_modulate.rgb, mask * (0.18 + wisp * 0.30) * v_modulate.a);

	} else if (surface_mode == 6) {
		float mask = seamless_mask(uv, wobble * 1.05, 0.16);
		if (mask < 0.01) discard;
		float inner = smoothstep(0.16, 0.50, mask);
		vec2 acid_wp = wp + vec2(t * 0.09, t * 0.11);
		float bub_edge = voronoi_edge(acid_wp * 3.1, t * 2.6);
		float bubble_ring = 1.0 - smoothstep(0.02, 0.12, bub_edge);
		float swirl = noise2d(acid_wp * 3.8 + vec2(-t * 0.24, t * 0.18));
		float meniscus = smoothstep(0.10, 0.26, mask) * (1.0 - smoothstep(0.26, 0.44, mask));
		vec3 deep_acid = mix(vec3(0.06, 0.34, 0.10), vec3(0.18, 0.68, 0.14), swirl * 0.72 + inner * 0.28);
		vec3 col = deep_acid + vec3(0.62, 1.0, 0.24) * (bubble_ring * 0.58 * inner + meniscus * 0.55);
		float alpha = smoothstep(0.04, 0.22, mask) * mix(0.76, 0.94, liquid_depth) * v_modulate.a;
		COLOR = vec4(col * v_modulate.rgb, alpha);

	} else if (surface_mode == 7) {
		float mask = seamless_mask(uv, wobble * 1.12, 0.26);
		if (mask < 0.01) discard;
		float s1 = noise2d(wp * 3.0 + vec2(t * 0.45, -t * 0.85));
		float s2 = noise2d(wp * 6.2 + vec2(-t * 0.55, -t * 1.15));
		float cloud = smoothstep(0.20, 0.84, s1 * 0.58 + s2 * 0.42);
		float pulse = 0.82 + 0.18 * sin(t * 9.0 + n1 * 6.0);
		vec3 col = mix(vec3(0.95, 0.42, 0.14), vec3(1.0, 0.88, 0.72), cloud) * pulse;
		COLOR = vec4(col * v_modulate.rgb, mask * (0.36 + cloud * 0.42) * v_modulate.a);

	} else if (surface_mode == 8) {
		float mask = seamless_mask(uv, wobble * 1.15, 0.28);
		if (mask < 0.01) discard;
		float g1 = noise2d(wp * 2.6 + vec2(t * 0.22, -t * 0.38));
		float g2 = noise2d(wp * 5.6 + vec2(-t * 0.34, -t * 0.56));
		float plume = smoothstep(0.20, 0.85, g1 * 0.55 + g2 * 0.45);
		float shimmer = 0.78 + 0.22 * sin(t * 5.5 + n2 * 8.0);
		vec3 col = mix(vec3(0.46, 0.62, 0.14), vec3(0.96, 0.82, 0.24), plume) * shimmer;
		if (fire_danger > 0.01) {
			col += vec3(1.0, 0.35, 0.08) * fire_danger * (0.5 + 0.5 * sin(t * 12.0));
		}
		COLOR = vec4(col * v_modulate.rgb, mask * (0.24 + plume * 0.32) * v_modulate.a);

	} else {
		float mask = seamless_mask(uv, wobble * 1.12, 0.22);
		if (mask < 0.01) discard;
		float streak = smoothstep(0.22, 0.78, n1 * 0.52 + n2 * 0.48);
		float irid_t = n1 * 0.65 + n2 * 0.55 + 0.08 * sin(t * 0.8 + wp.y * 2.5);
		vec3 spec_col = 0.5 + 0.5 * cos(6.28318 * (irid_t * 1.45 + vec3(0.08, 0.38, 0.72)));
		vec3 film_col = mix(vec3(0.035, 0.032, 0.052), spec_col * vec3(0.62, 0.80, 0.98), smoothstep(0.42, 0.86, n2) * 0.48);
		if (fire_danger > 0.01) {
			film_col += vec3(1.0, 0.46, 0.10) * fire_danger * (0.5 + 0.5 * sin(t * 7.5 + n1 * 8.0)) * 0.45;
		}
		float alpha = smoothstep(0.05, 0.30, mask) * (0.38 + 0.28 * streak) * clamp(film_strength, 0.14, 1.0) * v_modulate.a;
		COLOR = vec4(film_col * v_modulate.rgb, alpha);
	}
}

void light() {
	float e = (LIGHT_ENERGY * 0.46) / (1.0 + LIGHT_ENERGY * 0.62);
	float ndl = max(0.0, dot(NORMAL, LIGHT_DIRECTION));
	vec3 half_v = normalize(LIGHT_DIRECTION + vec3(0.0, 0.0, 1.0));
	if (surface_mode == 1 || surface_mode == 10) {
		float spec = pow(max(0.0, dot(NORMAL, half_v)), surface_mode == 10 ? 36.0 : 42.0);
		vec3 diff_l = LIGHT_COLOR.rgb * COLOR.rgb * e * (0.28 + ndl * 0.35);
		vec3 spec_l = LIGHT_COLOR.rgb * spec * e * (surface_mode == 10 ? 0.65 : 0.95);
		LIGHT = vec4(diff_l + spec_l, LIGHT_COLOR.a);
	} else {
		LIGHT = vec4(LIGHT_COLOR.rgb * COLOR.rgb * e * (0.55 + ndl * 0.45), LIGHT_COLOR.a);
	}
}
