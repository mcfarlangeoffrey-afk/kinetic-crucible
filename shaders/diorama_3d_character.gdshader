shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.2 — Cinema-Grade BG3 / Diablo IV Dark-Fantasy Hero Character PBR Shader (Vulkan 1.3 Forward+ / AgX)
// Alpha-clip capable variant synced 100% with diorama_3d_character_opaque.gdshader (ZERO SFU exp/pow in void light()!)
//   0 = SKIN (Penner Curvature-Dependent Pre-Integrated RGB Subsurface Scattering + Dual-Lobe Dermal GGX Specular)
//   1 = HAIR / BEARD (Lit Marschner / Kajiya-Kay Dual-Band Anisotropic Strand Specular + Hero Multi-Scatter Rescue!)
//   2 = CLOTH / VELVET / FUR (Lit Energy-Conserving Charlie Micro-Fiber Sheen + Metallic Embroidery Seamlessly Supported!)
//   3 = LEATHER (Full-Grain Satin GGX + Convex Curvature Edge Burnishing + Recessed Stitch Grime)
//   4 = METAL (Forged Conductor GGX + Curvature Bright-Edge Wear + Forge Oil Cavity Grime + Cathedral HDRI Reflections)
//   5 = EYE (Ultra-Sharp Wet Cornea Catchlight + HDRI Reflection)
//   6 = GEM / ALCHEMICAL GLASS (Physical Fresnel Glass Rim + Restrained Alchemical Core)
//   7 = UNIFIED ENEMY PBR ATLAS (Hammered Iron + Matte Cloth/Leather + Packed ORM AO + Emissive Eyes/Furnace)

uniform int mat_class = 2; // 0:Skin, 1:Hair/Beard, 2:Cloth/Velvet/Fur, 3:Leather, 4:Metal, 5:Eye, 6:Gem/Glass, 7:Unified Enemy PBR Atlas
uniform bool has_albedo_tex = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

uniform bool has_normal_tex = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale : hint_range(0.0, 2.5) = 1.0;

uniform bool has_rough_tex = false;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 rough_channel = vec4(0.0, 1.0, 0.0, 0.0);
uniform float roughness_val : hint_range(0.02, 1.0) = 0.55;
uniform bool has_ao_tex = false;

uniform bool has_metal_tex = false;
uniform sampler2D metal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 metal_channel = vec4(0.0, 0.0, 1.0, 0.0);
uniform float metallic_val : hint_range(0.0, 1.0) = 0.0;

uniform bool has_emit_tex = false;
uniform sampler2D emit_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool use_alpha_clip = false;
uniform float alpha_thresh : hint_range(0.05, 0.95) = 0.28;

uniform bool has_vertex_ao = true;
uniform bool cloak_uv_flex = false;
uniform float ao_strength : hint_range(0.0, 1.2) = 0.88;

uniform vec3 emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_energy : hint_range(0.0, 6.0) = 0.0;

// Live World-Space Coupling & Real-Time Cloth/Hair Physics Uniforms
uniform vec3 move_vel_local = vec3(0.0, 0.0, 0.0);
uniform vec3 wind_vec_local = vec3(0.0, 0.0, 0.0);
uniform float wet_level : hint_range(0.0, 1.0) = 0.0;
uniform float oil_level : hint_range(0.0, 1.0) = 0.0;
uniform float fire_glow : hint_range(0.0, 1.0) = 0.0;
uniform float soot_level : hint_range(0.0, 1.0) = 0.0;
uniform float ember_grime_level : hint_range(0.0, 1.0) = 0.0;
uniform float feet_world_y = 0.0;
uniform float rim_boost : hint_range(0.0, 1.0) = 0.18;
uniform bool is_hero_doll = false;
uniform vec3 hero_rim_col : source_color = vec3(0.58, 0.78, 1.0);
uniform vec3 hero_accent_col : source_color = vec3(0.0, 0.0, 0.0);
uniform float hero_accent_amt : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D gi_tex : hint_default_black, filter_linear, repeat_disable;
uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float gi_rim_strength : hint_range(0.0, 2.0) = 0.0;
uniform float windup_glint : hint_range(0.0, 1.0) = 0.0;

uniform float tempered_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tempered_axis = vec3(0.0, 1.0, 0.0);
uniform float tempered_min = 0.0;
uniform float tempered_max = 1.0;

varying float v_ao;
varying float v_flex;
varying float v_curv;
varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying vec3 v_strand_view;
varying vec3 v_gi_col;
varying vec3 v_gi_grad;
varying float v_local_tempered_proj;
varying vec3 v_local_tempered_pos;

