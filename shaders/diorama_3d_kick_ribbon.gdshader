shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — Pillar #4 Animated Directional Force-Chevron Kick Trajectory Ribbon
// Sleek, feathered, etched forged-brass / spectral-cyan directional telegraph (never neon tape).
// UV.x = 0..1 across ribbon width, UV.y = 0..1 along kick trajectory (origin -> impact)

uniform vec3 ribbon_color : source_color = vec3(1.0, 0.78, 0.26);
uniform float ribbon_len : hint_range(0.5, 16.0) = 4.0;
uniform float scroll_speed : hint_range(0.5, 8.0) = 3.2;
uniform float alpha_mult : hint_range(0.0, 1.5) = 0.72;

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0; // 0 center -> 1 side edge
	// Godot QuadMesh has UV.y = 0 at local +Y (target b3) and UV.y = 1 at local -Y (origin a3)
	float fwd = 1.0 - UV.y;

	// Smooth origin/tip feathering with subtle tapered blade silhouette
	float origin_fade = smoothstep(0.0, 0.20, fwd);
	float tip_fade = smoothstep(1.0, 0.78, fwd);
	float end_fade = origin_fade * tip_fade;

	float half_w = mix(0.76, 1.0, smoothstep(0.0, 0.24, fwd)) * mix(0.84, 1.0, smoothstep(1.0, 0.84, fwd));
	float xt = x / max(0.001, half_w);
	float side_fade = 1.0 - smoothstep(0.92, 1.02, xt);

	// Soft translucent etched interior + faint engraved centerline spine
	float body_glow = (1.0 - smoothstep(0.06, 0.88, xt)) * 0.16;
	float spine_pulse = 0.65 + 0.35 * sin(fwd * max(2.0, ribbon_len * 3.0) - TIME * scroll_speed * 2.0);
	float spine = (1.0 - smoothstep(0.0, 0.055, xt)) * 0.075 * spine_pulse;

	// Crisp hairline twin side rails with delicate engraved dash cadence
	float rail_band = smoothstep(0.80, 0.87, xt) * (1.0 - smoothstep(0.89, 0.96, xt));
	float rail_dash = 0.74 + 0.26 * smoothstep(-0.20, 0.40, sin(fwd * max(3.0, ribbon_len * 5.2) - TIME * scroll_speed * 0.5));
	float edge_rail = rail_band * rail_dash * 0.34;

	// Sharper, thinner, tapered forward-marching chevrons pointing & scrolling along +fwd
	float freq = max(1.6, ribbon_len * 1.05);
	float chev_coord = fract(fwd * freq - TIME * scroll_speed + xt * 0.54);
	float wing_taper = mix(1.0, 0.56, smoothstep(0.14, 0.82, xt));
	float lead_hw = 0.042 * wing_taper;
	float tail_hw = 0.110 * wing_taper;
	float chev_core = smoothstep(0.42 - tail_hw, 0.42 - lead_hw * 0.35, chev_coord)
		* (1.0 - smoothstep(0.42, 0.42 + lead_hw, chev_coord));
	float chev_wake = smoothstep(0.22, 0.36, chev_coord)
		* (1.0 - smoothstep(0.38, 0.42, chev_coord)) * 0.22;
	float chev_mask = 1.0 - smoothstep(0.56, 0.85, xt);
	float chev = (chev_core + chev_wake) * chev_mask;

	// Gentle forward momentum ramp toward the impact point
	float fwd_grad = mix(0.78, 1.12, smoothstep(0.0, 0.84, fwd));
	float energy = (body_glow + spine + edge_rail + chev * 0.88) * side_fade * end_fade * fwd_grad;

	// Warm ivory highlight for forged-brass/gold ribbons, crisp ice-cyan highlight for spectral-cyan
	vec3 hi_col = mix(vec3(0.84, 0.96, 1.0), vec3(1.0, 0.94, 0.78), clamp(ribbon_color.r - ribbon_color.b + 0.5, 0.0, 1.0));
	float hot = clamp(chev_core * 0.52 + edge_rail * 0.30, 0.0, 0.72);
	vec3 col = mix(ribbon_color, hi_col, hot);
	col *= mix(0.78, 1.0, clamp(chev_core + edge_rail * 1.4, 0.0, 1.0));

	ALBEDO = col * 1.15;
	ALPHA = clamp(energy * alpha_mult, 0.0, 0.78);
}
