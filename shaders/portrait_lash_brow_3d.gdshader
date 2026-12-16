shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v4 — Soft TAA-Converged ALPHA_HASH 3D Eyelashes & Volumetric Eyebrow Hair Shader
// Uses ALPHA_HASH_SCALE so 240-280 layered individual brow hairs & 64-78 curved lashes resolve into
// velvety, soft-rooted natural human hairs with ZERO razor-black sharpie outlines!
// UV.x = per-hair melanin ID [0..1]; UV.y = 1.0 (follicle root) -> 0.0 (tapered tip)

uniform vec3 root_color : source_color = vec3(0.08, 0.065, 0.065);
uniform vec3 tip_color : source_color = vec3(0.18, 0.15, 0.145);
uniform vec3 spec_tint : source_color = vec3(0.85, 0.80, 0.78);
uniform float spec_gain : hint_range(0.0, 1.5) = 0.26;
uniform float tip_cut : hint_range(0.0, 0.35) = 0.04;
uniform float strand_softness : hint_range(0.35, 1.0) = 0.76;

varying vec3 v_hair_dir_view;
varying float v_edge_fade;

void vertex() {
	vec3 b_loc = length(BINORMAL) > 0.001 ? BINORMAL : vec3(0.0, 0.0, 1.0);
	v_hair_dir_view = normalize((MODELVIEW_MATRIX * vec4(b_loc, 0.0)).xyz);
	// Vertex color R carries optional lateral/root density weight (default 1.0 if unset)
	v_edge_fade = clamp(COLOR.r, 0.35, 1.0);
}

void fragment() {
	float root_t = clamp(UV.y, 0.0, 1.0);
	float mel_var = (UV.x - 0.5) * 0.28;
	vec3 col = mix(tip_color, root_color, smoothstep(0.08, 0.88, root_t));
	col *= (1.0 + vec3(mel_var * 0.90, mel_var * 0.74, mel_var * 0.58));
	// Soft natural follicle shading at base
	col *= mix(1.0, 0.78, smoothstep(0.72, 1.0, root_t));

	// Smooth root-emergence & fine-tip alpha feathering converged silkily by TAA!
	float tip_fade = smoothstep(tip_cut, 0.36, root_t);
	float root_fade = 1.0 - smoothstep(0.88, 1.0, root_t) * 0.42;
	float a_soft = clamp(tip_fade * root_fade * v_edge_fade * strand_softness, 0.0, 1.0);

	ALBEDO = clamp(col, vec3(0.014), vec3(0.82));
	ROUGHNESS = 0.50;
	METALLIC = 0.0;
	SPECULAR = 0.18;
	ALPHA = a_soft;
	ALPHA_HASH_SCALE = 0.62;
}

void light() {
	vec3 N = normalize(NORMAL);
	vec3 V = normalize(VIEW);
	vec3 L = normalize(LIGHT);
	vec3 H = normalize(V + L);
	vec3 T = normalize(v_hair_dir_view);

	float raw_ndl = dot(N, L);
	float diff_w = clamp((raw_ndl + 0.42) / 1.42, 0.0, 1.0);
	float back_s = pow(clamp(dot(-V, L), 0.0, 1.0), 3.0) * 0.26;
	vec3 rad = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += (ALBEDO * (diff_w + back_s) / 3.14159265) * rad;

	float tdoth = clamp(dot(normalize(T + N * 0.18), H), -1.0, 1.0);
	float sin_th = sqrt(max(0.0, 1.0 - tdoth * tdoth));
	float spec_l = pow(sin_th, 68.0) * spec_gain * 0.070 * smoothstep(-0.1, 0.5, raw_ndl);
	SPECULAR_LIGHT += spec_tint * spec_l * rad;
}
