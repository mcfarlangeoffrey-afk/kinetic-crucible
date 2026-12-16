shader_type canvas_item;
render_mode blend_add, unshaded;

// AAA Blackbody Sculpted Volumetric Fire (OpenGL 3.3 / gl_compatibility)
// - Curved elliptical fuel base (zero flat rectangular cutoff!)
// - High-contrast fiery palette: deep blood-crimson curls -> rich roaring orange body -> tight HDR gold-white heart
// - Cellular Voronoi curling wisps + detached ember sparks + dynamic Gale Thrust wind_lean!

uniform float speed = 3.0;
uniform float intensity = 1.02;
uniform float seed_offset = 0.0;
uniform float wind_lean : hint_range(-1.5, 1.5) = 0.0;
uniform float hdr_boost : hint_range(1.0, 2.2) = 1.22;

varying vec4 v_modulate;
varying float v_seed;

void vertex() {
	v_modulate = COLOR;
	vec2 origin_w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	float auto_sd = fract(sin(dot(origin_w, vec2(0.0137, 0.0291))) * 437.54) * 37.0;
	v_seed = seed_offset + auto_sd;
}

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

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

float fbm2(vec2 p) {
	float v = 0.58 * noise2d(p);
	p = p * 2.12 + vec2(13.1, 7.7);
	v += 0.30 * noise2d(p);
	return v;
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += a * noise2d(p);
		p = p * 2.12 + vec2(13.1, 7.7);
		a *= 0.48;
	}
	return v;
}

float voronoi_fire(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float min_d = 1.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 nb = vec2(float(x), float(y));
			vec2 rnd = hash22(i + nb);
			vec2 diff = nb + 0.16 + 0.68 * rnd - f;
			min_d = min(min_d, dot(diff, diff));
		}
	}
	return sqrt(min_d);
}

float flame_plume(vec2 uv, float cx, float base_w, float height, float t, float sd) {
	float y_rise = clamp((0.86 - uv.y) / max(0.05, height), 0.0, 1.35);
	if (uv.y > 0.92 || y_rise > 1.25) {
		return 0.0;
	}
	// Upward-accelerating curl-like domain warp + physical wind lean
	float lean = wind_lean * y_rise * y_rise * 0.28;
	float wx = (fbm2(vec2(uv.x * 4.8 + sd, uv.y * 4.2 + t * 2.05)) - 0.44) * 0.42 * pow(max(0.0001, y_rise), 0.88);
	float wy = (fbm2(vec2(uv.x * 6.0 - sd * 0.7, uv.y * 5.0 + t * 2.55)) - 0.44) * 0.24 * y_rise;

	float dx = abs((uv.x + wx - lean) - cx);
	float wy_rise = clamp(y_rise + wy, 0.0, 1.25);

	// Tapered licking teardrop silhouette
	float taper = pow(max(0.0001, 1.0 - wy_rise * 0.88), 0.84);
	float swell = 1.0 + sin(min(1.0, wy_rise) * 3.14159) * 0.14;
	float half_w = base_w * taper * swell;

	float core_sdf = 1.0 - (dx / max(0.014, half_w));

	// Generous curved elliptical base fade ending cleanly BEFORE uv.y=0.88 (zero flat bottom lines!)
	float base_arch = 0.84 - (dx / max(0.05, base_w)) * (dx / max(0.05, base_w)) * 0.14;
	float base_soft = 1.0 - smoothstep(base_arch - 0.18, base_arch - 0.02, uv.y);
	float tip_soft = 1.0 - smoothstep(0.60, 1.08, wy_rise);
	return clamp(core_sdf * base_soft * tip_soft, 0.0, 1.0);
}

void fragment() {
	vec2 uv = UV;
	float sd_v = v_seed;
	float t = (TIME + sd_v * 1.73) * speed;

	// Wide organic overlapping base flame + 3 lively licking wisps cleanly padded inside quad bounds
	float h_var = 0.08 * sin(sd_v * 3.1);
	float f_main  = flame_plume(uv, 0.50, 0.28, 0.76 + h_var, t, sd_v);
	float f_left  = flame_plume(uv, 0.34, 0.19, 0.52 - h_var, t * 1.19, sd_v + 7.3);
	float f_right = flame_plume(uv, 0.66, 0.19, 0.56 + h_var * 0.6, t * 0.91, sd_v + 14.1);
	float shape = clamp(max(f_main, max(f_left * 0.92, f_right * 0.92)), 0.0, 1.0);
	// Soft quad safety envelope on all 4 sides so flame tongues NEVER clip into straight box lines!
	float quad_safe = smoothstep(0.03, 0.18, uv.x) * (1.0 - smoothstep(0.82, 0.97, uv.x)) * smoothstep(0.03, 0.15, uv.y) * (1.0 - smoothstep(0.82, 0.96, uv.y));
	shape *= quad_safe;
	if (shape < 0.008) {
		discard;
	}

	// Higher-contrast cellular turbulence carves intricate fiery tendrils & curling ribbons
	float y_up = clamp(1.0 - uv.y, 0.0, 1.0);
	float v_cell = voronoi_fire(vec2(uv.x * 4.8 - wind_lean * y_up * 1.2 + sd_v * 0.3, uv.y * 4.2 + t * 2.35));
	float f_rip = fbm2(vec2(uv.x * 7.5 + sd_v, uv.y * 6.5 + t * 2.9));
	float carve = mix(1.0, smoothstep(0.16, 0.78, (1.0 - v_cell * 0.78) * 0.65 + f_rip * 0.54), smoothstep(0.10, 0.78, y_up) * 0.82);
	float heat = clamp(shape * carve * 1.06, 0.0, 1.0);

	// Rising detached ember sparks licking off the upper flame tips
	float spark_n = noise2d(vec2(uv.x * 16.0 - wind_lean * 2.0 + sd_v, uv.y * 14.0 + t * 4.6));
	float spark = smoothstep(0.85, 0.96, spark_n) * smoothstep(0.08, 0.44, uv.y) * (1.0 - smoothstep(0.56, 0.90, uv.y)) * (1.0 - smoothstep(0.14, 0.42, abs(uv.x - 0.5 - wind_lean * 0.14)));

	// Rich high-contrast fiery blackbody ramp (deep crimson -> vivid furnace orange -> golden amber -> tight white-gold heart!)
	vec3 col = mix(vec3(0.45, 0.025, 0.004), vec3(0.96, 0.20, 0.015), smoothstep(0.05, 0.38, heat));
	col = mix(col, vec3(1.0, 0.52, 0.05), smoothstep(0.36, 0.68, heat));
	col = mix(col, vec3(1.0, 0.84, 0.26), smoothstep(0.66, 0.86, heat));
	col = mix(col, vec3(1.0, 0.97, 0.84) * hdr_boost, smoothstep(0.84, 0.98, heat));

	// Subtle hot-blue combustion kiss right at the fuel root
	float fuel_root = smoothstep(0.68, 0.84, uv.y) * (1.0 - smoothstep(0.83, 0.92, uv.y));
	col = mix(col, vec3(0.38, 0.68, 1.0), fuel_root * smoothstep(0.55, 0.86, heat) * 0.22);

	// Bright detached ember sparks
	col += vec3(1.0, 0.68, 0.18) * hdr_boost * spark * 0.92;

	// Soft elliptical outer alpha so fire melts into the floor seamlessly
	float alpha = clamp((smoothstep(0.05, 0.36, heat) * 0.92 + spark * 0.85) * intensity * v_modulate.a, 0.0, 1.0);
	COLOR = vec4(col * v_modulate.rgb * alpha, alpha);
}
