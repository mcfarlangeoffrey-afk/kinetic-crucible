shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — Zero-Screen-Copy 3D Thermal Heat-Shimmer & Blast Mirage Shader (Vulkan 1.3 Forward+)
// Eliminates full-screen 1280x720 opaque color copy + mipmap chain on burning tiles & furnaces!
// Renders translucent rising convective heat-mirage ribbons (mode 0) & expanding thermal shock-ring (mode 1)
// with Reversed-Z soft depth fade and zero SFU pow() stalls.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

uniform float strength : hint_range(0.0, 0.035) = 0.0085;
uniform float speed : hint_range(0.5, 8.0) = 3.6;
uniform float fade_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float radial_ring_mode : hint_range(0.0, 1.0) = 0.0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.62, 0.24);

varying float v_seed;

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

void vertex() {
	vec3 w_origin = MODEL_MATRIX[3].xyz;
	v_seed = fract(dot(w_origin.xz, vec2(0.1731, 0.3117)));
	if (radial_ring_mode < 0.5) {
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		float sz = length(MODEL_MATRIX[2].xyz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(INV_VIEW_MATRIX[0].xyz * sx, 0.0),
			vec4(INV_VIEW_MATRIX[1].xyz * sy, 0.0),
			vec4(INV_VIEW_MATRIX[2].xyz * sz, 0.0),
			MODEL_MATRIX[3]
		);
	}
}

void fragment() {
	vec2 centered = (UV - 0.5) * 2.0;
	float r2 = dot(centered, centered);
	if (r2 >= 0.98) {
		discard;
	}
	float r = sqrt(r2);

	// Scale softly with caller strength (0.0085 fire shimmer -> 1.0, 0.022 blast wave -> ~1.5)
	float str_gain = clamp(strength * 115.0, 0.35, 1.85);
	float alpha = 0.0;
	vec3 col = tint;

	if (radial_ring_mode > 0.5) {
		// Mode 1: Expanding supersonic thermal pressure shock mirage (SFU-free curve matching pow(1-p, 2.3)!)
		float p1 = clamp(1.0 - progress, 0.0, 1.0);
		float rad = mix(0.10, 0.94, 1.0 - p1 * p1 * mix(1.0, p1, 0.30));
		float dr = r - rad;
		float front_band = smoothstep(0.15, 0.0, abs(dr));
		float inner_halo = smoothstep(0.28, 0.0, -dr) * step(dr, 0.02) * 0.45;
		float ripple = 0.72 + 0.28 * sin(dr * 34.0 - TIME * speed * 2.4 + v_seed * 6.2831);
		float env = (1.0 - smoothstep(0.45, 1.0, progress)) * smoothstep(1.0, 0.84, r);
		float wave_w = (front_band * ripple + inner_halo) * env;
		col = mix(tint * 0.85, vec3(1.0, 0.90, 0.68), front_band * 0.75);
		alpha = clamp(wave_w * fade_alpha * 0.26 * str_gain, 0.0, 0.42);
	} else {
		// Mode 0: Delicate rising convective amber-gold heat-shimmer ribbons above fires & blast furnaces
		float h = clamp(1.0 - UV.y, 0.0, 1.0);
		float t = TIME * speed * 0.72 + v_seed * 19.3;
		float horiz = 1.0 - smoothstep(0.16, 0.94, r);
		float vert = smoothstep(0.04, 0.28, h) * (1.0 - smoothstep(0.62, 0.99, h));

		// Dual undulating convective mirage waves (pure analytic trig, zero procedural hashes!)
		float sway = sin(h * 5.2 - t * 1.15 + v_seed * 6.2831) * 0.18 * (0.35 + h);
		float u_w = (UV.x - 0.5) + sway;
		float w1 = sin(u_w * 17.0 + sin(h * 6.4 - t * 1.35) * 1.35) * 0.5 + 0.5;
		float w2 = cos(u_w * 26.0 - h * 8.5 + t * 1.85) * 0.5 + 0.5;
		float shimmer = smoothstep(0.32, 0.92, w1 * 0.62 + w2 * 0.38);
		float ribbon_crest = shimmer * shimmer;

		col = mix(tint * 0.55, vec3(1.0, 0.86, 0.58), ribbon_crest * 0.65);
		alpha = clamp(horiz * vert * (0.28 + 0.72 * ribbon_crest) * fade_alpha * 0.15 * str_gain, 0.0, 0.24);
	}

	if (alpha < 0.004) {
		discard;
	}

	// Reversed-Z soft depth fade (dissolves smoothly into masonry/heroes without any screen-texture copy!)
	float frag_lin = -VERTEX.z;
	float scene_lin = linearize_depth(texture(depth_tex, SCREEN_UV).r, SCREEN_UV, INV_PROJECTION_MATRIX);
	float depth_diff = max(0.0, scene_lin - frag_lin);
	float depth_fade = smoothstep(0.0, 0.35, depth_diff);
	if (depth_fade < 0.004) {
		discard;
	}

	ALBEDO = col;
	ALPHA = alpha * depth_fade;
}
