shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible — First-Person Weapon Viewmodel Shader (Early-Z Opaque, SFU-free)
// Preserves full PBR steel/oak texture detail along the shaft & grip while restricting Heavy Charge
// / Sweet-Spot blackbody ember heating strictly to the forged hammer head (v_local_y >= head_y_min).

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_albedo_tex = false;
uniform vec4 albedo_color : source_color = vec4(1.0);

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal_tex = false;
uniform float normal_scale : hint_range(0.0, 2.0) = 1.05;

uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_rough_tex = false;
uniform vec4 rough_channel = vec4(0.0, 1.0, 0.0, 0.0);
uniform float roughness_val : hint_range(0.0, 1.0) = 0.55;

uniform sampler2D metal_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_metal_tex = false;
uniform vec4 metal_channel = vec4(0.0, 0.0, 1.0, 0.0);
uniform float metallic_val : hint_range(0.0, 1.0) = 0.65;

uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_ao_tex = false;
uniform vec4 ao_channel = vec4(1.0, 0.0, 0.0, 0.0);

uniform float head_y_min = 0.84;
uniform float head_y_max = 0.96;
uniform float charge_01 : hint_range(0.0, 1.0) = 0.0;
uniform float sweet_spot : hint_range(0.0, 1.0) = 0.0;
uniform float heat_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float rim_strength : hint_range(0.0, 0.5) = 0.14;
uniform vec3 env_bounce_col : source_color = vec3(0.24, 0.14, 0.08);
uniform float bellows_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float moonlight_expose : hint_range(0.0, 1.0) = 0.0;

varying float v_local_y;
varying vec3 v_local_pos;
varying vec3 v_world_nrm;

vec3 eval_forge_heat(float t) {
	vec3 c_cherry = vec3(0.45, 0.04, 0.008);
	vec3 c_ember  = vec3(0.92, 0.24, 0.03);
	vec3 c_gold   = vec3(1.18, 0.56, 0.10);
	vec3 col = mix(c_cherry, c_ember, smoothstep(0.05, 0.52, t));
	return mix(col, c_gold, smoothstep(0.52, 1.0, t));
}

