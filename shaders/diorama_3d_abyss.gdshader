shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded, fog_disabled;

// Kinetic Crucible — True 3D Subterranean Abyssal Chasm Mist & Volcanic Molten Slag River Plane
uniform vec3 abyss_core : source_color = vec3(0.012, 0.016, 0.032);
uniform vec3 abyss_mist : source_color = vec3(0.10, 0.24, 0.36);
uniform vec3 abyss_glow : source_color = vec3(0.14, 0.44, 0.56);
uniform float foundry_mode : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm2(vec2 p) {
	return vnoise(p) * 0.62 + vnoise(p * 2.12 + vec2(7.3, -4.1)) * 0.38;
}

float fbm3(vec2 p) {
	const mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	float v = vnoise(p) * 0.54;
	p = rot * p * 2.06 + vec2(5.1, -3.7);
	v += vnoise(p) * 0.30;
	p = rot * p * 2.08 + vec2(-4.2, 8.9);
	v += vnoise(p) * 0.16;
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world_pos.xz * 0.085;
	float m1 = vnoise(p + vec2(TIME * 0.07, TIME * 0.04));
	float m2 = vnoise(p * 2.1 - vec2(TIME * 0.05, -TIME * 0.09));
	float vein = smoothstep(0.60, 0.88, m1 * 0.55 + m2 * 0.45);
	float ember = smoothstep(0.80, 0.96, vnoise(v_world_pos.xz * 0.55 + vec2(0.0, -TIME * 0.45)));

	vec3 col_abbey = mix(abyss_core, abyss_mist, m1 * 0.68);
	col_abbey += abyss_glow * vein * 1.15;
	col_abbey += abyss_glow * 2.15 * ember * 0.58;

	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	float depth_below = clamp(-v_world_pos.y, 0.0, 40.0);

	// Preserve Ch. I-IV muted subterranean height-fog look (matches pre-fog_disabled attenuation near abyss_y=-11.05;
	// abyss_mist is passed as raw linear Vector3 from GDScript so keep haze scale tightly in linear HDR space)
	float ab_keep = mix(0.11, 0.032, smoothstep(4.0, 14.0, depth_below)) * mix(1.0, 0.28, smoothstep(34.0, 92.0, cam_dist));
	vec3 ab_haze = mix(abyss_core, abyss_mist * 0.048, 0.65);

	// Auto-activate volcanic smelter river when foundry_mode > 0.5 OR abyss_glow is warm molten!
	float vol_w = clamp(max(foundry_mode, smoothstep(0.18, 0.35, abyss_glow.r - abyss_glow.b)), 0.0, 1.0);
	vec3 col = mix(ab_haze, col_abbey, ab_keep);
	if (vol_w > 0.01) {
		// Domain-warped flowing liquid-iron river + dark drifting volcanic basalt crust plates + AgX HDR fissures!
		vec2 flow_p = v_world_pos.xz * 0.34 + vec2(TIME * 0.075, TIME * 0.19);
		vec2 warp = vec2(
			fbm2(flow_p * 1.15 + vec2(TIME * 0.06, -TIME * 0.05)),
			fbm2(flow_p * 1.15 + vec2(6.4, -4.8) - vec2(TIME * 0.05, TIME * 0.06))
		) - 0.5;
		float river_n = fbm3(flow_p * 1.25 + warp * 1.45 + vec2(0.0, TIME * 0.09));
		// Crisp primary & fine convective magma fissures threading between dark volcanic slag crust plates
		float ridge_main = pow(clamp(1.0 - abs(fbm2(flow_p * 1.35 + warp * 1.65) * 2.0 - 1.0), 0.0, 1.0), 3.6);
		float ridge_fine = pow(clamp(1.0 - abs(vnoise(flow_p * 3.10 + warp * 2.10) * 2.0 - 1.0), 0.0, 1.0), 4.2);
		float fissure = clamp(ridge_main * 0.92 + ridge_fine * 0.55, 0.0, 1.0);
		float breathe = 0.88 + 0.12 * sin(TIME * 1.9 + v_world_pos.x * 0.45 - v_world_pos.z * 0.32);
		float magma = clamp((smoothstep(0.42, 0.86, river_n) * 0.54 + fissure * 0.86) * breathe, 0.0, 1.0);

		vec3 crust_col = mix(vec3(0.018, 0.010, 0.012), vec3(0.068, 0.026, 0.018), river_n);
		vec3 cherry_slag = vec3(0.95, 0.090, 0.010);
		vec3 molten_iron = mix(vec3(2.05, 0.46, 0.026), max(abyss_glow * 2.35, vec3(1.65, 0.36, 0.03)), 0.32);
		vec3 white_fissure = vec3(2.85, 1.82, 0.56);

		vec3 col_vol = mix(crust_col, cherry_slag, smoothstep(0.16, 0.44, magma));
		col_vol = mix(col_vol, molten_iron, smoothstep(0.42, 0.74, magma));
		col_vol = mix(col_vol, white_fissure, smoothstep(0.74, 0.98, magma));
		// Rising glowing slag spark specks drifting across the molten abyss
		float spark = smoothstep(0.84, 0.97, vnoise(v_world_pos.xz * 1.35 + warp * 1.4 + vec2(0.0, -TIME * 0.48)));
		col_vol += vec3(2.55, 1.15, 0.22) * spark * 0.65;

		// Gentle warm smoky-amber / dark-charcoal shader-side depth & distance fade (linear HDR, AgX-calibrated;
		// prevents height-fog blackout at y=-18.5..-24.5 while keeping foreground floors & AbyssBackdrop3D silhouettes dominant)
		float depth_keep = mix(0.21, 0.105, smoothstep(6.0, 26.0, depth_below));
		float dist_fade = smoothstep(55.0, 145.0, cam_dist);
		float vol_keep = depth_keep * mix(0.88, 0.0, dist_fade);
		vec3 vol_haze = mix(vec3(0.012, 0.0038, 0.0020), vec3(0.0), dist_fade);
		col_vol = mix(vol_haze, col_vol, vol_keep);
		col_vol = min(col_vol, vec3(0.95, 0.34, 0.06));

		col = mix(col, col_vol, vol_w);
	}
	ALBEDO = col;
}
