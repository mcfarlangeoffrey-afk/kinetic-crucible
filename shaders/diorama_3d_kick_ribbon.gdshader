shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — Pillar #4 Animated Directional Force-Chevron Kick Trajectory Ribbon
// Replaces flat solid BoxMesh kick beam with pulsing scrolling force arrows!
// UV.x = 0..1 across ribbon width, UV.y = 0..1 along kick trajectory (origin -> impact)

uniform vec3 ribbon_color : source_color = vec3(1.0, 0.78, 0.26);
uniform float ribbon_len : hint_range(0.5, 16.0) = 4.0;
uniform float scroll_speed : hint_range(0.5, 8.0) = 3.2;
uniform float alpha_mult : hint_range(0.0, 1.5) = 0.88;

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0; // 0 center -> 1 side edge
	// Godot QuadMesh has UV.y = 0 at local +Y (target b3) and UV.y = 1 at local -Y (origin a3)
	float fwd = 1.0 - UV.y;

	// Soft luminous side rails + tapered origin/end blend
	float end_fade = smoothstep(0.0, 0.12, fwd) * smoothstep(1.0, 0.86, fwd);
	float body_glow = (1.0 - smoothstep(0.18, 0.92, x)) * 0.34;
	float edge_rail = smoothstep(0.70, 0.86, x) * (1.0 - smoothstep(0.88, 1.0, x)) * 0.55;

	// Forward-marching chevron force arrows pointing & scrolling along +fwd (origin -> knockback target!)
	float chev_coord = fract(fwd * max(1.5, ribbon_len * 0.95) - TIME * scroll_speed + x * 0.46);
	float chev = smoothstep(0.12, 0.30, chev_coord) * (1.0 - smoothstep(0.36, 0.56, chev_coord));
	chev *= (1.0 - smoothstep(0.68, 0.94, x));

	float energy = (body_glow + edge_rail + chev * 0.95) * end_fade;
	vec3 col = mix(ribbon_color, vec3(1.0, 0.97, 0.86), clamp(chev * 0.65, 0.0, 1.0));

	ALBEDO = col * 1.65;
	ALPHA = clamp(energy * alpha_mult, 0.0, 0.95);
}
