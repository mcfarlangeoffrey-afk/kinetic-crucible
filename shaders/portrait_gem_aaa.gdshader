shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v5 — Museum-Grade Iridescent Moonstone / Adularescent Opal Gem Shader
// Replaces flat glowing white ovals with physically grounded crystalline depth, view-dependent
// blue-violet-silver adularescence (optical schiller) & crisp cathedral_hdri_1k.hdr facet glints!

uniform vec3 body_deep_col : source_color = vec3(0.08, 0.12, 0.22);
uniform vec3 body_mid_col : source_color = vec3(0.32, 0.42, 0.58);
uniform vec3 schiller_col_a : source_color = vec3(0.46, 0.78, 1.0);
uniform vec3 schiller_col_b : source_color = vec3(0.72, 0.62, 1.0);
uniform float schiller_strength : hint_range(0.0, 2.0) = 0.85;
uniform float u_chronos_glow : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_obj_pos;
varying vec3 v_obj_nrm;

void vertex() {
	v_obj_pos = VERTEX;
	v_obj_nrm = normalize(NORMAL);
}

void fragment() {
	vec3 N = normalize(NORMAL);
	vec3 V = normalize(VIEW);
	float ndv = clamp(dot(N, V), 0.0, 1.0);
	float f1 = 1.0 - ndv;
	float fres = f1 * f1 * f1;

	// Internal translucent chalcedony depth gradient (deep smoky core -> luminous milky rim!)
	vec3 base_c = mix(body_deep_col, body_mid_col, smoothstep(0.15, 0.88, 1.0 - ndv * 0.65));

	// Optical adularescence (moonstone blue-silver internal schiller band shifting across the cabochon dome!)
	vec3 schiller_axis = normalize(vec3(0.24, 0.48, 0.84));
	float b1 = clamp(dot(reflect(-V, N), schiller_axis) * 0.55 + 0.45, 0.0, 1.0);
	float b2 = b1 * b1;
	float band = b2 * b2;
	float dome_core = smoothstep(0.12, 0.78, ndv);
	vec3 schiller_c = mix(schiller_col_a, schiller_col_b, smoothstep(-0.4, 0.6, v_obj_nrm.y));

	// Subtle internal micro-crystalline silk shimmer
	float silk = 0.90 + 0.10 * sin(v_obj_pos.x * 950.0 + v_obj_pos.z * 780.0);
	vec3 internal_glow = schiller_c * (band * dome_core * 0.58 + fres * 0.34) * schiller_strength * silk;
	internal_glow *= (1.0 + u_chronos_glow * 0.65);

	ALBEDO = clamp(base_c, vec3(0.02), vec3(0.75));
	METALLIC = 0.12;
	ROUGHNESS = 0.032;
	SPECULAR = 0.92;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.015;
	// Restrained optical schiller (never blows out to flat white under AgX!)
	EMISSION = clamp(internal_glow, vec3(0.0), vec3(0.62));
}
