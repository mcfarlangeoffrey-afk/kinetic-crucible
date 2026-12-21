shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// Kinetic Crucible v5 — Frustum-Matched Dark-Cathedral Cinema Backdrop (105mm f/2.0 Bokeh!)
// Properly scaled inside the 20.5 deg telephoto frustum (0.60m quad at z=-0.52) so twin pointed
// Gothic lancet windows, stone vault piers, diagonal clerestory moonlight & warm flickering
// cathedral candle bokeh orbs frame the hero's silhouette like a live-action cinema still!

uniform vec3 bg_top_col : source_color = vec3(0.012, 0.018, 0.036);
uniform vec3 bg_center_col : source_color = vec3(0.052, 0.072, 0.135);
uniform vec3 bg_accent_col : source_color = vec3(0.42, 0.24, 0.10);
uniform float u_fire_glow : hint_range(0.0, 1.0) = 0.0;
uniform float u_chronos_glow : hint_range(0.0, 1.0) = 0.0;
uniform float u_wounded : hint_range(0.0, 1.0) = 0.0;
uniform float u_time = 0.0;
uniform float u_rack_focus : hint_range(0.0, 1.0) = 0.0;
uniform float u_gas_haze : hint_range(0.0, 1.0) = 0.0;
uniform float u_steam_haze : hint_range(0.0, 1.0) = 0.0;
uniform float u_stealth_conceal : hint_range(0.0, 1.0) = 0.0;

// Live 3D Dungeon World Bokeh Feed (64x64–128x128 shared World3D camera positioned at the player doll looking into the arena!)
// When use_live_world == 0.0 (Title/Hero Select/HD-2D Classic/QA beauty shots), renders the procedural Gothic cathedral backdrop.
uniform sampler2D live_world_tex : source_color, filter_linear, repeat_disable;
uniform float use_live_world : hint_range(0.0, 1.0) = 0.0;
uniform vec2 u_parallax_uv = vec2(0.0, 0.0);
uniform float u_pan_blur : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

