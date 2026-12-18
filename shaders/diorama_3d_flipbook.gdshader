shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible v2.1 — AAA 3D Volumetric Billboard Flipbook Shader (Vulkan 1.3 Forward+)
// Features:
//  - Arbitrary grid_cols x grid_rows (6x6 = 36-frame Mantaflow explosions, 4x4 = 16-frame smoke/dust/splash!)
//  - Smooth sub-frame interpolation (silky even at 0.28x Shift slow-motion!)
//  - Linearized Reversed-Z Soft Depth Fade against floors, walls, barrels & heroes (zero hard plane cuts!)
//  - Luminance-aware selective HDR emission boost so fireball cores trigger lush AgX bloom while soot stays dark & rich!

uniform sampler2D flipbook_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float grid_cols = 6.0;
uniform float grid_rows = 6.0;
uniform float hdr_boost : hint_range(0.5, 5.0) = 2.10;
uniform float soft_depth : hint_range(0.02, 2.0) = 0.42;
uniform float spin_rad : hint_range(-6.283, 6.283) = 0.0;
uniform float fire_bloom_mode : hint_range(0.0, 1.0) = 1.0;
uniform float water_splash_mode : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

// 6-Way Directional Lightmap & Wall-Occluded 2D GI Coupling (Contract 4F)
uniform bool use_6way_light = false;
uniform sampler2D light_pos_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D light_neg_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D gi_tex : hint_default_black, filter_linear, repeat_disable;
uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float gi_smoke_strength : hint_range(0.0, 2.5) = 1.0;
uniform vec3 smoke_key_dir = vec3(-0.42, 0.78, -0.46);
uniform vec3 smoke_key_col : source_color = vec3(0.72, 0.84, 1.0);
uniform vec3 smoke_amb_col : source_color = vec3(0.16, 0.19, 0.26);

varying vec3 v_world_pos;
varying vec2 v_origin_xz;
varying vec3 v_bb_x;
varying vec3 v_bb_y;
varying vec3 v_bb_z;
varying vec3 v_gi_grad;

float eval_6way(vec3 dir_bb, vec3 lp, vec3 ln) {
	vec3 w = dir_bb * dir_bb;
	vec3 pos_mask = step(vec3(0.0), dir_bb);
	return dot(mix(ln, lp, pos_mask), w);
}

