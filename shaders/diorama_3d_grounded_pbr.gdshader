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

uniform bool has_vcol_wear = false;
uniform float edge_wear_strength : hint_range(0.0, 0.65) = 0.24;
uniform float dust_strength : hint_range(0.0, 0.65) = 0.22;
uniform vec3 dust_tint : source_color = vec3(0.28, 0.26, 0.25);
uniform sampler2D gi_tex : hint_default_black, filter_linear, repeat_disable;
uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float gi_strength : hint_range(0.0, 2.0) = 0.0;
// Optional gentle rising heat-draft cloth flutter (0.0 = off / zero change on existing props).
// Calibrated to models/arch/gothic_banner.glb: top rod/brass UV.y >= 0.945 (pinned), cloth bottom hem UV.y ~ 0.015 (max sway).
uniform float cloth_sway : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying float v_local_y;
varying vec3 v_vcol;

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
	vec3 local_pos = VERTEX;
	if (cloth_sway > 0.001) {
		// Pin top rod & brass finials (UV.y >= 0.945) and upper hem (UV.y ~ 0.975); flutter bottom hem (UV.y ~ 0.015).
		float cloth_t = clamp((0.94 - UV.y) * 1.06383, 0.0, 1.0);
		float sway_w = cloth_t * cloth_t * cloth_sway;
		if (sway_w > 0.0001) {
			vec3 inst_pos = MODEL_MATRIX[3].xyz;
			float phase = dot(inst_pos.xz, vec2(0.71, 1.13)) + inst_pos.y * 0.37;
			// Rising convective heat-draft wave traveling upward along -Y -> +Y (Z amplitude bounded to prevent wall clipping).
			float draft_primary = sin(TIME * 2.15 - local_pos.y * 2.8 + phase);
			float draft_ripple = cos(TIME * 3.85 - local_pos.y * 5.2 + local_pos.x * 3.4 - phase * 0.65);
			local_pos.z += (draft_primary * 0.052 + draft_ripple * 0.022 + 0.012) * sway_w;
			local_pos.x += (sin(TIME * 1.65 - local_pos.y * 2.1 + phase * 1.3) * 0.028 + draft_ripple * 0.010) * sway_w;
			VERTEX = local_pos;
		}
	}
	v_local_y = local_pos.y;
	v_world_pos = (MODEL_MATRIX * vec4(local_pos, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_vcol = COLOR.rgb;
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
	float spec_val = 0.50;

	// Offline Blender-baked vertex-color wear: R=AO, G=convex edge curvature [0.5 neutral], B=upward dust/soot
	if (has_vcol_wear) {
		baked_ao *= mix(0.45, 1.0, clamp(v_vcol.r, 0.0, 1.0));
		float curv = (v_vcol.g - 0.5) * 2.0 * edge_wear_strength;
		float curv_hi = max(curv, 0.0);
		float curv_lo = max(-curv, 0.0);
		alb = mix(alb, alb * 1.32 + vec3(0.055) * (0.45 + 0.55 * metal), clamp(curv_hi * 1.4, 0.0, 0.65));
		alb *= (1.0 - clamp(curv_lo * 0.70, 0.0, 0.36));
		rough = clamp(rough - curv_hi * 0.28 + curv_lo * 0.22, 0.08, 0.98);
		spec_val = clamp(0.50 + curv_hi * 0.45 - curv_lo * 0.24, 0.16, 0.92);
		float dust_w = clamp(v_vcol.b * dust_strength, 0.0, 0.75);
		alb = mix(alb, dust_tint, dust_w);
		rough = mix(rough, 0.90, dust_w * 0.75);
		metal *= (1.0 - dust_w * 0.55);
		spec_val = mix(spec_val, 0.22, dust_w * 0.65);
	}

	alb *= mix(0.68, 1.0, baked_ao);
	alb = mix(alb, alb * 0.52 + grime_tint * 0.48, grime_mask);
	rough = clamp(rough + grime_mask * 0.22, 0.08, 0.98);
	metal *= (1.0 - grime_mask * 0.45);
	spec_val = mix(spec_val, 0.20, grime_mask * 0.55);

	// Subtle unified upward-weighted SFU-free Schlick Fresnel rim lift so props & chasm machinery catch skylight edges!
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float f1 = 1.0 - ndv;
	float f3 = f1 * f1 * f1;
	float up_w = smoothstep(-0.20, 0.70, v_world_nrm.y);
	float fres = f3 * (0.28 + 0.72 * up_w) * rim_strength * (1.0 - grime_mask * 0.65);

	float ao_out = clamp((1.0 - grime_mask * 0.58) * baked_ao, 0.22, 1.0);
	vec3 em = vec3(0.0);
	if (emission_energy > 0.001) {
		if (has_emission_tex) {
			em = texture(emission_tex, UV).rgb * emission_color * emission_energy;
		} else {
			em = emission_color * emission_energy;
		}
	}
	if (gi_strength > 0.001) {
		vec2 gi_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
		vec4 gi_s = texture(gi_tex, gi_uv);
		vec3 gi_col = gi_s.rgb * 2.0 * gi_strength;
		ao_out = clamp(ao_out * mix(0.50, 1.0, clamp((gi_s.a - 0.25) * 1.333333, 0.0, 1.0)), 0.22, 1.0);
		float gi_hemi = 0.55 + 0.45 * clamp(-v_world_nrm.y * 0.5 + 0.5, 0.0, 1.0);
		em += gi_col * max(alb, vec3(0.06)) * gi_hemi * 0.58 * ao_out;
		em += gi_col * f3 * (0.20 + 0.32 * metal) * 0.28 * ao_out;
	}

	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = clamp(metal, 0.0, 1.0);
	SPECULAR = spec_val;
	AO = ao_out;
	AO_LIGHT_AFFECT = 0.78;

	if (has_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}

	EMISSION = em + rim_color * alb * fres;
}
