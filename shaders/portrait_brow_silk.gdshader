shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v5 — MetaHuman-Grade Silky Alpha-Blended 3D Eyebrow & Clumped Eyelash Shader
// Eliminates 100% of ALPHA_HASH black-dot grain on thin sub-pixel brow/lash hairs!
// Renders 480+ overlapping multi-layer 3D brow hairs & 130 clumped 2-row lashes as velvety photographed keratin.
// UV.x = per-hair melanin ID [0..1]; UV.y = 1.0 (follicle root) -> 0.0 (tapered tip)

uniform vec3 root_color : source_color = vec3(0.18, 0.16, 0.20);
uniform vec3 tip_color : source_color = vec3(0.36, 0.33, 0.39);
uniform vec3 spec_tint : source_color = vec3(0.88, 0.86, 0.90);
uniform float spec_gain : hint_range(0.0, 1.5) = 0.26;
uniform float alpha_gain : hint_range(0.2, 1.2) = 0.86;
uniform float root_softness : hint_range(0.0, 1.0) = 0.55;

varying vec3 v_hair_dir_view;
varying float v_edge_fade;

void vertex() {
	vec3 b_loc = length(BINORMAL) > 0.001 ? BINORMAL : vec3(0.0, 0.0, 1.0);
	v_hair_dir_view = normalize((MODELVIEW_MATRIX * vec4(b_loc, 0.0)).xyz);
	v_edge_fade = clamp(COLOR.r, 0.30, 1.0);
}

void fragment() {
	float root_t = clamp(UV.y, 0.0, 1.0);
	float mel_var = (UV.x - 0.5) * 0.34;
	vec3 col = mix(tip_color, root_color, smoothstep(0.06, 0.88, root_t));
	col *= (1.0 + vec3(mel_var * 0.85, mel_var * 0.78, mel_var * 0.70));
	// Gentle follicle darkening near skin insertion
	col *= mix(1.0, 0.80, smoothstep(0.70, 1.0, root_t));

	// Silky natural tip taper + soft skin-insertion root emergence -> ZERO harsh black ink dashes!
	float tip_fade = smoothstep(0.0, 0.42, root_t);
	float root_fade = 1.0 - smoothstep(0.82, 1.0, root_t) * root_softness;
	float a_soft = clamp(tip_fade * root_fade * v_edge_fade * alpha_gain, 0.0, 0.96);

	ALBEDO = clamp(col, vec3(0.012), vec3(0.86));
	ROUGHNESS = 0.46;
	METALLIC = 0.0;
	SPECULAR = 0.20;
	ALPHA = a_soft;
}

void light() {
	vec3 N = normalize(NORMAL);
	vec3 V = normalize(VIEW);
	vec3 L = normalize(LIGHT);
	vec3 H = normalize(V + L);
	vec3 T = normalize(v_hair_dir_view);

	float raw_ndl = dot(N, L);
	float diff_w = clamp((raw_ndl + 0.45) / 1.45, 0.0, 1.0);
	float back_s = pow(clamp(dot(-V, L), 0.0, 1.0), 3.0) * 0.24;
	vec3 rad = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += (ALBEDO * (diff_w + back_s) / 3.14159265) * rad;

	float tdoth = clamp(dot(normalize(T + N * 0.16), H), -1.0, 1.0);
	float sin_th = sqrt(max(0.0, 1.0 - tdoth * tdoth));
	float spec_l = pow(sin_th, 72.0) * spec_gain * 0.072 * smoothstep(-0.1, 0.5, raw_ndl);
	SPECULAR_LIGHT += spec_tint * spec_l * rad;
}
