shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, fog_disabled;

// Kinetic Crucible — Grimdark Dark-Fantasy Iron Colossus Unified Shader (Intel Iris Xe Safe)
// Drives all 3 slots on foundry_colossus_kaiju.glb via mat_slot:
//  - mat_slot = 0: Deep blackened wrought iron (fine forged pitting, razor-tight bevel highlights gated by
//                  orm.b metal mask so matte black volcanic basalt rocks stay 0-sheen matte charcoal,
//                  downward-gated molten caldera bounce + tight boiling waterline glow at lava_y = -18.5)
//  - mat_slot = 1: Heavily soot-tarnished dark oxidized antique bronze (horn bands, studs, internal gears)
//  - mat_slot = 2: Brooding turbulent coal-bed & molten blood-ember furnace heart deep behind chest bars,
//                  razor-narrow crimson-ember visor eye slits, and hairline fuller trace (emit_tex gated)

uniform int mat_slot = 2; // 0 = blackened iron & basalt, 1 = oxidized dark bronze, 2 = furnace_ember
uniform float charge_01 : hint_range(0.0, 1.0) = 0.25;
uniform float act_heat : hint_range(0.0, 1.0) = 0.0;
uniform vec3 violet_col : source_color = vec3(0.28, 0.025, 0.04); // Deep charred ember-maroon idle trough
uniform vec3 plasma_col : source_color = vec3(1.0, 0.42, 0.05);   // Deep smoldering forge-gold crest
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D emit_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool use_normal_tex = false;
uniform bool use_orm_tex = false;
uniform bool use_emit_tex = false;
uniform bool use_noise_lut = false;
uniform vec3 base_tint : source_color = vec3(0.45, 0.43, 0.42);
uniform float lava_y = -18.5;
uniform float metallic_scale : hint_range(0.0, 1.0) = 0.92;
uniform float roughness_floor : hint_range(0.0, 1.0) = 0.72;
uniform vec3 lava_bounce_col : source_color = vec3(1.0, 0.24, 0.02);

varying vec3 v_local_pos;
varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying vec3 v_vcol;

void vertex() {
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_vcol = COLOR.rgb;
}

