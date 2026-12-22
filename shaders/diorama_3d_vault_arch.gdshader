shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible — Dedicated Overhead Vault Arch Cutaway PBR Shader (FoundryVaultArchesMM3D)
// Keeps diorama_3d_grounded_pbr.gdshader strictly 0-discard for full hardware Early-Z across 1,000+ props.
// Matches COLOR.rgb (R=AO, G=convex curvature [0.5 neutral], B=upward dust/soot) & gi_tex conventions,
// dissolving arch pixels crossing the camera-to-hero sightline corridor or near the camera via IGN dither.

uniform vec4 albedo_color : source_color = vec4(0.24, 0.25, 0.29, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.44;
uniform float metallic : hint_range(0.0, 1.0) = 0.78;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_albedo_tex = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal_tex = false;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.85;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_orm_tex = false;

uniform bool has_vcol_wear = true;
uniform float edge_wear_strength : hint_range(0.0, 0.65) = 0.30;
uniform float dust_strength : hint_range(0.0, 0.65) = 0.24;
uniform vec3 dust_tint : source_color = vec3(0.22, 0.19, 0.18);

uniform vec3 grime_tint : source_color = vec3(0.042, 0.038, 0.040);
uniform float grime_height : hint_range(0.05, 1.8) = 0.55;
uniform float grime_strength : hint_range(0.0, 0.9) = 0.44;
uniform float rim_strength : hint_range(0.0, 0.5) = 0.16;
uniform vec3 rim_color : source_color = vec3(0.92, 0.56, 0.28);

uniform sampler2D gi_tex : hint_default_black, filter_linear, repeat_disable;
uniform float gi_strength : hint_range(0.0, 2.0) = 0.0;
uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float foundry_mode : hint_range(0.0, 1.0) = 1.0;

uniform vec3 hero_world_pos = vec3(0.0, 1.15, 0.0);
uniform float fade_radius : hint_range(0.5, 16.0) = 3.4;
uniform float cam_near_fade : hint_range(0.5, 20.0) = 6.5;
uniform float cutaway_enabled : hint_range(0.0, 1.0) = 1.0;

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
	v_local_y = VERTEX.y;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_vcol = COLOR.rgb;
}

