shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled;

// Ultra-soft radial atmospheric fire/battle-haze glow for the far painted vista bridge.
// Zero hard edges — purely suggests distant clashes, torch-walls, and siege blasts through cavern mist.

uniform vec3 glow_color : source_color = vec3(1.0, 0.44, 0.12);
uniform float intensity : hint_range(0.0, 3.0) = 0.55;
uniform float phase_seed = 0.0;
uniform float flicker_speed = 3.2;
uniform bool use_instance_data = false;

varying vec3 v_glow_col;
varying vec3 v_glow_params;

void vertex() {
	v_glow_col = use_instance_data ? COLOR.rgb : glow_color;
	v_glow_params = use_instance_data ? INSTANCE_CUSTOM.rgb : vec3(intensity, phase_seed, flicker_speed);
}

void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float r2 = dot(p, p);
	float falloff = exp(-r2 * 4.2) * smoothstep(1.0, 0.25, sqrt(r2));
	// Gentle organic smoke-modulated flicker
	float p_seed = v_glow_params.y;
	float f_spd = v_glow_params.z;
	float sm = 0.78 + 0.22 * sin(TIME * f_spd + p_seed + p.x * 3.5) * cos(TIME * (f_spd * 0.63) - p.y * 2.8 + p_seed * 1.7);
	float a = clamp(falloff * v_glow_params.x * sm, 0.0, 0.95);
	ALBEDO = v_glow_col * a;
	ALPHA = a;
}
