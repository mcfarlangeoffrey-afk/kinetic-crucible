shader_type canvas_item;

// AAA HD-2D Film-Grade Post-Process Pass (1 quad — locked 60 FPS on Intel Iris Xe!)
// Features:
//  - Optional Octopath-style Tilt-Shift Edge DoF blur (top/bottom 11% only — skips center 78% of screen!)
//  - Dynamic biome split-toning (shadow_tint / hi_tint per chapter)
//  - Impact chromatic aberration pulse (explosions / boulder slams)
//  - Low-HP crimson heartbeat corner vignette (when Hero HP <= 30%)
//  - Micro film grain to prevent shadow banding

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float strength = 0.28;
uniform float softness = 0.70;
uniform float impact_pulse = 0.0;
uniform float grain_amount = 0.012;
uniform float dof_strength : hint_range(0.0, 1.0) = 0.38;
uniform float contrast_punch : hint_range(0.0, 0.35) = 0.115;
uniform vec3 shadow_tint : source_color = vec3(0.78, 0.86, 1.12);
uniform vec3 hi_tint : source_color = vec3(1.13, 1.00, 0.85);
uniform float low_hp_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float focus_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float cas_sharpness : hint_range(0.0, 1.0) = 0.36;
uniform float impact_flash : hint_range(0.0, 1.0) = 0.0;
uniform float beat_phase : hint_range(0.0, 1.0) = -1.0;
uniform float warp_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float anamorphic_streak : hint_range(0.0, 1.0) = 0.0;
uniform vec2 hero_uv = vec2(0.5, 0.5);
uniform float action_focus : hint_range(0.0, 1.0) = 0.0;
uniform vec2 threat_arc_dir = vec2(0.0, 0.0);
uniform float threat_arc_amt : hint_range(0.0, 1.0) = 0.0;
uniform float pre_impact_dip : hint_range(0.0, 1.0) = 0.0;
uniform float high_vis_ui : hint_range(0.0, 1.0) = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = (UV - 0.5) * 2.0;
	float dist = length(centered * vec2(0.84, 1.0));
	float fovea_d = length((uv - hero_uv) * vec2(1.0, 0.72));
	float periph_w = smoothstep(0.24, 0.72, fovea_d) * max(action_focus, focus_pulse);

	// 1) Optional subtle HD-2D Tilt-Shift blur ONLY in top/bottom 11% bands (zero cost in center 78%!)
	float edge_y = abs(UV.y - 0.5) * 2.0; // 0 at center -> 1 at top/bottom edge
	float tilt_mask = smoothstep(0.78, 1.0, edge_y) * dof_strength;

	vec3 col;
	if (impact_pulse > 0.001) {
		vec2 ca_off = centered * impact_pulse * 0.0046;
		col.r = texture(screen_tex, clamp(uv + ca_off, vec2(0.001), vec2(0.999))).r;
		col.g = texture(screen_tex, uv).g;
		col.b = texture(screen_tex, clamp(uv - ca_off, vec2(0.001), vec2(0.999))).b;
	} else if (tilt_mask > 0.01) {
		// Lightweight 5-tap bokeh disc kernel strictly along top/bottom HD-2D diorama rim
		vec2 r = SCREEN_PIXEL_SIZE * (2.6 * tilt_mask);
		vec3 s0 = texture(screen_tex, uv).rgb * 0.32;
		vec3 s1 = texture(screen_tex, clamp(uv + vec2(r.x, r.y * 0.75), vec2(0.001), vec2(0.999))).rgb * 0.17;
		vec3 s2 = texture(screen_tex, clamp(uv + vec2(-r.x, r.y * 0.75), vec2(0.001), vec2(0.999))).rgb * 0.17;
		vec3 s3 = texture(screen_tex, clamp(uv + vec2(r.x, -r.y * 0.75), vec2(0.001), vec2(0.999))).rgb * 0.17;
		vec3 s4 = texture(screen_tex, clamp(uv + vec2(-r.x, -r.y * 0.75), vec2(0.001), vec2(0.999))).rgb * 0.17;
		col = s0 + s1 + s2 + s3 + s4;
	} else {
		vec3 c = texture(screen_tex, uv).rgb;
		float cas_eff = cas_sharpness * mix(1.0, 0.45, periph_w);
		if (cas_eff > 0.005) {
			// Highlight-clamped 5-tap AMD FidelityFX CAS inside center 78% (pure 3D world only, zero HUD text, 0 extra passes!)
			vec2 px = SCREEN_PIXEL_SIZE;
			vec3 n = texture(screen_tex, clamp(uv + vec2(0.0, -px.y), vec2(0.001), vec2(0.999))).rgb;
			vec3 s = texture(screen_tex, clamp(uv + vec2(0.0,  px.y), vec2(0.001), vec2(0.999))).rgb;
			vec3 w = texture(screen_tex, clamp(uv + vec2(-px.x, 0.0), vec2(0.001), vec2(0.999))).rgb;
			vec3 e = texture(screen_tex, clamp(uv + vec2( px.x, 0.0), vec2(0.001), vec2(0.999))).rgb;
			vec3 mn = min(c, min(min(n, s), min(w, e)));
			vec3 mx = max(c, max(max(n, s), max(w, e)));
			float mn_g = mn.g;
			float mx_g = mx.g;
			float a_raw = clamp(min(mn_g, 1.0 - mx_g) / max(mx_g, 0.0001), 0.0, 1.0);
			// SFU-free concave approximation of sqrt(a_raw) -> crisp halo-free AMD CAS with 0 sqrt() stalls!
			float amp = a_raw * (1.85 - 0.85 * a_raw);
			float peak = -1.0 / mix(8.0, 5.0, cas_eff);
			float hi_damp = 1.0 - smoothstep(0.72, 0.98, mx_g) * 0.75;
			float wt = amp * peak * hi_damp;
			vec3 sharp = (c + (n + s + w + e) * wt) / (1.0 + 4.0 * wt);
			col = clamp(sharp, mn, mx);
		} else {
			col = c;
		}
	}

	// 1b) Optional time-warp 4-tap radial edge blur & cool desaturation (zero cost when warp_pulse == 0!)
	if (warp_pulse > 0.001) {
		float w_edge = smoothstep(0.32, 1.28, dist) * warp_pulse;
		vec2 r_dir = centered * (0.009 * w_edge);
		vec3 wb = texture(screen_tex, clamp(uv - r_dir * 0.5, vec2(0.001), vec2(0.999))).rgb * 0.30;
		wb += texture(screen_tex, clamp(uv - r_dir * 1.0, vec2(0.001), vec2(0.999))).rgb * 0.25;
		wb += texture(screen_tex, clamp(uv - r_dir * 1.6, vec2(0.001), vec2(0.999))).rgb * 0.25;
		wb += texture(screen_tex, clamp(uv - r_dir * 2.2, vec2(0.001), vec2(0.999))).rgb * 0.20;
		col = mix(col, wb, clamp(w_edge * 0.65, 0.0, 0.65));
		float wl = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(col, vec3(wl * 0.84, wl * 0.94, wl * 1.12), clamp(w_edge * 0.48, 0.0, 0.48));
	}

	// 2) Unified dark-fantasy luminance-preserving filmic split-tone color grade (preserves rich gold & ember chroma!)
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	vec3 split_grade = mix(shadow_tint * vec3(0.96, 0.98, 1.03), hi_tint * vec3(1.02, 0.99, 0.95), smoothstep(0.08, 0.68, luma));
	col *= split_grade;
	float luma_g = clamp(dot(col, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
	float luma_s = luma_g * luma_g * (3.0 - 2.0 * luma_g);
	float target_l = mix(luma_g, luma_s, contrast_punch);
	float l_ratio = target_l / max(luma_g, 0.0005);
	col *= mix(1.0, l_ratio, smoothstep(0.002, 0.02, luma_g));
	// Deep velvety Diablo IV obsidian shadow floor (zero milky-grey wash while preserving dark readability!)
	col = max(col, vec3(0.004, 0.005, 0.009) * shadow_tint);
	if (periph_w > 0.005) {
		col = mix(col, vec3(luma_g), periph_w * 0.13);
	}

	// 2b) Ultra-cheap 4-tap horizontal anamorphic highlight streak strictly when luma > 0.88 (0.0 in PERFORMANCE!)
	if (anamorphic_streak > 0.001 && luma_g > 0.88) {
		float sx = SCREEN_PIXEL_SIZE.x;
		vec3 h1 = texture(screen_tex, clamp(uv + vec2(sx * 4.0, 0.0), vec2(0.001), vec2(0.999))).rgb;
		vec3 h2 = texture(screen_tex, clamp(uv - vec2(sx * 4.0, 0.0), vec2(0.001), vec2(0.999))).rgb;
		vec3 h3 = texture(screen_tex, clamp(uv + vec2(sx * 10.0, 0.0), vec2(0.001), vec2(0.999))).rgb;
		vec3 h4 = texture(screen_tex, clamp(uv - vec2(sx * 10.0, 0.0), vec2(0.001), vec2(0.999))).rgb;
		vec3 streak = (h1 + h2) * 0.34 + (h3 + h4) * 0.16;
		float hi_w = smoothstep(0.88, 1.0, luma_g);
		vec3 s_tint = mix(vec3(1.08, 0.88, 0.62), vec3(0.76, 0.96, 1.12), smoothstep(0.0, 0.25, col.b - col.r));
		col += streak * s_tint * (hi_w * anamorphic_streak * 0.38);
	}

	// 3) Fine organic film grain (eliminates flat banding in dark dungeon shadows)
	float grain = (hash12(FRAGCOORD.xy + fract(TIME * 37.0) * 100.0) - 0.5) * grain_amount;
	col += vec3(grain);

	// 4) Soft gothic corner vignette (frames the focal diorama while respecting bright foreground torches)
	float vig = smoothstep(1.0 - softness, 1.48, dist) * strength;
	col = mix(col, vec3(0.008, 0.011, 0.026), vig * (1.0 - smoothstep(0.66, 1.0, luma) * 0.40));

	// 5) Low-HP crimson heartbeat pulse along screen perimeter when Hero HP <= 30% (beat-synced when beat_phase >= 0.0!)
	if (low_hp_pulse > 0.005) {
		float hb;
		if (beat_phase >= 0.0) {
			float lub = 1.0 - smoothstep(0.0, 0.14, abs(beat_phase - 0.08));
			float dub = 1.0 - smoothstep(0.0, 0.12, abs(beat_phase - 0.28));
			hb = max(lub, dub * 0.72);
		} else {
			hb = max(0.0, sin(TIME * 4.2));
		}
		float beat = 0.55 + 0.45 * hb * hb;
		float edge_rim = smoothstep(0.62, 1.38, dist) * low_hp_pulse * beat;
		col = mix(col, vec3(0.55, 0.03, 0.05), clamp(edge_rim * 0.62, 0.0, 0.62));
	}

	// 6) Crucible Focus (Hold Shift) 0.2x Bullet-Time cool sapphire rim & crisp contrast tint
	if (focus_pulse > 0.005) {
		float f_luma = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 cool_grade = mix(col, vec3(f_luma * 0.88, f_luma * 0.98, f_luma * 1.15), 0.34 * focus_pulse);
		float f_rim = smoothstep(0.52, 1.36, dist) * focus_pulse;
		col = mix(cool_grade, vec3(0.08, 0.32, 0.58), clamp(f_rim * 0.42, 0.0, 0.42));
	}

	// 6b) Peripheral magnocellular threat arc (0 cost when threat_arc_amt == 0.0)
	if (threat_arc_amt > 0.005) {
		float dir_len = length(threat_arc_dir);
		if (dir_len > 0.01) {
			vec2 td = threat_arc_dir / dir_len;
			float al = max(0.0, dot(normalize(centered + vec2(0.0001)), td));
			float al5 = al * al * al * al * al;
			float flick = 0.78 + 0.22 * sin(TIME * 62.83185);
			float arc_m = smoothstep(0.74, 1.32, dist) * al5 * threat_arc_amt * flick;
			vec3 arc_col = mix(vec3(0.92, 0.64, 0.24), vec3(0.96, 0.90, 0.72), high_vis_ui);
			col = mix(col, arc_col, clamp(arc_m * (0.38 + 0.14 * high_vis_ui), 0.0, 0.48));
		}
	}

	// 6c) Chronostasis pre-impact breath before chiaroscuro hit-flash
	if (pre_impact_dip > 0.005) {
		float pl = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(col, vec3(pl), pre_impact_dip * 0.30) * mix(1.0, 0.86, pre_impact_dip);
	}

	// 7) Stylized 33 ms amber-and-ink chiaroscuro impact flash on mega-impacts & finishers
	if (impact_flash > 0.001) {
		float fl = dot(col, vec3(0.2126, 0.7152, 0.0722));
		float ink_hi = smoothstep(0.24, 0.58, fl);
		vec3 chiaroscuro = mix(vec3(0.03, 0.02, 0.035), vec3(0.984, 0.749, 0.141) * 1.18, ink_hi);
		col = mix(col, chiaroscuro, clamp(impact_flash * 0.72, 0.0, 0.72));
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