void fragment() {
	vec3 wn = normalize(v_world_nrm);
	vec3 an = abs(wn);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float ndv = clamp(abs(dot(wn, view_dir)), 0.0, 1.0);
	float graze = 1.0 - ndv;
	float fres3 = graze * graze * graze;

	// Unpack lossless baked COLOR_0 (R=AO down to 0.20, G=curvature, B=upward volcanic ash)
	float v_ao = mix(0.20, 1.0, clamp(v_vcol.r, 0.0, 1.0));
	float v_curv = clamp(v_vcol.g, 0.0, 1.0);
	float v_dust = clamp(v_vcol.b, 0.0, 1.0);

	// Fine-grain dominant-axis planar forged iron pitting & soot (NO large low-freq cow-print blotches!)
	vec2 p_uv = (an.y >= an.x && an.y >= an.z) ? v_world_pos.xz
		: ((an.x >= an.z) ? vec2(v_world_pos.z, -v_world_pos.y)
		                  : vec2(v_world_pos.x, -v_world_pos.y));
	vec4 n_med = use_noise_lut ? texture(noise_lut, p_uv * 0.55) : vec4(0.5);
	vec4 n_fin = use_noise_lut ? texture(noise_lut, p_uv * 1.55) : vec4(0.5);
	float grime = clamp(n_med.r * 0.50 + n_fin.g * 0.50, 0.0, 1.0);

	// Baked PBR textures
	vec3 tex_alb = texture(albedo_tex, UV).rgb;
	vec3 orm = use_orm_tex ? texture(orm_tex, UV).rgb : vec3(1.0, roughness_floor, metallic_scale);
	float total_ao = clamp(v_ao * mix(0.26, 1.0, orm.r), 0.14, 1.0);
	// Distinguish forged iron/metal (orm.b >= 0.25) from ultra-matte volcanic basalt rock & charred timber (orm.b ~ 0.0)!
	float is_metal = use_orm_tex ? smoothstep(0.08, 0.26, orm.b) : 1.0;

	// BC5/RG-safe normal reconstruction + crisp fine forged hammering/pitting
	vec2 nxy = use_normal_tex ? (texture(normal_tex, UV).xy * 2.0 - vec2(1.0)) : vec2(0.0);
	if (use_noise_lut && mat_slot != 2) {
		float gd_x = texture(noise_lut, p_uv * 1.55 + vec2(0.018, 0.0)).g - n_fin.g;
		float gd_y = texture(noise_lut, p_uv * 1.55 + vec2(0.0, 0.018)).g - n_fin.g;
		nxy += vec2(gd_x, gd_y) * 0.55;
	}
	if (use_normal_tex || (use_noise_lut && mat_slot != 2)) {
		float nz = sqrt(max(0.04, 1.0 - clamp(dot(nxy, nxy), 0.0, 0.96)));
		NORMAL_MAP = normalize(vec3(nxy, nz)) * 0.5 + vec3(0.5);
		NORMAL_MAP_DEPTH = (mat_slot == 2) ? 0.90 : 1.25;
	}

	float eff_charge = clamp(charge_01 + act_heat * 0.22, 0.0, 1.0);
	float h_above = v_world_pos.y - lava_y;
	float up_face = smoothstep(0.05, 0.85, wn.y);

	// Razor-tight sharp bevel wear ONLY (never brightens broad convex pauldron domes or matte basalt rocks!)
	float sharp_edge = smoothstep(0.76, 0.96, v_curv) * (0.55 + 0.45 * grime) * is_metal;

	// Whisper-subtle cold cavern-slate grazing rim ONLY on sharp upper metal silhouettes (<= 0.045, zero chalky silver!)
	vec3 slate_rim = vec3(0.24, 0.26, 0.30) * fres3 * up_face * (0.20 + 0.80 * sharp_edge) * total_ao * is_metal * 0.14;

	// Strictly downward-gated molten caldera under-bounce (upward/front rock & thigh faces stay PITCH-DARK!)
	float down_face = smoothstep(0.25, -0.75, wn.y);
	float lava_height = smoothstep(22.0, 0.0, h_above);
	float lava_flick = 0.86 + 0.14 * sin(TIME * 2.2 + v_world_pos.x * 0.34 - v_world_pos.z * 0.28);
	vec3 lava_bounce = lava_bounce_col * down_face * (0.20 + 0.80 * lava_height) * (0.65 + 0.35 * grime) * lava_flick * mix(0.22, 0.42, total_ao) * (1.0 + act_heat * 0.22);

	// Razor-tight boiling molten waterline contact glow strictly within 0.0..1.4m of lava_y (-18.5m)!
	float wl_band = smoothstep(1.45, -0.10, h_above) * smoothstep(-2.4, -0.25, h_above);
	float wl_crust = smoothstep(0.22, 0.84, n_med.g * 0.60 + n_fin.r * 0.40);
	float wl_side = 1.0 - smoothstep(0.45, 0.92, wn.y); // hugs vertical/angled submerged edges, never flat rock tops!
	vec3 waterline_glow = mix(lava_bounce_col, plasma_col, wl_crust * 0.55) * wl_band * wl_side * (0.35 + 0.65 * wl_crust) * lava_flick * 0.85;

	if (mat_slot == 0) {
		// Deep blackened forged medieval iron (ALBEDO ~0.04..0.09) + ultra-matte volcanic basalt rock (is_metal=0)
		vec3 soot_col = vec3(0.018, 0.017, 0.019);
		vec3 rust_col = vec3(0.075, 0.036, 0.018);
		vec3 edge_steel = vec3(0.18, 0.18, 0.19);
		vec3 ash_tint = vec3(0.055, 0.054, 0.056);

		float patina = clamp((1.0 - total_ao) * 0.72 + (1.0 - grime) * 0.22, 0.0, 0.90);
		float rust_m = smoothstep(0.60, 0.92, n_med.b) * is_metal * (1.0 - sharp_edge) * 0.28;
		vec3 alb = tex_alb * base_tint * mix(0.86, 1.12, grime);
		alb = mix(alb, rust_col, rust_m);
		alb = mix(alb, soot_col, patina * 0.52);
		alb = mix(alb, ash_tint, v_dust * 0.14);
		alb = mix(alb, edge_steel, sharp_edge * 0.35 * total_ao);
		alb *= total_ao;

		ALBEDO = alb;
		ROUGHNESS = clamp(max(orm.g, mix(0.92, roughness_floor, is_metal)) + (1.0 - grime) * 0.08 - sharp_edge * 0.12, 0.72, 0.96);
		METALLIC = clamp(orm.b * metallic_scale * (1.0 - patina * 0.25), 0.0, 0.42);
		SPECULAR = mix(0.10, 0.20, is_metal);
		AO = total_ao;
		AO_LIGHT_AFFECT = 0.90;
		EMISSION = min(lava_bounce + waterline_glow + slate_rim, vec3(0.75, 0.26, 0.08));
	} else if (mat_slot == 1) {
		// Heavily soot-tarnished dark oxidized antique bronze (horn bands, studs, internal furnace gears)
		vec3 tarnish_dark = vec3(0.035, 0.028, 0.020);
		vec3 bronze_edge = vec3(0.24, 0.17, 0.09);
		float patina = clamp((1.0 - total_ao) * 0.76 + (1.0 - grime) * 0.24, 0.0, 0.92);
		vec3 alb = tex_alb * base_tint * mix(0.85, 1.12, grime);
		alb = mix(alb, tarnish_dark, patina * 0.62);
		alb = mix(alb, bronze_edge, sharp_edge * 0.34 * total_ao);
		alb *= total_ao;

		ALBEDO = alb;
		ROUGHNESS = clamp(max(orm.g, roughness_floor) + (1.0 - grime) * 0.10 - sharp_edge * 0.10, 0.58, 0.90);
		METALLIC = clamp(orm.b * metallic_scale * (1.0 - patina * 0.30), 0.24, 0.68);
		SPECULAR = 0.22;
		AO = total_ao;
		AO_LIGHT_AFFECT = 0.90;
		EMISSION = min(lava_bounce * 0.90 + waterline_glow + slate_rim * 0.8, vec3(0.68, 0.24, 0.07));
	} else {
		// Brooding dark-fantasy cracked-coal furnace bed deep behind vertical chest bars, visor eyes & hairline fuller
		// Strictly gated by emit_tex so non-emissive surfaces stay dark blackened iron!
		float emit_mask = use_emit_tex ? clamp(texture(emit_tex, UV).r, 0.0, 1.0) : 1.0;
		vec3 base_alb = tex_alb * base_tint * mix(0.25, 1.0, total_ao);
		vec3 blood_ember = vec3(0.95, 0.18, 0.015);

		// Turbulent cracked-coal & licking inner flame modulation (kills smooth solid orange egg look!)
		float turb_spd = 1.8 + eff_charge * 1.5 + act_heat * 0.5;
		float n_fire_a = use_noise_lut ? texture(noise_lut, vec2(v_local_pos.x * 0.28 + TIME * 0.04, v_local_pos.y * 0.32 - TIME * 0.22)).g : 0.55;
		float n_fire_b = use_noise_lut ? texture(noise_lut, vec2(v_local_pos.x * 0.68 - TIME * 0.06, v_local_pos.y * 0.72 - TIME * 0.36)).r : 0.55;
		float wave = 0.5 + 0.5 * sin(v_local_pos.y * 1.15 - TIME * turb_spd + v_local_pos.x * 0.45);
		float flame = smoothstep(0.18, 0.92, n_fire_a * 0.45 + n_fire_b * 0.30 + wave * 0.30);

		// Deep charred ember-maroon slag crust -> molten blood-ember -> smoldering forge-gold flame pockets!
		vec3 coal_col = mix(violet_col, blood_ember, smoothstep(0.05, 0.62, flame * 0.75 + eff_charge * 0.40));
		vec3 ember_rgb = mix(coal_col, plasma_col, smoothstep(0.45, 0.96, flame * (0.42 + 0.58 * eff_charge)));

		// Strong dark-slag vs blazing-fissure contrast so the recessed furnace reads like real burning coals!
		float coal_contrast = mix(0.18, 1.18, clamp(flame * 0.78 + v_curv * 0.22, 0.0, 1.0));
		float pulse_amp = mix(1.65, 2.75, eff_charge) + flame * mix(0.35, 0.65, eff_charge);
		vec3 emit_raw = ember_rgb * emit_mask * pulse_amp * coal_contrast;
		vec3 emit_safe = min(emit_raw, vec3(2.85, 1.18, 0.16));

		ALBEDO = mix(base_alb * 0.32, base_alb * 0.14 + blood_ember * 0.12, emit_mask);
		ROUGHNESS = mix(0.80, 0.48, emit_mask);
		METALLIC = mix(0.30, 0.06, emit_mask);
		SPECULAR = 0.18;
		AO = total_ao;
		EMISSION = emit_safe + (lava_bounce + waterline_glow) * (1.0 - emit_mask);
	}
}
