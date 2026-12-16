shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible — True 3D Painterly PBR Dungeon World Wall Shader (Cutaway-Enabled Variant)
// Identical shading to diorama_3d_world.gdshader, adding foreground south-wall cutaway discard
// strictly on wall materials so floors/cliffs/trim keep full hardware Early-Z & free depth prepass!

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float uv_scale = 0.165;
uniform bool use_mesh_uv = false;
uniform bool is_wall_surface = true;
uniform bool is_cliff_surface = false;
uniform float normal_depth : hint_range(0.0, 2.5) = 1.25;
uniform float rough_bias : hint_range(-0.4, 0.4) = 0.0;
uniform float parallax_depth : hint_range(0.0, 0.25) = 0.0;

uniform vec3 biome_tint : source_color = vec3(0.95, 0.97, 1.04);
uniform vec3 moss_tint : source_color = vec3(0.18, 0.36, 0.24);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.35;
uniform float wet_sheen : hint_range(0.0, 1.0) = 0.14;

uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;
uniform vec3 hero_world_pos = vec3(0.0, 1.15, 0.0);
uniform float cutaway_enabled = 1.0;
uniform float cutaway_rx = 4.8;
uniform float cutaway_rz = 6.4;
uniform float foundry_mode : hint_range(0.0, 1.0) = 0.0;
uniform float bellows_pulse : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying vec3 v_vert_col;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_vert_col = COLOR.rgb;
}

