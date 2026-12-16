shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.1 — Unified Dark-Fantasy Grounded PBR Shader
// Physically roots interactive props, CC0 dungeon dressing, and architectural fixtures
// into cathedral flagstones via bottom-up damp moss/slate grime AO + unified warm/cool Fresnel rim.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_albedo_tex = false;
uniform vec4 albedo_color : source_color = vec4(1.0);

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal_tex = false;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.85;

uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_rough_tex = false;
uniform vec4 rough_channel = vec4(0.0, 1.0, 0.0, 0.0);
uniform float roughness_val : hint_range(0.0, 1.0) = 0.78;

uniform sampler2D metal_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_metal_tex = false;
uniform vec4 metal_channel = vec4(0.0, 0.0, 1.0, 0.0);
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;

uniform bool use_ao_tex = false;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 ao_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float ao_strength : hint_range(0.0, 1.0) = 0.85;

uniform sampler2D emission_tex : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_emission_tex = false;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy : hint_range(0.0, 8.0) = 0.0;

// Unified cathedral grounding & art-direction cohesion parameters
uniform vec3 grime_tint : source_color = vec3(0.075, 0.088, 0.078);
uniform float grime_height : hint_range(0.05, 1.5) = 0.44;
uniform float grime_strength : hint_range(0.0, 0.9) = 0.54;
uniform float base_world_y = 0.0;
uniform bool use_world_base_y = false;
uniform float rim_strength : hint_range(0.0, 0.5) = 0.13;
uniform vec3 rim_color : source_color = vec3(0.74, 0.64, 0.52);

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying float v_local_y;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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
	v_local_y = VERTEX.y;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 alb = albedo_color.rgb;
	if (has_albedo_tex) {
		alb *= texture(albedo_tex, UV).rgb;
	}

	float rough = roughness_val;
	if (has_rough_tex) {
		rough *= dot(texture(rough_tex, UV), rough_channel);
	}

	float metal = metallic_val;
	if (has_metal_tex) {
		metal *= dot(texture(metal_tex, UV), metal_channel);
	}

	// Organic bottom-up damp stone grime & ambient contact occlusion rooting prop into flagstones
	float h_above = use_world_base_y ? (v_world_pos.y - base_world_y) : v_local_y;
	float grime_n = vnoise(v_world_pos.xz * 3.4 + vec2(v_world_pos.y * 2.1, 0.0));
	float grime_edge = grime_height * (0.72 + grime_n * 0.56);
	float grime_mask = (1.0 - smoothstep(0.0, max(0.05, grime_edge), max(0.0, h_above))) * grime_strength;

	// Darken base slightly and shift toward damp cathedral moss/slate (or foundry soot via grime_tint)
	float tex_ao = use_ao_tex ? clamp(dot(texture(ao_tex, UV), ao_channel), 0.15, 1.0) : 1.0;
	float baked_ao = mix(1.0, tex_ao, ao_strength);
	alb *= mix(0.68, 1.0, baked_ao);
	alb = mix(alb, alb * 0.52 + grime_tint * 0.48, grime_mask);
	rough = clamp(rough + grime_mask * 0.22, 0.08, 0.98);
	metal *= (1.0 - grime_mask * 0.45);

	// Subtle unified upward-weighted SFU-free Schlick Fresnel rim lift so props & chasm machinery catch skylight edges!
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float f1 = 1.0 - ndv;
	float up_w = smoothstep(-0.20, 0.70, v_world_nrm.y);
	float fres = (f1 * f1 * f1) * (0.28 + 0.72 * up_w) * rim_strength * (1.0 - grime_mask * 0.65);

	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = clamp(metal, 0.0, 1.0);
	AO = clamp((1.0 - grime_mask * 0.58) * baked_ao, 0.20, 1.0);
	AO_LIGHT_AFFECT = 0.78;

	if (has_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}

	vec3 em = vec3(0.0);
	if (emission_energy > 0.001) {
		if (has_emission_tex) {
			em = texture(emission_tex, UV).rgb * emission_color * emission_energy;
		} else {
			em = emission_color * emission_energy;
		}
	}
	EMISSION = em + rim_color * alb * fres;
}
