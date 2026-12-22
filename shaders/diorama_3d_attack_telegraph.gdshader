shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — Diegetic Ground-Projected Combat Telegraph Shader
// Strictly 0 discard, 0 pow()/exp() (Intel Iris Xe Forward+ safe!), AgX peak-clamped <= 1.45.
// Works seamlessly on disc, wedge, bash-cone (v_local_pos.xz) and brute charge lane (UV).

uniform vec3 primary_col : source_color = vec3(0.95, 0.10, 0.03);
uniform vec3 core_col : source_color = vec3(1.0, 0.42, 0.10);
uniform float urgency : hint_range(0.0, 1.0) = 0.5;
uniform float is_rim : hint_range(0.0, 1.0) = 0.0;
uniform float is_lane : hint_range(0.0, 1.0) = 0.0;
uniform float high_vis : hint_range(0.0, 1.0) = 0.0;
uniform float snap : hint_range(0.0, 1.0) = 0.0;
uniform float opacity_mult : hint_range(0.0, 1.5) = 1.0;

varying vec3 v_local_pos;
varying vec3 v_world_pos;
varying vec4 v_vcol;

void vertex() {
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_vcol = COLOR;
}

void fragment() {
	float u_loom = urgency * urgency;
	float hv = clamp(high_vis, 0.0, 1.0);
	float pulse = 0.88 + 0.14 * sin(TIME * mix(7.5, 24.0, u_loom));
	float sn = clamp(snap, 0.0, 1.0);

	// Sharp angular volcanic/crystalline ridged fissures (two rotated crossed lattices, zero pow/exp!)
	vec2 w = v_world_pos.xz;
	vec2 wr1 = vec2(w.x * 0.866 - w.y * 0.500, w.x * 0.500 + w.y * 0.866);
	vec2 wr2 = vec2(w.x * 0.616 + w.y * 0.788, -w.x * 0.788 + w.y * 0.616);
	float jag1 = abs(fract(wr1.y * 0.95) - 0.5) * 0.55;
	float jag2 = abs(fract(wr2.x * 1.15) - 0.5) * 0.50;
	float a1 = 1.0 - abs(sin((wr1.x + jag1) * 2.15 + TIME * 0.35));
	float a2 = 1.0 - abs(sin((wr2.y - jag2) * 2.65 - TIME * 0.28));
	float b1 = 1.0 - abs(sin((wr1.y - jag2 * 0.8) * 3.40 + 1.1));
	float b2 = 1.0 - abs(sin((wr2.x + jag1 * 0.9) * 3.95 + 2.3));
	// Square twice for crisp hairline magma fractures (SFU-free!)
	a1 *= a1; a1 *= a1;
	a2 *= a2; a2 *= a2;
	b1 *= b1; b1 *= b1;
	b2 *= b2; b2 *= b2;
	float major_fiss = max(a1 * a1, a2 * a2);
	float minor_fiss = max(b1, b2) * 0.42;
	float cracks = clamp(smoothstep(0.42, 0.92, major_fiss) * 0.88 + smoothstep(0.68, 0.96, minor_fiss) * 0.42, 0.0, 1.0);
	float fine_v = 0.5 + 0.5 * sin(w.x * 6.4 - w.y * 5.3 + TIME * 1.6);

	float r = length(v_local_pos.xz);
	float ang = atan(v_local_pos.x, v_local_pos.z);

	vec3 col = primary_col;
	float alpha = 0.0;

	if (is_lane > 0.5) {
		// Brute Charge corridor ribbon: crisp side rails + marching ember chevrons
		float cx = abs(UV.x - 0.5) * 2.0;
		float rails = smoothstep(0.80, 0.95, cx) * (0.70 + 0.30 * smoothstep(0.25, 0.80, abs(sin(UV.y * 28.0 - TIME * 7.5))));
		float chev_spd = mix(1.5, 4.0, u_loom);
		float chev_p = fract(UV.y * 5.5 - TIME * chev_spd + cx * 0.68);
		float chev = smoothstep(0.24, 0.42, chev_p) * (1.0 - smoothstep(0.50, 0.72, chev_p)) * (1.0 - smoothstep(0.58, 0.94, cx));
		float center_haze = (1.0 - smoothstep(0.0, 0.92, cx)) * (0.04 + cracks * 0.16 + 0.03 * fine_v);
		float end_fade = smoothstep(0.0, 0.07, UV.y) * smoothstep(1.0, 0.91, UV.y);
		float energy = (rails * 0.78 + chev * (0.50 + 0.28 * u_loom) + center_haze) * end_fade;
		float core_mix = clamp(rails * 0.45 + chev * 0.48 + sn * 0.24 + hv * 0.12, 0.0, 1.0);
		col = mix(primary_col, core_col, core_mix) * (0.98 + 0.34 * u_loom + 0.20 * sn + 0.28 * hv);
		alpha = energy * mix(0.28, 0.56, u_loom) * pulse * (1.0 + 0.35 * hv);
	} else if (is_rim > 0.5) {
		// Sleek double-etched glowing forge-rune perimeter border with segmented tick marks
		float inner_line = smoothstep(0.962, 0.948, r);
		float outer_halo = smoothstep(0.955, 0.980, r) * (1.0 - smoothstep(0.984, 1.005, r));
		float tick_seg = 0.55 + 0.45 * smoothstep(0.28, 0.76, abs(sin(ang * 16.0 + TIME * 1.8)));
		float micro_tick = smoothstep(0.84, 0.97, abs(sin(ang * 32.0)));
		float edge_fade = clamp(v_vcol.a, 0.35, 1.0);
		float rim_shape = clamp(inner_line * (0.85 + 0.25 * micro_tick) + outer_halo * (0.48 + 0.52 * tick_seg) + 0.38 * tick_seg, 0.0, 1.0);
		float rim_hot = rim_shape * (0.78 + 0.22 * fine_v) * edge_fade;
		col = mix(primary_col, core_col, clamp(inner_line * 0.52 + 0.16 * u_loom + 0.22 * sn + 0.20 * hv, 0.0, 1.0)) * (1.02 + 0.38 * u_loom + 0.26 * sn + 0.30 * hv);
		alpha = rim_hot * mix(0.46, 0.74, u_loom) * pulse * (1.0 + 0.28 * hv);
	} else {
		// Full-radius ground-projected fill: razor advancing charge-wave + trailing fissures + seamless rim halo
		float front_r = mix(0.18, 0.97, urgency);
		float charge_wave = smoothstep(0.075, 0.0, abs(r - front_r)) * (0.78 + 0.22 * fine_v);
		float behind_wave = smoothstep(front_r + 0.02, front_r - 0.30, r) * (1.0 - smoothstep(front_r, front_r + 0.03, r));
		float rim_halo = smoothstep(0.86, 0.99, r) * 0.26;
		float base_fill = mix(0.035, 0.085, u_loom) * clamp(v_vcol.a, 0.35, 1.0);
		float crack_vis = cracks * (mix(0.12, 0.26, u_loom) + behind_wave * 0.18 + hv * 0.16);
		float interior = base_fill * (0.48 + 0.52 * behind_wave) + crack_vis + rim_halo * (0.65 + 0.35 * fine_v);
		float energy = interior + charge_wave * (0.68 + 0.22 * u_loom);
		float hot_mix = clamp(charge_wave * 0.72 + cracks * (0.28 * u_loom + 0.22 * behind_wave) + sn * 0.22 + hv * 0.14, 0.0, 1.0);
		col = mix(primary_col, core_col, hot_mix) * (0.94 + 0.36 * u_loom + 0.24 * sn + 0.30 * hv);
		alpha = energy * mix(0.38, 0.70, u_loom) * pulse * (1.0 + 0.35 * hv);
	}

	// Hue-preserving AgX clamp keeps telegraphs crisp crimson/amber with zero peach blowout (bw98 <= 0.05%)
	vec3 raw_c = col;
	float peak_c = max(raw_c.r, max(raw_c.g, raw_c.b));
	ALBEDO = raw_c * min(1.0, 1.45 / max(peak_c, 0.0001));
	ALPHA = clamp(alpha * opacity_mult, 0.0, 0.88);
}