void fragment() {
	// 1. Smart Foreground Wall Cutaway: when Hero steps behind a tall southern wall, smoothly peel the upper wall
	//    away with crisp interleaved gradient noise so Hero & enemies are NEVER obscured in the overhead diorama camera!
	//    v10 Camera-Height Guard: strictly active only for elevated overhead cameras (> 4.5m above hero), so the
	//    eye-level 360-degree reverse portrait backdrop camera sees 100% solid Gothic South walls when facing North!
	if (cutaway_enabled > 0.5 && (CAMERA_POSITION_WORLD.y - hero_world_pos.y) > 4.5) {
		float dz = v_world_pos.z - hero_world_pos.z;
		float dx = abs(v_world_pos.x - hero_world_pos.x);
		float dy = v_world_pos.y - hero_world_pos.y;
		float rx = max(cutaway_rx, 1.5);
		float rz = max(cutaway_rz, 2.0);
		if (dz > 0.55 && dz < rz && dx < rx && dy > 0.72) {
			float cone = (1.0 - smoothstep(rx * 0.34, rx, dx)) * smoothstep(0.55, 1.45, dz) * (1.0 - smoothstep(rz * 0.74, rz, dz));
			float h_cut = smoothstep(0.72, 1.55, dy);
			float cut_alpha = cone * h_cut * 0.90;
			float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
			if (ign < cut_alpha) {
				discard;
			}
		}
	}

	// 2. World-space UV selection (seamless multi-tile projection destroys 1x1 grid repetition!)
	vec2 sample_uv = UV;
	if (!use_mesh_uv) {
		vec3 an = abs(v_world_norm);
		if (an.y >= an.x && an.y >= an.z) {
			sample_uv = v_world_pos.xz * uv_scale;
		} else if (an.x >= an.z) {
			sample_uv = vec2(v_world_pos.z, -v_world_pos.y) * uv_scale;
		} else {
			sample_uv = vec2(v_world_pos.x, -v_world_pos.y) * uv_scale;
		}
		if (parallax_depth > 0.001) {
			vec3 vd = normalize(CAMERA_POSITION_WORLD - v_world_pos);
			vec2 p_dir;
			if (an.y >= an.x && an.y >= an.z) {
				p_dir = -vd.xz / max(abs(vd.y), 0.42);
			} else if (an.x >= an.z) {
				p_dir = vec2(-vd.z, vd.y) / max(abs(vd.x), 0.42);
			} else {
				p_dir = vec2(-vd.x, vd.y) / max(abs(vd.z), 0.42);
			}
			float h0 = textureLod(orm_tex, sample_uv, 1.0).a;
			sample_uv += p_dir * (parallax_depth * uv_scale * (1.0 - h0));
		}
	}

	vec3 alb = texture(albedo_tex, sample_uv).rgb;
	vec3 nrm_map = texture(normal_tex, sample_uv).rgb;
	vec4 orm_s = texture(orm_tex, sample_uv);
	vec3 orm = orm_s.rgb;

	// 3. Multi-scale world-space geological weathering & Diablo IV soot/damp tonal breakup (1 cached LUT tap!)
	vec4 wn = texture(noise_lut, v_world_pos.xz * 0.030);
	float lut_ok = step(wn.r + wn.b, 1.98);
	float m1 = mix(0.45, wn.r, lut_ok);
	float m2 = mix(0.45, wn.g, lut_ok);
	float patch_n = m1 * 0.62 + m2 * 0.38;
	vec3 temp_shift = mix(vec3(0.90, 0.95, 1.08), vec3(1.09, 1.00, 0.90), m1);
	alb *= biome_tint * temp_shift * mix(0.78, 1.18, patch_n) * v_vert_col;

	// 3b. SFU-Free Zero-Extra-Tap Overhead Shadow Gobos: Cathedral Vault (Abbey) vs Diagonal Iron Gantry Trusses (Foundry)
	float fm = clamp(foundry_mode, 0.0, 1.0);
	float bp_pulse = clamp(bellows_pulse, 0.0, 1.0);
	if (!is_cliff_surface && (parallax_depth > 0.001 || is_wall_surface)) {
		float gobo_abbey = 1.0;
		if (fm < 0.99) {
			vec2 gp = v_world_pos.xz + vec2(-v_world_pos.y * 0.38, v_world_pos.y * 0.52);
			float rib_a = abs(fract((gp.x * 0.42 + gp.y * 0.28) * 0.159155) * 2.0 - 1.0);
			float rib_b = abs(fract((gp.x * 0.18 - gp.y * 0.44 + 1.4) * 0.159155) * 2.0 - 1.0);
			float vault_arch = smoothstep(0.16, 0.86, rib_a * 0.62 + rib_b * 0.38);
			float sky_drift = m1 * 0.65 + m2 * 0.35;
			gobo_abbey = mix(0.72, 1.16, smoothstep(0.18, 0.84, vault_arch * 0.62 + sky_drift * 0.38));
		}
		float gobo_foundry = 1.0;
		if (fm > 0.01) {
			vec2 gpf_raw = v_world_pos.xz + vec2(-v_world_pos.y * 0.26, v_world_pos.y * 0.36);
			vec2 gpf = vec2(gpf_raw.x * 0.883 + gpf_raw.y * 0.469, -gpf_raw.x * 0.469 + gpf_raw.y * 0.883);
			float girder_x = smoothstep(0.14, 0.34, abs(fract(gpf.x * 0.152789) * 2.0 - 1.0));
			float girder_z = smoothstep(0.10, 0.28, abs(fract(gpf.y * 0.108225 + 0.16) * 2.0 - 1.0));
			float truss_grid = mix(0.70, 1.08, girder_x * (0.66 + 0.34 * girder_z));
			float smoke_haze = m1 * 0.60 + m2 * 0.40;
			gobo_foundry = truss_grid * mix(0.84, 1.12, smoke_haze);
		}
		alb *= mix(gobo_abbey, gobo_foundry, fm);
	}

	// 5-tier floor-junction distance via 1-op periodic wrap
	float wy = v_world_pos.y;
	float d_floor_all = (wy < 0.0) ? -wy : ((wy > 4.60) ? (wy - 4.60) : abs(fract(wy * 0.869565 + 0.5) - 0.5) * 1.15);

	// Subtle damp moss (Abbey) / dry scorched foundry soot & ash (Foundry) in darker crevices & wall bases
	float luma = dot(alb, vec3(0.299, 0.587, 0.114));
	float moss_mask = smoothstep(0.54, 0.84, m2 * 0.65 + (1.0 - m1) * 0.35) * smoothstep(0.08, 0.42, 1.0 - luma);
	if (is_wall_surface || is_cliff_surface) {
		float low_band_abbey = 1.0 - smoothstep(0.0, 2.6, max(0.0, v_world_pos.y));
		float low_band_foundry = 1.0 - smoothstep(0.0, 1.05, d_floor_all);
		moss_mask = clamp(moss_mask + mix(low_band_abbey * 0.22, low_band_foundry * 0.46, fm), 0.0, 1.0);
	}
	vec3 crevice_col = mix(moss_tint * (0.65 + luma * 0.85), vec3(0.032, 0.028, 0.028), fm);
	alb = mix(alb, crevice_col, moss_mask * mix(moss_amount * 0.48, max(moss_amount * 0.55, 0.36), fm));

	// 4. Grounding Contact Ambient Occlusion + Height-Driven Mortar Cavity Specular & Stone Bevel Crispness
	float vert_ao = clamp(dot(v_vert_col, vec3(0.3333)), 0.45, 1.0);
	float ao = orm.r * mix(0.80, 1.0, vert_ao);
	float h_stone = orm_s.a;
	float mortar_cav = smoothstep(0.08, 0.48, h_stone);
	float spec_val = 0.50;
	if (parallax_depth > 0.001) {
		float bevel_lip = smoothstep(0.54, 0.84, h_stone) * (1.0 - smoothstep(0.84, 0.99, h_stone));
		ao *= mix(0.78, 1.0, mortar_cav);
		alb *= mix(0.88, 1.05, mortar_cav) + bevel_lip * 0.055;
		spec_val = mix(0.16, 0.62, mortar_cav);
	}
	float rough = clamp(orm.g + rough_bias, 0.14, 0.98);
	float metal = orm.b;
	if (is_wall_surface && abs(v_world_norm.y) < 0.5) {
		float base_ao = mix(0.44, 1.0, smoothstep(0.0, 0.85, d_floor_all));
		ao *= base_ao;
		alb *= mix(0.66, 1.0, smoothstep(0.0, 0.72, d_floor_all));
	}
	if (is_cliff_surface && v_world_pos.y < 0.0) {
		float abyss_fade = clamp(1.0 - smoothstep(-0.1, -8.5, v_world_pos.y), 0.06, 1.0);
		alb *= abyss_fade;
		ao *= mix(0.22, 1.0, abyss_fade);
	}

	// Damp dungeon micro-puddles (suppressed on dry scorched Foundry walls/floors!)
	float eff_wet = wet_sheen * (1.0 - fm * 0.86);
	if (eff_wet > 0.01 && v_world_norm.y > 0.5) {
		float puddle_n = m1 * 0.58 + m2 * 0.42;
		float damp_halo = smoothstep(0.38, 0.68, m1) * clamp(eff_wet * 1.65, 0.0, 1.0);
		float mirror_puddle = smoothstep(0.54, 0.73, puddle_n) * clamp(0.48 + eff_wet * 1.35, 0.0, 1.0);
		float wet_w = clamp(damp_halo * 0.45 + mirror_puddle * 0.88, 0.0, 1.0);
		alb *= mix(1.0, 0.56, wet_w * 0.78);
		rough = mix(rough, mix(0.22, 0.075, mirror_puddle), wet_w * 0.90);
		spec_val = mix(spec_val, 0.88, wet_w * 0.88);
	}
	if (fm > 0.01) {
		float soot_g = smoothstep(0.48, 0.86, m2 * 0.60 + (1.0 - m1) * 0.40);
		alb = mix(alb, alb * vec3(0.64, 0.58, 0.56), soot_g * 0.34 * fm);
		rough = mix(rough, clamp(rough + 0.14, 0.30, 0.98), soot_g * 0.45 * fm);
		spec_val = mix(spec_val, 0.22, soot_g * 0.42 * fm);
	}

	// 5. Real-time Smooth 3D Fog of War + Hitman Blueprint Architectural Memory!
	vec2 fov_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 fov = texture(fov_tex, fov_uv).rgb;
	float vis = max(fov.r, pan_reveal);
	float expl = max(fov.g, vis);
	float bp = fov.b;

	float vis_mult = mix(0.04, mix(0.38, 1.0, smoothstep(0.05, 0.60, vis)), smoothstep(0.02, 0.42, expl));
	vec3 final_alb = alb * vis_mult;
	if (expl > 0.05 && vis < 0.85) {
		float mem_w = smoothstep(0.05, 0.45, expl) * (1.0 - smoothstep(0.15, 0.80, vis));
		float ml = dot(final_alb, vec3(0.299, 0.587, 0.114));
		final_alb = mix(final_alb, vec3(ml * 0.78, ml * 0.88, ml * 1.12), mem_w * 0.45);
	}
	vec3 final_emit = vec3(0.0);
	if (fm > 0.01 && is_wall_surface && abs(v_world_norm.y) < 0.5) {
		// Subtle warm breathing furnace bounce kissing lower foundry masonry (zero glow on flat cutaway wall_cap!)
		float pulse_breath = 0.58 + 0.42 * bp_pulse;
		float lower_wall = (1.0 - smoothstep(0.0, 1.45, d_floor_all)) * (0.55 + 0.45 * m1);
		final_emit += vec3(0.44, 0.14, 0.024) * lower_wall * pulse_breath * fm * vis_mult * 0.36;
	}

	if (bp > 0.05 && expl < 0.55 && pan_reveal < 0.5) {
		float bp_w = bp * (1.0 - smoothstep(0.15, 0.55, expl));
		float rim_grid = smoothstep(0.92, 0.98, abs(sin(v_world_pos.x * 1.5708)) * 0.5 + abs(sin(v_world_pos.z * 1.5708)) * 0.5);
		vec3 bp_col = vec3(0.14, 0.28, 0.48) * (0.45 + 0.55 * luma) + vec3(0.18, 0.48, 0.78) * rim_grid * 0.35;
		final_alb = mix(final_alb, bp_col, bp_w * 0.72);
		final_emit += vec3(0.05, 0.14, 0.26) * bp_w * (0.4 + 0.6 * abs(v_world_norm.y));
	}

	float expl_w = smoothstep(0.05, 0.5, expl);
	ALBEDO = final_alb;
	NORMAL_MAP = nrm_map;
	NORMAL_MAP_DEPTH = normal_depth * mix(0.35, 1.0, expl_w);
	AO = ao;
	AO_LIGHT_AFFECT = 0.84;
	ROUGHNESS = mix(0.92, rough, expl_w);
	METALLIC = metal * smoothstep(0.1, 0.6, expl);
	SPECULAR = spec_val * mix(0.35, 1.0, expl_w);
	EMISSION = final_emit;
}