void vertex() {
	v_local_y = VERTEX.y;
	v_local_pos = VERTEX;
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
	float tex_ao = has_ao_tex ? clamp(dot(texture(ao_tex, UV), ao_channel), 0.18, 1.0) : 1.0;
	rough = clamp(rough, 0.16, 0.96);
	metal = clamp(metal, 0.0, 1.0);

	// Screen-space geometric bevel/crease edge in strictly uniform control flow (Intel Iris Xe IGC safe)
	float raw_ge = length(dFdx(NORMAL)) + length(dFdy(NORMAL));
	float geom_edge = smoothstep(0.06, 0.36, raw_ge);

	float crevice = clamp(1.0 - tex_ao, 0.0, 1.0);
	float is_iron = smoothstep(0.35, 0.72, metal);

	// SFU-free hammered-iron micro-pitting & burnished bevel edge wear matching diorama_3d_character.gdshader
	vec3 p_hm = v_local_pos * 34.0;
	float hm_a = sin(p_hm.x * 1.27 + sin(p_hm.y * 1.53 + p_hm.z * 1.11) * 1.45);
	float hm_b = cos(p_hm.y * 1.83 - sin(p_hm.z * 1.41 - p_hm.x * 1.67) * 1.35);
	float hm_c = sin((p_hm.x + p_hm.z) * 3.15 + p_hm.y * 2.75 + hm_a * 1.2);
	float iron_dimple = clamp(0.5 + 0.28 * hm_a + 0.22 * hm_b, 0.0, 1.0);
	float iron_pit = smoothstep(0.55, 0.90, 0.5 - 0.28 * hm_a - 0.22 * hm_c);
	float edge_wear = clamp(geom_edge * 0.82 * (0.62 + 0.48 * iron_dimple) * (1.0 - crevice * 0.65), 0.0, 1.0);

	// ORM.R crevice soot grounding + hammered-iron patina breakup
	alb *= mix(0.40, 1.0, tex_ao);
	alb = mix(alb, alb * 0.52 + vec3(0.010, 0.010, 0.011), crevice * 0.45);
	alb *= mix(1.0, mix(0.92, 0.78, iron_pit * 0.65) * mix(0.88, 1.0, iron_dimple), is_iron);
	alb = mix(alb, min(alb * 1.20 + vec3(0.032), vec3(0.78)), is_iron * edge_wear * 0.44);
	rough = clamp(rough + crevice * 0.24 + is_iron * (iron_pit * 0.14 + (0.5 - iron_dimple) * 0.07 - edge_wear * 0.09), 0.18, 0.96);
	metal = clamp(metal - crevice * 0.18 * metal - is_iron * iron_pit * 0.06, 0.0, 1.0);

	// Head-only thermal mask (crisp oak/steel handle below head_y_min stays completely un-glowing!)
	float head_mask = smoothstep(head_y_min, max(head_y_max, head_y_min + 0.02), v_local_y);
	float luma = dot(alb, vec3(0.2126, 0.7152, 0.0722));
	// Concentrate ember heat onto struck iron bevels & crevices without flattening PBR texture
	float edge_heat = smoothstep(0.06, 0.42, luma) * 0.55 + 0.45;
	float charge_amt = clamp(charge_01, 0.0, 1.0);
	float sweet_amt = clamp(sweet_spot, 0.0, 1.0);
	float heat_w = head_mask * max(charge_amt * 0.55, sweet_amt);

	// SFU-free cubic Fresnel rim blending cool-slate vs. warm-furnace bevel rim contrast
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float f1 = 1.0 - ndv;
	float f3 = f1 * f1 * f1;
	vec3 env_rim = mix(vec3(0.40, 0.48, 0.60), env_bounce_col * 2.05, 0.58) * (0.84 + 0.16 * clamp(bellows_pulse, 0.0, 1.0));
	vec3 steel_rim = mix(env_rim, vec3(0.95, 0.52, 0.18), heat_w) * alb * f3 * rim_strength * (0.65 + 0.55 * metal) * (0.45 + 0.55 * tex_ao);

	vec3 em = vec3(0.0);
	if (heat_w > 0.005) {
		float bevel_rim = 0.42 + 0.58 * clamp(f1 * 1.4, 0.0, 1.0);
		float heat_t = clamp(charge_amt * 0.55 + sweet_amt * (0.35 + 0.10 * heat_pulse), 0.0, 1.0);
		float v_a = abs(sin(v_local_pos.x * 26.0 + v_local_pos.y * 18.0 + sin(v_local_pos.z * 21.0) * 1.4));
		float v_b = abs(sin(v_local_pos.z * 31.0 - v_local_pos.y * 14.0 + v_local_pos.x * 9.0));
		float rune_vein = (1.0 - smoothstep(0.04, 0.18, min(v_a, v_b))) * (0.55 + 0.45 * heat_pulse);
		float em_cap = mix(0.11, 0.24, sweet_amt) * (0.86 + 0.14 * heat_pulse);
		alb = mix(alb, alb * vec3(1.12, 0.92, 0.76), heat_w * 0.20);
		em = eval_forge_heat(heat_t) * head_mask * (edge_heat * bevel_rim + rune_vein * 0.62) * em_cap;
		em = min(em, vec3(0.36, 0.17, 0.05));
	}

	float m_align = smoothstep(-0.10, 0.85, dot(normalize(v_world_nrm), normalize(vec3(0.2688, 0.6184, -0.7385))));
	vec3 moon_rim = vec3(0.32, 0.45, 0.66) * m_align * f3 * (0.35 + 0.65 * metal) * clamp(moonlight_expose, 0.0, 1.0) * (1.0 - heat_w * 0.65);
	moon_rim = min(moon_rim, vec3(0.16, 0.22, 0.30));

	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.54;
	AO = tex_ao;
	AO_LIGHT_AFFECT = 0.78;
	if (has_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
	EMISSION = em + steel_rim + moon_rim;
}
