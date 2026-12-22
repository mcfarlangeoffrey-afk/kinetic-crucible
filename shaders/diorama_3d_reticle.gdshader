shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — Diegetic Engraved Brass & Arcane Ground Reticle (replaces stark white torus!)
uniform vec3 reticle_color : source_color = vec3(0.96, 0.74, 0.34);
uniform float reticle_alpha : hint_range(0.0, 1.0) = 0.78;
uniform float spin_speed : hint_range(-4.0, 4.0) = 0.75;
uniform float pulse_amp : hint_range(0.0, 0.3) = 0.10;
uniform bool use_instance_data = false;

varying vec4 v_ret_col_a;
varying vec2 v_ret_anim;

void vertex() {
	v_ret_col_a = use_instance_data ? COLOR : vec4(reticle_color, reticle_alpha);
	v_ret_anim = use_instance_data ? INSTANCE_CUSTOM.rg : vec2(spin_speed, pulse_amp);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r >= 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);
	float s_spd = v_ret_anim.x;
	float pulse = 1.0 + sin(TIME * 4.5) * v_ret_anim.y;

	// 1. Delicate outer engraved compass ring with 4 notched cardinal breaks
	float r_outer = 0.78;
	float outer_band = exp(-pow((r - r_outer) / 0.042, 2.0));
	float notch_rot = ang + TIME * s_spd;
	float arc_mask = smoothstep(0.14, 0.34, abs(sin(notch_rot * 2.0)));
	float outer_ring = outer_band * (0.28 + 0.72 * arc_mask);

	// 2. Subtle cardinal diamond tick marks pointing inward
	float tick_ang = abs(sin((ang - TIME * s_spd * 0.5) * 2.0));
	float tick_mask = smoothstep(0.94, 0.995, 1.0 - tick_ang) * smoothstep(0.56, 0.64, r) * (1.0 - smoothstep(0.76, 0.84, r));

	// 3. Soft inner halo glow + crisp engraved center diamond spark
	float inner_glow = exp(-r * r * 5.2) * 0.22;
	float center_diamond = 1.0 - smoothstep(0.08, 0.14, abs(p.x) + abs(p.y));

	float lum = (outer_ring * 0.85 + tick_mask * 0.95 + inner_glow + center_diamond * 1.15) * pulse;
	float a = clamp(lum * v_ret_col_a.a, 0.0, 1.0);
	if (a < 0.008) {
		discard;
	}
	// Warm luminous core fading to antique brass/arcane fringe
	vec3 col = mix(v_ret_col_a.rgb, vec3(1.0, 0.96, 0.86), clamp(center_diamond * 0.65 + tick_mask * 0.25, 0.0, 1.0));
	ALBEDO = col * (1.0 + center_diamond * 0.55);
	ALPHA = a;
}
