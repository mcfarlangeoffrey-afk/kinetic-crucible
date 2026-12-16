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
	float tail = clamp((progress - 0.28) * 1.48, 0.0, 1.08);
	float u_lead = u + (1.0 - v) * 0.16;
	float head_mask = 1.0 - smoothstep(head - 0.10, head + 0.02, u_lead);
	float tail_mask = smoothstep(tail - 0.18, tail + 0.22, u);
	float arc_mask = head_mask * tail_mask;

	// Taper width smoothly at both ends of crescent so blade arc has razor-pointed tips
	float tip_taper = sin(clamp(u, 0.0, 1.0) * 3.14159);
	float width_mask = smoothstep(0.02, 0.32, v) * smoothstep(1.0, 0.88, v);

	// High-speed directional steel/plasma streaks along the sweep direction
	float streak1 = sin(v * 26.0 + u * 6.0 - progress * 14.0) * 0.5 + 0.5;
	float streak2 = sin(v * 50.0 - u * 10.0) * 0.5 + 0.5;
	float streaks = mix(0.62, 1.32, streak1 * 0.65 + streak2 * 0.35);

	// Razor white-hot outer cutting edge (v near 0.74..0.95)
	float edge_hot = smoothstep(0.62, 0.90, v) * smoothstep(1.0, 0.90, v);
	float fade_out = 1.0 - smoothstep(0.66, 1.0, progress);

	float alpha = clamp(arc_mask * width_mask * (0.55 + 0.45 * tip_taper) * streaks * fade_out, 0.0, 1.0);
	vec3 col = mix(slash_color, core_color, clamp(edge_hot * 0.90 + smoothstep(head - 0.25, head, u) * 0.45, 0.0, 1.0));

	ALBEDO = col * hdr_boost;
	ALPHA = alpha * 0.95;
}
