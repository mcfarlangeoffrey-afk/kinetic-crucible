shader_type sky;

// Kinetic Crucible — Biome-Adaptive Dual-Hemisphere Physically Grounded IBL Sky Shader
// Baked ONCE per floor load into the Forward+ radiance cubemap (0.0 ms/frame runtime cost!):
//  - Upper hemisphere: cool vaulted skylight + architectural clerestory/gantry rib luminance bands + focused directional key shaft
//  - Lower hemisphere: warm molten-amber / candlelit / abyssal under-bounce so metals, armor & wet stone reflect true floor light!

uniform vec3 sky_top_color : source_color = vec3(0.06, 0.10, 0.18);
uniform vec3 sky_horizon_color : source_color = vec3(0.16, 0.22, 0.34);
uniform vec3 ground_horizon_color : source_color = vec3(0.24, 0.12, 0.06);
uniform vec3 ground_bottom_color : source_color = vec3(0.06, 0.03, 0.02);
uniform vec3 key_dir = vec3(-0.42, 0.78, -0.46);
uniform vec3 key_color : source_color = vec3(0.74, 0.86, 1.0);
uniform float key_energy : hint_range(0.0, 8.0) = 1.65;
uniform vec3 bounce_color : source_color = vec3(1.0, 0.42, 0.12);
uniform float bounce_energy : hint_range(0.0, 6.0) = 0.95;

uniform sampler2D env_panorama : source_color, filter_linear_mipmap, hint_default_black;
uniform float env_pano_blend : hint_range(0.0, 1.0) = 0.0;
uniform float env_pano_exposure : hint_range(0.1, 4.0) = 0.85;

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;
	float az = atan(dir.x, dir.z);

	// 1. Smooth Dual-Hemisphere Architectural Gradient (continuous across horizon seam)
	float up_t = clamp(y, 0.0, 1.0);
	float up_curve = 1.0 - (1.0 - up_t) * (1.0 - up_t);
	vec3 sky_base = mix(sky_horizon_color, sky_top_color, up_curve);

	float dn_t = clamp(-y, 0.0, 1.0);
	float dn_curve = 1.0 - (1.0 - dn_t) * (1.0 - dn_t);
	vec3 ground_base = mix(ground_horizon_color, ground_bottom_color, dn_curve);

	// Soft 16-degree horizon transition avoids harsh specular split line on horizontal metals
	float hemi_blend = smoothstep(-0.14, 0.14, y);
	vec3 col = mix(ground_base, sky_base, hemi_blend);

	// 2. Subtle Vaulted Cathedral Clerestory / Foundry Gantry Specular Bands in Upper Hemisphere
	// Gives GGX metals, brass trim, wet stone & oil puddles rich architectural specular breakup
	float band_env = smoothstep(0.06, 0.35, y) * (1.0 - smoothstep(0.68, 0.96, y));
	float clerestory = 0.5 + 0.5 * cos(az * 4.0 + 0.45);
	float rib_mod = 0.78 + 0.44 * clerestory * clerestory;
	col *= mix(1.0, rib_mod, band_env * 0.55);

	// 3. Focused Overhead Key Skylight / Clerestory Shaft (dual-lobe: broad atmospheric glow + crisp specular core)
	vec3 kdir = normalize(key_dir);
	float kdot = max(dot(dir, kdir), 0.0);
	float k2 = kdot * kdot;
	float k4 = k2 * k2;
	float k8 = k4 * k4;
	float k32 = k8 * k8 * k8 * k8;
	float key_lobe = (k4 * 0.28 + k32 * 1.45) * smoothstep(-0.08, 0.20, y);
	col += key_color * key_energy * key_lobe;

	// 4. Radiant Lower-Hemisphere Molten Hearth / Torch Floor Under-Bounce
	// Illuminates undersides of iron girders, armor pauldrons, furnaces & overhangs without extra lights!
	float down_env = smoothstep(0.18, -0.58, y);
	float hearth_pockets = 0.72 + 0.28 * (0.5 + 0.5 * cos(az * 3.0 - 0.8));
	float bounce_lobe = down_env * (0.45 + 0.55 * dn_t) * hearth_pockets;
	col += bounce_color * bounce_energy * bounce_lobe;

	// 5. Optional Real Equirectangular Chapter HDRI Blend (baked once into radiance cubemap -> 0.0 ms/frame!)
	if (env_pano_blend > 0.001) {
		vec2 pano_uv = vec2(az / TAU + 0.5, acos(clamp(dir.y, -1.0, 1.0)) / PI);
		vec3 pano = min(texture(env_panorama, pano_uv).rgb * env_pano_exposure, vec3(8.0));
		col = mix(col, pano, env_pano_blend);
	}

	COLOR = col;
}
