shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — Localized Billboard Thermal Heat-Shimmer Shader
// Intended strictly for small (~2-3m) quads above COLOSSUS_MOLD and active casting beds.
// Diorama3DRenderer hides these quads in PERFORMANCE to avoid the opaque screen-texture copy.
// UV warp is strictly bounded <= 0.0045 and masked cleanly to alpha=0.0 at all quad edges.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;

uniform float intensity : hint_range(0.0, 1.0) = 0.35;
// 0.0 = mesh orientation (no billboarding), 1.0 = full-camera billboard (default), 2.0 = Y-axis billboard
uniform float billboard_mode = 1.0;
uniform float speed : hint_range(0.2, 6.0) = 1.35;
uniform float warp_scale : hint_range(0.0, 0.0045) = 0.0038;

varying vec3 v_world_pos;

void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);
	mat4 bb_model = MODEL_MATRIX;
	if (billboard_mode >= 1.5) {
		// Cylindrical Y-axis billboard facing camera horizontally
		vec3 up_y = vec3(0.0, 1.0, 0.0);
		vec3 to_cam = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
		to_cam.y = 0.0;
		vec3 fwd_y = (dot(to_cam, to_cam) > 0.000001) ? normalize(to_cam) : vec3(0.0, 0.0, 1.0);
		vec3 right_y = normalize(cross(up_y, fwd_y));
		bb_model = mat4(
			vec4(right_y * sx, 0.0),
			vec4(up_y * sy, 0.0),
			vec4(fwd_y * sz, 0.0),
			MODEL_MATRIX[3]
		);
		MODELVIEW_MATRIX = VIEW_MATRIX * bb_model;
	} else if (billboard_mode >= 0.5) {
		// Full-camera spherical billboard
		bb_model = mat4(
			vec4(INV_VIEW_MATRIX[0].xyz * sx, 0.0),
			vec4(INV_VIEW_MATRIX[1].xyz * sy, 0.0),
			vec4(INV_VIEW_MATRIX[2].xyz * sz, 0.0),
			MODEL_MATRIX[3]
		);
		MODELVIEW_MATRIX = VIEW_MATRIX * bb_model;
	}
	v_world_pos = (bb_model * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float inten = clamp(intensity, 0.0, 1.0);
	// QuadMesh UV.y = 1 at bottom (heat source) -> 0 at top
	float h = clamp(1.0 - UV.y, 0.0, 1.0);

	// Smooth vertical + radial feathered oval mask fading cleanly to 0.0 at every quad border
	vec2 centered = (UV - 0.5) * 2.0;
	float r_oval = length(centered * vec2(1.08, 1.02));
	float rad_mask = 1.0 - smoothstep(0.18, 0.94, r_oval);
	float vert_mask = smoothstep(0.02, 0.24, h) * (1.0 - smoothstep(0.56, 0.98, h));
	float horiz_mask = smoothstep(0.02, 0.22, UV.x) * (1.0 - smoothstep(0.78, 0.98, UV.x));
	float mask = rad_mask * vert_mask * horiz_mask;
	mask = mask * mask * (3.0 - 2.0 * mask);

	if (inten <= 0.001 || mask <= 0.001) {
		ALBEDO = vec3(0.0);
		ALPHA = 0.0;
	} else {
		float t = TIME * speed;
		float phase_w = dot(v_world_pos.xz, vec2(0.73, 1.19)) + v_world_pos.y * 0.45;
		// Rising dual-sine convective wave (pure analytic trig, bounded within [-1, 1])
		float wx = sin(h * 11.0 - t * 2.8 + phase_w + sin(UV.x * 8.5 + t * 1.4) * 0.85) * 0.62
			+ cos(h * 19.0 - t * 4.3 - phase_w * 0.70 + UV.x * 13.0) * 0.38;
		float wy = cos(h * 9.5 - t * 2.4 - phase_w * 0.85 + UV.x * 7.0) * 0.58
			+ sin(h * 16.5 - t * 3.7 + phase_w * 0.55 - UV.x * 11.5) * 0.42;

		float amp = clamp(warp_scale, 0.0, 0.0045) * inten * mask;
		vec2 uv_off = clamp(vec2(wx, wy * 0.55) * amp, vec2(-0.0045), vec2(0.0045));
		vec2 sample_uv = clamp(SCREEN_UV + uv_off, vec2(0.001), vec2(0.999));

		ALBEDO = textureLod(screen_tex, sample_uv, 0.0).rgb;
		// Offset already decays smoothly to 0 at edges; fade alpha inside the zero-warp margin to avoid double-image ghosting
		ALPHA = smoothstep(0.0, 0.22, mask) * smoothstep(0.0, 0.12, inten);
	}
}
