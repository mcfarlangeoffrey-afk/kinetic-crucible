shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — Far-Horizon Bridge Siege Vista Matte (Pilot 1, r=104m)
// Seamless blend between static oil-painted foundry_abyss_vista.png (always providing
// exact alpha vignette + fallback) and locked-camera live VideoStreamTheora (.ogv) crop.
// Zero discard, zero hint_screen_texture, zero pow/exp in light().

uniform sampler2D static_vista_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D vista_video_tex : source_color, filter_linear, repeat_disable;
uniform bool use_video = false;
uniform vec2 crop_u_range = vec2(0.1796875, 0.8203125);
uniform vec4 tint : source_color = vec4(0.88, 0.86, 0.84, 0.92);
uniform float siege_flash : hint_range(0.0, 1.0) = 0.0;
uniform float act_heat : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 st = texture(static_vista_tex, UV);
	vec3 col = st.rgb;

	if (use_video) {
		float u_span = max(0.001, crop_u_range.y - crop_u_range.x);
		float vu = (UV.x - crop_u_range.x) / u_span;
		vec2 vuv = clamp(vec2(vu, UV.y), vec2(0.002), vec2(0.998));
		vec3 vid = texture(vista_video_tex, vuv).rgb;
		float in_x = smoothstep(0.0, 0.015, vu) * (1.0 - smoothstep(0.985, 1.0, vu));
		col = mix(st.rgb, vid, in_x);
	}

	// Subtle Great Doors / bridgehead warm pulse synced to Act-2 siege impacts
	vec2 d_gate = (UV - vec2(0.545, 0.50)) * vec2(1.0, 2.2);
	float flash_w = 1.0 - smoothstep(0.0, 0.22, length(d_gate));
	col += vec3(0.45, 0.16, 0.03) * flash_w * (siege_flash * 0.65 + act_heat * 0.18);

	col *= tint.rgb;
	ALBEDO = min(col, vec3(0.93));
	ALPHA = st.a * tint.a;
}