void vertex() {
	float flex = cloak_uv_flex ? smoothstep(0.18, 0.96, UV.y) : (has_vertex_ao ? clamp(UV2.x, 0.0, 1.0) : 0.0);
	float curv = has_vertex_ao ? clamp(UV2.y, 0.0, 1.0) : 0.5;
	float ao = has_vertex_ao ? clamp(COLOR.g, 0.24, 1.0) : 1.0;

	if (flex > 0.01) {
		float speed_m = clamp(length(move_vel_local), 0.0, 3.0);
		float wind_m = clamp(length(wind_vec_local), 0.0, 2.5);
		float motion_amp = 1.0 + speed_m * 0.55 + wind_m * 0.65;
		float freq = 3.0 + speed_m * 2.4 + wind_m * 3.2;
		float w1 = sin(TIME * freq - VERTEX.y * 6.2 + VERTEX.x * 4.4);
		float w2 = cos(TIME * (freq * 1.618) - VERTEX.y * 10.4 - VERTEX.z * 5.6 + VERTEX.x * 2.8);
		float billow_y = abs(w1) * 0.0045 * motion_amp + abs(move_vel_local.z) * 0.016;
		vec3 draft = vec3(
			(w1 * 0.013 + w2 * 0.0065) * motion_amp,
			billow_y,
			(w2 * 0.015 + w1 * 0.0055 + 0.004) * motion_amp
		);
		vec3 drag = -move_vel_local * 0.058 + wind_vec_local * 0.11;
		drag.x += -move_vel_local.x * 0.022 * (0.5 + 0.5 * w1);
		vec3 disp = clamp((draft + drag) * flex, vec3(-0.14), vec3(0.14));
		VERTEX += disp;
	}

	v_ao = ao;
	v_flex = flex;
	v_curv = curv;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 b_loc = length(BINORMAL) > 0.001 ? BINORMAL : vec3(0.0, -1.0, 0.0);
	v_strand_view = normalize((MODELVIEW_MATRIX * vec4(b_loc, 0.0)).xyz);
	vec3 t_axis_n = (dot(tempered_axis, tempered_axis) > 0.0001) ? normalize(tempered_axis) : vec3(0.0, 1.0, 0.0);
	v_local_tempered_proj = dot(VERTEX, t_axis_n);
	v_local_tempered_pos = VERTEX;

	// 4-tap finite-difference GI gradient in vertex() (0 extra fragment taps on Iris Xe, 0 SFU in light()!)
	v_gi_col = vec3(0.0);
	v_gi_grad = vec3(0.0);
	if (gi_rim_strength > 0.001) {
		vec2 inv_map = 1.0 / max(map_size_3d, vec2(1.0));
		vec2 guv = clamp(v_world_pos.xz * inv_map, vec2(0.002), vec2(0.998));
		vec2 d_uv = inv_map * 1.15;
		vec3 g_px = textureLod(gi_tex, clamp(guv + vec2(d_uv.x, 0.0), vec2(0.002), vec2(0.998)), 0.0).rgb * 2.0;
		vec3 g_nx = textureLod(gi_tex, clamp(guv - vec2(d_uv.x, 0.0), vec2(0.002), vec2(0.998)), 0.0).rgb * 2.0;
		vec3 g_pz = textureLod(gi_tex, clamp(guv + vec2(0.0, d_uv.y), vec2(0.002), vec2(0.998)), 0.0).rgb * 2.0;
		vec3 g_nz = textureLod(gi_tex, clamp(guv - vec2(0.0, d_uv.y), vec2(0.002), vec2(0.998)), 0.0).rgb * 2.0;
		v_gi_col = (g_px + g_nx + g_pz + g_nz) * 0.25;
		vec3 luma_w = vec3(0.299, 0.587, 0.114);
		vec2 grad = vec2(dot(g_px - g_nx, luma_w), dot(g_pz - g_nz, luma_w));
		float glen = length(grad);
		if (glen > 0.001) {
			v_gi_grad = vec3(grad / glen, clamp(glen * 2.2, 0.0, 1.0));
		}
	}
}

// Physically Based GGX Microfacet Specular Helpers (Karis height-correlated visibility -> 1 div vs 3!)
float ggx_d(float ndh, float a) {
	float a2 = a * a;
	float d = ndh * ndh * (a2 - 1.0) + 1.0;
	return a2 / max(3.14159265 * d * d, 0.0001);
}

float ggx_vis_karis(float ndv, float ndl, float a) {
	return 0.5 / max(mix(2.0 * ndl * ndv, ndl + ndv, a), 0.02);
}

vec3 fresnel_schlick(float cos_t, vec3 f0) {
	float t = clamp(1.0 - cos_t, 0.0, 1.0);
	float t2 = t * t;
	return f0 + (1.0 - f0) * (t2 * t2 * t);
}

