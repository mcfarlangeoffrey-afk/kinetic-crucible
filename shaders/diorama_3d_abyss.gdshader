shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded, fog_disabled;

// Kinetic Crucible — True 3D Subterranean Abyssal Chasm Mist & Volcanic Tectonic Basalt Lava Sea
uniform vec3 abyss_core : source_color = vec3(0.012, 0.016, 0.032);
uniform vec3 abyss_mist : source_color = vec3(0.10, 0.24, 0.36);
uniform vec3 abyss_glow : source_color = vec3(0.14, 0.44, 0.56);
uniform float foundry_mode : hint_range(0.0, 1.0) = 0.0;

// Ch. V-VI tectonic lava sea & enclosing cavern seam-match uniforms
// island_bounds = (min_x, max_x, min_z, max_z) in world 3D space
uniform vec4 island_bounds = vec4(4.0, 96.0, 4.0, 60.0);
uniform float cavern_fade_start = 42.0;
uniform float cavern_fade_end = 128.0;
uniform vec3 cavern_haze_color : source_color = vec3(0.085, 0.078, 0.082);
uniform vec3 titan_reef_pos = vec3(7.0, -18.5, -41.0);
uniform float titan_reef_radius = 15.5;

// Photogrammetry basalt textures (used for both dark slab relief AND hardware-bilinear seamless domain warp!)
uniform sampler2D rock_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_rock_tex = false;
uniform bool low_quality = false;

// 64x64 RG8 precomputed PCG2D Voronoi cell-jitter LUT (eliminates ~204 emulated uint32 muls/px on Intel Iris Xe Gen12!)
uniform sampler2D jitter_lut : filter_nearest, repeat_enable;
uniform bool has_jitter_lut = false;

varying vec3 v_world_pos;

// Kept strictly for Ch. I-IV abbey branch below (never called in Ch. V-VI vol_w branch!)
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

// Bit-exact 32-bit unsigned integer PCG2D hash on integer cell coords (zero float fract/sin rounding drift across GPUs!)
vec2 hash22_int(ivec2 c) {
	uint x = uint(c.x) * 1664525u + 1013904223u;
	uint y = uint(c.y) * 1664525u + 1013904223u;
	x += y * 1664525u;
	y += x * 1664525u;
	x = x ^ (x >> 16u);
	y = y ^ (y >> 16u);
	x += y * 1664525u;
	y += x * 1664525u;
	x = x ^ (x >> 16u);
	y = y ^ (y >> 16u);
	// Top 24 bits -> exact IEEE-754 float strictly in [0.0, 1.0)
	return vec2(float(x >> 8u), float(y >> 8u)) * (1.0 / 16777216.0);
}

vec2 cell_jitter(ivec2 c) {
	return has_jitter_lut ? texelFetch(jitter_lut, c & ivec2(63, 63), 0).rg : hash22_int(c);
}