vec3 sample_gi_grad(vec2 xz) {
	vec2 inv_map = vec2(1.0) / max(map_size_3d, vec2(1.0));
	vec2 uv = clamp(xz * inv_map, vec2(0.002), vec2(0.998));
	vec2 eps = clamp(vec2(1.75) * inv_map, vec2(0.002), vec2(0.08));
	float gxp = dot(textureLod(gi_tex, clamp(uv + vec2(eps.x, 0.0), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.30, 0.59, 0.11));
	float gxn = dot(textureLod(gi_tex, clamp(uv - vec2(eps.x, 0.0), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.30, 0.59, 0.11));
	float gzp = dot(textureLod(gi_tex, clamp(uv + vec2(0.0, eps.y), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.30, 0.59, 0.11));
	float gzn = dot(textureLod(gi_tex, clamp(uv - vec2(0.0, eps.y), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.30, 0.59, 0.11));
	vec2 gv = vec2(gxp - gxn, gzp - gzn);
	float gl = length(gv);
	return vec3(gl > 0.001 ? gv / gl : vec2(0.0), clamp(gl * 5.0, 0.0, 1.0));
}

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

vec2 frame_uv(vec2 uv, float frame_idx) {
	float total = max(1.0, grid_cols * grid_rows);
	float f = clamp(floor(frame_idx), 0.0, total - 1.0);
	float col = mod(f, grid_cols);
	float row = floor(f / grid_cols);
	vec2 pad_uv = mix(vec2(0.004), vec2(0.996), clamp(uv, vec2(0.0), vec2(1.0)));
	return (vec2(col, row) + pad_uv) / vec2(grid_cols, grid_rows);
}

void vertex() {
	// Camera-facing billboard matrix preserving uniform node scale + optional Z-roll rotation
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);
	float ca = cos(spin_rad);
	float sa = sin(spin_rad);
	vec3 rx = INV_VIEW_MATRIX[0].xyz * ca + INV_VIEW_MATRIX[1].xyz * sa;
	vec3 ry = -INV_VIEW_MATRIX[0].xyz * sa + INV_VIEW_MATRIX[1].xyz * ca;
	vec3 rz = INV_VIEW_MATRIX[2].xyz;
	vec3 w_origin = MODEL_MATRIX[3].xyz;
	vec3 bx = normalize(rx);
	vec3 by = normalize(ry);
	vec3 bz = normalize(rz);
	v_world_pos = w_origin + bx * (VERTEX.x * sx) + by * (VERTEX.y * sy) + bz * (VERTEX.z * sz);
	v_origin_xz = w_origin.xz;
	v_bb_x = bx;
	v_bb_y = by;
	v_bb_z = bz;
	v_gi_grad = use_6way_light ? sample_gi_grad(w_origin.xz) : vec3(0.0);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(rx * sx, 0.0),
		vec4(ry * sy, 0.0),
		vec4(rz * sz, 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	float total = max(1.0, grid_cols * grid_rows);
	float f_exact = clamp(progress, 0.0, 0.999) * (total - 1.0);
	float f0 = floor(f_exact);
	float f1 = min(f0 + 1.0, total - 1.0);
	float frac = fract(f_exact);

	vec2 uv0 = frame_uv(UV, f0);
	vec2 uv1 = frame_uv(UV, f1);
	vec4 c0 = texture(flipbook_tex, uv0);
	vec4 c1 = texture(flipbook_tex, uv1);
	vec4 c = mix(c0, c1, frac);

	// Soft Reversed-Z scene depth fade so fireballs & smoke melt seamlessly around stone walls & floors!
	float frag_lin = -VERTEX.z;
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float scene_lin = linearize_depth(raw_d, SCREEN_UV, INV_PROJECTION_MATRIX);
	float depth_diff = max(0.0, scene_lin - frag_lin);
	float depth_fade = smoothstep(0.0, soft_depth, depth_diff);

	float tail_fade = 1.0 - smoothstep(0.84, 1.0, progress);
	float alpha = c.a * tint.a * tail_fade * depth_fade;
	if (alpha < 0.012) {
		discard;
	}

	// Selective Blackbody HDR Boost / Glassy Translucent FLIP Water Splash Shading / 6-Way Volumetric Smoke:
	vec3 base_col = c.rgb * tint.rgb;
	if (water_splash_mode > 0.5) {
		// True photographic dark-cathedral water spray: shadow body stays virtually transparent (ZERO grey cutout sticker!),
		// while high-contrast aerated foam crests, breaking filaments & sunlit/moonlit droplets sparkle crisply!
		float luma = dot(c.rgb, vec3(0.28, 0.56, 0.16));
		float foam_crest = smoothstep(0.72, 0.94, luma);
		float hot_drop = smoothstep(0.84, 0.98, luma);
		float edge_break = smoothstep(0.24, 0.88, c.a);
		float fine_mist = clamp((abs(dFdx(luma)) + abs(dFdy(luma))) * 5.5, 0.0, 1.0);
		float spray_vis = clamp(pow(foam_crest, 1.35) * 0.95 + hot_drop * 0.65 + fine_mist * 0.45, 0.0, 1.0);
		vec3 spray_col = mix(vec3(0.68, 0.84, 0.94), vec3(0.96, 0.99, 1.0) * 1.32, clamp(hot_drop * 0.85 + foam_crest * 0.35, 0.0, 1.0));
		ALBEDO = spray_col * tint.rgb;
		alpha *= edge_break * (0.04 + spray_vis * 0.86);
	} else if (fire_bloom_mode > 0.5) {
		float peak = max(c.r, max(c.g, c.b));
		float heat_m = smoothstep(0.24, 0.78, peak);
		float hot_core = smoothstep(0.66, 0.96, dot(c.rgb, vec3(0.32, 0.56, 0.12)));
		float early_flash = 1.0 + (1.0 - smoothstep(0.0, 0.24, progress)) * 0.65;
		vec3 col = base_col * mix(0.92, hdr_boost * early_flash, heat_m);
		col += vec3(1.15, 0.78, 0.30) * hot_core * hdr_boost * 0.45 * early_flash;
		ALBEDO = col;
	} else {
		if (use_6way_light) {
			vec3 lp = mix(texture(light_pos_tex, uv0).rgb, texture(light_pos_tex, uv1).rgb, frac);
			vec3 ln = mix(texture(light_neg_tex, uv0).rgb, texture(light_neg_tex, uv1).rgb, frac);
			vec3 bx = normalize(v_bb_x);
			vec3 by = normalize(v_bb_y);
			vec3 bz = normalize(v_bb_z);
			float k_len = length(smoke_key_dir);
			vec3 k_dir_w = k_len > 0.001 ? smoke_key_dir / k_len : vec3(-0.42, 0.78, -0.46);
			vec3 k_bb = vec3(dot(k_dir_w, bx), dot(k_dir_w, by), dot(k_dir_w, bz));
			float key_w = eval_6way(k_bb, lp, ln);
			float avg_l = dot(lp + ln, vec3(1.0 / 6.0));
			float rim_back = ln.b * 0.26 + lp.b * 0.12;

			vec2 gi_uv = clamp(mix(v_origin_xz, v_world_pos.xz, 0.55) / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
			vec3 gi_c = texture(gi_tex, gi_uv).rgb * 2.0;
			vec3 down_bb = vec3(-bx.y, -by.y, -bz.y);
			vec3 gi_dir_w = normalize(vec3(v_gi_grad.x * 1.15, -0.74, v_gi_grad.y * 1.15));
			vec3 gi_dir_bb = vec3(dot(gi_dir_w, bx), dot(gi_dir_w, by), dot(gi_dir_w, bz));
			float gi_w = mix(eval_6way(down_bb, lp, ln), eval_6way(gi_dir_bb, lp, ln), v_gi_grad.z) * 0.85 + avg_l * 0.22;

			vec3 direct = smoke_key_col * (key_w * 1.48 + rim_back * 0.32);
			vec3 bounce = gi_c * gi_smoke_strength * gi_w * 1.15;
			// Note: smoke_amb_col is source_color (sRGB->linear ~0.035 default), so boost wrap while keeping deep dark-fantasy core contrast
			vec3 amb = (smoke_amb_col * 2.1 + vec3(0.018, 0.022, 0.032)) * mix(0.32, 1.08, avg_l);
			// Guard against any legacy channel-packed RGB texture leaking neon chroma into 6-way shading
			float c_lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
			float c_sat = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
			vec3 safe_c = mix(c.rgb, vec3(c_lum), smoothstep(0.18, 0.38, c_sat));
			// Gently ease baked albedo contrast so 6-way lightmap drives true directional sculpting without double-darkening
			base_col = mix(vec3(0.72), safe_c, 0.42) * tint.rgb * (direct + bounce + amb) * 0.74;
			alpha *= 0.78;
		}
		ALBEDO = base_col * hdr_boost;
	}
	float max_a = (water_splash_mode <= 0.5 && fire_bloom_mode <= 0.5) ? (use_6way_light ? 0.60 : 0.94) : 0.98;
	ALPHA = clamp(alpha, 0.0, max_a);
}
