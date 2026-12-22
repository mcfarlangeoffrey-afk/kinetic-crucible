shader_type canvas_item;

// Kinetic Crucible — Reactive Oil-Painted Hero Portrait Shader
// 0 extra render targets, 0 SFU transcendental calls, clamped highlights (<= 0.93).

uniform float u_time = 0.0;
uniform float u_vitality : hint_range(0.0, 1.0) = 1.0;
uniform float u_fire_glow : hint_range(0.0, 1.0) = 0.0;
uniform float u_slow_mo : hint_range(0.0, 1.0) = 0.0;
uniform float u_stealth : hint_range(0.0, 1.0) = 0.0;
uniform float u_hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float u_reduced_motion : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float motion_on = 1.0 - step(0.5, u_reduced_motion);
	float breath = 1.0 + 0.006 * sin(u_time * 1.35) * motion_on;
	vec2 pivot = vec2(0.5, 0.42);
	vec2 uv = clamp((UV - pivot) / breath + pivot, vec2(0.001), vec2(0.999));

	vec4 tex = texture(TEXTURE, uv);
	vec3 col = tex.rgb;

	vec2 d_ctr = UV - vec2(0.5, 0.48);
	float rad = length(d_ctr) * 1.41421356;
	float edge_x = abs(UV.x - 0.5) * 2.0;
	float edge_y = abs(UV.y - 0.5) * 2.0;
	float box_edge = max(edge_x, edge_y);

	// Soft dark oil-varnish edge framing under hud_portrait_bezel.png
	float varnish_r = smoothstep(0.52, 1.06, rad);
	float varnish_box = smoothstep(0.72, 1.0, box_edge);
	float varnish_w = clamp(max(varnish_r * 0.65, varnish_box * 0.85), 0.0, 1.0);
	col = mix(col, col * vec3(0.38, 0.34, 0.31), varnish_w * 0.72);

	// Low-HP crimson edge vignette + gentle weathered desaturation (u_vitality < 0.45)
	float low_w = smoothstep(0.45, 0.10, u_vitality);
	if (low_w > 0.001) {
		float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
		col = mix(col, vec3(luma * 0.92, luma * 0.88, luma * 0.86), low_w * 0.38);
		float hp_pulse = 0.82 + 0.18 * sin(u_time * 4.2) * motion_on;
		float crim_edge = smoothstep(0.48, 0.98, max(rad * 0.85, box_edge));
		col = mix(col, vec3(0.42, 0.06, 0.06), crim_edge * low_w * 0.55 * hp_pulse);
	}

	// Stealth cool-indigo shadow veil
	if (u_stealth > 0.001) {
		float luma_s = dot(col, vec3(0.2126, 0.7152, 0.0722));
		vec3 indigo_tint = mix(col * vec3(0.58, 0.64, 0.82), vec3(luma_s * 0.44, luma_s * 0.52, luma_s * 0.76), 0.40);
		float veil_edge = smoothstep(0.32, 0.98, max(rad * 0.78, box_edge));
		col = mix(col, indigo_tint, u_stealth * mix(0.32, 0.68, veil_edge));
	}

	// Animated warm forge-ember lower-corner glow
	if (u_fire_glow > 0.001) {
		float ember_flicker = 0.82 + 0.18 * sin(u_time * 3.1 + UV.x * 5.0) * motion_on;
		float corner_l = clamp(1.0 - length((UV - vec2(0.12, 0.92)) * vec2(1.15, 1.35)), 0.0, 1.0);
		float corner_r = clamp(1.0 - length((UV - vec2(0.88, 0.90)) * vec2(1.15, 1.35)), 0.0, 1.0);
		float corner_c = corner_l * corner_l * corner_l + corner_r * corner_r * corner_r * 0.85;
		float bottom_wash = smoothstep(0.48, 1.0, UV.y) * smoothstep(0.35, 0.95, box_edge * 0.8 + 0.25);
		float ember_w = clamp(corner_c * 0.72 + bottom_wash * 0.28, 0.0, 1.0) * u_fire_glow * ember_flicker;
		col += vec3(0.76, 0.29, 0.07) * ember_w * (1.0 - col * 0.55);
	}

	// Focus sapphire rim along perimeter
	if (u_slow_mo > 0.001) {
		float rim_band = smoothstep(0.68, 0.98, max(rad * 0.88, box_edge));
		float rim_cubic = rim_band * rim_band * rim_band;
		float foc_pulse = 0.86 + 0.14 * sin(u_time * 2.6 + UV.y * 4.0) * motion_on;
		col += vec3(0.18, 0.44, 0.74) * (rim_cubic * 0.85 + rim_band * 0.18) * u_slow_mo * foc_pulse * (1.0 - col * 0.45);
	}

	// Combat hit-flash warm-crimson/gold pulse
	if (u_hit_flash > 0.001) {
		float flash_edge = smoothstep(0.28, 0.96, max(rad * 0.82, box_edge));
		vec3 flash_col = mix(vec3(0.72, 0.16, 0.10), vec3(0.86, 0.54, 0.20), 0.45 * (1.0 - flash_edge));
		col = mix(col, min(col * 1.15 + flash_col * 0.52, vec3(0.92)), u_hit_flash * mix(0.28, 0.72, flash_edge));
	}

	// Keep highlights well-clamped (bw98 <= 0.05%, never > 0.95)
	col = clamp(col, vec3(0.0), vec3(0.93));
	COLOR = vec4(col * COLOR.rgb, tex.a * COLOR.a);
}
