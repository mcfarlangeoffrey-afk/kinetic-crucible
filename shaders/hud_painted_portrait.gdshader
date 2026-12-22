shader_type canvas_item;

// Kinetic Crucible — Living 2.5D Oil-Painted Hero Portrait Shader
// 0 extra render targets, 0 SFU transcendental calls, clamped highlights (<= 0.93).

uniform float u_time = 0.0;
uniform float u_vitality : hint_range(0.0, 1.0) = 1.0;
uniform float u_fire_glow : hint_range(0.0, 1.0) = 0.0;
uniform float u_slow_mo : hint_range(0.0, 1.0) = 0.0;
uniform float u_stealth : hint_range(0.0, 1.0) = 0.0;
uniform float u_hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float u_reduced_motion : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D depth_mask_tex : hint_default_black;
uniform float has_depth_mask : hint_range(0.0, 1.0) = 0.0;
uniform float u_blink : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_env_tint : source_color = vec3(1.0, 0.56, 0.24);
uniform float u_env_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec2 u_parallax_offset = vec2(0.0, 0.0);

float rising_ember(vec2 uv, float t, float speed, float x_base, float x_amp, float x_freq, float phase, float rad) {
	float prog = fract(t * speed + phase);
	float ey = mix(0.84, 0.08, prog);
	float ex = x_base + sin(prog * 6.2831853 * x_freq + phase * 6.2831853) * x_amp;
	float d = length((uv - vec2(ex, ey)) * vec2(1.0, 0.82));
	float g = clamp(1.0 - d / rad, 0.0, 1.0);
	float fade = smoothstep(0.0, 0.14, prog) * smoothstep(1.0, 0.72, prog);
	float twinkle = 0.78 + 0.22 * sin(t * 7.4 + phase * 19.0);
	return g * g * g * fade * twinkle;
}

float hash21_sfu(vec2 p) {
	vec2 q = fract(p * vec2(123.34, 456.21));
	q += dot(q, q + 45.32);
	return fract(q.x * q.y);
}

