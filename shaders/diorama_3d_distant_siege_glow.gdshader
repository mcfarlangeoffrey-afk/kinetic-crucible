shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled;

// Ultra-soft radial atmospheric fire/battle-haze glow for the far painted vista bridge.
// Zero hard edges — purely suggests distant clashes, torch-walls, and siege blasts through cavern mist.

uniform vec3 glow_color : source_color = vec3(1.0, 0.44, 0.12);
uniform float intensity : hint_range(0.0, 3.0) = 0.55;
uniform float phase_seed = 0.0;
uniform float flicker_speed = 3.2;

void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float r2 = dot(p, p);
	float falloff = exp(-r2 * 4.2) * smoothstep(1.0, 0.25, sqrt(r2));
	// Gentle organic smoke-modulated flicker
	float sm = 0.78 + 0.22 * sin(TIME * flicker_speed + phase_seed + p.x * 3.5) * cos(TIME * (flicker_speed * 0.63) - p.y * 2.8 + phase_seed * 1.7);
	float a = clamp(falloff * intensity * sm, 0.0, 0.95);
	ALBEDO = glow_color * a;
	ALPHA = a;
}
