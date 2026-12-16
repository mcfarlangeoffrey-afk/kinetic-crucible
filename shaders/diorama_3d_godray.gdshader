shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — True 3D Cathedral Clerestory Volumetric God-Ray Shader (Early-Discard + Reversed-Z Soft Depth!)
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec4 ray_color : source_color = vec4(0.76, 0.86, 1.0, 0.18);
uniform float ray_intensity : hint_range(0.0, 2.0) = 0.64;
uniform float beam_half_height = 5.75;
uniform float depth_softness : hint_range(0.05, 4.0) = 0.85;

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
	float edge = (ndv * ndv) * mix(1.0, ndv, 0.65);
	float h = clamp((v_local_y + beam_half_height) / max(0.1, beam_half_height * 2.0), 0.0, 1.0);
	float v_fade = smoothstep(0.0, 0.38, h) * (1.0 - smoothstep(0.66, 1.0, h));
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

	// Fast analytic streaming cathedral dust shafts (zero procedural vnoise hashes!)
	float streak = 0.68 + 0.32 * sin(UV.x * 18.8495 + TIME * 0.30);
	float w_d = sin(v_world_pos.x * 2.1 + v_world_pos.y * 1.7 + TIME * 0.35) * cos(v_world_pos.z * 1.9 - v_world_pos.y * 2.3 - TIME * 0.42);
	float dust = smoothstep(0.18, 0.82, w_d * 0.5 + 0.5);

	float a = env_a * depth_fade * streak * (0.78 + dust * 0.55) * ray_color.a * ray_intensity;
	if (a < 0.003) {
		discard;
	}
	ALBEDO = ray_color.rgb * (0.95 + dust * 0.75);
	ALPHA = a;
}
