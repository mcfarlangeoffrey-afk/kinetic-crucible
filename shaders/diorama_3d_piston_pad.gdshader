shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — Diegetic FORGE_PISTON Industrial Impact-Die Target & Telegraph Pad
// Replaces flat cream-yellow pre-slam squares with a crisp octagonal/circular scorched-iron
// reticle, 4 riveted cardinal hazard ticks, inward amber warning chevrons, shrinking inner
// slam ring, and concentric engraved rune ring. Zero screen/depth texture copies; HDR <= 1.45.

uniform float warn_t : hint_range(0.0, 1.0) = 0.0; // 0=idle dark reticle, 0..0.85=rising amber, 0.85..1.0=molten lock flash
uniform float slam_flash : hint_range(0.0, 1.0) = 0.0; // 1->0 expanding molten impact ring & flash on slam
uniform vec2 map_size_3d = vec2(100.0, 64.0);
uniform sampler2D fov_tex : hint_default_white, filter_linear, repeat_disable;
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;

float sd_octagon(vec2 p, float r) {
	vec2 q = abs(p);
	return max(max(q.x, q.y), (q.x + q.y) * 0.70710678) - r;
}

float sd_box(vec2 p, vec2 b) {
	vec2 d = abs(p) - b;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float aa = max(length(fwidth(p)) * 0.75, 0.012);
	// Soft feathered radial edge — strictly alpha=0.0 before quad borders (zero harsh square!)
	float outer_fade = 1.0 - smoothstep(0.84, 0.985, r);
	if (outer_fade <= 0.001) {
		ALBEDO = vec3(0.0);
		ALPHA = 0.0;
	} else {
		// FOV / Blueprint visibility (hint_default_white -> exact no-op when fov_tex is unbound)
		vec2 fov_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
		vec3 fov = textureLod(fov_tex, fov_uv, 0.0).rgb;
		float vis = max(fov.r, pan_reveal);
		float expl = max(fov.g, vis);
		float vis_mult = mix(0.0, mix(0.30, 1.0, smoothstep(0.05, 0.60, vis)), smoothstep(0.02, 0.42, expl));

		float wt = clamp(warn_t, 0.0, 1.0);
		float sf = clamp(slam_flash, 0.0, 1.0);
		float w_ramp = clamp(wt * 1.1764706, 0.0, 1.0); // wt / 0.85
		float w_peak = smoothstep(0.85, 1.0, wt);
		float w_active = max(w_ramp, sf);

		float ang = atan(p.y, p.x);

		// 1. Dark scorched-iron octagonal die rim + subtle interior/outer scorch vignette (keeps anvil plate readable)
		float d_oct = sd_octagon(p, 0.76);
		float oct_rim = 1.0 - smoothstep(0.032 - aa, 0.044 + aa, abs(d_oct));
		float oct_bevel = 1.0 - smoothstep(0.008, 0.020 + aa, abs(d_oct + 0.022));
		float oct_inside = 1.0 - smoothstep(-0.01, 0.05, d_oct);
		float oct_halo = (1.0 - smoothstep(0.02, 0.13, d_oct)) * smoothstep(-0.02, 0.03, d_oct);
		float scorch_fill = oct_inside * (0.28 + 0.72 * smoothstep(0.10, 0.74, r)) + oct_halo * 0.45;

		// 2. Fold all 4 cardinal axes onto +X for riveted hazard ticks & inward warning chevrons
		vec2 ap = abs(p);
		vec2 tp = (ap.x >= ap.y) ? ap : ap.yx;
		float d_tick = sd_box(tp - vec2(0.71, 0.0), vec2(0.105, 0.056));
		float tick_bar = 1.0 - smoothstep(0.0, aa, d_tick);
		float tick_slot = 1.0 - smoothstep(0.0, aa, sd_box(tp - vec2(0.68, 0.0), vec2(0.062, 0.020)));

		// 4 cardinal rivets (on tick outer lugs) + 4 diagonal corner rivets
		float d_riv_c = length(tp - vec2(0.775, 0.0));
		float d_riv_d = length(ap - vec2(0.535, 0.535));
		float rivets = 1.0 - smoothstep(0.026 - aa * 0.5, 0.036 + aa * 0.5, min(d_riv_c, d_riv_d));

		// 3. Concentric engraved circular rune ring (12 notched foundry segments; constant TIME coeff avoids phase-scrub jitter)
		float d_rune_r = abs(r - 0.56);
		float rune_groove = 1.0 - smoothstep(0.034 - aa, 0.048 + aa, d_rune_r);
		float rune_seg_a = smoothstep(0.10, 0.36, sin(ang * 12.0 + TIME * 0.45 + w_ramp * 1.8) * 0.5 + 0.5);
		float rune_seg_b = smoothstep(0.18, 0.42, abs(sin(ang * 2.0))); // clean gap around the 4 cardinal ticks
		float rune_glow = (1.0 - smoothstep(0.014 - aa * 0.5, 0.028 + aa, d_rune_r)) * (0.30 + 0.70 * rune_seg_a) * (0.25 + 0.75 * rune_seg_b);

		// 4. Inward-pointing, seamlessly marching amber warning chevrons on each cardinal axis (active as warn_t rises)
		float chev_w_mask = (1.0 - smoothstep(0.105, 0.138 + aa, tp.y)) * smoothstep(0.16, 0.25, tp.x) * (1.0 - smoothstep(0.45, 0.54, tp.x));
		float chev_slide = fract(TIME * 1.9 + w_ramp * 2.2) * 0.18;
		float chev_coord = tp.x - tp.y * 0.88 + chev_slide;
		float chev_1 = 1.0 - smoothstep(0.012, 0.026 + aa, abs(chev_coord - 0.32));
		float chev_2 = 1.0 - smoothstep(0.012, 0.026 + aa, abs(chev_coord - 0.50));
		float chev_3 = 1.0 - smoothstep(0.012, 0.026 + aa, abs(chev_coord - 0.68));
		float chevrons = max(max(chev_1, chev_2), chev_3) * chev_w_mask * smoothstep(0.02, 0.22, w_ramp);

		// 5. Shrinking inner slam-countdown ring (0.60 -> 0.14 over warn_t 0..0.85) + tight lock pulse at 0.85..1.0
		float r_slam = mix(0.60, 0.14, w_ramp) + w_peak * 0.045 * sin(w_peak * 3.14159265);
		float slam_w = mix(0.020, 0.036, max(w_ramp, w_peak));
		float inner_ring = (1.0 - smoothstep(slam_w - aa, slam_w + aa, abs(r - r_slam))) * smoothstep(0.01, 0.12, wt);
		float inner_halo = (1.0 - smoothstep(0.0, 0.14, r - r_slam)) * smoothstep(r_slam - 0.16, r_slam, r) * 0.22 * w_ramp;

		// Faint stamped center diamond/crosshair target (grounds the idle reticle)
		float d_center = abs(p.x) + abs(p.y);
		float center_ring = 1.0 - smoothstep(0.014, 0.026 + aa, abs(d_center - 0.14));
		float center_core = 1.0 - smoothstep(0.02, 0.11, d_center);

		// 6. Expanding molten shockwave ring on slam impact (slam_flash decays 1.0 -> 0.0)
		float r_shock = mix(0.16, 0.86, 1.0 - sf);
		float shock_ring = (1.0 - smoothstep(0.018, 0.075 + aa, abs(r - r_shock))) * sf;
		float shock_core = (1.0 - smoothstep(0.05, 0.56, r)) * sf * sf;

		// Palette: dark scorched-iron idle -> deep amber ramp -> fiery molten-orange flash (AgX-tuned, HDR <= 1.45, 0% blown white!)
		vec3 iron_dark = vec3(0.038, 0.032, 0.029);
		vec3 iron_rim = vec3(0.088, 0.072, 0.060);
		vec3 rivet_col = vec3(0.20, 0.145, 0.088);
		vec3 ember_dim = vec3(0.76, 0.13, 0.010);
		vec3 amber_hot = vec3(1.28, 0.29, 0.018);
		vec3 molten_flash = vec3(1.45, 0.44, 0.030);

		float pulse = 0.88 + 0.12 * sin(TIME * 11.0 + w_ramp * 8.0);
		float flash_k = clamp(max(w_peak, sf), 0.0, 1.0);
		vec3 glow_col = mix(ember_dim, amber_hot, smoothstep(0.0, 0.85, w_ramp));
		glow_col = mix(glow_col, molten_flash, flash_k);

		// Base dark scorched-iron metallic pad layer
		vec3 base_col = iron_dark;
		base_col = mix(base_col, iron_rim, clamp(oct_rim * 0.85 + tick_bar * 0.90 + center_ring * 0.45, 0.0, 1.0));
		base_col = mix(base_col, rivet_col, rivets * 0.90);
		float base_alpha = clamp(
			scorch_fill * mix(0.16, 0.40, w_active)
			+ oct_rim * mix(0.42, 0.78, w_active)
			+ tick_bar * mix(0.48, 0.82, w_active)
			+ rune_groove * mix(0.26, 0.62, w_active)
			+ center_ring * mix(0.28, 0.62, w_active)
			+ rivets * mix(0.50, 0.84, w_active),
			0.0, 0.84
		);

		// Glowing telegraph/impact energy mask
		float idle_ember = (rune_glow * 0.09 + tick_slot * 0.10 + center_ring * 0.06) * (1.0 - w_active);
		float warn_energy = (
			rune_glow * (0.28 + 0.72 * w_ramp)
			+ oct_bevel * (0.22 + 0.68 * w_ramp)
			+ tick_slot * (0.35 + 0.65 * w_ramp)
			+ chevrons * 0.92
			+ inner_ring * (0.65 + 0.55 * w_peak)
			+ inner_halo
			+ center_core * (0.18 * w_ramp + 0.95 * w_peak)
		) * w_ramp * pulse;
		float peak_flood = oct_inside * (0.12 + 0.34 * oct_rim + 0.22 * (1.0 - smoothstep(0.0, 0.56, r))) * w_peak;
		float impact_energy = (shock_ring * 1.15 + shock_core * 0.72 + rune_glow * sf * 0.65 + (oct_bevel + tick_slot) * sf * 0.48);

		float glow_w = clamp(idle_ember + warn_energy + peak_flood + impact_energy, 0.0, 1.0);
		// Keep emissive glow strictly gated inside live/explored FOV
		vec3 col = mix(base_col, glow_col * (0.88 + 0.18 * flash_k), glow_w) * vis_mult;
		// Strict HDR ceiling <= 1.45 with saturated fiery ratio so AgX stays rich molten-orange (0% blown white)
		col = clamp(col, vec3(0.0), vec3(1.45, 0.58, 0.06));

		float alpha = clamp(max(base_alpha, glow_w * 0.92) * outer_fade * vis_mult, 0.0, 0.94);
		ALBEDO = col;
		ALPHA = alpha;
	}
}
