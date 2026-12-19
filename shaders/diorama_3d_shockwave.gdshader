shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible v2.2 — Jagged Cracked-Ember Pressure Crest & Smoky Dust Wake Shader
// Seamless unit-circle multi-frequency distortion breaks circular uniformity into fractured
// dark-fantasy shock fronts and trailing dust/ember streaks (zero flat rubber bands, zero cutout).

uniform vec3 ring_color : source_color = vec3(1.0, 0.42, 0.06);
uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float hdr_boost : hint_range(0.3, 4.0) = 1.72;
uniform float implode_mode : hint_range(0.0, 1.0) = 0.0;
uniform float dust_wave_mode : hint_range(0.0, 1.0) = 0.0;

varying float v_seed;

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

float fbm2(vec2 p) {
	return vnoise(p) * 0.64 + vnoise(p * 2.13 + vec2(6.7, -4.3)) * 0.36;
}

void vertex() {
	v_seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453) * 19.7;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	vec2 dir = p / max(r, 0.0001);

	float t_dir = mix(progress, 1.0 - progress, implode_mode);
	float it = max(1.0 - t_dir, 0.0);
	float rad = mix(0.10, 0.88, 1.0 - it * it * sqrt(it));
	float thickness = mix(0.044, 0.015, t_dir);
	if (dust_wave_mode > 0.5) {
		thickness = mix(0.072, 0.028, t_dir);
	}

	// Seamless multi-frequency angular distortion on unit circle (no atan branch seam!)
	float jag_lo = fbm2(dir * 3.6 + vec2(v_seed, progress * 0.90)) - 0.5;
	float jag_mid = vnoise(dir * 8.2 + vec2(-v_seed * 1.3, r * 5.2 - progress * 2.1)) - 0.5;
	float jag_hi = vnoise(dir * 16.5 + vec2(r * 9.5 + progress * 3.4, v_seed * 0.8)) - 0.5;
	float jag_amp = mix(0.095, 0.135, dust_wave_mode) * (0.58 + 0.42 * t_dir);
	float r_jit = r + (jag_lo * 0.62 + jag_mid * 0.26 + jag_hi * 0.12) * jag_amp;
	float d = abs(r_jit - rad);

	// Fractured angular breakup so the front reads as torn cracked shock segments, never a uniform hoop
	float seg_n = fbm2(dir * 4.8 + vec2(v_seed * 0.7, -progress * 0.55));
	float arc_break = smoothstep(0.20, 0.78, seg_n + 0.12 * (1.0 - dust_wave_mode));
	float crack_ridge = 1.0 - abs(vnoise(dir * 14.0 + vec2(r * 11.0 - progress * 3.8, v_seed * 2.1)) * 2.0 - 1.0);
	float c2 = crack_ridge * crack_ridge;
	float c4 = c2 * c2;

	// Jagged cracked-ember pressure crest + hot serrated leading fracture core
	float crest = smoothstep(thickness * 1.35, 0.0, d) * (0.14 + 0.86 * arc_break) * (0.72 + 0.42 * (jag_mid + 0.5));
	float razor = smoothstep(thickness * 0.36, 0.0, d) * (0.18 + 0.82 * arc_break) * (0.50 + 0.50 * crack_ridge);

	// Fractured radial spark splinters skidding across and just ahead of the shock front
	float spark_env = smoothstep(rad - thickness * 3.4, rad - thickness * 0.2, r) * (1.0 - smoothstep(rad + 0.008, rad + 0.085, r));
	float spark_gate = smoothstep(0.50, 0.88, vnoise(dir * 22.0 + vec2(v_seed, progress * 1.8)));
	float sparks = c4 * spark_env * spark_gate * (0.45 + 0.55 * arc_break) * (1.0 - dust_wave_mode * 0.78);

	// Turbulent billowing trailing smoky dust wake & radial drag streaks (no circular bullseye inner echo)
	float wake_len = thickness * mix(4.6, 6.8, dust_wave_mode) + 0.065;
	float wake_env = smoothstep(rad - wake_len, rad - thickness * 0.12, r_jit) * (1.0 - smoothstep(rad, rad + 0.024, r_jit));
	float wake_wisp = smoothstep(0.28, 0.84, fbm2(p * 7.8 - dir * (progress * 3.6) + vec2(v_seed, -v_seed * 0.6)));
	float rad_streak = c2 * wake_env * (0.25 + 0.75 * arc_break) * 0.24;
	float wake = (wake_env * wake_wisp * (0.24 + 0.76 * arc_break) + rad_streak) * mix(0.32, 0.52, dust_wave_mode);

	float edge_guard = smoothstep(0.99, 0.84, r);
	float fade = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.30, 1.0, progress)) * edge_guard;
	if (implode_mode > 0.5) {
		fade = smoothstep(0.0, 0.14, progress) * (1.0 - smoothstep(0.75, 1.0, progress)) * edge_guard;
	}

	float crest_w = crest * mix(0.84, 0.48, dust_wave_mode) + sparks * 1.15;
	float energy = clamp((crest_w + wake) * fade, 0.0, 1.0);

	vec3 hot_tip = mix(ring_color, vec3(1.0, 0.84, 0.44), 0.52);
	vec3 ember_col = mix(ring_color * 0.42, ring_color, smoothstep(0.05, 0.55, crest_w));
	ember_col = mix(ember_col, hot_tip, clamp(razor * 0.62 + sparks * 0.85, 0.0, 0.88));

	vec3 dust_col = mix(vec3(0.32, 0.29, 0.27), ring_color, clamp(razor * 0.54 * (1.0 - progress * 0.75) + crest * 0.18, 0.0, 0.56));
	vec3 col = mix(ember_col, dust_col, dust_wave_mode);

	// Hue-preserving peak clamp prevents blown white under AgX (zero output when energy == 0)
	float out_a = energy * mix(0.76, 0.56, dust_wave_mode);
	vec3 raw_c = col * hdr_boost;
	float peak_c = max(raw_c.r, max(raw_c.g, raw_c.b));
	ALBEDO = raw_c * min(1.0, 1.55 / max(peak_c, 0.0001)) * step(0.002, out_a);
	ALPHA = out_a;
}
