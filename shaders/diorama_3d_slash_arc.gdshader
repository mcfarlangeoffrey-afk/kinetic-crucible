shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — Pillar #4 3D Tapered Metallic/Elemental Blade Slash Ribbon Shader
// UV.x = 0..1 along curved crescent sweep (tail -> leading blade tip)
// UV.y = 0..1 across blade width (inner trailing edge -> razor outer cutting edge)

uniform vec3 slash_color : source_color = vec3(1.0, 0.82, 0.36);
uniform vec3 core_color : source_color = vec3(1.0, 0.98, 0.90);
uniform float progress : hint_range(0.0, 1.0) = 0.35;
uniform float hdr_boost : hint_range(0.5, 4.0) = 2.1;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	return fract(p * (p + p));
}

void fragment() {
	float u = UV.x;
	float v = UV.y;

	// Fast leading blade tip racing across u = 0..1 with swept razor-point skew (outer edge leads inner edge!)
	float head = clamp(progress * 2.35 + 0.18, 0.0, 1.25);
	float tail = clamp((progress - 0.24) * 1.54, 0.0, 1.08);
	float u_lead = u + (1.0 - v) * 0.19;
	float head_mask = 1.0 - smoothstep(head - 0.08, head + 0.02, u_lead);
	// Sharper jagged domain-warped ember erosion breaking up the trailing wake
	float erode_n = sin(u * 24.0 - progress * 26.0 + sin(v * 18.0 + u * 13.0) * 1.8) * 0.5 + 0.5;
	float erode_hi = abs(sin(u * 39.0 + v * 15.0 - progress * 19.0));
	float erode_mix = erode_n * 0.65 + erode_hi * 0.35;
	float tail_mask = smoothstep(tail - 0.12, tail + 0.26, u - (1.0 - erode_mix) * 0.24 * (1.0 - v));
	float arc_mask = head_mask * tail_mask;

	// Sleeker crescent silhouette tapered sharply at both blade tips
	float tip_taper = sin(clamp(u, 0.0, 1.0) * 3.14159);
	float width_mask = smoothstep(0.18, 0.48, v) * smoothstep(1.0, 0.88, v);

	// High-speed directional forged-steel & ember streaks + fine crackling spark flecks
	float streak1 = sin(v * 30.0 + u * 7.0 - progress * 16.0) * 0.5 + 0.5;
	float streak2 = sin(v * 58.0 - u * 12.0) * 0.5 + 0.5;
	float streaks = mix(0.45, 1.42, streak1 * 0.62 + streak2 * 0.38);
	float spark_env = smoothstep(0.48, 0.58, v) * (1.0 - smoothstep(0.84, 0.91, v));
	float spark_hit = smoothstep(0.90, 0.99, sin(u * 62.0 + progress * 18.0) * sin(v * 46.0 - u * 27.0)) * spark_env;

	// Deep crimson-iron trailing wake -> molten amber mid-band -> razor white-gold forged cutting edge
	float inner_wake = 1.0 - smoothstep(0.24, 0.52, v);
	float edge_hot = smoothstep(0.80, 0.94, v) * smoothstep(1.0, 0.92, v);
	float fade_out = 1.0 - smoothstep(0.64, 1.0, progress);

	float alpha = clamp((arc_mask * width_mask * (0.48 + 0.52 * tip_taper) * streaks + spark_hit * arc_mask * 0.90) * fade_out, 0.0, 1.0);
	vec3 wake_col = slash_color * vec3(0.42, 0.10, 0.04);
	vec3 mid_col = mix(wake_col, slash_color, smoothstep(0.36, 0.78, v));
	vec3 col = mix(mid_col, core_color, clamp(edge_hot * 0.96 + spark_hit * 0.88 + smoothstep(head - 0.18, head, u) * 0.36, 0.0, 1.0));
	col *= mix(1.0, 0.62, inner_wake * 0.68);

	// Hue-preserving AgX peak clamp <= 1.60 (sleek molten steel, zero pale blowout!)
	vec3 raw_c = col * hdr_boost;
	float peak_c = max(raw_c.r, max(raw_c.g, raw_c.b));
	ALBEDO = raw_c * min(1.0, 1.60 / max(peak_c, 0.0001));
	ALPHA = alpha * 0.92;
}
