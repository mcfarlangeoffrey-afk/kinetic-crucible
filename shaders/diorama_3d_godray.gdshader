shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — True 3D Cathedral Clerestory Volumetric God-Ray Shader (Early-Discard + Reversed-Z Soft Depth!)
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec4 ray_color : source_color = vec4(0.76, 0.86, 1.0, 0.18);
uniform float ray_intensity : hint_range(0.0, 2.0) = 0.78;
uniform float beam_half_height = 5.75;
uniform float depth_softness : hint_range(0.05, 4.0) = 0.85;
uniform float fp_view : hint_range(0.0, 1.0) = 0.0;
uniform vec3 hero_world_pos = vec3(0.0, -999.0, 0.0);
uniform float hero_fade_radius : hint_range(0.5, 4.0) = 1.95;
uniform float ultra_atten : hint_range(0.2, 1.5) = 1.0;

varying vec3 v_world_pos;
varying float v_local_y;

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_local_y = VERTEX.y;
}

void fragment() {
	// Early-discard grazing cylinder skirt & axial ends BEFORE depth_tex read!
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float ndv2 = ndv * ndv;
	float edge = ndv2 * ndv2 * ndv2;
	float h = clamp((v_local_y + beam_half_height) / max(0.1, beam_half_height * 2.0), 0.0, 1.0);
	float v_fade = smoothstep(0.0, mix(0.36, 0.28, fp_view), h) * (1.0 - smoothstep(mix(0.64, 0.24, fp_view), mix(1.0, 0.96, fp_view), h));
	float env_a = edge * v_fade;
	if (env_a < 0.004) {
		discard;
	}

	// Reversed-Z Linear Soft Depth Fade (eliminates razor polygon cuts against floors, pillars, walls & furnaces!)
	float frag_lin = -VERTEX.z;
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float scene_lin = linearize_depth(raw_d, SCREEN_UV, INV_PROJECTION_MATRIX);
	float depth_diff = max(0.0, scene_lin - frag_lin);
	float depth_fade = smoothstep(0.0, max(depth_softness, 0.01), depth_diff);
	if (depth_fade < 0.004) {
		discard;
	}

	// Sharpened multi-frequency seamless volumetric cathedral dust-shaft streaks (integer TAU multiples -> 0 UV seam!)
	float phi = UV.x * 6.2831853;
	float s_broad = 0.5 + 0.5 * sin(phi * 3.0 + TIME * 0.22);
	float s_mid = 0.5 + 0.5 * sin(phi * 7.0 - TIME * 0.16 + 1.35);
	float s_fine = 0.5 + 0.5 * sin(phi * 13.0 + TIME * 0.31 + 2.70);
	float streak_raw = (s_broad * s_broad) * 0.44 + (s_mid * s_mid) * 0.36 + (s_fine * s_fine) * 0.20;
	float cam_elev_k = smoothstep(0.12, 0.42, abs(normalize(CAMERA_POSITION_WORLD - v_world_pos).y));
	float streak_iso = 0.28 + 1.04 * smoothstep(0.14, 0.86, streak_raw);
	float streak_horiz = 0.56 + 0.44 * smoothstep(0.14, 0.86, streak_raw);
	float streak = mix(streak_horiz, streak_iso, cam_elev_k);

	// Gentle scrolling volumetric dust haze & fine pinpoint drifting dust motes (zero vnoise/SFU calls!)
	float w_d = sin(v_world_pos.x * 2.1 + v_world_pos.y * 1.4 - TIME * 0.38)
	          * cos(v_world_pos.z * 1.9 - v_world_pos.y * 1.9 - TIME * 0.31);
	float dust = smoothstep(0.16, 0.84, w_d * 0.5 + 0.5);
	float w_m = sin(v_world_pos.x * 15.2 - v_world_pos.z * 12.6 + v_world_pos.y * 8.4 - TIME * 0.92)
	          * sin(v_world_pos.z * 16.8 + v_world_pos.x * 10.9 - v_world_pos.y * 9.6 - TIME * 0.68)
	          * (0.5 + 0.5 * sin(v_world_pos.y * 3.7 + v_world_pos.x * 4.1 - TIME * 0.45));
	float mote = smoothstep(0.82, 0.985, w_m);
	float mote_s = mote * mote;

	// Improved mid-beam readability with hue-preserving ALBEDO, hero-safe radial clearing & clamped ALPHA
	float mid_boost = 0.86 + 0.28 * sin(h * 3.14159265);
	float near_fp = mix(1.0, smoothstep(2.2, 6.8, frag_lin), fp_view);
	float hero_d = length((v_world_pos - hero_world_pos) * vec3(1.0, 0.55, 1.0));
	float hero_clear = smoothstep(hero_fade_radius * 0.45, hero_fade_radius, hero_d);
	float cam_elev_atten = mix(0.45, 1.0, cam_elev_k);
	float alpha_cap = mix(0.095, 0.055, fp_view);
	float a = clamp(env_a * depth_fade * streak * mid_boost * (0.74 + dust * 0.40 + mote_s * 0.26) * ray_color.a * ray_intensity * 1.12 * near_fp * mix(1.0, 0.48, fp_view) * mix(0.18, 1.0, hero_clear) * cam_elev_atten, 0.0, alpha_cap) * ultra_atten;
	if (a < 0.003) {
		discard;
	}
	vec3 core_col = mix(ray_color.rgb, min(ray_color.rgb * 1.16 + vec3(0.04), vec3(1.0)), mote_s * 0.40 + streak_raw * 0.14);
	ALBEDO = min(core_col * (0.92 + dust * 0.26 + mote_s * 0.22), vec3(1.08));
	ALPHA = a;
}