void fragment() {
	vec4 tex_c = has_albedo_tex ? texture(albedo_tex, UV) : vec4(1.0);
	if (use_alpha_clip && tex_c.a < alpha_thresh) {
		discard;
	}

	vec3 alb = tex_c.rgb * albedo_color.rgb;
	float rough = roughness_val;
	float tex_ao = 1.0;
	float rough_tex_r = 1.0;
	if (has_rough_tex) {
		vec4 r_sample = texture(rough_tex, UV);
		rough_tex_r = r_sample.r;
		if (dot(rough_channel, vec4(1.0)) > 0.5) {
			rough = clamp(roughness_val * dot(r_sample, rough_channel), 0.04, 0.98);
		}
		if (has_ao_tex) {
			tex_ao = clamp(r_sample.r, 0.18, 1.0);
		}
	}
	float metal = metallic_val;
	if (has_metal_tex) {
		metal = clamp(metallic_val * dot(texture(metal_tex, UV), metal_channel), 0.0, 1.0);
	}

	if (has_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}

	// Compute screen-space geometric crease/bevel edge strictly in uniform control flow (Intel Iris Xe IGC safe!)
	float raw_ge = length(dFdx(NORMAL)) + length(dFdy(NORMAL));
	float geom_edge = smoothstep(0.06, 0.36, raw_ge);

	float ao = mix(1.0, v_ao, ao_strength);
	if (has_ao_tex && (mat_class == 2 || mat_class == 3 || mat_class == 4)) {
		float t_ao_w = mix(1.0, tex_ao, ao_strength);
		ao = min(ao, t_ao_w) * mix(1.0, t_ao_w, 0.20);
	}
	float curv_pos = clamp((v_curv - 0.5) * 2.0, 0.0, 1.0); // convex ridge (nose/ear/armor bevel)
	float curv_neg = clamp((0.5 - v_curv) * 2.0, 0.0, 1.0); // concave seam/pocket
	vec3 emit = vec3(0.0);
	float spec = 0.50;

	if (mat_class == 0) {
		// SKIN: Warm dermal hemoglobin crevice & scatter tint + regional pore roughness (ZERO fake unlit emission!)
		vec3 sss_crevice = mix(vec3(0.60, 0.28, 0.21), vec3(1.0), ao);
		alb *= sss_crevice;
		alb = mix(alb, alb * vec3(1.04, 0.96, 0.92), curv_pos * 0.28);
		rough = clamp(rough, 0.34, 0.82);
		metal = 0.0;
		spec = 0.28;
	} else if (mat_class == 1) {
		// HAIR / VIKING BEARD / LASHES / BROWS: Deep root/lock crevice AO + low IBL mirror wash so raven & chestnut stay dark!
		alb *= mix(0.42, 1.0, ao);
		rough = clamp(max(rough, 0.50), 0.48, 0.90);
		metal = 0.0;
		spec = 0.07;
	} else if (mat_class == 2) {
		// CLOTH / VELVET / EMBROIDERED BROCADE / WOLF FUR: Matte heavy wool/velvet (0.05 spec) + gleaming metallic gold thread!
		float is_gold_thread = smoothstep(0.35, 0.70, metal);
		if (!has_normal_tex) {
			vec2 tw = UV * 64.0;
			float twill = sin(tw.x * 6.2831853 + tw.y * 6.2831853) * 0.5 + 0.5;
			float rib = sin(tw.y * 12.5663706 - abs(sin(tw.x * 0.7853982)) * 2.2) * 0.5 + 0.5;
			float weave = mix(twill, rib, 0.45);
			alb *= mix(1.0, 0.86 + 0.24 * weave, 1.0 - is_gold_thread);
			rough = clamp(rough + (0.5 - weave) * 0.10 * (1.0 - is_gold_thread), 0.04, 0.98);
		}
		if (cloak_uv_flex) {
			float hem_grime = smoothstep(0.68, 0.98, UV.y) * (1.0 - is_gold_thread);
			alb = mix(alb, alb * 0.38 + vec3(0.022, 0.020, 0.018), hem_grime * 0.62);
			rough = mix(rough, 0.96, hem_grime * 0.55);
		}
		float crevice_2 = clamp(max(1.0 - ao, curv_neg * 0.70), 0.0, 1.0);
		alb *= mix(0.36, 1.0, ao);
		alb = mix(alb, alb * 0.62 + vec3(0.012, 0.011, 0.010), crevice_2 * 0.34 * (1.0 - is_gold_thread));
		rough = mix(clamp(max(rough, 0.78), 0.78, 0.96), clamp(rough, 0.18, 0.38), is_gold_thread);
		spec = mix(0.05, 0.88, is_gold_thread);
	} else if (mat_class == 3) {
		// FULL-GRAIN LEATHER & MIXED OAK/IRON WEAPONS: Warm rubbed leather burnishing + steel specular parity when metallic!
		float is_metal_3 = smoothstep(0.40, 0.75, metal);
		float crevice_3 = clamp(max(1.0 - ao, curv_neg * 0.75), 0.0, 1.0);
		alb *= mix(0.36, 1.0, ao);
		alb = mix(alb, alb * 0.56 + vec3(0.012, 0.011, 0.010), crevice_3 * 0.42);
		alb = mix(alb, alb * 1.15 + vec3(0.020, 0.014, 0.010), curv_pos * 0.40 * (1.0 - is_metal_3));
		alb = mix(alb, min(alb * 1.20 + vec3(0.040), vec3(0.84)), is_metal_3 * clamp(curv_pos * 0.55 + geom_edge * 0.65, 0.0, 1.0) * 0.50);
		rough = clamp(rough - curv_pos * 0.06 + crevice_3 * 0.14 - is_metal_3 * (geom_edge * 0.12 + curv_pos * 0.05), 0.20, 0.88);
		spec = mix(0.38, 0.88, is_metal_3);
	} else if (mat_class == 4) {
		// BATTLE-WORN FORGED METAL: Object-space hammered micro-pitting + sharper burnished bevel contrast + forge soot cavity grime!
		vec3 p_hm4 = v_local_tempered_pos * 34.0;
		float hm4_a = sin(p_hm4.x * 1.27 + sin(p_hm4.y * 1.53 + p_hm4.z * 1.11) * 1.45);
		float hm4_b = cos(p_hm4.y * 1.83 - sin(p_hm4.z * 1.41 - p_hm4.x * 1.67) * 1.35);
		float hm4_c = sin((p_hm4.x + p_hm4.z) * 3.15 + p_hm4.y * 2.75 + hm4_a * 1.2);
		float iron_dimple4 = clamp(0.5 + 0.28 * hm4_a + 0.22 * hm4_b, 0.0, 1.0);
		float iron_pit4 = smoothstep(0.55, 0.90, 0.5 - 0.28 * hm4_a - 0.22 * hm4_c);
		float crevice = clamp(max(1.0 - ao, curv_neg * 0.78), 0.0, 1.0);
		float edge_wear4 = clamp((curv_pos * 0.62 + geom_edge * 0.70) * (0.62 + 0.48 * iron_dimple4) * (1.0 - crevice * 0.65), 0.0, 1.0);
		alb *= mix(0.34, 1.0, ao);
		alb = mix(alb, alb * 0.50 + vec3(0.010, 0.010, 0.011), crevice * 0.52);
		alb *= mix(0.92, 0.76, iron_pit4 * 0.70) * mix(0.86, 1.02, iron_dimple4);
		alb = mix(alb, min(alb * 1.20 + vec3(0.032), vec3(0.76)), edge_wear4 * 0.48);
		rough = clamp(rough - edge_wear4 * 0.14 - smoothstep(0.62, 0.92, iron_dimple4) * 0.06 + iron_pit4 * 0.18 + (0.5 - iron_dimple4) * 0.08 + crevice * 0.30, 0.20, 0.86);
		metal = clamp(max(metal, 0.80) - crevice * 0.22 - iron_pit4 * 0.10, 0.42, 0.94);
		spec = 0.88;
	} else if (mat_class == 5) {
		// LIVING WET CORNEA EYE: Crisp moist off-white sclera + vivid iris + ultra-glossy HDRI cornea catchlight!
		alb *= mix(0.76, 1.0, ao);
		rough = 0.025;
		metal = 0.0;
		spec = 0.98;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.02;
		// Subtle natural wet ocular scatter keeps sclera & heterochromia irises alive inside brow-ridge PCF13 shadows!
		emit = alb * 0.11;
	} else if (mat_class == 7) {
		// Unified Diablo IV Enemy PBR Atlas & Gear: 3-regime separation (matte wool / satin leather / object-space hammered iron)!
		ao = mix(1.0, tex_ao, ao_strength);
		float is_metal = smoothstep(0.42, 0.72, metal);
		float is_leather = smoothstep(0.14, 0.34, metal) * (1.0 - is_metal);
		float is_cloth = clamp(1.0 - is_metal - is_leather, 0.0, 1.0);
		float cloth_w = 0.5 + 0.5 * sin(UV.x * 168.0 + UV.y * 132.0) * cos(UV.y * 156.0 - UV.x * 108.0);
		vec3 p_hm7 = v_local_tempered_pos * 34.0;
		float hm7_a = sin(p_hm7.x * 1.27 + sin(p_hm7.y * 1.53 + p_hm7.z * 1.11) * 1.45);
		float hm7_b = cos(p_hm7.y * 1.83 - sin(p_hm7.z * 1.41 - p_hm7.x * 1.67) * 1.35);
		float hm7_c = sin((p_hm7.x + p_hm7.z) * 3.15 + p_hm7.y * 2.75 + hm7_a * 1.2);
		float iron_g = clamp(0.5 + 0.28 * hm7_a + 0.22 * hm7_b, 0.0, 1.0);
		float iron_pit7 = smoothstep(0.55, 0.90, 0.5 - 0.28 * hm7_a - 0.22 * hm7_c);
		float crevice7 = clamp(max(1.0 - ao, curv_neg * 0.65), 0.0, 1.0);
		float edge_wear7 = clamp((curv_pos * 0.55 + geom_edge * 0.68) * (0.60 + 0.50 * iron_g) * (1.0 - crevice7 * 0.65), 0.0, 1.0);
		float l_edge7 = clamp(curv_pos * 0.65 + geom_edge * 0.42, 0.0, 1.0) * (1.0 - crevice7 * 0.60);
		alb *= mix(0.62, 1.0, ao);
		alb = mix(alb, alb * 0.68 + vec3(0.012, 0.011, 0.010), crevice7 * 0.26);
		alb *= mix(1.0, 0.90 + 0.16 * cloth_w, is_cloth);
		alb = mix(alb, alb * 1.14 + vec3(0.018, 0.012, 0.008), is_leather * l_edge7 * 0.50);
		alb *= mix(1.0, 0.86 + 0.20 * iron_g - 0.14 * iron_pit7, is_metal);
		alb = mix(alb, min(alb * 1.18 + vec3(0.030), vec3(0.78)), is_metal * edge_wear7 * 0.46);
		float r_cloth = clamp(max(rough, 0.78) + (0.5 - cloth_w) * 0.08, 0.78, 0.96);
		float r_leather = clamp(rough * 1.02 - l_edge7 * 0.07 + crevice7 * 0.14, 0.42, 0.86);
		float r_iron = clamp(rough * 0.88 + (0.5 - iron_g) * 0.14 + iron_pit7 * 0.16 - edge_wear7 * 0.13 - smoothstep(0.62, 0.92, iron_g) * 0.05 + crevice7 * 0.18, 0.20, 0.80);
		rough = r_cloth * is_cloth + r_leather * is_leather + r_iron * is_metal;
		metal = mix(0.0, clamp(metal * 1.05 - iron_pit7 * 0.06, 0.56, 0.92), is_metal);
		spec = 0.05 * is_cloth + 0.30 * is_leather + 0.88 * is_metal;
		if (has_emit_tex) {
			vec3 et = texture(emit_tex, UV).rgb;
			emit = et * emission_color * min(emission_energy, 4.5);
		} else if (emission_energy > 0.01) {
			emit = emission_color * min(emission_energy, 2.2);
		}
		// Material-aware muted slate-tinted grazing silhouette rim so dark enemies separate softly without stark white outlines!
		float f_e = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float f_e2 = f_e * f_e;
		float up_e = smoothstep(-0.10, 0.75, v_world_nrm.y);
		float e_rim_str = 0.05 * is_cloth + 0.08 * is_leather + 0.16 * is_metal;
		vec3 e_rim_tint = mix(vec3(0.32, 0.36, 0.42), alb, 0.55);
		emit += min(e_rim_tint * (f_e2 * f_e) * up_e * e_rim_str * (0.45 + 0.55 * ao), vec3(0.16));
	} else {
		// LUMINOUS ALCHEMICAL GLASS / GEM (restrained authentic glow, never blown-out neon!)
		alb *= mix(0.60, 1.0, ao);
		rough = 0.07;
		spec = 0.92;
		emit = emission_color * min(emission_energy, 2.2);
	}

	// LIVE ARENA ENVIRONMENTAL COUPLING (Grounds the hero directly into Water, Oil, Fire & Explosions!)
	float h_above_feet = max(0.0, v_world_pos.y - feet_world_y);
	float hem_wave = sin(v_world_pos.x * 9.0 + v_world_pos.z * 7.5) * 0.045;
	if (wet_level > 0.01 && mat_class != 5 && mat_class != 6) {
		// Knee-high wet darkening & slick glossy water film when wading through pools & waterfalls!
		float wet_top = (mat_class == 2 && v_flex > 0.15) ? 0.78 : 0.58;
		float wet_h = (1.0 - smoothstep(0.10, wet_top, h_above_feet + hem_wave)) * wet_level;
		alb *= mix(1.0, 0.48, wet_h);
		rough = mix(rough, 0.07, wet_h * 0.90);
		spec = mix(spec, 0.95, wet_h * 0.84);
		if (mat_class == 3 || mat_class == 4) {
			CLEARCOAT = max(CLEARCOAT, wet_h * 0.45);
			CLEARCOAT_ROUGHNESS = 0.08;
		}
	}
	if (oil_level > 0.01 && mat_class != 5 && mat_class != 6) {
		// Distinct viscous crude-oil coating & SFU-free cubic Fresnel petrol-iridescent sheen
		float oil_top = (mat_class == 2 && v_flex > 0.15) ? 0.64 : 0.50;
		float oil_h = (1.0 - smoothstep(0.08, oil_top, h_above_feet + hem_wave * 0.85)) * oil_level;
		alb = mix(alb, alb * 0.26 + vec3(0.006, 0.007, 0.009), oil_h * 0.92);
		rough = mix(rough, 0.045, oil_h * 0.94);
		spec = mix(spec, 0.98, oil_h * 0.92);
		CLEARCOAT = max(CLEARCOAT, oil_h * 0.72);
		CLEARCOAT_ROUGHNESS = 0.05;
		float o_f1 = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float o_f3 = o_f1 * o_f1 * o_f1;
		float o_ph = h_above_feet * 14.0 + o_f1 * 5.0;
		vec3 o_irid = vec3(0.14 + 0.10 * cos(o_ph), 0.16 + 0.10 * cos(o_ph + 2.1), 0.18 + 0.10 * cos(o_ph + 4.2));
		emit += o_irid * o_f3 * oil_h * 0.28;
	}
	float grime_crevice = clamp(max(1.0 - ao, curv_neg * 0.85), 0.0, 1.0);
	if (soot_level > 0.01 && mat_class != 5 && mat_class != 6) {
		// Live matte forge soot darkening crevices & dusting armor/cloth without graying eyes or glass
		float soot_crev = mix(0.46, 0.84, grime_crevice);
		float s_k = clamp(soot_level * soot_crev, 0.0, 0.82);
		alb = mix(alb, vec3(0.026, 0.025, 0.030), s_k);
		rough = max(rough, mix(rough, 0.94, s_k));
		metal = mix(metal, metal * 0.55, s_k * 0.65);
		spec = mix(spec, 0.14, s_k * 0.70);
	}
	if (ember_grime_level > 0.01 && mat_class != 5 && mat_class != 6) {
		// Subtle cooling forge embers smoldering strictly along crevices & hammered armor edges
		vec3 p_eg = v_local_tempered_pos * 26.0;
		float eg_n = 0.5 + 0.30 * sin(p_eg.x * 1.37 + cos(p_eg.y * 1.61 + p_eg.z * 1.19) * 1.4) + 0.20 * cos(p_eg.z * 1.93 - p_eg.y * 1.27);
		float eg_seam = smoothstep(0.32, 0.82, max(grime_crevice * 0.85, (curv_pos * 0.55 + geom_edge * 0.65) * 0.85)) * smoothstep(0.38, 0.78, eg_n);
		float eg_pulse = 0.78 + 0.22 * sin(TIME * 4.5 + v_world_pos.x * 5.2 + v_world_pos.z * 4.7 + eg_n * 3.0);
		float eg_cls = (mat_class == 0 || mat_class == 1) ? 0.18 : ((mat_class == 4 || mat_class == 7) ? 0.85 : 0.48);
		vec3 eg_col = mix(vec3(0.55, 0.07, 0.008), vec3(1.15, 0.34, 0.03), smoothstep(0.45, 0.88, eg_n));
		emit += min(eg_col * eg_seam * ember_grime_level * eg_cls * eg_pulse, vec3(0.68));
	}
	if (fire_glow > 0.01 && mat_class != 5) {
		// Restrained downward/grazing warm molten bounce from nearby ground blazes (NEVER turns faces orange!)
		float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float f1 = clamp(1.0 - ndv, 0.0, 1.0);
		float f3 = f1 * f1 * f1;
		float f4 = f3 * f1;
		float down_w = 0.35 + 0.65 * clamp(-v_world_nrm.y * 0.65 + 0.35, 0.0, 1.0);
		float flick = 0.88 + 0.12 * sin(TIME * 17.3 + v_world_pos.x * 3.1);
		float fg_scale = (mat_class == 0) ? 0.065 : ((mat_class == 1) ? 0.08 : 0.18);
		emit += vec3(1.0, 0.38, 0.06) * mix(f3, f4, 0.4) * down_w * fire_glow * fg_scale * flick;
	}
	if (is_hero_doll && mat_class != 5) {
		float f_h = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float f_h2 = f_h * f_h;
		float f_h3 = f_h2 * f_h;
		float f_rim = mix(f_h2, f_h3, 0.45);
		float up_w = smoothstep(-0.15, 0.72, v_world_nrm.y) * smoothstep(0.22, 0.90, h_above_feet);
		float fire_damp = 1.0 - fire_glow * 0.35;
		float h_gi_warmth = clamp((v_gi_col.r - v_gi_col.b) * 1.4, -1.0, 1.0);
		vec3 h_opp_rim = mix(vec3(0.96, 0.78, 0.44), vec3(0.52, 0.78, 1.0), h_gi_warmth * 0.5 + 0.5);
		vec3 adapt_hero_rim = mix(hero_rim_col, h_opp_rim, 0.32 * clamp(gi_rim_strength, 0.0, 1.0));
		float fur_damp = (mat_class == 2 && use_alpha_clip) ? 0.50 : 1.0;
		emit += min(adapt_hero_rim * f_rim * (0.30 + 0.70 * up_w) * rim_boost * (0.36 + 0.24 * metal) * (0.45 + 0.55 * ao) * fire_damp * fur_damp, vec3(0.48));
		if (hero_accent_amt > 0.01) {
			emit += hero_accent_col * hero_accent_amt * (f_h3 * 0.28 + metal * curv_pos * 0.22) * (0.45 + 0.55 * up_w);
		}
	}

	if (gi_rim_strength > 0.001 && mat_class != 5) {
		float g_ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float gf1 = 1.0 - g_ndv;
		float gf2 = gf1 * gf1;
		float gf_rim = mix(gf2, gf2 * gf1, 0.45);
		vec2 n_xz = v_world_nrm.xz;
		float n_xz_len = length(n_xz);
		float dir_align = (n_xz_len > 0.001 && v_gi_grad.z > 0.01)
			? smoothstep(-0.22, 0.88, dot(n_xz / n_xz_len, v_gi_grad.xy))
			: 0.45;
		float gi_dir_w = mix(0.45, dir_align, v_gi_grad.z);
		float gi_mag = dot(v_gi_col, vec3(0.299, 0.587, 0.114));
		vec3 gi_safe = v_gi_col / (1.0 + max(gi_mag - 1.25, 0.0) * 0.55);
		float gi_str = clamp(gi_rim_strength, 0.0, 1.5);
		float cls_scale = (mat_class == 0) ? 0.18 : ((mat_class == 1) ? 0.24 : ((mat_class == 7) ? 0.42 : 0.48));
		float side_w = 0.40 + 0.60 * clamp(1.0 - abs(v_world_nrm.y) * 0.65, 0.0, 1.0);
		float ao_gate = 0.50 + 0.50 * ao;
		vec3 gi_add = gi_safe * gf_rim * gi_dir_w * side_w * gi_str * cls_scale * (0.65 + 0.55 * metal) * ao_gate;
		gi_add += gi_safe * alb * (0.28 + 0.72 * gi_dir_w) * gi_str * ((mat_class == 0) ? 0.08 : 0.16) * ao_gate;
		// Upward warm/chromatic floor bounce on lower legs, boots & downward-facing armor undersides (cleanly clamped, keeps faces natural)
		float leg_h = 1.0 - smoothstep(0.10, 1.25, h_above_feet);
		float under_w = smoothstep(0.42, -0.55, v_world_nrm.y);
		float up_bounce = clamp(leg_h * (0.45 + 0.55 * under_w) + under_w * 0.30, 0.0, 1.0);
		float bounce_cls = (mat_class == 0) ? 0.05 : ((mat_class == 1) ? 0.06 : ((mat_class == 4 || mat_class == 7) ? 0.22 : 0.14));
		gi_add += gi_safe * (alb * 0.38 + vec3(0.08) * (0.40 + 0.60 * metal)) * up_bounce * gi_str * bounce_cls * ao_gate;
		emit += min(gi_add, vec3(1.15));
		// Subtle cool slate-steel grazing silhouette lift on dark shadowed backs where GI is near zero (squint-test readability!)
		float gf3 = gf2 * gf1;
		float dark_w = (1.0 - clamp(gi_mag * 2.6 * gi_dir_w, 0.0, 0.85)) * clamp(gi_rim_strength, 0.0, 1.0);
		float up_side = smoothstep(-0.20, 0.65, v_world_nrm.y);
		float back_lift = (mat_class == 7) ? mix(0.08, 0.16, smoothstep(0.35, 0.65, metal)) : ((mat_class == 4) ? 0.24 : ((mat_class == 2 && cloak_uv_flex) ? 0.21 : (is_hero_doll ? 0.18 : 0.14)));
		if (mat_class == 0) {
			back_lift = 0.06;
		} else if (mat_class == 2 && use_alpha_clip) {
			back_lift = 0.09;
		}
		float gi_warmth = clamp((v_gi_col.r - v_gi_col.b) * 1.4, -1.0, 1.0);
		vec3 opp_rim = mix(vec3(0.96, 0.78, 0.44), vec3(0.52, 0.78, 1.0), gi_warmth * 0.5 + 0.5);
		vec3 back_rim_col = (mat_class == 7) ? mix(vec3(0.32, 0.36, 0.42), alb, 0.55) : mix(vec3(0.54, 0.66, 0.84), opp_rim, 0.42);
		vec3 back_rim_cap = (mat_class == 7) ? vec3(0.16) : vec3(0.38);
		emit += min(back_rim_col * gf3 * (0.38 + 0.62 * up_side) * dark_w * back_lift * ao_gate, back_rim_cap);
	}

	if (!is_hero_doll && windup_glint > 0.005 && mat_class != 5) {
		float wg_ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float wg_f1 = 1.0 - wg_ndv;
		float wg_f3 = wg_f1 * wg_f1 * wg_f1;
		float wg_up = smoothstep(-0.10, 0.65, v_world_nrm.y);
		float wg_cls = (mat_class == 0) ? 0.14 : (0.28 + 0.34 * metal);
		emit += min(vec3(1.0, 0.90, 0.64) * wg_f3 * wg_up * windup_glint * wg_cls * (0.50 + 0.50 * ao), vec3(0.65));
	}

	if (tempered_amount > 0.001) {
		float t_span = max(tempered_max - tempered_min, 0.0001);
		float head_u = smoothstep(tempered_min, tempered_min + t_span, v_local_tempered_proj);
		float metal_heat = has_metal_tex ? smoothstep(0.18, 0.58, metal) : 1.0;
		float wood_mask = 1.0 - metal_heat;
		// Keep oak shaft & grip completely dark charred oak (subtly scorched near transition collar, zero glow!)
		float char_u = smoothstep(tempered_min - t_span * 0.20, tempered_min + t_span * 0.25, v_local_tempered_proj);
		float wood_dark = mix(0.84, 0.48, char_u);
		alb *= mix(1.0, wood_dark, wood_mask * tempered_amount);
		rough = mix(rough, max(rough, 0.90), char_u * wood_mask * tempered_amount);
		if (head_u > 0.001 && metal_heat > 0.001) {
			vec3 t_axis_f = (dot(tempered_axis, tempered_axis) > 0.0001) ? normalize(tempered_axis) : vec3(0.0, 1.0, 0.0);
			float t_rad = length(v_local_tempered_pos - t_axis_f * v_local_tempered_proj);
			float rad_u = smoothstep(0.08, 0.27, t_rad / max(t_span, 0.10)) * smoothstep(0.20, 0.56, head_u);
			// Object-space hammered forge-scale breakup (0 extra samplers, locked to weapon mesh during swings!)
			vec3 lp = v_local_tempered_pos * 28.0;
			float sc1 = sin(lp.x * 1.13 + sin(lp.y * 1.47 + lp.z * 0.91) * 1.6);
			float sc2 = cos(lp.y * 1.71 - sin(lp.z * 1.29 - lp.x * 1.37) * 1.5);
			float sc3 = sin((lp.x + lp.z) * 2.45 + lp.y * 2.10 + sc1 * 1.1);
			float scale_n = clamp(0.5 + 0.26 * sc1 + 0.16 * sc2 + 0.08 * sc3, 0.0, 1.0);
			// Preserve carved iron normal/AO/albedo silhouette detail under blackbody molten heat
			bool packed_arm = has_rough_tex && has_metal_tex && (rough_channel.g > 0.5) && (metal_channel.b > 0.5);
			float arm_ao = has_ao_tex ? tex_ao : (packed_arm ? clamp(rough_tex_r, 0.12, 1.0) : 1.0);
			float t_ao = clamp(ao * arm_ao, 0.12, 1.0);
			float t_alb_lum = clamp(dot(tex_c.rgb, vec3(0.299, 0.587, 0.114)), 0.0, 1.0);
			// Linear-space calibrated albedo luminance (source_color tex is already decoded from sRGB!)
			float crevice_k = smoothstep(0.10, 0.72, t_ao) * smoothstep(0.015, 0.24, t_alb_lum);
			float crust = smoothstep(0.32, 0.84, scale_n * 0.62 + (1.0 - rough) * 0.20 + clamp(t_alb_lum * 2.2, 0.0, 1.0) * 0.18);
			float t_detail = clamp(crevice_k * mix(0.14, 1.0, crust), 0.05, 1.0);
			vec3 N_t = normalize(NORMAL);
			float nm_edge = 0.0;
			if (has_normal_tex && length(TANGENT) > 0.001) {
				vec3 nm = NORMAL_MAP * 2.0 - 1.0;
				nm.xy *= normal_scale;
				nm_edge = clamp(length(nm.xy) * 1.45, 0.0, 1.0);
				N_t = normalize(TANGENT * nm.x + BINORMAL * nm.y + N_t * max(nm.z, 0.001));
			}
			float t_fres = 1.0 - max(dot(N_t, normalize(VIEW)), 0.0);
			float t_fres2 = t_fres * t_fres;
			float t_fres3 = t_fres2 * t_fres;
			float t_edge = clamp(curv_pos * 0.62 + nm_edge * 0.42 + geom_edge * 0.68 + t_fres2 * 0.68, 0.0, 1.0);
			float t_pulse = 0.91 + 0.06 * sin(TIME * 4.0 + v_local_tempered_proj * 5.0 + scale_n * 2.0) + 0.04 * cos(TIME * 6.7 - v_world_pos.y * 3.2);
			float head_grad = smoothstep(0.04, 0.94, head_u);
			float heat_base = clamp(head_grad * 0.78 + rad_u * 0.34, 0.0, 1.15);
			float heat = clamp((heat_base * (0.20 + 0.80 * t_detail) + t_edge * 0.42 * smoothstep(0.12, 0.58, heat_base) - (1.0 - t_ao) * 0.28) * t_pulse, 0.0, 1.0);
			vec3 c_cherry = vec3(0.62, 0.06, 0.008);
			vec3 c_tangerine = vec3(1.55, 0.38, 0.025);
			vec3 c_whitehot = vec3(2.45, 1.25, 0.38);
			vec3 bb = mix(vec3(0.0), c_cherry, smoothstep(0.12, 0.42, heat));
			bb = mix(bb, c_tangerine, smoothstep(0.42, 0.76, heat));
			float hot_zone = max(smoothstep(0.72, 0.96, head_u), rad_u * smoothstep(0.44, 0.72, head_u));
			float sharp_edge = clamp(t_fres3 * 1.18 + geom_edge * 0.95 + nm_edge * 0.40 + curv_pos * 0.55 + smoothstep(0.88, 1.0, head_u) * 0.80, 0.0, 1.0);
			float white_gate = smoothstep(0.56, 0.86, heat) * hot_zone * smoothstep(0.40, 0.86, sharp_edge) * smoothstep(0.18, 0.52, t_detail);
			float white_pulse = 0.88 + 0.12 * sin(TIME * 5.6 + v_world_pos.x * 4.0 + v_world_pos.z * 4.0 + scale_n * 1.5);
			bb = mix(bb, c_whitehot * white_pulse, white_gate);
			// Dark blackened forged iron base (~0.18x albedo) with oxidized matte forge-scale roughness (no waxy plastic sheen!)
			float head_mask = clamp(head_u + rad_u * 0.28, 0.0, 1.0) * metal_heat;
			float w_amt = head_mask * tempered_amount;
			alb = mix(alb, alb * 0.18, w_amt);
			metal = mix(metal, metal * 0.60, w_amt * (0.35 + 0.65 * heat));
			rough = mix(rough, mix(0.80, 0.48, heat), w_amt);
			spec = mix(spec, 0.24, w_amt * (0.45 + 0.55 * heat));
			emit *= mix(1.0, mix(0.20, 0.12, head_mask), tempered_amount);
			emit += bb * w_amt * (0.34 + 0.66 * smoothstep(0.0, 0.24, head_u));
			emit = min(emit, vec3(3.2));
		} else {
			// Dampen hero accent/rim on dark shaft while tempered so handle stays strictly dark charred oak
			emit *= mix(1.0, 0.22, tempered_amount);
		}
	}

	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.82;
	EMISSION = emit;
}

