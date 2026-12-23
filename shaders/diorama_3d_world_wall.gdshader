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

uniform sampler2D gi_tex : hint_default_black, filter_linear, repeat_disable;
uniform float gi_strength : hint_range(0.0, 2.5) = 0.0;
uniform sampler2D history_tex : hint_default_black, filter_linear, repeat_disable;
uniform float history_strength : hint_range(0.0, 1.5) = 0.0;
uniform sampler2D gobo_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 gobo_weights = vec4(0.0);
uniform float gobo_strength : hint_range(0.0, 0.85) = 0.0;
uniform float gobo_scale = 0.065;
uniform vec2 gobo_scroll = vec2(0.012, 0.007);
uniform float micro_shadow_strength : hint_range(0.0, 0.85) = 0.0;
uniform vec3 key_light_dir = vec3(-0.42, 0.78, -0.46);
uniform float fp_view : hint_range(0.0, 1.0) = 0.0;
uniform float ots_view : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D detail_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_detail_normal = false;
uniform float detail_normal_strength : hint_range(0.0, 1.0) = 0.44;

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
	//    v10 Camera-Height Guard: strictly active only for cameras > 2.2m above hero (Heroic OTS sits >= 2.55m
	//    above hero), while _portrait_bg_cam remains fixed at 1.56m (solid walls preserved when facing North)!
	if (cutaway_enabled > 0.5 && (CAMERA_POSITION_WORLD.y - hero_world_pos.y) > 2.2) {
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
	float pom_nrm_boost = 1.0;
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
			vec3 cam_vec = CAMERA_POSITION_WORLD - v_world_pos;
			float cam_d = length(cam_vec);
			vec3 vd = cam_vec / max(cam_d, 0.001);
			vec2 p_dir_1;
			vec2 p_dir_pom;
			if (an.y >= an.x && an.y >= an.z) {
				p_dir_1 = -vd.xz / max(abs(vd.y), 0.42);
				p_dir_pom = -vd.xz / max(abs(vd.y), 0.48);
			} else if (an.x >= an.z) {
				p_dir_1 = vec2(-vd.z, vd.y) / max(abs(vd.x), 0.42);
				p_dir_pom = vec2(-vd.z, vd.y) / max(abs(vd.x), 0.48);
			} else {
				p_dir_1 = vec2(-vd.x, vd.y) / max(abs(vd.z), 0.42);
				p_dir_pom = vec2(-vd.x, vd.y) / max(abs(vd.z), 0.48);
			}
			float pom_w = max(fp_view, ots_view) * (1.0 - smoothstep(5.5, 12.0, cam_d));
			float h0 = textureLod(orm_tex, sample_uv, 1.0).a;
			vec2 uv_1step = sample_uv + p_dir_1 * (parallax_depth * uv_scale * (1.0 - h0));
			if (pom_w > 0.01) {
				vec2 pom_delta = p_dir_pom * (parallax_depth * uv_scale * mix(1.0, 1.35, pom_w));
				vec2 step_uv = pom_delta * 0.25;
				float cur_layer = 0.0;
				float prev_layer = 0.0;
				vec2 uv_cur = sample_uv;
				float h_cur = 1.0 - textureLod(orm_tex, uv_cur, 0.0).a;
				float h_prev = h_cur;
				for (int pi = 0; pi < 4; pi++) {
					if (cur_layer < h_cur) {
						prev_layer = cur_layer;
						h_prev = h_cur;
						uv_cur += step_uv;
						cur_layer += 0.25;
						h_cur = 1.0 - textureLod(orm_tex, uv_cur, 0.0).a;
					}
				}
				float after_d = h_cur - cur_layer;
				float before_d = h_prev - prev_layer;
				float denom_p = after_d - before_d;
				float w_i = (abs(denom_p) > 0.0001) ? clamp(after_d / denom_p, 0.0, 1.0) : 0.0;
				vec2 uv_pom = uv_cur - step_uv * w_i;
				sample_uv = mix(uv_1step, uv_pom, pom_w);
				pom_nrm_boost = 1.0 + 0.16 * pom_w;
			} else {
				sample_uv = uv_1step;
			}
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

	// 3b. Overhead Shadow Gobos: 1-tap chapter gobo_atlas cookie when active, else zero-tap procedural fallback
	float fm = clamp(foundry_mode, 0.0, 1.0);
	float bp_pulse = clamp(bellows_pulse, 0.0, 1.0);
	float gobo_w_sum = gobo_weights.r + gobo_weights.g + gobo_weights.b + gobo_weights.a;
	if (!is_cliff_surface && gobo_strength > 0.001 && gobo_w_sum > 0.001) {
		vec2 k_proj = key_light_dir.xz / max(abs(key_light_dir.y), 0.35);
		vec2 guv = (v_world_pos.xz - k_proj * v_world_pos.y * 0.45) * gobo_scale + gobo_scroll * TIME;
		vec4 gs = texture(gobo_tex, guv);
		float inv_gw = 1.0 / max(gobo_w_sum, 0.001);
		float g_val = clamp(dot(gs, gobo_weights) * inv_gw, 0.0, 1.0);
		alb *= mix(1.0, mix(0.72, 1.22, g_val), gobo_strength * (abs(v_world_norm.y) < 0.5 ? 0.75 : 0.45));
		if (gobo_weights.a > 0.01 && abs(v_world_norm.y) < 0.5) {
			alb *= mix(vec3(1.0), vec3(0.94, 0.98, 1.08), smoothstep(0.60, 0.95, gs.a) * (gobo_weights.a * inv_gw) * gobo_strength * 0.45);
		}
	} else if (!is_cliff_surface && (parallax_depth > 0.001 || is_wall_surface)) {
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
		float low_band_foundry = 1.0 - smoothstep(0.0, 1.18, d_floor_all);
		moss_mask = clamp(moss_mask + mix(low_band_abbey * 0.22, low_band_foundry * 0.52, fm), 0.0, 1.0);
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
		alb *= mix(mix(0.88, 0.78, fm), 1.05, mortar_cav) + bevel_lip * mix(0.055, 0.088, fm);
		spec_val = mix(0.16, 0.62, mortar_cav);
		// 2-tap height micro-shadow along key_light_dir (0 taps when micro_shadow_strength == 0.0 in PERFORMANCE!)
		if (micro_shadow_strength > 0.001 && !use_mesh_uv) {
			vec3 ld = normalize(key_light_dir);
			vec3 an_m = abs(v_world_norm);
			vec2 l_step;
			float ndl_g;
			if (an_m.y >= an_m.x && an_m.y >= an_m.z) {
				l_step = ld.xz;
				ndl_g = abs(ld.y);
			} else if (an_m.x >= an_m.z) {
				l_step = vec2(ld.z, -ld.y);
				ndl_g = abs(ld.x);
			} else {
				l_step = vec2(ld.x, -ld.y);
				ndl_g = abs(ld.z);
			}
			vec2 ms_uv = (l_step / max(ndl_g, 0.45)) * (parallax_depth * uv_scale * 0.65);
			float hs1 = textureLod(orm_tex, sample_uv + ms_uv * 0.55, 0.5).a;
			float hs2 = textureLod(orm_tex, sample_uv + ms_uv * 1.15, 1.0).a;
			float occ_m = max(hs1 - h_stone, (hs2 - h_stone) * 0.72);
			float micro_sh = 1.0 - clamp(occ_m * 3.4, 0.0, 1.0) * micro_shadow_strength * 0.55;
			alb *= mix(1.0, micro_sh, 0.62);
			ao *= mix(1.0, micro_sh, 0.72);
		}
	}
	float rough = clamp(orm.g + rough_bias, 0.14, 0.98);
	float metal = orm.b;
	if (is_wall_surface && abs(v_world_norm.y) < 0.5) {
		float base_ao = mix(mix(0.44, 0.34, fm), 1.0, smoothstep(0.0, mix(0.85, 1.08, fm), d_floor_all));
		ao *= base_ao;
		alb *= mix(mix(0.66, 0.56, fm), 1.0, smoothstep(0.0, mix(0.72, 0.92, fm), d_floor_all));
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
		float soot_g = smoothstep(0.46, 0.86, m2 * 0.58 + (1.0 - m1) * 0.42);
		float mortar_soot = (1.0 - mortar_cav) * (0.52 + 0.48 * soot_g);
		// Subtle vertical ash-streak runoff on masonry walls for Title Vista & FP eye-level breakup
		float ash_streak = 0.0;
		if (is_wall_surface && abs(v_world_norm.y) < 0.5) {
			float sx_w = (abs(v_world_norm.x) >= abs(v_world_norm.z)) ? v_world_pos.z : v_world_pos.x;
			vec2 st_n = texture(noise_lut, vec2(sx_w * 0.34, v_world_pos.y * 0.075)).rg;
			float drip = smoothstep(0.44, 0.84, st_n.r * 0.68 + m2 * 0.32);
			float band_w = 0.45 + 0.55 * (1.0 - smoothstep(0.0, 2.2, d_floor_all));
			float ledge_drip = smoothstep(0.55, 0.92, st_n.g) * smoothstep(0.95, 2.8, d_floor_all);
			ash_streak = clamp((drip * band_w * 0.62 + ledge_drip * 0.28) * (0.65 + 0.35 * (1.0 - mortar_cav)), 0.0, 0.72);
		}
		alb = mix(alb, alb * vec3(0.60, 0.55, 0.53), soot_g * 0.34 * fm);
		alb = mix(alb, alb * vec3(0.48, 0.45, 0.44), clamp((mortar_soot * 0.46 + ash_streak * 0.40) * fm, 0.0, 0.64));
		ao *= mix(1.0, 0.78, clamp(mortar_soot * 0.45 + ash_streak * 0.28, 0.0, 1.0) * fm);
		rough = mix(rough, clamp(rough + 0.16, 0.30, 0.98), clamp(soot_g * 0.45 + mortar_soot * 0.38 + ash_streak * 0.30, 0.0, 1.0) * fm);
		spec_val = mix(spec_val, 0.19, clamp(soot_g * 0.42 + mortar_soot * 0.40 + ash_streak * 0.28, 0.0, 1.0) * fm);
	}

	// 4b. Persistent Battlefield History (strictly upward-normal-masked to horizontal non-wall steps/ledges; never smears vertically up walls/pillars)
	vec2 fov_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	float hist_up = smoothstep(0.55, 0.78, v_world_norm.y);
	if (history_strength > 0.001 && !is_cliff_surface && !is_wall_surface && hist_up > 0.001 && d_floor_all < 1.4) {
		float h_scorch = clamp(texture(history_tex, fov_uv).r * history_strength * hist_up * (1.0 - smoothstep(0.0, 1.35, d_floor_all)) * 0.62, 0.0, 1.0);
		if (h_scorch > 0.01) {
			float sc_n = h_scorch * (0.72 + 0.28 * m2);
			alb = mix(alb, vec3(0.032, 0.028, 0.026), sc_n * 0.75);
			rough = mix(rough, 0.94, sc_n * 0.82);
			spec_val = mix(spec_val, 0.14, sc_n * 0.72);
			ao *= mix(1.0, 0.76, sc_n);
		}
	}

	// 4c. Close-up eye-level stone/brick micro-grain, roughness variation & basalt detail normal (0 cost in Ch. I Iso!)
	float wall_vert_f = (is_wall_surface && abs(v_world_norm.y) < 0.5) ? 1.0 : 0.0;
	float close_w_gate = max(fp_view, fm * wall_vert_f * 0.58);
	if (close_w_gate > 0.05) {
		float cam_d_fp = length(CAMERA_POSITION_WORLD - v_world_pos);
		float near_w = (1.0 - smoothstep(3.0, 13.5, cam_d_fp)) * close_w_gate;
		if (near_w > 0.005) {
			vec2 mn_rg = texture(noise_lut, sample_uv * 4.6).rg;
			float micro_n = mn_rg.r;
			float mineral_g = mn_rg.g;
			float grain_mix = micro_n * 0.64 + mineral_g * 0.36;
			alb *= 1.0 + (grain_mix - 0.5) * 0.14 * near_w;
			float stone_sheen = (0.5 - grain_mix) * 0.18 + (1.0 - mortar_cav) * 0.16 * fm;
			rough = clamp(rough + stone_sheen * near_w, 0.24, 0.98);
			spec_val = mix(spec_val, clamp(0.18 + mortar_cav * 0.36 + (grain_mix - 0.5) * 0.14, 0.14, 0.60), near_w * fm * 0.62);
		}
		float near_n_w = (1.0 - smoothstep(1.8, 5.2, cam_d_fp)) * fp_view;
		if (has_detail_normal && near_n_w > 0.005) {
			vec2 dn_xy = (texture(detail_normal_tex, sample_uv * 5.25).rg * 2.0 - 1.0) * (detail_normal_strength * near_n_w * mix(0.55, 1.0, mortar_cav));
			vec3 nb = vec3(nrm_map.rg * 2.0 - 1.0, max(nrm_map.b * 2.0 - 1.0, 0.05));
			vec3 nc = normalize(vec3(nb.xy + dn_xy, nb.z));
			nrm_map = nc * 0.5 + 0.5;
			ao *= mix(1.0, mix(0.84, 1.04, mortar_cav), near_n_w * 0.65);
		}
	}

	// 5. Real-time Smooth 3D Fog of War + Hitman Blueprint Architectural Memory!
	vec3 fov = texture(fov_tex, fov_uv).rgb;
	float vis = max(fov.r, pan_reveal);
	float expl = max(fov.g, vis);
	float bp = fov.b;

	float unexp_floor = (foundry_mode > 0.5) ? mix(0.04, 0.14, fp_view) : 0.04;
	float vis_mult = mix(unexp_floor, mix(0.38, 1.0, smoothstep(0.05, 0.60, vis)), smoothstep(0.02, 0.42, expl));
	vec3 final_alb = alb * vis_mult;
	if (expl > 0.05 && vis < 0.85) {
		float mem_w = smoothstep(0.05, 0.45, expl) * (1.0 - smoothstep(0.15, 0.80, vis));
		float ml = dot(final_alb, vec3(0.299, 0.587, 0.114));
		final_alb = mix(final_alb, vec3(ml * 0.78, ml * 0.88, ml * 1.12), mem_w * 0.45);
	}
	vec3 final_emit = vec3(0.0);
	if (is_wall_surface && v_world_norm.y > 0.5) {
		// Subtle cool overhead slate/bevel sheen on cutaway wall caps so architectural mass reads cleanly instead of pitch-black voids
		float cap_ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float cap_f = 1.0 - cap_ndv;
		float cap_f2 = cap_f * cap_f;
		float cap_bevel = smoothstep(0.42, 0.85, h_stone) * 0.42 + 0.58;
		if (foundry_mode > 0.5 && v_world_norm.y > 0.85) {
			// Dark beveled cast-iron cutaway lip (0 extra samplers via fast analytic 2.0m tile edges)
			vec2 tile_uv = fract(v_world_pos.xz / 2.0);
			float dx_e = min(tile_uv.x, 1.0 - tile_uv.x);
			float dz_e = min(tile_uv.y, 1.0 - tile_uv.y);
			float edge_d = min(dx_e, dz_e);
			float outer_drop = smoothstep(0.0, 0.030, edge_d);
			float rim_bevel = smoothstep(0.016, 0.052, edge_d) * (1.0 - smoothstep(0.064, 0.108, edge_d));
			float inner_groove = smoothstep(0.098, 0.118, edge_d) * (1.0 - smoothstep(0.118, 0.142, edge_d));
			float is_interior = smoothstep(0.085, 0.155, edge_d);
			vec2 edge_dir = (dx_e < dz_e) ? vec2((tile_uv.x < 0.5) ? -1.0 : 1.0, 0.0) : vec2(0.0, (tile_uv.y < 0.5) ? -1.0 : 1.0);
			vec2 key_xz = key_light_dir.xz;
			float key_xz_len = max(length(key_xz), 0.001);
			float bevel_key = clamp(dot(edge_dir, key_xz / key_xz_len) * 0.5 + 0.5, 0.25, 1.0);
			// Matte weathered dark basalt/slate cutaway cap (no glossy metallic mirror or orange specular veins!)
			vec3 cap_base = final_alb * mix(0.92, 0.68, is_interior) * (0.86 + 0.14 * outer_drop) * (1.0 - inner_groove * 0.30);
			float cb_l = dot(cap_base, vec3(0.2126, 0.7152, 0.0722));
			cap_base = mix(vec3(cb_l) * vec3(0.94, 0.96, 1.04), cap_base, 0.40);
			vec3 stone_core = vec3(0.036, 0.039, 0.046) * (0.76 + 0.28 * m2) * cap_bevel;
			vec3 bevel_stone = vec3(0.095, 0.102, 0.118) * (0.68 + 0.44 * bevel_key) * (0.76 + 0.24 * m2);
			final_alb = mix(max(cap_base, stone_core * vis_mult), bevel_stone * vis_mult, rim_bevel * 0.48);
			final_emit += (vec3(0.018, 0.020, 0.026) * (0.20 + 0.40 * cap_f2) * is_interior + vec3(0.038, 0.042, 0.052) * rim_bevel * bevel_key * (0.35 + 0.45 * cap_f2)) * cap_bevel * vis_mult * 0.45;
			rough = max(rough, mix(0.92, 0.88, rim_bevel));
			metal = min(metal, 0.05);
			spec_val = min(spec_val, mix(0.18, 0.22, rim_bevel));
			ao *= mix(0.90, 1.0, rim_bevel) * (1.0 - inner_groove * 0.28);
		} else {
			vec3 cap_tint = mix(vec3(0.058, 0.072, 0.094), vec3(0.064, 0.070, 0.080), fm);
			final_alb = max(final_alb, cap_tint * cap_bevel * vis_mult);
			final_emit += cap_tint * (0.28 + 0.85 * cap_f2) * cap_bevel * vis_mult * 0.44;
			rough = min(rough, 0.72);
			spec_val = max(spec_val, 0.42);
		}
	} else {
		if (gi_strength > 0.001) {
			// True wall/closed-door-occluded 2D GI sampled from the open sub-texel directly facing this wall face (zero back-side bleed!)
			vec2 gi_uv = clamp((v_world_pos.xz + v_world_norm.xz * 0.50) / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
			vec4 gi_s = texture(gi_tex, gi_uv);
			vec3 gi_col = gi_s.rgb * 2.0 * gi_strength;
			float gi_ao = mix(0.45, 1.0, clamp((gi_s.a - 0.25) * 1.333333, 0.0, 1.0));
			ao *= gi_ao;
			float pulse_mod = 0.85 + 0.15 * bp_pulse;
			float lower_wall = (1.0 - smoothstep(0.0, 2.8, d_floor_all)) * 0.82 + 0.18;
			if (foundry_mode > 0.5) {
				float gi_l = dot(gi_col, vec3(0.2126, 0.7152, 0.0722));
				vec3 gi_mood = max(vec3(gi_l) + (gi_col - vec3(gi_l)) * 0.94, vec3(0.0));
				vec3 bounce_alb = max(final_alb, vec3(0.085) * vis_mult * mix(0.55, 1.0, gi_ao));
				vec3 gi_emit = gi_mood * bounce_alb * lower_wall * pulse_mod * vis_mult * 1.08;
				final_emit += gi_emit / (vec3(1.0) + gi_emit * 0.48);
			} else {
				vec3 bounce_alb = max(final_alb, vec3(0.075) * vis_mult);
				final_emit += gi_col * bounce_alb * lower_wall * pulse_mod * vis_mult * 0.92;
			}
		} else if (fm > 0.01 && is_wall_surface && abs(v_world_norm.y) < 0.5) {
			// Tiny fallback only when gi_strength <= 0.001 (pre-bind)
			float pulse_breath = 0.58 + 0.42 * bp_pulse;
			float lower_wall = (1.0 - smoothstep(0.0, 1.45, d_floor_all)) * (0.55 + 0.45 * m1);
			final_emit += vec3(0.44, 0.14, 0.024) * lower_wall * pulse_breath * fm * vis_mult * 0.36;
		}
		// Subtle upward warm molten-lava rim bounce & caustic tint on lower Foundry wall bricks (stronger near low Y / cliff edges)
		if (foundry_mode > 0.5 && abs(v_world_norm.y) < 0.65) {
			float low_y_w = 1.0 - smoothstep(-0.5, 2.9, wy);
			float low_brick = 1.0 - smoothstep(0.0, 1.55, d_floor_all);
			float rim_h = clamp(low_brick * (0.45 + 0.55 * low_y_w) + (is_cliff_surface ? low_y_w * 0.55 : 0.0), 0.0, 1.0);
			if (rim_h > 0.01) {
				float w_caust = 0.45;
				if (lut_ok > 0.5) {
					float wx = (abs(v_world_norm.x) >= abs(v_world_norm.z)) ? v_world_pos.z : v_world_pos.x;
					vec4 wlv = texture(noise_lut, vec2(wx * 0.11 + TIME * 0.010, wy * 0.13 - TIME * 0.062));
					w_caust = (1.0 - smoothstep(0.02, 0.28, wlv.b)) * 0.55 + wlv.r * 0.45;
				}
				vec3 lava_rim_col = mix(vec3(0.72, 0.15, 0.018), vec3(1.0, 0.36, 0.05), w_caust);
				float brick_catch = 0.52 + 0.48 * smoothstep(0.25, 0.80, h_stone);
				float cliff_boost = (is_cliff_surface && wy < 0.0) ? 1.35 : 1.0;
				final_emit += min(lava_rim_col * (0.28 + 0.72 * w_caust) * rim_h * brick_catch * cliff_boost * (0.82 + 0.26 * bp_pulse) * vis_mult * 0.18, vec3(0.32));
			}
		}
	}

	if (bp > 0.05 && expl < 0.55 && pan_reveal < 0.5) {
		float bp_w = bp * (1.0 - smoothstep(0.15, 0.55, expl)) * (1.0 - smoothstep(0.10, 0.65, fp_view));
		float rim_grid = smoothstep(0.92, 0.98, abs(sin(v_world_pos.x * 1.5708)) * 0.5 + abs(sin(v_world_pos.z * 1.5708)) * 0.5);
		vec3 bp_col = vec3(0.14, 0.28, 0.48) * (0.45 + 0.55 * luma) + vec3(0.18, 0.48, 0.78) * rim_grid * 0.35;
		final_alb = mix(final_alb, bp_col, bp_w * 0.72);
		final_emit += vec3(0.05, 0.14, 0.26) * bp_w * (0.4 + 0.6 * abs(v_world_norm.y));
	}

	float expl_w = smoothstep(0.05, 0.5, expl);
	float fp_nrm_floor = (foundry_mode > 0.5) ? mix(0.35, 0.80, fp_view) : 0.35;
	ALBEDO = final_alb;
	NORMAL_MAP = nrm_map;
	NORMAL_MAP_DEPTH = normal_depth * pom_nrm_boost * mix(fp_nrm_floor, 1.0, expl_w);
	AO = ao;
	AO_LIGHT_AFFECT = 0.84;
	ROUGHNESS = mix(0.92, rough, expl_w);
	METALLIC = metal * smoothstep(0.1, 0.6, expl);
	SPECULAR = spec_val * mix(0.35, 1.0, expl_w);
	EMISSION = final_emit;
}