// Softly defocused pointed Gothic ogive lancet window with dark stone tracery mullions
float gothic_lancet_window(vec2 p, vec2 center, float w, float h) {
	vec2 q = p - center;
	float arch_y = h * 0.18;
	float d_x = abs(q.x) - w;
	float d_bot = -q.y - h * 0.72;
	float r_og = w * 1.62;
	float ox = abs(q.x) + (r_og - w);
	float oy = max(0.0, q.y - arch_y);
	float d_top = length(vec2(ox, oy)) - r_og;
	float d = max(max(d_x, d_bot), d_top);
	float win = 1.0 - smoothstep(-0.04, 0.16, d);
	// Softly blurred stone lancet mullions & leaded-glass transom
	float m_v = smoothstep(0.012, 0.052, abs(q.x));
	float m_h1 = smoothstep(0.014, 0.055, abs(q.y - 0.05));
	float m_h2 = smoothstep(0.014, 0.055, abs(q.y + 0.36));
	return win * mix(0.42, 1.0, m_v * m_h1 * m_h2);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p * vec2(0.95, 1.05));

	// Live 3D Dungeon f/2.0 Cinema Depth-of-Field Mode (64x64–128x128 live world feed with head-turn parallax + 7-tap optical hex bokeh + zero-cost whip-pan smear!)
	if (use_live_world > 0.01) {
		// Unrolled 7-tap rotated hexagonal/circular optical bokeh disc (1 center + 6 hex ring taps at 60 deg spacing)
		// Rapid hero spins elongate the horizontal disc axis cleanly for cinema whip-pan motion blur at 0 extra taps!
		// Rear-view threats rack-focus the disc tighter so danger behind the hero's shoulders sharpens cleanly!
		float r_a = mix(0.009 + u_chronos_glow * 0.006, 0.0038, u_rack_focus);
		vec2 r_pan = vec2(r_a * (1.0 + u_pan_blur * 1.45), r_a);
		vec2 uv_c = clamp(UV + u_parallax_uv, vec2(0.02), vec2(0.98));
		vec3 s0 = texture(live_world_tex, uv_c).rgb;
		vec3 s1 = texture(live_world_tex, clamp(uv_c + vec2( 0.9659,  0.2588) * r_pan, vec2(0.015), vec2(0.985))).rgb;
		vec3 s2 = texture(live_world_tex, clamp(uv_c + vec2( 0.2588,  0.9659) * r_pan, vec2(0.015), vec2(0.985))).rgb;
		vec3 s3 = texture(live_world_tex, clamp(uv_c + vec2(-0.7071,  0.7071) * r_pan, vec2(0.015), vec2(0.985))).rgb;
		vec3 s4 = texture(live_world_tex, clamp(uv_c + vec2(-0.9659, -0.2588) * r_pan, vec2(0.015), vec2(0.985))).rgb;
		vec3 s5 = texture(live_world_tex, clamp(uv_c + vec2(-0.2588, -0.9659) * r_pan, vec2(0.015), vec2(0.985))).rgb;
		vec3 s6 = texture(live_world_tex, clamp(uv_c + vec2( 0.7071, -0.7071) * r_pan, vec2(0.015), vec2(0.985))).rgb;
		vec3 luma_w = vec3(0.299, 0.587, 0.114);
		float w0 = 1.25 + smoothstep(0.30, 1.15, dot(s0, luma_w)) * 1.85;
		float w1 = 1.00 + smoothstep(0.30, 1.15, dot(s1, luma_w)) * 1.85;
		float w2 = 1.00 + smoothstep(0.30, 1.15, dot(s2, luma_w)) * 1.85;
		float w3 = 1.00 + smoothstep(0.30, 1.15, dot(s3, luma_w)) * 1.85;
		float w4 = 1.00 + smoothstep(0.30, 1.15, dot(s4, luma_w)) * 1.85;
		float w5 = 1.00 + smoothstep(0.30, 1.15, dot(s5, luma_w)) * 1.85;
		float w6 = 1.00 + smoothstep(0.30, 1.15, dot(s6, luma_w)) * 1.85;
		vec3 live_c = (s0 * w0 + s1 * w1 + s2 * w2 + s3 * w3 + s4 * w4 + s5 * w5 + s6 * w6) / (w0 + w1 + w2 + w3 + w4 + w5 + w6);
		// Subtle figure-ground cinema separation while keeping shadow-side South walls, monsters, flames & masonry richly legible in all 360 deg!
		float live_lum = dot(live_c, vec3(0.299, 0.587, 0.114));
		live_c = live_c * 0.94 + max(vec3(0.0), live_c - vec3(0.45)) * 0.30;
		// Gentle ambient floor only in near-black dungeon corners (no fake painted fire blobs!)
		vec3 floor_amb = mix(bg_top_col, bg_center_col, max(0.0, 1.0 - r * r * 0.65)) * 0.34;
		live_c = max(live_c, floor_amb);
		if (u_chronos_glow > 0.01) {
			live_c = mix(live_c, vec3(live_lum) * vec3(0.32, 0.64, 1.15) + vec3(0.02, 0.07, 0.18), u_chronos_glow * 0.65);
		}
		if (u_wounded > 0.01) {
			float edge_v = smoothstep(0.46, 1.28, r);
			live_c = mix(live_c, vec3(0.24, 0.022, 0.028), edge_v * u_wounded * 0.58);
		}
		if (u_gas_haze > 0.01) {
			float gas_wave = 0.78 + 0.22 * sin(u_time * 2.1 + p.x * 3.5 + p.y * 2.4);
			float gas_edge = 0.34 + 0.54 * smoothstep(0.24, 1.26, r);
			live_c = mix(live_c, vec3(0.18, 0.23, 0.06) * gas_wave, gas_edge * u_gas_haze * 0.68);
		}
		if (u_steam_haze > 0.01) {
			float st_billow = 0.76 + 0.24 * sin(u_time * 2.8 + p.x * 3.2 - p.y * 3.6);
			float st_veil = 0.28 + 0.52 * smoothstep(0.18, 1.18, r);
			live_c = mix(live_c, vec3(0.66, 0.78, 0.84) * st_billow, st_veil * u_steam_haze * 0.62);
		}
		if (u_stealth_conceal > 0.01) {
			float st_edge = smoothstep(0.32, 1.24, r);
			live_c = mix(live_c, live_c * vec3(0.76, 0.86, 1.08), u_stealth_conceal * 0.55);
			live_c = mix(live_c, vec3(0.012, 0.028, 0.068), st_edge * u_stealth_conceal * 0.72);
		}
		float vig_l = 1.0 - smoothstep(0.52, 1.38, r) * 0.42;
		ALBEDO = live_c * vig_l;
		ALPHA = 1.0;
	} else {

	// 1) Deep Velvet Cathedral Vault Base + Architectural Stone Piers (carves figure-ground separation!)
	float halo = exp(-r * r * 1.45);
	vec3 col_core = mix(bg_top_col, bg_center_col, halo) * 0.44;
	// Subtle vertical blurred Gothic nave columns flanking the composition
	float pier_l = exp(-pow((p.x + 0.92) / 0.14, 2.0));
	float pier_r = exp(-pow((p.x - 0.94) / 0.14, 2.0));
	col_core *= (1.0 - (pier_l + pier_r) * 0.42);

	// 2) Twin Pointed Gothic Lancet Windows cleanly visible on BOTH sides of the hero silhouette!
	float win_l = gothic_lancet_window(p, vec2(-0.62, 0.18), 0.19, 0.78);
	float win_r = gothic_lancet_window(p, vec2(0.66, 0.14), 0.17, 0.72);
	// Soft diagonal clerestory moonlight volumetric shaft sweeping across the upper vault
	float shaft_d = abs((p.x + 0.24) * 0.78 + (p.y - 0.26) * 0.62);
	float moon_shaft = exp(-pow(shaft_d / 0.28, 2.0)) * smoothstep(-0.75, 0.80, p.y) * 0.22;

	vec3 moon_col = mix(vec3(0.09, 0.16, 0.30), vec3(0.18, 0.38, 0.68), u_chronos_glow * 0.75);
	col_core += moon_col * (win_l * 0.56 + win_r * 0.34 + moon_shaft);

	// Warm distant cathedral candelabra / brazier ambient glow rising on the lower-left & lower-right!
	float hearth_flick = 0.89 + 0.11 * sin(u_time * 8.6 + sin(u_time * 3.1));
	float hearth_r = exp(-pow(length((p - vec2(0.60, -0.52)) * vec2(0.92, 1.12)) / 0.64, 2.0)) * hearth_flick;
	float hearth_l = exp(-pow(length((p - vec2(-0.66, -0.58)) * vec2(0.95, 1.15)) / 0.58, 2.0)) * hearth_flick;
	col_core += bg_accent_col * (hearth_r * 0.36 + hearth_l * 0.24) * (1.0 + u_fire_glow * 1.4);

	// 3) Live Arena Mood Coupling
	if (u_fire_glow > 0.01) {
		float flick = 0.85 + 0.15 * sin(u_time * 15.2 + p.x * 3.4);
		vec3 fire_bg = vec3(0.38, 0.10, 0.018) * exp(-pow(length(p - vec2(0.18, -0.28)) * 0.86, 2.0)) * flick;
		col_core = mix(col_core, col_core * 0.62 + fire_bg, u_fire_glow * 0.82);
	}
	if (u_chronos_glow > 0.01) {
		vec3 chr_bg = vec3(0.03, 0.14, 0.32) * exp(-r * r * 1.2) + vec3(0.16, 0.12, 0.04) * win_l * 0.55;
		col_core = mix(col_core, col_core * 0.52 + chr_bg, u_chronos_glow * 0.85);
	}
	if (u_wounded > 0.01) {
		float edge_v = smoothstep(0.42, 1.25, r);
		col_core = mix(col_core, vec3(0.24, 0.022, 0.028), edge_v * u_wounded * 0.62);
	}
	if (u_gas_haze > 0.01) {
		float gas_wave = 0.78 + 0.22 * sin(u_time * 2.1 + p.x * 3.5 + p.y * 2.4);
		float gas_edge = 0.34 + 0.54 * smoothstep(0.24, 1.26, r);
		col_core = mix(col_core, vec3(0.18, 0.23, 0.06) * gas_wave, gas_edge * u_gas_haze * 0.68);
	}
	if (u_steam_haze > 0.01) {
		float st_billow = 0.76 + 0.24 * sin(u_time * 2.8 + p.x * 3.2 - p.y * 3.6);
		float st_veil = 0.28 + 0.52 * smoothstep(0.18, 1.18, r);
		col_core = mix(col_core, vec3(0.66, 0.78, 0.84) * st_billow, st_veil * u_steam_haze * 0.64);
	}
	if (u_stealth_conceal > 0.01) {
		float st_edge = smoothstep(0.32, 1.24, r);
		col_core = mix(col_core, col_core * vec3(0.68, 0.82, 1.12), u_stealth_conceal * 0.62);
		col_core = mix(col_core, vec3(0.012, 0.028, 0.068), st_edge * u_stealth_conceal * 0.74);
	}

	// 4) 12 Creamy Large 105mm f/1.8 Out-of-Focus Cathedral Candlelight Bokeh Orbs (early-out cubic bell, zero pow/exp!)
	vec3 bokeh = vec3(0.0);
	float rf_scale = mix(1.0, 0.58, u_rack_focus);
	for (int i = 0; i < 12; i++) {
		float fi = float(i);
		float h1 = hash21(vec2(fi * 1.73 + 0.3, 4.19));
		float h2 = hash21(vec2(fi * 3.11 + 0.7, 8.71));
		float h3 = hash21(vec2(fi * 5.47 + 0.5, 2.33));
		float side_s = (mod(fi, 2.0) < 0.5) ? -1.0 : 1.0;
		float bx = side_s * (0.50 + h1 * 0.44) + sin(u_time * (0.24 + h3 * 0.30) + fi * 2.1) * 0.05;
		float spd = (0.018 + h3 * 0.036) * (1.0 + u_fire_glow * 2.4 - u_chronos_glow * 0.65);
		float by = fract(h2 - u_time * spd) * 2.0 - 1.0;
		vec2 dv = p - vec2(bx, by);
		float rad = (0.095 + h3 * 0.145) * rf_scale;
		float inv_r = 1.0 / max(rad * 0.72, 0.01);
		float nd2 = dot(dv, dv) * inv_r * inv_r;
		if (nd2 < 2.94) {
			float bf = max(0.0, 1.0 - nd2 * 0.34);
			float d = sqrt(dot(dv, dv));
			float disc = (bf * bf * bf) * (0.68 + 0.32 * smoothstep(rad * 0.45, rad * 0.88, d));
			float twink = 0.85 + 0.15 * sin(u_time * (2.4 + h3 * 3.8) + fi * 3.7);
			vec3 mcol = mix(vec3(1.0, 0.68, 0.30), vec3(0.42, 0.66, 0.96), step(0.58, h1));
			mcol = mix(mcol, vec3(1.0, 0.42, 0.08), u_fire_glow * 0.88);
			mcol = mix(mcol, vec3(0.42, 0.86, 1.0), u_chronos_glow * 0.88);
			bokeh += mcol * disc * twink * (0.18 + 0.24 * u_fire_glow + 0.18 * u_chronos_glow);
		}
	}
	if (u_gas_haze > 0.01) {
		bokeh = mix(bokeh, bokeh * vec3(0.75, 0.95, 0.35), u_gas_haze * 0.65);
	}
	if (u_stealth_conceal > 0.01) {
		bokeh = mix(bokeh, bokeh * vec3(0.32, 0.58, 1.05), u_stealth_conceal * 0.75);
	}

	// 5) Deep Caravaggio Vignette framing the portrait
	float vig = 1.0 - smoothstep(0.48, 1.38, r) * 0.52;
	ALBEDO = (col_core + bokeh) * vig;
	ALPHA = 1.0;
	}
}
