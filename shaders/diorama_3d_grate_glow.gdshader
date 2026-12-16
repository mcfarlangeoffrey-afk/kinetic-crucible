shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

// Kinetic Crucible v2.1 — Tier 1 Underlit Subterranean Floor-Grate Pit Shader (1 Draw Call, 0 Lights!)
// Renders a deep pitch-black sewer/furnace pit with subtle breathing subterranean glow beneath iron bars.

uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;
uniform vec3 pit_glow_color : source_color = vec3(0.18, 0.56, 0.72);
uniform vec3 pit_ember_color : source_color = vec3(0.95, 0.36, 0.08);
uniform float ember_mix : hint_range(0.0, 1.0) = 0.25;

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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 fov_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 fov_s = texture(fov_tex, fov_uv).rgb;
	float vis = max(fov_s.r, pan_reveal);
	float expl = max(fov_s.g, vis);
	float vis_mult = mix(0.04, mix(0.32, 1.0, smoothstep(0.05, 0.60, vis)), smoothstep(0.02, 0.42, expl));

	// Deep pitch-black shaft edges fading to subtle eerie subterranean vapor/ember glow in the center
	vec2 c = (UV - 0.5) * 2.0;
	float r = length(c);
	float depth_core = 1.0 - smoothstep(0.12, 0.94, r);
	float w1 = vnoise(v_world_pos.xz * 2.4 + vec2(TIME * 0.16, -TIME * 0.11));
	float w2 = vnoise(v_world_pos.xz * 5.2 + vec2(-TIME * 0.22, TIME * 0.14));
	float pulse = 0.78 + 0.22 * sin(TIME * 1.4 + v_world_pos.x * 0.7 + v_world_pos.z * 0.5);
	float mist = (w1 * 0.62 + w2 * 0.38) * pulse;

	vec3 glow_tint = mix(pit_glow_color, pit_ember_color, ember_mix);
	vec3 pit_dark = vec3(0.008, 0.010, 0.016);
	vec3 col = pit_dark + glow_tint * depth_core * (0.34 + 0.66 * mist) * 0.95;

	ALBEDO = col * vis_mult;
}
