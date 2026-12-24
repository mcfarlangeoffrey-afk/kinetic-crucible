shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible — True 3D Painterly PBR Dungeon World Shader (Vulkan Forward+ / Iris Xe Tuned)
// Features:
//  - World-space multi-tile UV projection (eliminates 1x1 tile seams completely!)
//  - Triplanar wall/cliff projection so masonry courses never stretch
//  - Crisp Sobel tangent-space Normal + Packed ORM (R=AO, G=Roughness, B=Metallic)
//  - Grounding contact AO along floor/wall junctions + macro geological color variation
//  - Real-time bilinear 44x28 FOV & Hitman Blueprint Memory masking
//  - Smart foreground south-wall cutaway around the Hero (No Rest for the Wicked / Diablo IV readability!)

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float uv_scale = 0.165;
uniform bool use_mesh_uv = false;
uniform bool is_wall_surface = false;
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
uniform float cutaway_enabled = 0.0;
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
uniform float cauldron_caustics_strength : hint_range(0.0, 1.5) = 0.0;
uniform float water_caustic_max_y = 0.65;
uniform float lava_caustic_max_y = 2.6;
uniform vec4 gantry_shadow_0 = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 gantry_shadow_1 = vec4(0.0, 0.0, 0.0, 0.0);
uniform float gantry_shadow_strength : hint_range(0.0, 0.65) = 0.0;
uniform float fp_view : hint_range(0.0, 1.0) = 0.0;
uniform float ots_view : hint_range(0.0, 1.0) = 0.0;
uniform float moon_glaze_strength : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying vec3 v_vert_col;

float eval_gantry_shadow(vec2 xz, vec4 rect) {
	if (rect.z <= rect.x || rect.w <= rect.y) {
		return 0.0;
	}
	vec2 sz = rect.zw - rect.xy;
	float feather = min(0.65, min(sz.x, sz.y) * 0.22);
	float fx = smoothstep(rect.x, rect.x + feather, xz.x) * (1.0 - smoothstep(rect.z - feather, rect.z, xz.x));
	float fz = smoothstep(rect.y, rect.y + feather, xz.y) * (1.0 - smoothstep(rect.w - feather, rect.w, xz.y));
	float rect_mask = fx * fz;
	if (rect_mask <= 0.001) {
		return 0.0;
	}
	float span_w = max(min(sz.x, sz.y), 1.0);
	float u = (sz.x >= sz.y) ? xz.x : xz.y;
	float v = (sz.x >= sz.y) ? ((xz.y - rect.y) / max(sz.y, 0.1)) : ((xz.x - rect.x) / max(sz.x, 0.1));
	float v_off = (v - 0.5) * span_w;
	float rail_a = 1.0 - smoothstep(0.05, 0.13, abs(v - 0.14));
	float rail_b = 1.0 - smoothstep(0.05, 0.13, abs(v - 0.86));
	float rails = max(rail_a, rail_b);
	float cross_b = 1.0 - smoothstep(0.10, 0.24, abs(fract(u * 0.55) * 2.0 - 1.0));
	float diag_a = 1.0 - smoothstep(0.10, 0.26, abs(sin((u + v_off) * 1.75)));
	float diag_b = 1.0 - smoothstep(0.10, 0.26, abs(sin((u - v_off) * 1.75)));
	float inner = smoothstep(0.08, 0.18, v) * (1.0 - smoothstep(0.82, 0.92, v));
	float lattice = clamp(max(rails, max(cross_b * 0.78, max(diag_a, diag_b) * 0.88) * inner), 0.0, 1.0);
	return rect_mask * max(lattice, 0.16 * inner);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_vert_col = COLOR.rgb;
}

