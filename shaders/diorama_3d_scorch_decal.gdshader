shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible v2.1 — Photoreal Blast-Streaked Carbonized Soot, Calcined Ash Halo & Micro-Coal Decal (Pass 5)
// Features asymmetric radial soot blast rays blown across the flagstones, a subtle pale calcined ash rim,
// matte black carbonized center letting stone masonry read through, and ultra-fine flickering dying micro-coals!

uniform float heat : hint_range(0.0, 1.0) = 1.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.62;
uniform float seed_val : hint_range(0.0, 100.0) = 1.0;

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

float fbm3(vec2 p) {
	float v = vnoise(p) * 0.55;
	v += vnoise(p * 2.12 + vec2(9.2, -4.7)) * 0.30;
	v += vnoise(p * 4.45 + vec2(-3.8, 11.1)) * 0.15;
	return v;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r >= 0.99) {
		discard;
	}

	// Organic domain-warped soot + subtle directional blast-pressure soot rays blown outward!
	vec2 wp = p * 2.4 + vec2(seed_val * 1.37, -seed_val * 0.89);
	float n1 = fbm3(wp);
	float n2 = fbm3(wp * 2.45 + vec2(n1 * 1.55, -n1 * 1.25));
	float ang = atan(p.y, p.x);
	// Soft broken directional blast streaks (uses polar fbm so they look like real powder-burn rays, not cartoon spikes!)
	float streak_n = fbm3(vec2(cos(ang) * 2.8 + seed_val * 0.7, sin(ang) * 2.8 - seed_val * 0.5) + p * 1.4);
	vec2 p_warp = p + (vec2(n1, n2) - 0.5) * 0.44;
	float r_org = length(p_warp) - (streak_n - 0.5) * 0.20 * smoothstep(0.12, 0.72, r);

	// 3-zone physical scorch profile: outer dusty soot scatter -> pale calcined ash ring -> carbonized matte core!
	float outer_soot = (1.0 - smoothstep(0.22, 0.96, r_org)) * smoothstep(0.18, 0.78, n1 * 0.52 + n2 * 0.34 + streak_n * 0.24);
	float ash_ring = exp(-pow((r_org - 0.36) / 0.18, 2.0)) * smoothstep(0.30, 0.82, n2);
	float inner_char = (1.0 - smoothstep(0.02, 0.52, r_org)) * (0.72 + 0.28 * n2);

	// Ultra-fine irregular dying micro-coals strictly nested inside charred core (50% smaller, cools smoothly!)
	vec2 c_grid = p * 15.0 + vec2(seed_val * 1.9, -seed_val * 2.7);
	vec2 c_id = floor(c_grid);
	vec2 c_f = fract(c_grid) - 0.5;
	float rnd_c = hash21(c_id + vec2(floor(seed_val), 7.1));
	float speck = 0.0;
	if (rnd_c > 0.78) {
		vec2 off = (vec2(hash21(c_id + vec2(1.3, 4.7)), hash21(c_id + vec2(8.1, 2.9))) - 0.5) * 0.62;
		float d_s = length((c_f - off) * vec2(1.25, 0.88));
		float flk = 0.52 + 0.48 * sin(TIME * (3.8 + rnd_c * 7.2) + rnd_c * 52.0);
		float sz_c = mix(0.04, 0.11, fract(rnd_c * 13.7));
		speck = (1.0 - smoothstep(sz_c * 0.35, sz_c, d_s)) * flk * (1.0 - smoothstep(0.06, 0.50, r_org));
	}
	float hearth_bed = (1.0 - smoothstep(0.0, 0.36, r_org)) * smoothstep(0.48, 0.86, n2) * pow(heat, 1.8) * 0.42;
	float ember_amt = clamp(speck * pow(heat, 1.25) * 1.35 + hearth_bed, 0.0, 1.0);

	float soot_alpha = (outer_soot * 0.58 + inner_char * 0.64 + ash_ring * 0.30) * opacity;
	float alpha = clamp(max(soot_alpha, speck * heat * 0.88), 0.0, 0.84);
	if (alpha < 0.012) {
		discard;
	}

	vec3 char_core = vec3(0.006, 0.006, 0.009);
	vec3 soot_mid  = vec3(0.024, 0.024, 0.029);
	vec3 calcined_ash = vec3(0.185, 0.180, 0.184); // Subtle pale wood/stone-ash dust rim!

	vec3 soot_col = mix(soot_mid, char_core, clamp(inner_char, 0.0, 1.0));
	soot_col = mix(soot_col, calcined_ash, clamp(ash_ring * 0.55 * (1.0 - inner_char * 0.72), 0.0, 0.55));

	vec3 ember_c = mix(vec3(0.86, 0.09, 0.006), vec3(2.15, 0.68, 0.08), smoothstep(0.35, 0.92, ember_amt));
	vec3 col = mix(soot_col, ember_c, smoothstep(0.06, 0.76, ember_amt));

	ALBEDO = col;
	ALPHA = alpha;
}