// IQ's exact 2-pass 3x3 Voronoi border distance around best_c using exact integer cell coords (ivec2)
// and p - vec2(ni) (never separate fract(p) / floor(p) so Intel Iris Xe IGC cannot desync at cell edges!).
// Bounded jitter [0.24..0.76] guarantees exact 1-Lipschitz continuity (0 C^0 jumps) over the 8 neighbors around best_c.
// Returns:
//   x  = exact perpendicular Euclidean border distance (0 on crack, strictly C^0-continuous everywhere)
//   y  = per-slab deterministic hash [0..1)
//   zw = unit 2D vector pointing toward nearest adjacent fissure edge
vec4 voronoi_plates(vec2 p) {
	ivec2 ni = ivec2(floor(p));
	vec2 f = p - vec2(float(ni.x), float(ni.y));
	float md = 8.0;
	vec2 mr = vec2(0.0);
	ivec2 best_g = ivec2(0, 0);
	float best_id = 0.5;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			ivec2 g = ivec2(i, j);
			vec2 h = cell_jitter(ni + g);
			vec2 o = 0.24 + 0.52 * h;
			vec2 r = vec2(float(i), float(j)) + o - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				best_g = g;
				best_id = h.x;
			}
		}
	}
	float ed = 8.0;
	vec2 edge_dir = vec2(1.0, 0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			if (i == 0 && j == 0) {
				continue;
			}
			ivec2 g = best_g + ivec2(i, j);
			vec2 o = 0.24 + 0.52 * cell_jitter(ni + g);
			vec2 r = vec2(float(g.x), float(g.y)) + o - f;
			vec2 diff = r - mr;
			float diff_len = max(length(diff), 0.0001);
			vec2 dir_n = diff / diff_len;
			float d = dot(0.5 * (mr + r), dir_n);
			if (d < ed) {
				ed = d;
				edge_dir = dir_n;
			}
		}
	}
	return vec4(max(ed, 0.0), best_id, edge_dir.x, edge_dir.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world_pos.xz * 0.085;
	float m1 = vnoise(p + vec2(TIME * 0.07, TIME * 0.04));
	float m2 = vnoise(p * 2.1 - vec2(TIME * 0.05, -TIME * 0.09));
	float vein = smoothstep(0.60, 0.88, m1 * 0.55 + m2 * 0.45);
	float ember = smoothstep(0.80, 0.96, vnoise(v_world_pos.xz * 0.55 + vec2(0.0, -TIME * 0.45)));

	vec3 col_abbey = mix(abyss_core, abyss_mist, m1 * 0.68);
	col_abbey += abyss_glow * vein * 1.15;
	col_abbey += abyss_glow * 2.15 * ember * 0.58;

	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	float depth_below = clamp(-v_world_pos.y, 0.0, 40.0);

	// Preserve Ch. I-IV muted subterranean height-fog look (matches pre-fog_disabled attenuation near abyss_y=-11.05;
	// abyss_mist is passed as raw linear Vector3 from GDScript so keep haze scale tightly in linear HDR space)
	float ab_keep = mix(0.11, 0.032, smoothstep(4.0, 14.0, depth_below)) * mix(1.0, 0.28, smoothstep(34.0, 92.0, cam_dist));
	vec3 ab_haze = mix(abyss_core, abyss_mist * 0.048, 0.65);

	// Auto-activate volcanic tectonic lava sea when foundry_mode > 0.5 OR abyss_glow is warm molten
	float vol_w = clamp(max(foundry_mode, smoothstep(0.18, 0.35, abyss_glow.r - abyss_glow.b)), 0.0, 1.0);
	vec3 col = mix(ab_haze, col_abbey, ab_keep);
	if (vol_w > 0.01) {
		const mat2 rot_sub = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
		const mat2 rot_hi = mat2(vec2(0.54, 0.84), vec2(-0.84, 0.54));
		vec2 wp = v_world_pos.xz;
		vec2 wp_hi = rot_hi * wp;
		float fm_w = smoothstep(0.0, 0.4, foundry_mode);

		// Signed distance to the Foundry fortress island perimeter (negative inside, 0 at wall edge, positive outside)
		vec2 b_min = island_bounds.xz;
		vec2 b_max = island_bounds.yw;
		vec2 b_center = (b_min + b_max) * 0.5;
		vec2 b_half = max((b_max - b_min) * 0.5, vec2(1.0));
		vec2 q_isl = abs(wp - b_center) - b_half;
		float d_outside = length(max(q_isl, vec2(0.0)));
		float d_island = d_outside + min(max(q_isl.x, q_isl.y), 0.0);

		// Smooth volcanic-haze distance blend into dark siege cavern behind the bridge & outer abyss rim
		float haze_d = max(cam_dist, d_outside * 1.15);
		float far_north_d = max(0.0, -wp.y - 46.0);
		float haze_eff_d = max(haze_d, far_north_d * 1.45 + 32.0);
		float haze_t = smoothstep(cavern_fade_start, max(cavern_fade_end, cavern_fade_start + 1.0), haze_eff_d);
		float far_north_dark = smoothstep(48.0, 116.0, -wp.y);
		float far_rim_dark = smoothstep(cavern_fade_start * 1.08, max(cavern_fade_end, cavern_fade_start + 1.0), haze_d);
		float cavern_dark_t = clamp(max(far_rim_dark * 0.78, far_north_dark * 0.90), 0.0, 1.0);
		vec3 horizon_haze = mix(cavern_haze_color, vec3(0.010, 0.010, 0.014), cavern_dark_t);
		vec3 target_haze = mix(vec3(0.008, 0.007, 0.008) * (1.0 - haze_t), horizon_haze, fm_w);

		// All derivatives & texture taps stay in uniform control flow (zero vnoise/fbm2/hash21 in vol_w!)
		// Hardware-bilinear mipmapped rock_normal_tex eliminates Intel Iris Xe IGC vnoise() integer-grid 1-px tears
		// AND saves ~40 hash21/px while aligning jagged fissure serrations directly to the photogrammetry rock crags!
		float wp_fw = fwidth(wp.x) + fwidth(wp.y);
		vec2 ruv1 = wp * 0.135 + vec2(0.17, 0.31);
		vec2 ruv2 = rot_sub * (wp * 0.31) + vec2(0.63, -0.29);
		vec3 rock_a_s = vec3(0.0);
		vec2 rock_n_s = vec2(0.0);
		vec2 warp_lo = vec2(0.0);
		vec2 warp_hi = vec2(0.0);
		vec2 warp_crisp = vec2(0.0);
		float macro_tone = 0.5;
		float boil = 0.5;
		vec2 spark_rg = vec2(0.5);

		if (has_rock_tex) {
			vec3 ra1 = texture(rock_albedo_tex, ruv1).rgb;
			vec2 rn1 = (texture(rock_normal_tex, ruv1).rg * 2.0 - 1.0) * 1.55;
			// Broad sweeping macro warp (mip 2.5, cliff_basalt_normal std ~0.185)
			vec2 wuv_lo = wp * 0.024 + vec2(TIME * 0.0024, -TIME * 0.0016);
			warp_lo = textureLod(rock_normal_tex, wuv_lo, 2.5).rg * 2.0 - 1.0;
			macro_tone = clamp(0.5 + (warp_lo.x * 0.65 - warp_lo.y * 0.55) * 1.15, 0.0, 1.0);
			if (!low_quality) {
				vec3 ra2 = texture(rock_albedo_tex, ruv2).rgb;
				vec2 rn2_raw = (texture(rock_normal_tex, ruv2).rg * 2.0 - 1.0) * 0.90;
				vec2 rn2 = vec2(rot_sub[0][0] * rn2_raw.x + rot_sub[1][0] * rn2_raw.y,
								rot_sub[0][1] * rn2_raw.x + rot_sub[1][1] * rn2_raw.y);
				rock_a_s = mix(ra1, ra2, 0.40);
				rock_n_s = rn1 + rn2 * 0.65;
				// Rotated medium jagged fracture warp (mip 1.0, std ~0.23) + 0-tap crisp crag warp from rock_n_s
				vec2 wuv_hi = wp_hi * 0.072 + vec2(-TIME * 0.0020, TIME * 0.0024) + vec2(0.37, 0.71);
				warp_hi = textureLod(rock_normal_tex, wuv_hi, 1.0).rg * 2.0 - 1.0;
				warp_crisp = rock_n_s;
				boil = clamp(0.5 + (textureLod(rock_normal_tex, wp * 0.088 + warp_lo * 0.14 + vec2(0.0, -TIME * 0.016), 1.0).r - 0.5) * 2.6, 0.0, 1.0);
				spark_rg = texture(rock_normal_tex, wp * 0.21 + vec2(TIME * 0.028, -TIME * 0.052)).rg;
			} else {
				rock_a_s = ra1;
				rock_n_s = rn1;
				// Cheap 1-tap macro + reuse rn1 in PERFORMANCE (skips extra rock/warp/boil/spark taps!)
				warp_hi = rn1 * 0.45;
				boil = clamp(0.5 + rn1.x * 0.65, 0.0, 1.0);
			}
		} else {
			// Integer-free smooth trig fallback when rock textures are unbound (zero floor/fract/vnoise!)
			vec2 wt = wp * 0.16 + vec2(TIME * 0.04, -TIME * 0.03);
			warp_lo = vec2(sin(wt.x + cos(wt.y * 0.83)), cos(wt.y - sin(wt.x * 0.79))) * 0.28;
			vec2 wh = wp_hi * 0.48;
			warp_hi = vec2(sin(wh.x * 1.13 + wh.y * 0.71), cos(wh.y * 1.07 - wh.x * 0.67)) * 0.22;
			macro_tone = 0.5 + 0.35 * sin(wp.x * 0.11 - wp.y * 0.09);
			boil = 0.5 + 0.42 * sin(wp.x * 0.42 + wp.y * 0.37 - TIME * 0.35);
		}

		vec3 col_vol = target_haze;
		if (haze_t < 0.995) {
			// Giant drifting ~17 m tectonic basalt slabs + rotated ~6 m fractured sub-plates
			// Texture-driven 3-octave jagged warp (calibrated to cliff_basalt_normal mip stds: 0.185 / 0.23 / 0.39)
			vec2 p_mac = wp * 0.058 + warp_lo * 0.76 + warp_hi * 0.24 + warp_crisp * 0.062 + vec2(TIME * 0.006, TIME * 0.010);
			vec2 p_sub = rot_sub * (wp * 0.165) + warp_lo * 0.92 + warp_hi * 0.32 + warp_crisp * 0.088 + vec2(-TIME * 0.009, TIME * 0.014);

			float aa_m = clamp(wp_fw * 0.058 * 1.05, 0.002, 0.055);
			float aa_s = clamp(wp_fw * 0.165 * 1.05, 0.003, 0.075);

			vec4 mac = voronoi_plates(p_mac);
			float e_mac = mac.x;
			// Smooth mac_id toward 0.5 on cell border (e_mac -> 0) so downstream shading is strictly C^0-continuous
			float mac_id = mix(0.5, mac.y, smoothstep(0.006, 0.050, e_mac));
			vec2 mac_dir = mac.zw;

			// Selective dendritic sub-plate fractures (skipped in PERFORMANCE low_quality & far haze!)
			float sub_fade = (1.0 - smoothstep(0.60, 0.84, haze_t)) * (low_quality ? 0.0 : 1.0);
			float sub_open = smoothstep(0.22, 0.78, macro_tone + (mac_id - 0.5) * 0.32) * sub_fade;
			float e_sub = 0.5;
			if (!low_quality && haze_t < 0.85) {
				e_sub = voronoi_plates(p_sub).x;
			}

			// Desaturated cool-neutral obsidian-charcoal slabs (~78-82% of surface, SAT <= 0.25)
			float slab_tone = clamp(macro_tone * 0.62 + mac_id * 0.38, 0.0, 1.0);
			vec3 crust_col;
			vec3 rock_n;
			if (has_rock_tex) {
				// cliff_basalt_albedo mean sRGB ~0.15 (~0.019 linear); desaturate toward cool obsidian & lift slightly for crag relief
				float ra_l = dot(rock_a_s, vec3(0.2126, 0.7152, 0.0722));
				vec3 rock_obs = mix(vec3(ra_l) * vec3(0.92, 0.96, 1.06), rock_a_s, 0.30);
				crust_col = clamp(rock_obs * mix(0.95, 1.85, slab_tone), vec3(0.009, 0.010, 0.013), vec3(0.056, 0.059, 0.068));
				// OpenGL +G maps to -Z for uv = wp (x, z)
				rock_n = normalize(vec3(rock_n_s.x, 1.0, -rock_n_s.y));
			} else {
				rock_n = normalize(vec3(warp_hi.x * 1.4, 1.0, warp_hi.y * 1.4));
				vec3 basalt_lo = vec3(0.010, 0.011, 0.014);
				vec3 basalt_hi = vec3(0.042, 0.044, 0.050);
				crust_col = mix(basalt_lo, basalt_hi, clamp(slab_tone, 0.0, 1.0));
			}

			// Subtle cool caldera overhead raking + faint glassy obsidian crest glint so dark slabs read as thick 3D craggy rock
			float ndl_sky = clamp(dot(rock_n, normalize(vec3(-0.34, 0.68, -0.65))), 0.0, 1.0);
			crust_col *= (0.68 + 0.62 * ndl_sky);
			float r_spec = clamp(dot(rock_n, normalize(vec3(-0.20, 0.82, 0.54))), 0.0, 1.0);
			float rs2 = r_spec * r_spec;
			float rs8 = rs2 * rs2 * rs2 * rs2;
			crust_col += vec3(0.018, 0.021, 0.028) * rs8 * (1.0 - haze_t * 0.72);

			// Tight directional magma grazing light on broken rock bevels immediately bordering fissures
			// (gated strictly to e_mac in 0.012..0.135 so slab interiors stay cool desaturated obsidian, never muddy brown!)
			float rim_mac = (1.0 - smoothstep(0.024, 0.135, e_mac)) * smoothstep(0.012, 0.052, e_mac);
			float rim_sub = (1.0 - smoothstep(0.014, 0.095, e_sub)) * smoothstep(0.008, 0.036, e_sub) * sub_open;
			vec3 l_fis = normalize(vec3(mac_dir.x, 0.28, mac_dir.y));
			float ndl_fis = clamp(dot(rock_n, l_fis), 0.0, 1.0);
			float slope_catch = clamp(1.0 - rock_n.y, 0.0, 1.0);
			crust_col += vec3(0.28, 0.068, 0.018) * (rim_mac * (0.20 + 1.15 * ndl_fis) + rim_sub * (0.22 + 0.78 * slope_catch) * 0.42);

			// Narrow crisp jagged incandescent magma fissures (~18-22% total area -> ~78-82% dark cooled obsidian-basalt)
			float pinch = 0.70 + 0.60 * smoothstep(-0.32, 0.32, warp_lo.x + warp_hi.y * 0.55);
			float w_mac = clamp(0.048 * pinch + 0.010, 0.026, 0.094);
			float w_sub = clamp(0.044 * (0.55 + 0.45 * sub_open) * (0.76 + 0.48 * clamp(0.5 + warp_lo.y, 0.0, 1.0)), 0.022, 0.074);
			float f_mac = 1.0 - smoothstep(0.0, max(w_mac, aa_m * 1.4), e_mac);
			float f_sub = (1.0 - smoothstep(0.0, max(w_sub, aa_s * 1.6), e_sub)) * sub_open * 0.76;
			float f_core = 1.0 - smoothstep(0.0, max(w_mac * 0.34, aa_m), e_mac);

			float breathe = 0.86 + 0.14 * sin(TIME * 1.15 + wp.x * 0.065 - wp.y * 0.052 + (mac_id - 0.5) * 4.0);
			float fissure_heat = clamp((max(f_mac * (0.72 + 0.36 * boil), f_sub * (0.64 + 0.34 * boil)) + f_core * 0.28) * breathe, 0.0, 1.0);

			// Glowing hot jagged shoreline crust breakup hugging island_bounds perimeter (~4.5 m band)
			// plus organic Titan caldera reef collar & jib crane pier shoreline lava glow
			if (fm_w > 0.01) {
				float shore_dist = abs(d_island - 1.2) + warp_lo.x * 3.6 + warp_hi.y * 1.4;
				float shore_band = smoothstep(4.6, 0.35, shore_dist);
				float shore_crack = (1.0 - smoothstep(0.02, 0.16, e_sub)) * sub_fade * 0.58 + smoothstep(0.35, 0.82, macro_tone) * 0.42;
				float shore_w = clamp(shore_band * (0.28 + 0.72 * shore_crack), 0.0, 1.0) * fm_w;
				fissure_heat = clamp(max(fissure_heat, shore_w * (0.68 + 0.24 * boil)), 0.0, 1.0);
				crust_col += vec3(0.11, 0.026, 0.008) * shore_band * (1.0 - shore_w * 0.6) * fm_w;

				vec2 to_reef = wp - titan_reef_pos.xz;
				float reef_r = max(titan_reef_radius, 1.0);
				float reef_warp = warp_lo.x * 3.4 + warp_hi.y * 1.45 + (macro_tone - 0.5) * 2.2;
				float d_reef = length(to_reef) + reef_warp;
				vec2 to_jib = to_reef - vec2(reef_r * 0.62, reef_r * 0.32);
				float d_jib = length(to_jib * vec2(0.85, 1.25)) + warp_lo.y * 2.1 + warp_hi.x * 0.95;
				float reef_ring = smoothstep(reef_r * 0.28, reef_r * 0.68, d_reef) * (1.0 - smoothstep(reef_r * 0.85, reef_r * 1.38, d_reef));
				float jib_collar = smoothstep(reef_r * 0.14, reef_r * 0.34, d_jib) * (1.0 - smoothstep(reef_r * 0.40, reef_r * 0.72, d_jib)) * 0.82;
				float titan_shore = clamp(max(reef_ring, jib_collar), 0.0, 1.0) * fm_w;
				float titan_fissure = clamp((1.0 - smoothstep(0.02, 0.22, e_sub)) * sub_fade * 0.52 + (1.0 - smoothstep(0.02, 0.18, e_mac)) * 0.35 + smoothstep(0.32, 0.84, boil) * 0.38, 0.0, 1.0);
				float titan_glow_w = clamp(titan_shore * (0.34 + 0.66 * titan_fissure), 0.0, 1.0);
				fissure_heat = clamp(max(fissure_heat, titan_glow_w * (0.74 + 0.24 * boil)), 0.0, 1.0);
				crust_col += vec3(0.14, 0.032, 0.009) * titan_shore * (1.0 - titan_glow_w * 0.55);
			}

			// 5-stop AgX blackbody ramp calibrated directly into linear HDR ceiling <= (1.05, 0.42, 0.08)
			vec3 glow_norm = abyss_glow / max(max(abyss_glow.r, max(abyss_glow.g, abyss_glow.b)), 0.25);
			vec3 c_cherry  = vec3(0.18, 0.014, 0.004);
			vec3 c_crimson = vec3(0.46, 0.044, 0.007);
			vec3 c_orange  = mix(vec3(0.84, 0.20, 0.016), glow_norm * 0.86, 0.18);
			vec3 c_amber   = vec3(1.00, 0.35, 0.044);
			vec3 c_wgold   = vec3(1.05, 0.42, 0.080);

			vec3 magma_col = mix(c_cherry, c_crimson, smoothstep(0.10, 0.36, fissure_heat));
			magma_col = mix(magma_col, c_orange, smoothstep(0.36, 0.66, fissure_heat));
			magma_col = mix(magma_col, c_amber, smoothstep(0.66, 0.88, fissure_heat));
			float pin_hot = smoothstep(0.88, 0.99, fissure_heat) * smoothstep(0.58, 0.92, boil);
			magma_col = mix(magma_col, c_wgold, pin_hot);

			float fissure_mask = smoothstep(0.08, 0.32, fissure_heat);
			col_vol = mix(crust_col, magma_col, fissure_mask);

			// Rising slow-drifting ember flecks via texture normal peaks (zero vnoise(), skipped in PERFORMANCE)
			float e_fade = (1.0 - smoothstep(42.0, 108.0, cam_dist)) * (low_quality ? 0.0 : 1.0);
			if (has_rock_tex && !low_quality && e_fade > 0.01) {
				float sp_peak = max(abs(spark_rg.x - 0.5), abs(spark_rg.y - 0.5));
				float spark = smoothstep(0.30, 0.42, sp_peak) * smoothstep(0.62, 0.92, boil) * e_fade;
				spark *= (0.14 + 0.86 * smoothstep(0.05, 0.52, fissure_heat));
				col_vol += vec3(0.66, 0.28, 0.06) * spark;
			}

			col_vol = mix(col_vol, target_haze, haze_t);
		}

		// Strictly clamped linear HDR output -> 0.00% blown white under AgX
		col_vol = min(col_vol, vec3(1.05, 0.42, 0.08));
		col = mix(col, col_vol, vol_w);
	}
	ALBEDO = col;
}
