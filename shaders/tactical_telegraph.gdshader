shader_type canvas_item;
render_mode blend_add, unshaded;

// Scrolling Luminous Runic Chevron Telegraph Shader for Line2D Vectors (OpenGL 3.3 / gl_compatibility)
// Transforms static shove / rolling boulder / Gale preview lines into animated directional energy vectors!

uniform vec4 glow_color : source_color = vec4(1.0, 0.72, 0.22, 0.92);
uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.78, 1.0);
uniform float flow_speed = 2.6;
uniform float chevron_freq = 4.5;
uniform float pulse_boost = 0.28;

void fragment() {
	// UV.x runs along the Line2D length; UV.y runs 0..1 across its width (center at 0.5)
	float cy = abs(UV.y - 0.5) * 2.0; // 0 at center -> 1 at outer border

	// Forward-pointing chevron V-pattern scrolling smoothly along +UV.x
	float chevron_phase = fract((UV.x * chevron_freq) - (TIME * flow_speed) - (cy * 0.58));
	float chevron_body = smoothstep(0.18, 0.46, chevron_phase) * (1.0 - smoothstep(0.56, 0.84, chevron_phase));

	// Continuous glowing energy rails + bright central spine so vector never breaks visually
	float spine = 1.0 - smoothstep(0.0, 0.42, cy);
	float rail = smoothstep(0.58, 0.78, cy) * (1.0 - smoothstep(0.78, 0.98, cy));
	float outer_fade = 1.0 - smoothstep(0.72, 1.0, cy);

	float pulse = 1.0 + sin(TIME * 6.5 - UV.x * 8.0) * pulse_boost;
	float intensity = (spine * 0.48 + chevron_body * outer_fade * 0.95 + rail * 0.40) * pulse;

	vec3 col = mix(glow_color.rgb, core_color.rgb, clamp(chevron_body * spine * 1.15, 0.0, 1.0));
	float alpha = clamp(intensity * glow_color.a * COLOR.a, 0.0, 1.0);
	COLOR = vec4(col * COLOR.rgb * alpha, alpha);
}