void fragment() {
	// 1. Opaque Early-Z Path (NO discard instruction -> full hardware Hi-Z, zero fragment shader in Depth Prepass & Shadow Pass!)
	//    Foreground south-wall cutaway discard lives exclusively in diorama_3d_world_wall.gdshader.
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
		// Fast 1-step bump-offset parallax reading packed height from mip-1 orm_tex.a;
		// upgrades smoothly to 4-step linear Steep Parallax (POM) at close range in FP/OTS (0-cost no-op in Iso!).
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

	// 3. Multi-scale world-space geological weathering, 0-tap macro battle-wear masks & per-slab jitter (1 cached LUT tap!)
	vec4 wn = texture(noise_lut, v_world_pos.xz * 0.030);
	float lut_ok = step(wn.r + wn.b, 1.98);
	float m1 = mix(0.45, wn.r, lut_ok);
	float m2 = mix(0.45, wn.g, lut_ok);
	float m3 = mix(0.50, wn.b, lut_ok);
	float m4 = mix(0.50, wn.a, lut_ok);
	vec2 wp_m1 = vec2(v_world_pos.x * 0.891 - v_world_pos.z * 0.454, v_world_pos.x * 0.454 + v_world_pos.z * 0.891);
	vec2 wp_m2 = vec2(v_world_pos.x * 0.602 + v_world_pos.z * 0.799, -v_world_pos.x * 0.799 + v_world_pos.z * 0.602);
	float macro_a = clamp(0.5 + 0.28 * sin(wp_m1.x * 0.36 + m1 * 4.2) * cos(wp_m1.y * 0.31 - m2 * 3.8) + 0.22 * sin(wp_m2.x * 0.62 - m4 * 2.9), 0.0, 1.0);
	float macro_b = clamp(0.5 + 0.28 * cos(wp_m2.x * 0.40 + m2 * 4.0) * sin(wp_m2.y * 0.34 + m1 * 3.5) + 0.22 * cos(wp_m1.y * 0.68 + m3 * 3.1), 0.0, 1.0);
	float patch_n = m1 * 0.44 + m2 * 0.26 + macro_a * 0.30;
	vec3 temp_shift = mix(vec3(0.90, 0.95, 1.08), vec3(1.09, 1.00, 0.90), m1 * 0.62 + macro_b * 0.38);
	alb *= biome_tint * temp_shift * mix(0.76, 1.18, patch_n) * v_vert_col;

	// 3a. 0-tap, SFU-free per-slab discrete value, mineral warmth & roughness jitter (breaks 3x3 square tile repetition!)
	float fm = clamp(foundry_mode, 0.0, 1.0);
	float bp_pulse = clamp(bellows_pulse, 0.0, 1.0);
	float slab_rough_off = 0.0;
	bool is_open_floor = (!use_mesh_uv && !is_cliff_surface && !is_wall_surface && v_world_norm.y > 0.5);
	if (is_open_floor) {
		vec2 slab_id = floor(sample_uv * 3.0);
		vec2 sh_p = fract(slab_id * vec2(0.1031, 0.1030));
		sh_p += dot(sh_p, sh_p.yx + 33.33);
		float slab_h = fract((sh_p.x + sh_p.y) * sh_p.x);
		float slab_h2 = fract(slab_h * 7.13 + sh_p.y);
		vec3 slab_warm = mix(vec3(0.93, 0.96, 1.05), vec3(1.07, 1.00, 0.93), slab_h2);
		alb *= mix(mix(0.84, 1.14, slab_h), mix(0.93, 1.06, slab_h), fp_view) * slab_warm;
		slab_rough_off = (slab_h - 0.5) * mix(0.14, 0.06, fp_view);
		if (foundry_mode > 0.5) {
			// Deepen resting Ch. V open-floor basalt flagstones into cool dark volcanic soot-slate (Y ~ 0.11-0.15; Ch. I-IV untouched)
			alb *= mix(1.0, 0.76, fm) * mix(vec3(1.0), vec3(0.92, 0.94, 1.02), fm);
		}
	}

	// 3b. Overhead Shadow Gobos: 1-tap chapter gobo_atlas cookie when active, else zero-tap procedural fallback
	float gobo_w_sum = gobo_weights.r + gobo_weights.g + gobo_weights.b + gobo_weights.a;
	float gobo_caustic_lift = 0.0;
	if (!is_cliff_surface && gobo_strength > 0.001 && gobo_w_sum > 0.001) {
		vec2 k_proj = key_light_dir.xz / max(abs(key_light_dir.y), 0.35);
		vec2 guv = (v_world_pos.xz - k_proj * v_world_pos.y * 0.45) * gobo_scale + gobo_scroll * TIME;
		vec4 gs = texture(gobo_tex, guv);
		float inv_gw = 1.0 / max(gobo_w_sum, 0.001);
		float g_val = clamp(dot(gs, gobo_weights) * inv_gw, 0.0, 1.0);
		// Centered around neutral brightness so gobos sculpt contrast decisively without compounding shadow crush
		float gobo_curve = (foundry_mode > 0.5) ? mix(0.62, 1.26, g_val) : mix(0.68, 1.24, g_val);
		alb *= mix(1.0, gobo_curve, gobo_strength);
		if (gobo_weights.b > 0.01) {
			gobo_caustic_lift = smoothstep(0.56, 0.94, gs.b) * (gobo_weights.b * inv_gw) * gobo_strength;
		}
		if (gobo_weights.a > 0.01) {
			alb *= mix(vec3(1.0), vec3(0.94, 0.98, 1.10), smoothstep(0.60, 0.95, gs.a) * (gobo_weights.a * inv_gw) * gobo_strength * 0.55);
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
			// Rotate overhead gantry shadows ~28 deg so rafters cut diagonally across orthogonal stone tile joints (0 sin() SFU!)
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

	// 5-tier floor-junction distance computed ONLY for vertical walls/cliffs via 1-op periodic wrap (skipped on horizontal floors!)
	float d_floor_all = 1.0;
	if (is_wall_surface || is_cliff_surface) {
		float wy = v_world_pos.y;
		d_floor_all = (wy < 0.0) ? -wy : ((wy > 4.60) ? (wy - 4.60) : abs(fract(wy * 0.869565 + 0.5) - 0.5) * 1.15);
	}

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
	float crevice_trap = 1.0 - smoothstep(0.18, 0.68, h_stone);
	float spec_val = 0.50;
	float ash_drift = is_open_floor ? smoothstep(mix(0.38, 0.30, fm), mix(0.78, 0.80, fm), m1 * 0.46 + macro_a * 0.54) * smoothstep(mix(0.20, 0.16, fm), mix(0.72, 0.76, fm), m2 * 0.58 + macro_b * 0.42 + crevice_trap * 0.14) : 0.0;
	float seam_bury = ash_drift * mix(0.24, 0.58, fm);
	if (foundry_mode > 0.5 && is_open_floor) {
		// Deepen Ch. V basalt mortar groove cavities (1.0 - mortar_cav) for crisp flagstone relief
		alb *= mix(1.0, mix(0.56, 1.04, mortar_cav), fm * 0.65);
	}
	if (parallax_depth > 0.001) {
		float eff_cav = mix(mortar_cav, 0.72, seam_bury);
		float bevel_lip = smoothstep(0.54, 0.84, h_stone) * (1.0 - smoothstep(0.84, 0.99, h_stone)) * (1.0 - seam_bury);
		ao *= mix(0.78, 1.0, eff_cav);
		alb *= mix(0.88, 1.05, eff_cav) + bevel_lip * mix(0.055, 0.088, fm);
		spec_val = mix(0.16, 0.62, eff_cav);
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
	float rough = clamp(orm.g + rough_bias + slab_rough_off, 0.14, 0.98);
	float metal = orm.b;
	if (is_wall_surface && abs(v_world_norm.y) < 0.5) {
		// Deep damp grime / foundry soot band where vertical masonry roots into ALL 5 floor tiers (z=0..4!)
		float base_ao = mix(mix(0.44, 0.34, fm), 1.0, smoothstep(0.0, mix(0.85, 1.08, fm), d_floor_all));
		ao *= base_ao;
		alb *= mix(mix(0.66, 0.56, fm), 1.0, smoothstep(0.0, mix(0.72, 0.92, fm), d_floor_all));
	}
	if (is_cliff_surface && v_world_pos.y < 0.0) {
		// Deep chasm walls smoothly plunge into subterranean abyss depths!
		float abyss_fade = clamp(1.0 - smoothstep(-0.1, -8.5, v_world_pos.y), 0.06, 1.0);
		alb *= abyss_fade;
		ao *= mix(0.22, 1.0, abyss_fade);
	}

	// Signature Diablo IV wet cathedral seepage puddles (Abbey) + 3-layer Foundry ash drifts, worn lanes & oil sheen!
	float eff_wet = wet_sheen * (1.0 - fm * 0.86);
	if (eff_wet > 0.01 && v_world_norm.y > 0.5) {
		float puddle_n = m1 * 0.58 + m2 * 0.42;
		float damp_halo = smoothstep(0.38, 0.68, m1) * clamp(eff_wet * 1.65, 0.0, 1.0);
		float mirror_puddle = smoothstep(0.54, 0.73, puddle_n) * clamp(0.48 + eff_wet * 1.35, 0.0, 1.0);
		float wet_w = clamp(damp_halo * 0.45 + mirror_puddle * 0.88, 0.0, 1.0);
		// Physically darken porous soaked stone inside seepage puddles & drop roughness to slick mirror slate!
		alb *= mix(1.0, 0.56, wet_w * 0.78);
		rough = mix(rough, mix(0.22, 0.075, mirror_puddle), wet_w * 0.90);
		spec_val = mix(spec_val, 0.88, wet_w * 0.88);
	}
	if (is_open_floor) {
		// Layer 1: Consolidated multi-tile (3x3-6x6) matte charcoal-ash/soot drifts pooling into stone mortar recesses
		float ash_k = ash_drift * mix(0.24, 0.68, fm);
		alb = mix(alb, alb * vec3(0.54, 0.50, 0.48) + vec3(0.010, 0.009, 0.010), ash_k);
		rough = mix(rough, 0.92, ash_drift * mix(0.30, 0.70, fm));
		spec_val = mix(spec_val, 0.16, ash_drift * mix(0.26, 0.64, fm));

		// Layer 2: Multi-tile sweeping worn boot-traffic & dragged-ingot lanes polishing raised stone crowns
		float crown_mask = smoothstep(0.38, 0.76, h_stone);
		float worn_lane = smoothstep(0.50, 0.84, (1.0 - macro_a) * 0.56 + macro_b * 0.44) * smoothstep(0.25, 0.75, m2 * 0.55 + m4 * 0.45) * (1.0 - ash_drift * 0.65);
		alb *= mix(1.0, mix(1.09, 1.04, fp_view * fm), worn_lane * crown_mask * 0.65);
		rough = clamp(rough - worn_lane * crown_mask * 0.15, 0.18, 0.96);
		spec_val = mix(spec_val, 0.58, worn_lane * crown_mask * 0.52);

		// Layer 3: Subtle cross-tile diagonal stress micro-fissures via already-fetched wn.b (0 extra taps!)
		float diag_crack = (1.0 - smoothstep(0.008, 0.048, wn.b)) * smoothstep(0.40, 0.78, m2) * lut_ok;
		alb *= mix(1.0, 0.44, diag_crack * 0.78);
		ao *= mix(1.0, 0.52, diag_crack * 0.75);
		rough = mix(rough, 0.96, diag_crack * 0.70);

		// Foundry multi-tile slag stains & sparse industrial oil/quench-condensation sheen islands (bw98-safe)
		if (fm > 0.01) {
			float slag_stain = smoothstep(0.56, 0.86, macro_b * 0.58 + (1.0 - m3) * 0.24 + m2 * 0.18) * (1.0 - ash_drift * 0.55);
			vec3 slag_tint = mix(vec3(0.088, 0.048, 0.034), vec3(0.052, 0.032, 0.026), m1);
			alb = mix(alb, slag_tint, slag_stain * mix(0.26, 0.46, crevice_trap) * fm);
			rough = mix(rough, 0.86, slag_stain * 0.48 * fm);
			float oil_patch = smoothstep(0.66, 0.88, macro_b * 0.54 + m1 * 0.46) * (1.0 - ash_drift * 0.85) * smoothstep(0.12, 0.58, crevice_trap + 0.25);
			alb *= mix(1.0, 0.58, oil_patch * fm);
			rough = mix(rough, 0.26, oil_patch * 0.84 * fm);
			spec_val = mix(spec_val, 0.46, oil_patch * 0.80 * fm);
		}
	} else if (fm > 0.01) {
		// Dry scorched foundry soot breakup on vertical walls & cliffs across multi-tile spans
		float soot_g = smoothstep(0.46, 0.86, macro_a * 0.45 + m2 * 0.35 + (1.0 - m1) * 0.20);
		alb = mix(alb, alb * vec3(0.64, 0.58, 0.56), soot_g * 0.34 * fm);
		rough = mix(rough, clamp(rough + 0.12, 0.30, 0.98), soot_g * 0.42 * fm);
		spec_val = mix(spec_val, 0.22, soot_g * 0.38 * fm);
	}

	// 4a. Projected overhead gantry crane diagonal X-truss lattice shadow (Foundry upward-facing floors only)
	float gantry_dark_w = 0.0;
	if (foundry_mode > 0.5 && gantry_shadow_strength > 0.001 && v_world_norm.y > 0.5 && !is_wall_surface && !is_cliff_surface) {
		float g_sh = max(eval_gantry_shadow(v_world_pos.xz, gantry_shadow_0), eval_gantry_shadow(v_world_pos.xz, gantry_shadow_1));
		if (g_sh > 0.001) {
			gantry_dark_w = g_sh * clamp(gantry_shadow_strength, 0.0, 0.65);
			alb *= (1.0 - gantry_dark_w);
			ao *= (1.0 - gantry_dark_w * 0.45);
			spec_val *= mix(1.0, 0.65, gantry_dark_w);
		}
	}

	// 4b. Persistent Battlefield History (R=scorch/soot, G=wet/oil porosity, B=scuffs/ash, A=cooling magma cracks)
	// Strictly upward-normal-masked so decals stay on horizontal floors/steps and never smear vertically up walls/pillars.
	vec2 fov_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 magma_hist_emit = vec3(0.0);
	float h_wet = 0.0;
	float hist_up = smoothstep(0.55, 0.78, v_world_norm.y);
	if (history_strength > 0.001 && !is_cliff_surface && !is_wall_surface && hist_up > 0.001) {
		vec4 hist = texture(history_tex, fov_uv);
		float hs = history_strength * hist_up;
		float h_scorch = clamp(hist.r * hs, 0.0, 1.0);
		if (h_scorch > 0.01) {
			float sc_n = h_scorch * (0.72 + 0.28 * m2);
			alb = mix(alb, vec3(0.032, 0.028, 0.026), sc_n * 0.78);
			rough = mix(rough, 0.94, sc_n * 0.85);
			spec_val = mix(spec_val, 0.14, sc_n * 0.75);
			ao *= mix(1.0, 0.76, sc_n);
		}
		h_wet = clamp(hist.g * hs, 0.0, 1.0);
		if (h_wet > 0.01) {
			alb *= mix(1.0, 0.58, h_wet * 0.88);
			rough = mix(rough, 0.08, h_wet * 0.92);
			spec_val = mix(spec_val, 0.92, h_wet * 0.90);
		}
		float h_scuff = clamp(hist.b * hs, 0.0, 1.0);
		if (h_scuff > 0.01) {
			alb = mix(alb, alb * 0.72 + vec3(0.045, 0.044, 0.046), h_scuff * 0.52);
			rough = mix(rough, 0.88, h_scuff * 0.65);
			spec_val = mix(spec_val, 0.24, h_scuff * 0.55);
		}
		float h_magma = clamp(hist.a * hs, 0.0, 1.0);
		if (h_magma > 0.01) {
			float crack_m = 1.0 - smoothstep(0.05, 0.35, h_stone);
			float fissure = clamp(crack_m * (0.65 + 0.35 * (1.0 - wn.b)) + smoothstep(0.75, 0.98, h_magma) * 0.18, 0.0, 1.0);
			vec3 mag_col = mix(vec3(0.88, 0.10, 0.015), vec3(1.90, 0.72, 0.10), h_magma);
			magma_hist_emit = mag_col * fissure * h_magma * 1.45;
			alb = mix(alb, vec3(0.04, 0.025, 0.02), fissure * h_magma * 0.65);
		}
	}

	// 3c. Close-up eye-level stone/iron micro-grain & grazing specular calm (0 extra textures, 0 cost in Iso!)
	float cam_d_fp = 0.0;
	if (fp_view > 0.05) {
		vec3 cam_vec_fp = CAMERA_POSITION_WORLD - v_world_pos;
		cam_d_fp = length(cam_vec_fp);
		float near_w = (1.0 - smoothstep(3.0, 11.5, cam_d_fp)) * fp_view;
		if (near_w > 0.005) {
			float micro_n = texture(noise_lut, sample_uv * 4.6).r;
			alb *= 1.0 + (micro_n - 0.5) * 0.11 * near_w;
			rough = clamp(rough + (0.5 - micro_n) * 0.10 * near_w, 0.16, 0.98);
		}
		if (v_world_norm.y > 0.5 && cam_d_fp > 0.001) {
			float graze_fp = 1.0 - smoothstep(0.08, 0.40, abs(cam_vec_fp.y / cam_d_fp));
			rough = max(rough, mix(0.20, 0.52, fp_view * graze_fp));
			spec_val = mix(spec_val, min(spec_val, 0.28), fp_view * graze_fp * 0.72);
		}
	}

	// 5. Real-time Smooth 3D Fog of War + Hitman Blueprint Architectural Memory!
	vec3 fov = texture(fov_tex, fov_uv).rgb;
	float vis = max(fov.r, pan_reveal);
	float expl = max(fov.g, vis);
	float bp = fov.b;

	// Live FOV = 1.0, Explored out-of-FOV = 0.38 cool readable memory, Blueprint = cobalt draft, Unexplored = 0.04 ink shadow (0.14 in Foundry FP!)
	float unexp_floor = (foundry_mode > 0.5) ? mix(0.04, 0.14, fp_view) : 0.04;
	float vis_mult = mix(unexp_floor, mix(0.38, 1.0, smoothstep(0.05, 0.60, vis)), smoothstep(0.02, 0.42, expl));
	vec3 final_alb = alb * vis_mult;
	if (foundry_mode > 0.5) {
		// Gently trim Ch. V resting floor/wall albedo saturation (~14%) so heroes, runes & VFX pop (Ch. I-IV untouched)
		float al_l = dot(final_alb, vec3(0.2126, 0.7152, 0.0722));
		final_alb = mix(final_alb, vec3(al_l), 0.14);
	}
	if (expl > 0.05 && vis < 0.85) {
		float mem_w = smoothstep(0.05, 0.45, expl) * (1.0 - smoothstep(0.15, 0.80, vis));
		float ml = dot(final_alb, vec3(0.299, 0.587, 0.114));
		final_alb = mix(final_alb, vec3(ml * 0.78, ml * 0.88, ml * 1.12), mem_w * 0.45);
	}
	vec3 final_emit = vec3(0.0);
	vec3 gi_raw = vec3(0.0);
	vec3 gi_col = vec3(0.0);
	if (gi_strength > 0.001) {
		// True wall/closed-door-occluded 2D multi-bounce GI + gentle crevice AO (strictly FOV-gated, zero closed-door bleed!)
		vec2 gi_uv = (abs(v_world_norm.y) < 0.5)
			? clamp((v_world_pos.xz + v_world_norm.xz * 0.50) / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999))
			: fov_uv;
		vec4 gi_s = texture(gi_tex, gi_uv);
		gi_raw = gi_s.rgb * 2.0;
		gi_col = gi_raw * gi_strength;
		// Keep crevice AO subtle (min ~0.42, not 0.25) so wall corners stay readable alongside SSAO
		float gi_ao = mix(0.42, 1.0, clamp((gi_s.a - 0.25) * 1.333333, 0.0, 1.0));
		ao *= gi_ao;
		float pulse_mod = 0.85 + 0.15 * bp_pulse;
		float vert_fall = is_cliff_surface
			? (1.0 - smoothstep(-3.0, 1.8, v_world_pos.y)) * 0.82
			: (is_wall_surface ? (1.0 - smoothstep(0.0, 2.8, d_floor_all)) * 0.90 + 0.10 : 1.0);
		if (foundry_mode > 0.5) {
			// High-contrast Diablo IV GI S-curve: low-GI ambient troughs stay cool dark charcoal-indigo
			// while active hearth/furnace/channel/grate pools (gi_l > 0.25) bloom with rich incandescent forge bounce; Ch. I-IV untouched.
			float gi_l = dot(gi_col, vec3(0.2126, 0.7152, 0.0722));
			float gi_toe = smoothstep(0.04, 0.42, gi_l);
			float gi_sat = mix(0.72, 0.96, gi_toe);
			vec3 gi_mood = max(vec3(gi_l) + (gi_col - vec3(gi_l)) * gi_sat, vec3(0.0));
			vec3 bounce_alb = max(final_alb, vec3(0.076) * vis_mult * mix(0.52, 1.0, gi_ao));
			vec3 gi_emit = gi_mood * bounce_alb * pulse_mod * vert_fall * vis_mult * 1.12;
			gi_emit *= mix(0.62, 1.24, gi_toe);
			vec3 gi_cool_trough = vec3(0.010, 0.013, 0.020) * (1.0 - gi_toe) * vert_fall * mix(0.56, 1.0, gi_ao) * vis_mult;
			final_emit += (gi_emit / (vec3(1.0) + gi_emit * 0.48) + gi_cool_trough) * (1.0 - gantry_dark_w * 0.85);
		} else {
			vec3 bounce_alb = max(final_alb, vec3(0.07) * vis_mult);
			final_emit += gi_col * bounce_alb * pulse_mod * vert_fall * vis_mult * 0.95;
		}
	} else if (fm > 0.01) {
		// Tiny fallback only when gi_strength <= 0.001 (pre-bind)
		float pulse_breath = 0.58 + 0.42 * bp_pulse;
		float warm_catch = (is_cliff_surface ? (1.0 - smoothstep(-2.8, 1.2, v_world_pos.y)) * 0.75 : (1.0 - smoothstep(0.0, 1.35, d_floor_all)) * 0.36);
		float floor_glow = (v_world_norm.y > 0.5 ? smoothstep(0.42, 0.86, m1) * 0.28 : warm_catch);
		final_emit += vec3(0.42, 0.13, 0.024) * floor_glow * pulse_breath * fm * vis_mult * 0.42 * (1.0 - gantry_dark_w * 0.85);
	}
	final_emit += magma_hist_emit * vis_mult;
	if (gobo_caustic_lift > 0.001) {
		final_emit += vec3(0.24, 0.58, 0.68) * gobo_caustic_lift * smoothstep(0.25, 0.75, v_world_norm.y) * vis_mult * 0.24;
	}
	if (foundry_mode > 0.5 && moon_glaze_strength > 0.01) {
		float north_exp = smoothstep(22.0, 8.0, v_world_pos.z) * clamp(moon_glaze_strength, 0.0, 1.0);
		vec3 moon_d = normalize(vec3(0.2688, 0.6184, -0.7385));
		float m_ndl = max(dot(normalize(v_world_norm), moon_d), 0.0);
		float m_ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float m_f1 = 1.0 - m_ndv;
		float m_f3 = m_f1 * m_f1 * m_f1;
		float dim_gi = 1.0 - smoothstep(0.06, 0.38, dot(gi_col, vec3(0.2126, 0.7152, 0.0722)));
		float wet_m = 0.38 + 0.62 * max(wet_sheen, h_wet);
		final_emit += min(vec3(0.11, 0.155, 0.23) * (m_ndl * 0.32 + m_f3 * 0.42) * north_exp * dim_gi * wet_m * vis_mult, vec3(0.055, 0.075, 0.11));
		rough = max(0.14, rough - north_exp * m_ndl * 0.06);
	}

	// 5b. Foundry dual-scrolled noise_lut caustics (0 extra samplers: Voronoi f2-f1 in noise_lut.b, FBM in .r)
	if (foundry_mode > 0.5 && cauldron_caustics_strength > 0.001 && lut_ok > 0.5) {
		if (is_open_floor && v_world_pos.y < water_caustic_max_y) {
			float wy_f = 1.0 - smoothstep(water_caustic_max_y * 0.25, max(water_caustic_max_y, 0.05), v_world_pos.y);
			// Gate strictly on actual wetness (history_tex.g) or WET-stamped cyan GI; suppress violet/purple Grotto & dry eastern Quench Vault
			float cyan_gi = (gi_col.g - gi_col.r) * 1.15;
			float wet_blue = gi_raw.b - gi_raw.r; // > 0.36 separates DioramaGI WET-stamped tiles from dry _COL_QUENCH room mood (~0.32)
			float not_violet = (1.0 - smoothstep(0.75, 0.90, gi_col.r / max(gi_col.g, 0.001))) * step(gi_col.r, gi_col.g * 0.9);
			float gi_wet_gate = smoothstep(0.08, 0.32, cyan_gi) * smoothstep(0.36, 0.48, wet_blue) * not_violet;
			float wet_gate = max(smoothstep(0.08, 0.32, h_wet), gi_wet_gate);
			float wc_env = wy_f * wet_gate;
			if (wc_env > 0.001) {
				vec2 cuv1 = v_world_pos.xz * 0.115 + vec2(TIME * 0.028, -TIME * 0.021);
				vec2 p_rot = vec2(v_world_pos.x * 0.799 - v_world_pos.z * 0.602, v_world_pos.x * 0.602 + v_world_pos.z * 0.799);
				vec2 cuv2 = p_rot * 0.152 + vec2(-TIME * 0.024, TIME * 0.031) + vec2(0.37, 0.71);
				float cv1 = texture(noise_lut, cuv1).b;
				float cv2 = texture(noise_lut, cuv2).b;
				float web1 = 1.0 - smoothstep(0.0, 0.38, cv1);
				float web2 = 1.0 - smoothstep(0.0, 0.40, cv2);
				float node = clamp(web1 * web2, 0.0, 1.0);
				float caust_web = clamp((web1 * 0.55 + web2 * 0.45) * 0.72 + node * 0.45, 0.0, 1.15);
				vec3 wc_col = mix(vec3(0.14, 0.54, 0.66), vec3(0.38, 0.80, 0.90), node);
				float norm_w = smoothstep(0.55, 0.85, v_world_norm.y);
				vec3 water_caust = wc_col * caust_web * wc_env * norm_w * cauldron_caustics_strength * (0.72 + 0.28 * m2) * (1.0 - gantry_dark_w * 0.75) * vis_mult;
				final_alb += min(water_caust * 0.04, vec3(0.06));
				final_emit += min(water_caust * 0.08, vec3(0.14));
			}
		} else if (is_cliff_surface && v_world_pos.y < lava_caustic_max_y && abs(v_world_norm.y) < 0.85) {
			float ly_top = 1.0 - smoothstep(lava_caustic_max_y - 2.6, lava_caustic_max_y, v_world_pos.y);
			float ly_bot = 0.55 + 0.45 * smoothstep(-18.0, -7.0, v_world_pos.y);
			float lava_warm_gate = smoothstep(gi_col.b * 1.15, gi_col.b * 1.45 + 0.02, gi_col.r) * step(gi_col.b * 1.25, gi_col.r) * smoothstep(0.02, 0.08, gi_col.r);
			float ly_w = ly_top * ly_bot * lava_warm_gate;
			if (ly_w > 0.001) {
				float cx = (abs(v_world_norm.x) >= abs(v_world_norm.z)) ? v_world_pos.z : v_world_pos.x;
				vec4 lv1 = texture(noise_lut, vec2(cx * 0.085 + TIME * 0.012, v_world_pos.y * 0.095 - TIME * 0.068));
				vec4 lv2 = texture(noise_lut, vec2(cx * 0.145 - TIME * 0.018 + 0.31, v_world_pos.y * 0.165 - TIME * 0.105 + 0.57));
				float lweb1 = 1.0 - smoothstep(0.0, 0.48, lv1.b);
				float lweb2 = 1.0 - smoothstep(0.0, 0.50, lv2.b);
				float lfbm = lv1.r * 0.58 + lv2.r * 0.42;
				float lnode = clamp(lweb1 * lweb2, 0.0, 1.0);
				float lava_flick = clamp((lweb1 * 0.34 + lweb2 * 0.28 + lnode * 0.18 + lfbm * 0.55) * (0.55 + 0.45 * lfbm), 0.0, 1.15);
				vec3 lc_col = mix(vec3(0.68, 0.12, 0.012), vec3(0.96, 0.28, 0.03), clamp(lava_flick * 0.65, 0.0, 1.0));
				lc_col += vec3(1.0, 0.46, 0.09) * lnode * 0.14;
				float lava_e = (lava_flick * 0.11 + lfbm * 0.04) * ly_w * cauldron_caustics_strength * (0.84 + 0.26 * bp_pulse) * (0.68 + 0.32 * h_stone) * vis_mult;
				final_emit += min(lc_col * lava_e, vec3(0.18));
			}
		}
	}

	// Hitman Blueprint Memory (unexplored but revealed during Establishing Pan): cool architectural drafting rim (faded out in OTS/FP!)
	if (bp > 0.05 && expl < 0.55 && pan_reveal < 0.5) {
		float bp_w = bp * (1.0 - smoothstep(0.15, 0.55, expl)) * (1.0 - smoothstep(0.10, 0.65, fp_view));
		float rim_grid = smoothstep(0.92, 0.98, abs(sin(v_world_pos.x * 1.5708)) * 0.5 + abs(sin(v_world_pos.z * 1.5708)) * 0.5);
		vec3 bp_col = vec3(0.14, 0.28, 0.48) * (0.45 + 0.55 * luma) + vec3(0.18, 0.48, 0.78) * rim_grid * 0.35;
		final_alb = mix(final_alb, bp_col, bp_w * 0.72);
		final_emit += vec3(0.05, 0.14, 0.26) * bp_w * (0.4 + 0.6 * abs(v_world_norm.y));
	}

	// Subtle cool ambient bounce inside unexplored dark margins so silhouettes feel dimensional, never harsh black cutouts
	float expl_w = smoothstep(0.05, 0.5, expl);
	float fp_nrm_floor = (foundry_mode > 0.5) ? mix(0.35, 0.78, fp_view) : 0.35;
	ALBEDO = final_alb;
	NORMAL_MAP = nrm_map;
	NORMAL_MAP_DEPTH = normal_depth * pom_nrm_boost * (1.0 - seam_bury * 0.92) * mix(fp_nrm_floor, 1.0, expl_w);
	AO = ao;
	AO_LIGHT_AFFECT = 0.84;
	ROUGHNESS = mix(0.92, rough, expl_w);
	METALLIC = metal * smoothstep(0.1, 0.6, expl);
	SPECULAR = spec_val * mix(0.35, 1.0, expl_w);
	EMISSION = final_emit;
}
