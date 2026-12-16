shader_type canvas_item;

// Kinetic Crucible — Pillar #4 Forged-Metal Liquid-Glass Vitality, Focus & Boss Gauge Shader
// Cylindrical alchemical glass bevel, flowing energy caustics, rising ember motes, hot meniscus & danger pulse!

uniform vec4 fill_color : source_color = vec4(0.86, 0.14, 0.18, 1.0);
uniform vec4 hi_color : source_color = vec4(1.0, 0.56, 0.42, 1.0);
uniform float flow_speed : hint_range(0.0, 8.0) = 2.4;
uniform float shimmer_amp : hint_range(0.0, 0.6) = 0.24;
uniform float pulse_amp : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = UV;
	// Cylindrical alchemical glass depth: bright upper meniscus -> rich core -> dark forged underside
	float top_bevel = smoothstep(0.36, 0.0, uv.y);
	float bot_shade = smoothstep(0.54, 1.0, uv.y);
	vec3 col = fill_color.rgb * mix(1.08, 0.48, bot_shade);
	col = mix(col, hi_color.rgb, top_bevel * 0.50);

	// Dual-octave flowing liquid energy caustics
	float w1 = sin(uv.x * 18.0 - TIME * flow_speed + uv.y * 4.2) * 0.5 + 0.5;
	float w2 = sin(uv.x * 34.0 + TIME * (flow_speed * 0.72) - uv.y * 6.0) * 0.5 + 0.5;
	float shimmer = smoothstep(0.36, 0.92, w1 * 0.62 + w2 * 0.38);
	col += hi_color.rgb * (shimmer * shimmer_amp * (1.0 - bot_shade * 0.45));

	// Subtle internal glowing alchemical bubbles/motes drifting across the glass tube
	float m1 = pow(max(0.0, sin(uv.x * 46.0 - TIME * (flow_speed * 1.4)) * sin(uv.y * 14.0 + TIME * 2.2)), 6.0);
	col += hi_color.rgb * (m1 * 0.42);

	// Razor specular glass highlight line along upper 14% ridge + faint bottom bounce
	float ridge = smoothstep(0.06, 0.14, uv.y) * (1.0 - smoothstep(0.14, 0.26, uv.y));
	float bot_rim = smoothstep(0.84, 0.94, uv.y) * (1.0 - smoothstep(0.94, 1.0, uv.y));
	col += vec3(1.0, 0.97, 0.92) * (ridge * 0.32 + bot_rim * 0.10);

	// Bright leading meniscus tip on the right edge of the fill bar
	float tip = smoothstep(0.88, 1.0, uv.x);
	col = mix(col, hi_color.rgb * 1.32, tip * 0.52);

	// Optional low-HP warning heartbeat pulse
	if (pulse_amp > 0.01) {
		float beat = 0.5 + 0.5 * sin(TIME * 7.5);
		col = mix(col, vec3(1.0, 0.84, 0.72), pulse_amp * beat * 0.40);
	}

	COLOR = vec4(col * COLOR.rgb, fill_color.a * COLOR.a);
}
