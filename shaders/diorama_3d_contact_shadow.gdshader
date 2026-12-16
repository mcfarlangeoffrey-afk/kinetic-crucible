shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — Soft Gaussian Radial Contact Shadow Decal (replaces flat grey CylinderMesh!)
uniform vec3 shadow_color : source_color = vec3(0.004, 0.006, 0.014);
uniform float shadow_opacity : hint_range(0.0, 1.0) = 0.88;
uniform float softness : hint_range(1.5, 8.0) = 2.65;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r2 = dot(p, p);
	if (r2 >= 1.0) {
		discard;
	}
	// Grounded dark contact core right under boots + velvety penumbra fading cleanly to zero before quad edge
	float gauss = exp(-r2 * softness);
	float edge_fade = 1.0 - smoothstep(0.58, 1.0, sqrt(r2));
	float a = gauss * edge_fade * shadow_opacity;
	if (a < 0.004) {
		discard;
	}
	ALBEDO = shadow_color;
	ALPHA = a;
}