void fragment() {
	// 1. Camera-proximity & hero-sightline IGN dither cutaway.
	//    Camera-height guard (> 2.2m): Heroic OTS >= 2.55m enables cutaway, while _portrait_bg_cam fixed at 1.56m keeps solid arches.
	if (cutaway_enabled > 0.5 && (CAMERA_POSITION_WORLD.y - hero_world_pos.y) > 2.2) {
		vec3 seg_a = CAMERA_POSITION_WORLD;
		vec3 seg_b = hero_world_pos + vec3(0.0, 1.2, 0.0);
		vec3 ab = seg_b - seg_a;
		float ab_len2 = max(dot(ab, ab), 0.0001);
		float seg_t = clamp(dot(v_world_pos - seg_a, ab) / ab_len2, 0.0, 1.0);
		vec3 closest = seg_a + ab * seg_t;
		float dist_seg = length(v_world_pos - closest);
		float dist_cam = length(v_world_pos - seg_a);
		float r_fade = max(fade_radius, 0.5);
		float c_fade = max(cam_near_fade, 0.5);
		float sight_fade = 1.0 - smoothstep(r_fade * 0.22, r_fade * 0.64, dist_seg);
		float near_fade = 1.0 - smoothstep(c_fade * 0.45, c_fade, dist_cam);
		float cut_alpha = clamp(max(sight_fade, near_fade), 0.0, 0.96);
		if (cut_alpha > 0.001) {
			float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
			if (ign < cut_alpha) {
				discard;
			}
		}
	}

	// 2. Grounded PBR shading matching diorama_3d_grounded_pbr.gdshader COLOR.rgb wear conventions
	vec3 nw = normalize(v_world_nrm);
	vec3 alb = albedo_color.rgb;
	if (has_albedo_tex) {
		alb *= texture(albedo_tex, UV).rgb;
	}
	float rough = roughness;
	float metal = metallic;
	float baked_ao = 1.0;
	float spec_val = 0.50;
	float h_arch = 0.5;
	if (has_orm_tex) {
		vec4 orm_s = texture(orm_tex, UV);
		baked_ao *= mix(1.0, clamp(orm_s.r, 0.15, 1.0), 0.85);
		rough = clamp(rough * orm_s.g, 0.18, 0.98);
		metal = clamp(metal * orm_s.b, 0.0, 1.0);
		h_arch = orm_s.a;
	}

	float stone_mask = 1.0 - smoothstep(0.10, 0.30, metallic);
	float iron_w = 1.0 - stone_mask;
	if (has_vcol_wear) {
		baked_ao *= mix(0.42, 1.0, clamp(v_vcol.r, 0.0, 1.0));
		float curv = (v_vcol.g - 0.5) * 2.0 * edge_wear_strength;
		float curv_hi = max(curv, 0.0);
		float curv_lo = max(-curv, 0.0);
		// Sharpen forged wrought-iron collar/bolt/chain bevel highlights & recessed seam crevices
		float wear_gain = mix(1.22, 1.55, iron_w);
		vec3 bevel_lift = mix(vec3(0.020), vec3(0.036, 0.040, 0.052), iron_w) * (0.45 + 0.55 * metal);
		alb = mix(alb, alb * mix(1.16, 1.24, iron_w) + bevel_lift, clamp(curv_hi * wear_gain, 0.0, mix(0.46, 0.62, iron_w)));
		alb *= (1.0 - clamp(curv_lo * mix(0.70, 0.86, iron_w), 0.0, mix(0.36, 0.44, iron_w)));
		float r_floor = mix(0.34, 0.36, iron_w);
		rough = clamp(rough - curv_hi * mix(0.12, 0.24, iron_w) + curv_lo * mix(0.22, 0.28, iron_w), r_floor, 0.98);
		spec_val = clamp(mix(0.46, 0.42, iron_w) + curv_hi * mix(0.18, 0.36, iron_w) - curv_lo * mix(0.24, 0.28, iron_w), 0.16, 0.68);
		float dust_w = clamp(v_vcol.b * dust_strength, 0.0, 0.75);
		vec3 dust_cool = mix(dust_tint, vec3(dot(dust_tint, vec3(0.2126, 0.7152, 0.0722))) * vec3(0.84, 0.88, 0.96), 0.65);
		alb = mix(alb, dust_cool, dust_w);
		rough = mix(rough, 0.90, dust_w * 0.75);
		metal *= (1.0 - dust_w * 0.55);
		spec_val = mix(spec_val, 0.22, dust_w * 0.65);
	}

	// Bottom-up pier soot grime grounding the arch feet into masonry/flagstones
	float grime_n = vnoise(v_world_pos.xz * 2.8 + vec2(v_world_pos.y * 1.9, 0.0));
	float grime_edge = grime_height * (0.72 + grime_n * 0.56);
	float grime_mask = (1.0 - smoothstep(0.0, max(0.05, grime_edge), max(0.0, v_local_y))) * grime_strength;

	alb *= mix(0.68, 1.0, baked_ao);
	alb = mix(alb, alb * 0.52 + grime_tint * 0.48, grime_mask);
	rough = clamp(rough + grime_mask * 0.22, 0.08, 0.98);
	metal *= (1.0 - grime_mask * 0.45);
	spec_val = mix(spec_val, 0.20, grime_mask * 0.55);

	if (stone_mask > 0.5) {
		// Rebalance stone masonry & soffit to dark charred basalt / iron-ash with matte roughness
		float alb_l = dot(alb, vec3(0.2126, 0.7152, 0.0722));
		alb = mix(alb, vec3(alb_l) * vec3(0.90, 0.93, 1.00), 0.74) * 0.78;
		float mortar_cav = smoothstep(0.08, 0.48, h_arch);
		float bevel_lip = smoothstep(0.54, 0.84, h_arch) * (1.0 - smoothstep(0.84, 0.99, h_arch));
		alb = alb * mix(0.52, 1.02, mortar_cav) + alb * bevel_lip * 0.12;
		float soffit_char = clamp(-nw.y * 0.75 + 0.25, 0.0, 1.0) * smoothstep(0.8, 3.2, v_local_y);
		alb *= (1.0 - soffit_char * (0.55 + 0.45 * grime_n) * 0.44);
		baked_ao *= mix(0.56, 1.0, mortar_cav);
		rough = max(rough, mix(0.84, 0.96, soffit_char * 0.65));
		spec_val = min(mix(0.12, spec_val * 0.34, mortar_cav), 0.18);
	} else {
		// Dark forged wrought iron: pull warm tan/ochre saturation into dark slate-charcoal iron
		float alb_l = dot(alb, vec3(0.2126, 0.7152, 0.0722));
		alb = mix(alb, vec3(alb_l) * vec3(0.76, 0.80, 0.90), 0.78) * 0.58;
		float iron_under_soot = clamp(-nw.y * 0.65 + 0.20, 0.0, 1.0) * smoothstep(0.8, 3.0, v_local_y);
		alb *= (1.0 - iron_under_soot * (0.45 + 0.55 * grime_n) * 0.28);
		rough = clamp(rough, 0.38, 0.84);
		metal = clamp(metal * 0.82, 0.18, 0.62);
		spec_val = clamp(spec_val, 0.24, 0.58);
	}

	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float f1 = 1.0 - ndv;
	float f3 = f1 * f1 * f1;
	float ao_out = clamp((1.0 - grime_mask * 0.58) * baked_ao, 0.22, 1.0);

	// 3. Underside-weighted GI room-mood bounce & Foundry restrained crimson-ember under-glow
	vec3 em = vec3(0.0);
	if (gi_strength > 0.001) {
		vec2 gi_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
		vec4 gi_s = texture(gi_tex, gi_uv);
		vec3 gi_col = gi_s.rgb * 2.0 * gi_strength;
		float gi_l = dot(gi_col, vec3(0.2126, 0.7152, 0.0722));
		if (foundry_mode > 0.5) {
			gi_col = max(vec3(gi_l) + (gi_col - vec3(gi_l)) * mix(0.28, 0.24, stone_mask), vec3(0.0));
		}
		// Cool-damp amber room GI on both basalt stone & forged wrought-iron undersides so neither reads mustard-yellow
		float under_damp = clamp(-nw.y * 0.70 + 0.30, 0.0, 1.0);
		vec3 gi_cool = vec3(gi_l) * mix(vec3(0.68, 0.73, 0.86), vec3(0.64, 0.67, 0.78), stone_mask);
		vec3 gi_eff = mix(gi_col, gi_cool, under_damp * mix(0.68, 0.78, stone_mask));
		ao_out = clamp(ao_out * mix(0.50, 1.0, clamp((gi_s.a - 0.25) * 1.333333, 0.0, 1.0)), 0.22, 1.0);
		float gi_hemi = 0.45 + 0.55 * clamp(-nw.y * 0.65 + 0.35, 0.0, 1.0);
		vec3 gi_alb = max(alb, vec3(mix(0.028, 0.022, stone_mask)));
		vec3 gi_emit = gi_eff * gi_alb * gi_hemi * mix(0.28, 0.24, stone_mask) * ao_out;
		gi_emit += gi_eff * f3 * (0.20 + 0.26 * metal) * mix(0.18, 0.14, stone_mask) * ao_out;
		em += gi_emit / (vec3(1.0) + gi_emit * 0.55);
	}
	if (foundry_mode > 0.5) {
		float under_w = clamp(-nw.y * 0.76 + 0.24, 0.0, 1.0);
		float arch_h_w = smoothstep(0.6, 4.0, v_local_y);
		float curv_edge = has_vcol_wear ? clamp((v_vcol.g - 0.5) * 2.2, 0.0, 1.0) : 0.35;
		float bounce_mask = under_w * arch_h_w * (0.35 + 0.65 * grime_n) * ao_out;
		vec3 stone_ember = vec3(0.24, 0.030, 0.012) * bounce_mask * 0.18;
		vec3 iron_ember = vec3(0.24, 0.032, 0.014) * bounce_mask * 0.16;
		// Restrained crimson-ember under-bounce + cool slate-steel bevel catchlights on forged iron collars, rings & chains
		vec3 iron_under_rim = vec3(0.26, 0.042, 0.018) * max(alb, vec3(0.04)) * iron_w * under_w * (0.25 + 0.75 * f3) * (0.35 + 0.65 * curv_edge) * ao_out * 0.38;
		vec3 iron_steel_catch = vec3(0.32, 0.38, 0.50) * iron_w * f3 * (0.35 + 0.65 * curv_edge) * ao_out * 0.34;
		em += mix(iron_ember, stone_ember, stone_mask) + iron_under_rim + iron_steel_catch;
	}

	float curv_rim_boost = has_vcol_wear ? (1.0 + iron_w * clamp((v_vcol.g - 0.5) * 2.0, 0.0, 0.45) * 0.75) : 1.0;
	float rim_w = (0.30 + 0.70 * smoothstep(-0.45, 0.65, -nw.y * foundry_mode + nw.y * (1.0 - foundry_mode))) * rim_strength * curv_rim_boost * (1.0 - grime_mask * 0.65) * mix(0.65, 0.50, stone_mask);
	vec3 foundry_rim_col = mix(vec3(0.30, 0.36, 0.48), vec3(0.24, 0.036, 0.016), clamp(-nw.y * 0.75 + 0.25, 0.0, 1.0));
	foundry_rim_col = mix(foundry_rim_col, vec3(0.24, 0.032, 0.014), stone_mask);
	vec3 rim_tint = mix(rim_color, foundry_rim_col, foundry_mode);
	em += rim_tint * max(alb, vec3(mix(0.04, 0.025, stone_mask))) * f3 * rim_w;
	em += vec3(0.42, 0.58, 0.84) * f3 * smoothstep(0.08, 0.75, nw.y) * (1.0 - grime_mask * 0.55) * mix(0.22, 0.18, stone_mask);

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

	EMISSION = min(em, vec3(0.56));
}
