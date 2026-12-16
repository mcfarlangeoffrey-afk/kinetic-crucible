shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v7 — Museum-Grade Brushed Sterling-Mithril & Filigree Jewelry Shader
// Replaces rough battlefield armor shaders on Nyx's forehead circlet with razor-crisp
// micro-brushed precious silver reflecting cathedral_hdri_1k.hdr + soft edge Fresnel!

uniform vec3 base_metal_col : source_color = vec3(0.95, 0.97, 1.00);
uniform vec3 crevice_patina_col : source_color = vec3(0.28, 0.32, 0.42);
uniform vec3 rim_emit_col : source_color = vec3(0.76, 0.82, 0.94);
uniform float metallic_val : hint_range(0.0, 1.0) = 0.84;
uniform float roughness_val : hint_range(0.04, 0.65) = 0.23;
uniform float brush_strength : hint_range(0.0, 0.5) = 0.14;
uniform float clearcoat_val : hint_range(0.0, 1.0) = 0.56;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.52;
uniform float u_fire_glow : hint_range(0.0, 1.0) = 0.0;
uniform float u_chronos_glow : hint_range(0.0, 1.0) = 0.0;
uniform bool is_collar_trim = false;
uniform float engraving_strength : hint_range(0.0, 1.0) = 0.35;
uniform vec3 u_spell_flash_col : source_color = vec3(0.0);

varying float v_ao;
varying vec3 v_obj_pos;

void vertex() {
	v_ao = clamp(COLOR.g, 0.22, 1.0);
	v_obj_pos = VERTEX;
}

void fragment() {
	// Ultra-fine anisotropic jewelers' lathe micro-brush grain along the forged filigree bevel
	float brush = sin(UV.x * 260.0 + sin(UV.y * 42.0) * 1.8) * 0.5 + 0.5;
	float micro_pit = sin(v_obj_pos.x * 840.0) * cos(v_obj_pos.z * 920.0) * 0.5 + 0.5;
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float f1 = 1.0 - ndv;
	float rim_f = f1 * f1 * mix(1.0, f1, 0.6);

	if (is_collar_trim) {
		// v9 Muted Dark-Fantasy Collar Trim: completely kills neon collar-pipe glow with deep oxidized patina!
		float pat_c = smoothstep(0.32, 0.92, v_ao);
		vec3 alb = mix(crevice_patina_col * 0.55, base_metal_col, pat_c) * (0.94 + 0.08 * brush) * 0.48;
		float d_b = cos(UV.x * 260.0 + sin(UV.y * 42.0) * 1.8) * brush_strength * 0.18;
		vec3 n_ts = normalize(vec3(d_b, (micro_pit - 0.5) * brush_strength * 0.12, 1.0)) * 0.5 + 0.5;
		NORMAL_MAP = n_ts;
		NORMAL_MAP_DEPTH = 0.28;

		float rgh = max(clamp(roughness_val + (1.0 - brush) * 0.08 + (1.0 - pat_c) * 0.22, 0.16, 0.86), 0.56);
		vec3 emit = vec3(0.0);
		if (dot(u_spell_flash_col, u_spell_flash_col) > 0.00001) {
			emit += u_spell_flash_col * rim_f * 0.06;
		}

		ALBEDO = clamp(alb, vec3(0.02), vec3(0.75));
		METALLIC = min(metallic_val, 0.48);
		ROUGHNESS = rgh;
		SPECULAR = 0.34;
		CLEARCOAT = 0.06;
		CLEARCOAT_ROUGHNESS = 0.38;
		AO = mix(1.0, v_ao, max(ao_strength, 0.72));
		AO_LIGHT_AFFECT = 0.72;
		EMISSION = emit;
	} else {
		// v9 Forged Filigree Jewelry: chased scrollwork & brass micro-knurling relief + deep crevice patina!
		float pat_m = smoothstep(0.28, 0.88, v_ao);
		float k_a = sin(v_obj_pos.x * 1450.0 + v_obj_pos.y * 1450.0);
		float k_b = sin(v_obj_pos.x * 1450.0 - v_obj_pos.y * 1450.0 + v_obj_pos.z * 920.0);
		float knurl = k_a * k_b;
		float chase_wave = sin(UV.x * 96.0 + sin(UV.y * 28.0) * 2.2);
		float groove = smoothstep(0.35, 0.92, abs(chase_wave)) * (0.65 + 0.35 * knurl);
		float eng = engraving_strength;

		vec3 alb = mix(crevice_patina_col * 0.78, base_metal_col, pat_m);
		alb = mix(alb, crevice_patina_col * 0.72, (1.0 - groove) * eng * 0.36);
		alb *= (0.94 + 0.10 * brush + knurl * eng * 0.045);

		// Crisp chased filigree & knurling normal relief
		float d_b = cos(UV.x * 260.0 + sin(UV.y * 42.0) * 1.8) * brush_strength * 0.24;
		float d_eng_x = cos(UV.x * 96.0 + sin(UV.y * 28.0) * 2.2) * eng * 0.34
			+ cos(v_obj_pos.x * 1450.0 + v_obj_pos.y * 1450.0) * eng * 0.14;
		float d_eng_y = (micro_pit - 0.5) * brush_strength * 0.14
			+ cos(v_obj_pos.x * 1450.0 - v_obj_pos.y * 1450.0 + v_obj_pos.z * 920.0) * eng * 0.14;
		vec3 n_ts = normalize(vec3(d_b + d_eng_x, d_eng_y, 1.0)) * 0.5 + 0.5;
		NORMAL_MAP = n_ts;
		NORMAL_MAP_DEPTH = 0.42 + eng * 0.24;

		float rgh = clamp(roughness_val + (1.0 - brush) * 0.06 + (1.0 - pat_m) * 0.22 + (1.0 - groove) * eng * 0.14, 0.10, 0.62);

		// Subtle chamfer edge gleam + spell flash rim gleam
		vec3 emit = rim_emit_col * (0.03 + rim_f * 0.11) * pat_m;
		if (u_fire_glow > 0.01) {
			emit += vec3(1.0, 0.48, 0.14) * rim_f * u_fire_glow * 0.18;
		}
		if (u_chronos_glow > 0.01) {
			emit += vec3(0.36, 0.78, 1.0) * rim_f * u_chronos_glow * 0.24;
		}
		if (dot(u_spell_flash_col, u_spell_flash_col) > 0.00001) {
			emit += u_spell_flash_col * (0.08 + rim_f * 0.36) * (0.35 + 0.65 * pat_m);
		}

		ALBEDO = clamp(alb, vec3(0.04), vec3(0.99));
		METALLIC = metallic_val;
		ROUGHNESS = rgh;
		SPECULAR = 0.92;
		CLEARCOAT = clearcoat_val * pat_m * (0.72 + 0.28 * groove);
		CLEARCOAT_ROUGHNESS = 0.09;
		AO = mix(1.0, v_ao, ao_strength);
		AO_LIGHT_AFFECT = 0.62;
		EMISSION = emit;
	}
}