void light() {
	if (ATTENUATION >= 0.002) {
		// NORMAL, VIEW, LIGHT are already unit-length in Godot 4 Forward+ void light() (-30 inversesqrt SFU/px across 10 lights!)
		vec3 N = NORMAL;
		vec3 V = VIEW;
		vec3 L = LIGHT;
		float raw_ndl = dot(N, L);
		if (mat_class < 2 || mat_class == 5 || raw_ndl > (is_hero_doll ? -0.18 : -0.08)) {
			vec3 H = normalize(V + L);

			float ndl = max(raw_ndl, 0.0);
			float ndv = max(dot(N, V), 0.001);
			float ndh = max(dot(N, H), 0.0);
			float vdh = max(dot(V, H), 0.0);

			vec3 light_rad = LIGHT_COLOR * ATTENUATION;
			float curv_pos = clamp((v_curv - 0.5) * 2.0, 0.0, 1.0);
			float ao_d = mix(1.0, v_ao, 0.45);
			float f1 = clamp(1.0 - ndv, 0.0, 1.0);
			float f3 = f1 * f1 * f1;
			float f4 = f3 * f1;

			if (mat_class == 0) {
				// === CLASS 0: SFU-FREE WRAPPED DERMAL WARMTH & PRE-INTEGRATED SKIN SSS + DUAL-LOBE GGX SPECULAR ===
				float wrap_r = mix(0.28, 0.58, curv_pos);
				float wrap_g = mix(0.13, 0.27, curv_pos);
				float wrap_b = mix(0.06, 0.13, curv_pos);
				float diff_r = smoothstep(-wrap_r, 1.0, raw_ndl);
				float diff_g = clamp((raw_ndl + wrap_g) / (1.0 + wrap_g), 0.0, 1.0);
				float diff_b = clamp((raw_ndl + wrap_b) / (1.0 + wrap_b), 0.0, 1.0);
				float td = (raw_ndl + 0.06) * 2.941;
				float tb = max(0.0, 1.0 - td * td * 0.34);
				float term_band = (tb * tb * tb) * (0.26 + 0.46 * curv_pos);
				float back_wrap = smoothstep(-0.32, 0.18, raw_ndl) * (1.0 - smoothstep(0.05, 0.55, raw_ndl));
				vec3 dermal_scatter = vec3(0.20, 0.052, 0.020) * term_band + vec3(0.12, 0.036, 0.014) * back_wrap * (0.35 + 0.65 * curv_pos);
				vec3 sss_diff = vec3(diff_r, diff_g, diff_b) + dermal_scatter;
				DIFFUSE_LIGHT += (ALBEDO * sss_diff * 0.31830989) * light_rad * ao_d;

				float r1 = max(ROUGHNESS, 0.26);
				float r2 = min(ROUGHNESS + 0.28, 0.92);
				float a1 = r1 * r1;
				float a2 = r2 * r2;
				vec3 F = fresnel_schlick(vdh, vec3(0.028));
				float spec1 = ggx_d(ndh, a1) * ggx_vis_karis(ndv, ndl, a1);
				float spec2 = ggx_d(ndh, a2) * ggx_vis_karis(ndv, ndl, a2);
				SPECULAR_LIGHT += F * (spec1 * 0.62 + spec2 * 0.38) * ndl * light_rad;

			} else if (mat_class == 1) {
				// === CLASS 1: LIT MARSCHNER / KAJIYA-KAY DUAL-BAND ANISOTROPIC HAIR & BEARD ===
				float h_wrap = is_hero_doll ? 0.30 : 0.20;
				float hair_diff = clamp((raw_ndl + h_wrap) / (1.0 + h_wrap), 0.0, 1.0);
				DIFFUSE_LIGHT += (ALBEDO * hair_diff * 0.31830989) * light_rad * ao_d;
				if (is_hero_doll) {
					vec3 scatter_rad = LIGHT_COLOR * mix(0.26, 1.0, ATTENUATION);
					DIFFUSE_LIGHT += (ALBEDO * 0.22 * (1.0 - hair_diff * 0.72)) * scatter_rad * ao_d;
				}

				float silk_w = 1.0 - smoothstep(0.68, 0.82, ROUGHNESS);
				if (is_hero_doll) {
					silk_w = max(silk_w, 0.36);
				}
				if (silk_w > 0.01) {
					vec3 T_strand = normalize(v_strand_view);
					vec3 T1 = normalize(T_strand + N * 0.14);
					vec3 T2 = normalize(T_strand - N * 0.22);
					float dot1 = dot(T1, H);
					float dot2 = dot(T2, H);
					float sin1_sq = max(0.0, 1.0 - dot1 * dot1);
					float sin2_sq = max(0.0, 1.0 - dot2 * dot2);
					float s2 = sin1_sq * sin1_sq;
					float s4 = s2 * s2;
					float s8 = s4 * s4;
					float s16 = s8 * s8;
					float s32 = s16 * s16;
					float b2 = sin2_sq * sin2_sq;
					float b4 = b2 * b2;
					float b8 = b4 * b4;
					float b12 = b8 * b4;
					float light_vis = smoothstep(0.02, 0.42, raw_ndl);
					float lum_h = dot(ALBEDO, vec3(0.299, 0.587, 0.114));
					vec3 prim_col = mix(ALBEDO * 0.55 + vec3(0.032, 0.036, 0.048), vec3(0.76, 0.80, 0.86), smoothstep(0.32, 0.82, lum_h));
					SPECULAR_LIGHT += (prim_col * (s32 * 0.055) + ALBEDO * (0.90 * b12 * 0.085)) * silk_w * light_vis * light_rad * ao_d;
				}

			} else if (mat_class == 2 && METALLIC < 0.45) {
				// === CLASS 2: MATTE HEAVY WOOL / CRUSHED VELVET / WOLF FUR WITH GRAZING MICRO-FIBER SHEEN ===
				DIFFUSE_LIGHT += (ALBEDO * ndl * 0.31830989) * light_rad * ao_d;
				float graz = mix(f3, f4, 0.6) * smoothstep(0.0, 0.48, ndl);
				vec3 sheen_col = use_alpha_clip ? vec3(0.52, 0.44, 0.36) : vec3(0.46, 0.52, 0.62);
				vec3 sheen_tint = mix(ALBEDO * 1.20 + vec3(0.018), sheen_col, use_alpha_clip ? 0.10 : 0.12);
				float sheen_k = use_alpha_clip ? 0.075 : (is_hero_doll ? 0.110 : 0.078);
				SPECULAR_LIGHT += sheen_tint * graz * sheen_k * light_rad * ao_d;

			} else if (mat_class == 5) {
				// === CLASS 5: LIVING WET CORNEA EYE (Soft Ocular Wrap + Razor-Crisp Corneal Catchlight!) ===
				float eye_diff = clamp((raw_ndl + 0.34) * 0.74626866, 0.0, 1.0);
				DIFFUSE_LIGHT += (ALBEDO * eye_diff * 0.31830989) * light_rad;
				vec3 F = fresnel_schlick(vdh, vec3(0.048));
				float a = 0.001024; // 0.032^2
				SPECULAR_LIGHT += (ggx_d(ndh, a) * ggx_vis_karis(ndv, ndl, a) * F) * ndl * light_rad;

			} else if (mat_class == 7) {
				// Unified Enemy PBR void light(): Karis-GGX hammered iron + leather + wool Charlie sheen + crisp silhouette rim!
				vec3 f0 = mix(vec3(0.08 * SPECULAR_AMOUNT), ALBEDO, METALLIC);
				vec3 F = fresnel_schlick(vdh, f0);
				vec3 kd = (vec3(1.0) - F) * (1.0 - METALLIC);
				DIFFUSE_LIGHT += (kd * ALBEDO * (ndl * 0.31830989)) * light_rad * ao_d;

				float r = max(ROUGHNESS, 0.18);
				float a = r * r;
				vec3 spec_t = (ggx_d(ndh, a) * ggx_vis_karis(ndv, ndl, a) * F) * ndl;
				float sp_m = max(spec_t.r, max(spec_t.g, spec_t.b));
				spec_t *= 1.0 / (1.0 + sp_m * mix(0.38, 0.62, METALLIC));
				float cloth_sheen_w = (1.0 - smoothstep(0.08, 0.22, SPECULAR_AMOUNT)) * (1.0 - METALLIC);
				float cloth_graz = mix(f3, f4, 0.6) * smoothstep(0.0, 0.48, ndl);
				vec3 cloth_sheen = mix(ALBEDO * 1.18 + vec3(0.015), vec3(0.46, 0.50, 0.58), 0.10) * cloth_graz * 0.075 * cloth_sheen_w * ao_d;
				float rim_graz = mix(f3, f4, 0.4) * smoothstep(-0.08, 0.55, raw_ndl);
				vec3 rim_c = mix(vec3(0.32, 0.36, 0.42), ALBEDO, 0.55);
				float rim_w = smoothstep(0.08, 0.22, SPECULAR_AMOUNT);
				SPECULAR_LIGHT += (spec_t + cloth_sheen + rim_c * rim_graz * (0.03 + 0.06 * METALLIC) * rim_w) * light_rad;

			} else {
				// === CLASSES 3/4/6 & GOLD BROCADE EMBROIDERY: FULL CONDUCTOR / DIELECTRIC KARIS-GGX PBR ===
				vec3 f0 = mix(vec3(0.08 * SPECULAR_AMOUNT), ALBEDO, METALLIC);
				vec3 F = fresnel_schlick(vdh, f0);
				vec3 kd = (vec3(1.0) - F) * (1.0 - METALLIC);
				DIFFUSE_LIGHT += (kd * ALBEDO * (ndl * 0.31830989)) * light_rad * ao_d;

				float r = max(ROUGHNESS, 0.14);
				float a = r * r;
				vec3 spec_t = (ggx_d(ndh, a) * ggx_vis_karis(ndv, ndl, a) * F) * ndl;
				float sp_m = max(spec_t.r, max(spec_t.g, spec_t.b));
				spec_t *= 1.0 / (1.0 + sp_m * mix(0.38, 0.62, METALLIC));
				SPECULAR_LIGHT += spec_t * light_rad;
			}

			if (is_hero_doll && mat_class != 5 && mat_class != 7) {
				float h_rim = f3 * smoothstep(-0.18, 0.52, raw_ndl);
				float rim_k = (mat_class == 0) ? 0.06 : ((mat_class == 2 && use_alpha_clip) ? 0.05 : (0.11 + 0.14 * METALLIC));
				vec3 h_rim_tint = mix(ALBEDO * 0.65 + hero_rim_col * 0.35, hero_rim_col, 0.45 + 0.35 * METALLIC);
				SPECULAR_LIGHT += h_rim_tint * h_rim * rim_boost * rim_k * light_rad * ao_d;
			}
		}
	}
}
