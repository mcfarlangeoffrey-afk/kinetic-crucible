shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Kinetic Crucible — Reversed-Z Soft-Depth Subterranean Chasm Mist & Volcanic Convective Furnace Haze Plane
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 mist_color : source_color = vec3(0.10, 0.20, 0.32);
uniform vec3 mist_glow : source_color = vec3(0.16, 0.42, 0.56);
uniform float mist_opacity : hint_range(0.0, 0.85) = 0.44;
uniform float foundry_mode : hint_range(0.0, 1.0) = 0.0;
uniform float depth_softness : hint_range(0.05, 4.0) = 0.85;

varying vec3 v_world_pos;

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Linearized Reversed-Z soft cliff intersection (dissolves razor horizontal line against basalt chasm walls!)
	float frag_lin = -VERTEX.z;
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float scene_lin = linearize_depth(raw_d, SCREEN_UV, INV_PROJECTION_MATRIX);
	float depth_diff = max(0.0, scene_lin - frag_lin);
	float depth_fade = smoothstep(0.0, max(depth_softness, 0.01), depth_diff);
	if (depth_fade < 0.004) {
		discard;
	}

	vec2 p = v_world_pos.xz * 0.020;
	vec4 sa = texture(noise_lut, p + vec2(TIME * 0.014, TIME * 0.008));
	float lut_ok = step(sa.r + sa.b, 1.98);
	float m1 = mix(0.55, sa.r, lut_ok);
	float m2 = mix(0.55, texture(noise_lut, p * 2.15 - vec2(TIME * 0.011, -TIME * 0.017)).r, lut_ok);
	float cloud_abbey = smoothstep(0.22, 0.85, m1 * 0.58 + m2 * 0.42);
	float glow_abbey = smoothstep(0.58, 0.90, m2 * 0.65 + m1 * 0.35);
	vec3 col_abbey = mix(mist_color, mist_glow, glow_abbey * 0.55);

	// Auto-activate rising convective ember-underlit furnace haze when volcanic
	float vol_w = clamp(max(foundry_mode, smoothstep(0.14, 0.30, mist_glow.r - mist_glow.b)), 0.0, 1.0);
	vec3 col = col_abbey;
	float cloud = cloud_abbey;
	if (vol_w > 0.01) {
		vec2 pv = v_world_pos.xz * 0.062;
		vec4 sc = texture(noise_lut, pv * 1.35 + vec2(TIME * 0.028, -TIME * 0.040));
		vec2 curl = (vec2(sc.r, sc.g) - 0.5) * 0.24 * lut_ok;
		float plume1 = mix(0.55, texture(noise_lut, pv * 1.15 + curl + vec2(0.0, -TIME * 0.036)).r, lut_ok);
		float plume2 = mix(0.55, texture(noise_lut, pv * 2.40 - curl * 0.85 + vec2(TIME * 0.022, -TIME * 0.056)).r, lut_ok);
		float billow = smoothstep(0.22, 0.82, plume1 * 0.58 + plume2 * 0.42);
		float ember_rim = smoothstep(0.34, 0.72, plume2) * (1.0 - smoothstep(0.68, 0.94, plume1));
		float thermal_pulse = 0.84 + 0.16 * sin(TIME * 2.2 + v_world_pos.x * 0.45);

		vec3 smoke_dark = mix(vec3(0.042, 0.028, 0.030), mist_color * 0.72, 0.42);
		vec3 ember_under = vec3(1.68, 0.46, 0.058) * thermal_pulse;
		vec3 col_vol = mix(smoke_dark, ember_under, clamp(ember_rim * 0.68 + smoothstep(0.64, 0.94, plume2) * 0.30, 0.0, 0.88));

		col = mix(col_abbey, col_vol, vol_w);
		cloud = mix(cloud_abbey, billow, vol_w);
	}

	ALBEDO = col;
	ALPHA = cloud * mist_opacity * depth_fade;
}
