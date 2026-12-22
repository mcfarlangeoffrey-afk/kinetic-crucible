shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — 3-Strata Parallax Volcanic Smoke & Ash Haze Shader
// Drives FoundryAbyssSmokeStrataMI (3 stacked horizontal quads at y = -6.5, -11.5, -16.0 m).
// Strictly zero cutout, zero screen-texture copy, zero depth-texture copy, peak alpha <= 0.34/layer.
// Layer index: 0.0 = top (-6.5 m, cooler charcoal-slate wisps), 1.0 = bottom (-16.0 m, warmer amber-crimson).

uniform vec4 island_bounds = vec4(4.0, 96.0, 4.0, 60.0);
uniform vec2 cavern_center_xz = vec2(50.0, 32.0);
uniform float outer_fade_start = 84.0;
uniform float outer_fade_end = 128.0;
uniform float top_y = -6.5;
uniform float bot_y = -16.0;
uniform bool use_vertex_layer = false;

uniform float max_alpha : hint_range(0.0, 0.34) = 0.30;
uniform float drift_speed : hint_range(0.0, 3.0) = 1.0;
uniform float noise_scale = 0.036;
uniform vec3 smoke_dark_color : source_color = vec3(0.105, 0.112, 0.128);
uniform vec3 smoke_ember_color : source_color = vec3(0.56, 0.30, 0.18);
uniform float ember_underlight : hint_range(0.0, 2.0) = 1.0;
uniform float perimeter_boost : hint_range(0.0, 1.0) = 0.48;
uniform float moon_rim_strength : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying float v_layer_r;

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
	return vnoise(p) * 0.64 + vnoise(p * 2.08 + vec2(7.3, -4.1)) * 0.36;
}

float fbm3(vec2 p) {
	const mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	float v = vnoise(p) * 0.54;
	p = rot * p * 2.05 + vec2(5.1, -3.7);
	v += vnoise(p) * 0.30;
	p = rot * p * 2.09 + vec2(-4.2, 8.9);
	v += vnoise(p) * 0.16;
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_layer_r = COLOR.r;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);

	// Smooth camera-near fade + radial outer fade + UV quad-border guard so quads never clip visibly
	float near_fade = smoothstep(3.5, 8.0, cam_dist);
	float radial_d = length(wp - cavern_center_xz);
	float radial_fade = 1.0 - smoothstep(outer_fade_start, max(outer_fade_end, outer_fade_start + 1.0), radial_d);
	float uv_edge = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float has_uv = step(0.0001, fwidth(UV.x) + fwidth(UV.y));
	float uv_fade = mix(1.0, smoothstep(0.0, 0.12, uv_edge), has_uv);
	float env_fade = near_fade * radial_fade * uv_fade;

	float y_span = max(abs(top_y - bot_y), 0.5);
	float h_layer = clamp((top_y - v_world_pos.y) / y_span, 0.0, 1.0);
	float layer_t = use_vertex_layer ? clamp(v_layer_r, 0.0, 1.0) : h_layer;

	// Distinct per-layer parallax drift, scale & phase so the 3 strata never stack or repeat identically
	float sc = noise_scale * mix(0.86, 1.24, layer_t);
	vec2 drift_dir = mix(vec2(0.022, -0.014), vec2(-0.016, 0.026), layer_t);
	vec2 layer_seed = vec2(layer_t * 31.7, -layer_t * 19.3);
	float t = TIME * drift_speed;

	vec2 q = wp * sc + layer_seed + drift_dir * t;
	vec2 warp = vec2(
		fbm2(q * 1.18 + vec2(t * 0.015, -t * 0.011)),
		fbm2(q * 1.18 + vec2(9.4, -6.8) - vec2(t * 0.012, t * 0.016))
	) - 0.5;

	float billow_lo = fbm3(q + warp * 1.35);
	float billow_hi = fbm2(q * 2.15 - warp * 0.85 + vec2(t * 0.018, t * 0.010));
	float wisp = smoothstep(0.28, 0.86, billow_lo * 0.66 + billow_hi * 0.34);

	// Distance outside island_bounds perimeter: denser around walls/waterfalls/titan, airier inside central chasm
	vec2 b_min = island_bounds.xz;
	vec2 b_max = island_bounds.yw;
	vec2 b_center = (b_min + b_max) * 0.5;
	vec2 b_half = max((b_max - b_min) * 0.5, vec2(1.0));
	vec2 qi = abs(wp - b_center) - b_half;
	float d_out = length(max(qi, vec2(0.0)));
	float d_isl = d_out + min(max(qi.x, qi.y), 0.0);

	// Perimeter band cradling the fortress cliff rim and abyss titan (~-4..+38 m)
	float perim_band = smoothstep(-8.0, 6.0, d_isl) * (1.0 - smoothstep(26.0, 64.0, d_out));
	// Deeper strata (below y = -11 m) are denser to anchor lower monuments & waterfalls
	float deep_w = smoothstep(0.32, 0.88, layer_t);
	float density = mix(0.56, 0.92, deep_w) + perim_band * perimeter_boost * (0.55 + 0.45 * deep_w);

	float alpha_cap = min(max_alpha, 0.34);
	float a = clamp(wisp * density * alpha_cap * env_fade, 0.0, alpha_cap);

	// Desaturated cool charcoal-slate ash smoke kissed gently warm from beneath by lava fissures
	float under_w = clamp(mix(0.08, 0.42, layer_t) + perim_band * 0.12, 0.0, 0.62) * ember_underlight;
	// Warm magma scatter kisses thinner billowing wisp bellies; thick cores stay moody charcoal-slate ash
	float thin_belly = smoothstep(0.24, 0.74, billow_hi) * (1.0 - smoothstep(0.66, 0.95, billow_lo) * 0.60);
	float glow_pulse = 0.88 + 0.12 * sin(TIME * 0.95 + wp.x * 0.048 - wp.y * 0.038 + layer_t * 2.3);
	float ember_mix = clamp(under_w * (0.26 + 0.74 * thin_belly), 0.0, 0.62);

	// Restrain chroma even if a caller passes a saturated tint so abyss meanSAT stays moody (~0.35-0.48)
	float em_l = dot(smoke_ember_color, vec3(0.2126, 0.7152, 0.0722));
	vec3 ember_muted = mix(vec3(em_l) * vec3(1.02, 0.98, 0.96), smoke_ember_color, 0.62);
	float dk_l = dot(smoke_dark_color, vec3(0.2126, 0.7152, 0.0722));
	vec3 ash_dark = mix(vec3(dk_l) * vec3(0.94, 0.98, 1.06), smoke_dark_color, 0.50);

	vec3 smoke_col = mix(ash_dark, ember_muted * 0.36 * glow_pulse, ember_mix);
	float moon_w = (1.0 - layer_t) * smoothstep(26.0, -10.0, wp.y) * smoothstep(0.22, 0.76, billow_hi) * clamp(moon_rim_strength, 0.0, 1.0);
	smoke_col = mix(smoke_col, vec3(0.14, 0.175, 0.24), moon_w * 0.42);
	// Premultiplied alpha output: strictly (0,0,0,0) when a == 0, clamped so stacked layers never blow white
	ALBEDO = min(smoke_col * a, vec3(0.24, 0.11, 0.085));
	ALPHA = a;
}
