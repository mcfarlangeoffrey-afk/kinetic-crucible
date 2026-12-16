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
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(rx * sx, 0.0),
		vec4(ry * sy, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * sz, 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	float total = max(1.0, grid_cols * grid_rows);
	float f_exact = clamp(progress, 0.0, 0.999) * (total - 1.0);
	float f0 = floor(f_exact);
	float f1 = min(f0 + 1.0, total - 1.0);
	float frac = fract(f_exact);

	vec4 c0 = texture(flipbook_tex, frame_uv(UV, f0));
	vec4 c1 = texture(flipbook_tex, frame_uv(UV, f1));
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

	// Selective Blackbody HDR Boost / Glassy Translucent FLIP Water Splash Shading:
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
		ALBEDO = base_col * hdr_boost;
	}
	ALPHA = clamp(alpha, 0.0, 0.98);
}
