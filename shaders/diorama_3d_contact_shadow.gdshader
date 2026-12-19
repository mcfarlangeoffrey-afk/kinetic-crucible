shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible v2.2 — Dual-Lobe Radial Contact Shadow Decal (zero cutout)
// Tight crisp dark contact core bolted under boots/props + velvety wider ambient halo
// so characters and props ground firmly onto wet flagstones and glossy oil slicks.
uniform vec3 shadow_color : source_color = vec3(0.004, 0.006, 0.014);
uniform float shadow_opacity : hint_range(0.0, 1.0) = 0.88;
uniform float softness : hint_range(1.5, 8.0) = 2.65;
uniform float core_strength : hint_range(0.0, 1.0) = 0.58;
uniform float core_sharpness : hint_range(4.0, 16.0) = 9.2;
uniform float halo_strength : hint_range(0.0, 0.8) = 0.34;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r2 = dot(p, p);
	float r = sqrt(min(r2, 1.0));
	float edge_fade = (1.0 - smoothstep(0.56, 0.99, r)) * step(r2, 1.0);

	// Tight crisp contact core + caller-tuned Gaussian body + wide velvety ambient penumbra halo
	float core = exp(-r2 * max(core_sharpness, softness * 2.2));
	float body = exp(-r2 * softness);
	float halo_u = 1.0 - smoothstep(0.0, 0.98, r);
	float halo = halo_u * halo_u * halo_strength;

	float base_occ = clamp(body * 0.72 + halo, 0.0, 1.0);
	float combined = 1.0 - (1.0 - base_occ) * (1.0 - core * core_strength);
	float a = clamp(combined * edge_fade * min(shadow_opacity * 1.06, 0.96), 0.0, 0.96);

	ALBEDO = mix(shadow_color, shadow_color * 0.35, core * 0.75);
	ALPHA = a;
}