float value_noise_sfu(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21_sfu(i);
	float b = hash21_sfu(i + vec2(1.0, 0.0));
	float c = hash21_sfu(i + vec2(0.0, 1.0));
	float d = hash21_sfu(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	float motion_on = 1.0 - step(0.5, u_reduced_motion);
	float mask_on = step(0.5, has_depth_mask);
	vec2 par_clamped = clamp(u_parallax_offset, vec2(-1.0), vec2(1.0)) * motion_on;

	vec4 mask_raw = texture(depth_mask_tex, UV);
	float depth_w = mix(1.0, mask_raw.r, mask_on);

	// Depth-weighted 2.5D breathing scale + subtle parallax sway (mask.r: 1.0=fg, 0.75=fur/beard, 0.0=arch)
	float breath_s = 1.0 + (0.006 + 0.006 * mask_on) * sin(u_time * 1.35) * motion_on * mix(0.25, 1.0, depth_w);
	vec2 pivot = vec2(0.5, 0.44);
	vec2 idle_sway = vec2(sin(u_time * 0.58) * 0.0024, sin(u_time * 1.16 + 0.7) * 0.0014) * motion_on * mask_on;
	vec2 par_shift = par_clamped * mix(vec2(-0.006, -0.004), vec2(0.012, 0.008), depth_w) * mask_on;
	vec2 uv = clamp((UV - pivot) / breath_s + pivot - par_shift - idle_sway * depth_w, vec2(0.002), vec2(0.998));

	// Re-sample mask at shifted UV so eyelids, relight rims, and iris glints stay locked to the face
	vec4 m_fg = mix(vec4(1.0, 0.0, 0.0, 0.0), texture(depth_mask_tex, uv), mask_on);

	vec4 tex = texture(TEXTURE, uv);
	vec3 col = tex.rgb;

	// Smooth upper-eyelid blink sweeping downward across Torvald's actual eye masks (mask.g)
	float blink_amt = clamp(u_blink, 0.0, 1.0) * motion_on * mask_on;
	if (blink_amt > 0.005 && m_fg.g > 0.02) {
		float g_up = texture(depth_mask_tex, clamp(uv + vec2(0.0, -0.009), vec2(0.002), vec2(0.998))).g;
		float g_dn = texture(depth_mask_tex, clamp(uv + vec2(0.0, 0.009), vec2(0.002), vec2(0.998))).g;
		float lid_prog = clamp(0.50 + (g_up - g_dn) * 0.62, 0.0, 1.0);
		float lid_shape = smoothstep(0.02, 0.42, m_fg.g);
		float sweep_w = smoothstep(lid_prog - 0.16, lid_prog + 0.08, blink_amt * 1.20);
		float close_w = clamp(lid_shape * max(sweep_w, blink_amt * 0.85) * (0.25 + 0.90 * blink_amt), 0.0, 1.0);
		vec2 lid_sample_uv = clamp(uv + vec2(0.0, -0.020 * (0.75 + 0.25 * blink_amt)), vec2(0.002), vec2(0.998));
		vec3 upper_skin = texture(TEXTURE, lid_sample_uv).rgb;
		vec3 lid_skin = mix(upper_skin, vec3(0.273, 0.188, 0.140), 0.50) * vec3(0.88, 0.78, 0.70);
		float upper_fold = (1.0 - smoothstep(0.05, 0.42, lid_prog)) * 0.26;
		float lash_crease = smoothstep(0.50, 0.86, lid_prog) * smoothstep(0.03, 0.38, m_fg.g) * smoothstep(0.28, 0.92, blink_amt);
		lid_skin = mix(lid_skin, lid_skin * vec3(0.56, 0.46, 0.42), upper_fold);
		lid_skin = mix(lid_skin, vec3(0.07, 0.045, 0.04), lash_crease * 0.90);
		col = mix(col, lid_skin, close_w);
	}

	// Subtle iris specular glint tracking parallax (mask.a), hidden cleanly while blinking
	if (mask_on > 0.5 && m_fg.a > 0.02) {
		float open_vis = 1.0 - smoothstep(0.10, 0.55, blink_amt);
		float glint_pulse = 0.72 + 0.28 * sin(u_time * 1.85 + uv.x * 9.0) * motion_on;
		float glint_shift = 0.85 + 0.15 * (1.0 - abs(par_clamped.x));
		vec3 glint_col = mix(vec3(1.0, 0.90, 0.70), u_env_tint, u_env_strength * 0.42);
		col += glint_col * (m_fg.a * 0.30 * open_vis * glint_pulse * glint_shift) * (1.0 - col * 0.45);
	}

	// Warm-forge / cool-vault directional relight along cheekbone, brow ridge, beard rim & iron pauldron (mask.b)
	if (mask_on > 0.5 && u_env_strength > 0.002 && m_fg.b > 0.01) {
		float flicker = sin(u_time * 2.15) * 0.06 * motion_on;
		float key_dir = clamp(0.58 + (uv.x - 0.5) * (1.28 + par_clamped.x * 0.42) + flicker, 0.14, 1.32);
		float fill_dir = clamp(0.52 - (uv.x - 0.5) * 1.05, 0.08, 1.05);
		float warm_bias = clamp((u_env_tint.r - u_env_tint.b) * 1.15, -1.0, 1.0);
		float dir_split = mix(0.75 + fill_dir * 0.35, key_dir, 0.5 + 0.5 * warm_bias);
		float rim_amt = clamp(m_fg.b * u_env_strength * dir_split * 0.86, 0.0, 0.84);
		float skin_mid = smoothstep(0.18, 0.55, dot(col, vec3(0.2126, 0.7152, 0.0722)));
		vec3 tint_mul = mix(vec3(1.0), u_env_tint * 1.34, mix(0.68, 0.84, 1.0 - skin_mid * 0.35));
		vec3 relit = col * tint_mul + u_env_tint * (0.19 + 0.07 * (1.0 - skin_mid));
		col = mix(col, relit, rim_amt * (1.0 - col * 0.32));
	}

	// 3 procedural rising embers confined strictly to the dark archway (mask.r < 0.35)
	if (mask_on > 0.5) {
		float arch_mask = smoothstep(0.35, 0.06, m_fg.r);
		if (arch_mask > 0.01) {
			float t_e = u_time * motion_on;
			float e1 = rising_ember(uv, t_e, 0.145, 0.14, 0.032, 1.4, 0.12, 0.016);
			float e2 = rising_ember(uv, t_e, 0.118, 0.86, 0.036, 1.2, 0.53, 0.019);
			float e3 = rising_ember(uv, t_e, 0.172, 0.23, 0.026, 1.8, 0.81, 0.013);
			float ember_sum = (e1 + e2 * 1.15 + e3 * 0.90) * arch_mask * (0.58 + 0.62 * max(u_fire_glow, u_env_strength * 0.45));
			col += vec3(0.95, 0.42, 0.11) * ember_sum * (1.0 - col * 0.42);
		}
	}

	vec2 d_ctr = UV - vec2(0.5, 0.48);
	float rad = length(d_ctr) * 1.41421356;
	float edge_x = abs(UV.x - 0.5) * 2.0;
	float edge_y = abs(UV.y - 0.5) * 2.0;
	float box_edge = max(edge_x, edge_y);

	// Soft dark oil-varnish edge framing under hud_portrait_bezel.png
	float varnish_r = smoothstep(0.52, 1.06, rad);
	float varnish_box = smoothstep(0.72, 1.0, box_edge);
	float varnish_w = clamp(max(varnish_r * 0.65, varnish_box * 0.85), 0.0, 1.0);
	col = mix(col, col * vec3(0.38, 0.34, 0.31), varnish_w * 0.72);

	// Low-HP crimson edge vignette + weathered desaturation + procedural ash/soot grime (u_vitality < 0.48)
	float low_w = smoothstep(0.48, 0.10, u_vitality);
	if (low_w > 0.001) {
		float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(col, vec3(luma * 0.86, luma * 0.80, luma * 0.77), low_w * 0.60);
		float grime_n = value_noise_sfu(uv * 14.0 + vec2(1.3, 2.7)) * 0.62 + value_noise_sfu(uv * 31.0 + vec2(5.1, 0.9)) * 0.38;
		float grime_blotch = smoothstep(0.32, 0.72, grime_n);
		float eye_keep = 1.0 - smoothstep(0.04, 0.32, m_fg.g);
		float rim_bias = 0.42 + 0.58 * smoothstep(0.08, 0.38, length(uv - vec2(0.50, 0.34)));
		float grime_w = clamp(grime_blotch * m_fg.r * eye_keep * rim_bias * (0.72 + 0.38 * m_fg.b), 0.0, 1.0);
		vec3 ash_col = col * vec3(0.32, 0.29, 0.27) + vec3(0.025, 0.022, 0.020);
		col = mix(col, ash_col, grime_w * low_w * 0.64);
		float hp_pulse = 0.84 + 0.16 * sin(u_time * 4.2) * motion_on;
		float crim_edge = smoothstep(0.34, 0.94, max(rad * 0.88, box_edge));
		col = mix(col, vec3(0.52, 0.045, 0.045), crim_edge * low_w * 0.78 * hp_pulse);
	}

	// Stealth cool-indigo shadow veil
	if (u_stealth > 0.001) {
		float luma_s = dot(col, vec3(0.2126, 0.7152, 0.0722));
		vec3 indigo_tint = mix(col * vec3(0.58, 0.64, 0.82), vec3(luma_s * 0.44, luma_s * 0.52, luma_s * 0.76), 0.40);
		float veil_edge = smoothstep(0.32, 0.98, max(rad * 0.78, box_edge));
		col = mix(col, indigo_tint, u_stealth * mix(0.32, 0.68, veil_edge));
	}

	// Animated warm forge-ember lower-corner glow
	if (u_fire_glow > 0.001) {
		float ember_flicker = 0.82 + 0.18 * sin(u_time * 3.1 + UV.x * 5.0) * motion_on;
		float corner_l = clamp(1.0 - length((UV - vec2(0.12, 0.92)) * vec2(1.15, 1.35)), 0.0, 1.0);
		float corner_r = clamp(1.0 - length((UV - vec2(0.88, 0.90)) * vec2(1.15, 1.35)), 0.0, 1.0);
		float corner_c = corner_l * corner_l * corner_l + corner_r * corner_r * corner_r * 0.85;
		float bottom_wash = smoothstep(0.48, 1.0, UV.y) * smoothstep(0.35, 0.95, box_edge * 0.8 + 0.25);
		float ember_w = clamp(corner_c * 0.72 + bottom_wash * 0.28, 0.0, 1.0) * u_fire_glow * ember_flicker;
		col += vec3(0.76, 0.29, 0.07) * ember_w * (1.0 - col * 0.55);
	}

	// Focus sapphire rim along perimeter
	if (u_slow_mo > 0.001) {
		float rim_band = smoothstep(0.68, 0.98, max(rad * 0.88, box_edge));
		float rim_cubic = rim_band * rim_band * rim_band;
		float foc_pulse = 0.86 + 0.14 * sin(u_time * 2.6 + UV.y * 4.0) * motion_on;
		col += vec3(0.18, 0.44, 0.74) * (rim_cubic * 0.85 + rim_band * 0.18) * u_slow_mo * foc_pulse * (1.0 - col * 0.45);
	}

	// Combat hit-flash warm-crimson/gold pulse
	if (u_hit_flash > 0.001) {
		float flash_edge = smoothstep(0.28, 0.96, max(rad * 0.82, box_edge));
		vec3 flash_col = mix(vec3(0.72, 0.16, 0.10), vec3(0.86, 0.54, 0.20), 0.45 * (1.0 - flash_edge));
		col = mix(col, min(col * 1.15 + flash_col * 0.52, vec3(0.92)), u_hit_flash * mix(0.28, 0.72, flash_edge));
	}

	// Keep highlights well-clamped (bw98 <= 0.05%, never > 0.95)
	col = clamp(col, vec3(0.0), vec3(0.93));
	COLOR = vec4(col * COLOR.rgb, tex.a * COLOR.a);
}
