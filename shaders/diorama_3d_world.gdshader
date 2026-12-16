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

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying vec3 v_vert_col;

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
	if (!use_mesh_uv) {
		vec3 an = abs(v_world_norm);
		if (an.y >= an.x && an.y >= an.z) {
			sample_uv = v_world_pos.xz * uv_scale;
		} else if (an.x >= an.z) {
			sample_uv = vec2(v_world_pos.z, -v_world_pos.y) * uv_scale;
		} else {
			sample_uv = vec2(v_world_pos.x, -v_world_pos.y) * uv_scale;
		}
		// Fast 1-step bump-offset parallax reading packed Poly Haven height from mip-1 orm_tex.a (-1 dependent aniso tap!)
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

	// 3. Multi-scale world-space geological weathering, 0-tap per-slab jitter & 3-layer macro breakup (1 cached LUT tap!)
	vec4 wn = texture(noise_lut, v_world_pos.xz * 0.030);
	float lut_ok = step(wn.r + wn.b, 1.98);
	float m1 = mix(0.45, wn.r, lut_ok);
	float m2 = mix(0.45, wn.g, lut_ok);
	float patch_n = m1 * 0.62 + m2 * 0.38;
	vec3 temp_shift = mix(vec3(0.90, 0.95, 1.08), vec3(1.09, 1.00, 0.90), m1);
	alb *= biome_tint * temp_shift * mix(0.76, 1.20, patch_n) * v_vert_col;

	// 3a. 0-tap, SFU-free per-slab discrete value, mineral warmth & roughness jitter (breaks 3x3 square tile repetition!)
	float slab_rough_off = 0.0;
	bool is_open_floor = (!use_mesh_uv && !is_cliff_surface && !is_wall_surface && v_world_norm.y > 0.5);
	if (is_open_floor) {
		vec2 slab_id = floor(sample_uv * 3.0);
		vec2 sh_p = fract(slab_id * vec2(0.1031, 0.1030));
		sh_p += dot(sh_p, sh_p.yx + 33.33);
		float slab_h = fract((sh_p.x + sh_p.y) * sh_p.x);
		float slab_h2 = fract(slab_h * 7.13 + sh_p.y);
		vec3 slab_warm = mix(vec3(0.93, 0.96, 1.05), vec3(1.07, 1.00, 0.93), slab_h2);
		alb *= mix(0.84, 1.14, slab_h) * slab_warm;
		slab_rough_off = (slab_h - 0.5) * 0.14;
	}

	// 3b. SFU-Free Zero-Extra-Tap Overhead Shadow Gobos: Cathedral Vault (Abbey) vs ~28-deg Diagonal Gantry Trusses (Foundry)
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
	float ash_drift = is_open_floor ? smoothstep(0.38, 0.78, m1) * smoothstep(0.20, 0.72, m2) : 0.0;
	float seam_bury = ash_drift * mix(0.24, 0.50, fm);
	if (parallax_depth > 0.001) {
		float eff_cav = mix(mortar_cav, 0.72, seam_bury);
		float bevel_lip = smoothstep(0.54, 0.84, h_stone) * (1.0 - smoothstep(0.84, 0.99, h_stone)) * (1.0 - seam_bury);
		ao *= mix(0.78, 1.0, eff_cav);
		alb *= mix(0.88, 1.05, eff_cav) + bevel_lip * 0.055;
		spec_val = mix(0.16, 0.62, eff_cav);
	}
	float rough = clamp(orm.g + rough_bias + slab_rough_off, 0.14, 0.98);
	float metal = orm.b;
	if (is_wall_surface && abs(v_world_norm.y) < 0.5) {
		// Deep damp grime / foundry soot band where vertical masonry roots into ALL 5 floor tiers (z=0..4!)
		float base_ao = mix(0.44, 1.0, smoothstep(0.0, 0.85, d_floor_all));
		ao *= base_ao;
		alb *= mix(0.66, 1.0, smoothstep(0.0, 0.72, d_floor_all));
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
		// Layer 1: Consolidated multi-tile matte charcoal-ash/soot drifts softening straight tile seams
		float ash_k = ash_drift * mix(0.24, 0.62, fm);
		alb = mix(alb, alb * vec3(0.56, 0.52, 0.50) + vec3(0.010, 0.009, 0.010), ash_k);
		rough = mix(rough, 0.92, ash_drift * mix(0.30, 0.68, fm));
		spec_val = mix(spec_val, 0.16, ash_drift * mix(0.26, 0.62, fm));

		// Layer 2: Sweeping worn boot-traffic & dragged-ingot smooth stone lanes across tiles
		float worn_lane = smoothstep(0.54, 0.86, 1.0 - m1) * smoothstep(0.25, 0.75, m2);
		alb *= mix(1.0, 1.12, worn_lane * 0.65);
		rough = clamp(rough - worn_lane * 0.16, 0.16, 0.96);
		spec_val = mix(spec_val, 0.68, worn_lane * 0.58);

		// Layer 3: Subtle cross-tile diagonal stress micro-fissures via already-fetched wn.b (0 extra taps!)
		float diag_crack = (1.0 - smoothstep(0.008, 0.048, wn.b)) * smoothstep(0.40, 0.78, m2) * lut_ok;
		alb *= mix(1.0, 0.44, diag_crack * 0.78);
		ao *= mix(1.0, 0.52, diag_crack * 0.75);
		rough = mix(rough, 0.96, diag_crack * 0.70);

		// Foundry sparse industrial oil/quench-condensation sheen islands
		if (fm > 0.01) {
			float oil_patch = smoothstep(0.68, 0.86, m1 * 0.62 + m2 * 0.38) * (1.0 - ash_drift * 0.85);
			alb *= mix(1.0, 0.62, oil_patch * fm);
			rough = mix(rough, 0.15, oil_patch * 0.88 * fm);
			spec_val = mix(spec_val, 0.78, oil_patch * 0.85 * fm);
		}
	} else if (fm > 0.01) {
		// Dry scorched foundry soot breakup on vertical walls & cliffs
		float soot_g = smoothstep(0.48, 0.86, m2 * 0.60 + (1.0 - m1) * 0.40);
		alb = mix(alb, alb * vec3(0.66, 0.60, 0.58), soot_g * 0.30 * fm);
		rough = mix(rough, clamp(rough + 0.12, 0.30, 0.98), soot_g * 0.40 * fm);
		spec_val = mix(spec_val, 0.22, soot_g * 0.38 * fm);
	}

	// 5. Real-time Smooth 3D Fog of War + Hitman Blueprint Architectural Memory!
	vec2 fov_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 fov = texture(fov_tex, fov_uv).rgb;
	float vis = max(fov.r, pan_reveal);
	float expl = max(fov.g, vis);
	float bp = fov.b;

	// Live FOV = 1.0, Explored out-of-FOV = 0.38 cool readable memory, Blueprint = cobalt draft, Unexplored = 0.04 ink shadow
	float vis_mult = mix(0.04, mix(0.38, 1.0, smoothstep(0.05, 0.60, vis)), smoothstep(0.02, 0.42, expl));
	vec3 final_alb = alb * vis_mult;
	if (expl > 0.05 && vis < 0.85) {
		float mem_w = smoothstep(0.05, 0.45, expl) * (1.0 - smoothstep(0.15, 0.80, vis));
		float ml = dot(final_alb, vec3(0.299, 0.587, 0.114));
		final_alb = mix(final_alb, vec3(ml * 0.78, ml * 0.88, ml * 1.12), mem_w * 0.45);
	}
	vec3 final_emit = vec3(0.0);
	if (fm > 0.01) {
		// Subtle warm breathing furnace bounce kissing lower masonry, cliff lips & scorched flagstones (strictly FOV-gated!)
		float pulse_breath = 0.58 + 0.42 * bp_pulse;
		float warm_catch = (is_cliff_surface ? (1.0 - smoothstep(-2.8, 1.2, v_world_pos.y)) * 0.75 : (1.0 - smoothstep(0.0, 1.35, d_floor_all)) * 0.36);
		float floor_glow = (v_world_norm.y > 0.5 ? smoothstep(0.42, 0.86, m1) * 0.28 : warm_catch);
		final_emit += vec3(0.42, 0.13, 0.024) * floor_glow * pulse_breath * fm * vis_mult * 0.42;
	}

	// Hitman Blueprint Memory (unexplored but revealed during Establishing Pan): cool architectural drafting rim!
	if (bp > 0.05 && expl < 0.55 && pan_reveal < 0.5) {
		float bp_w = bp * (1.0 - smoothstep(0.15, 0.55, expl));
		float rim_grid = smoothstep(0.92, 0.98, abs(sin(v_world_pos.x * 1.5708)) * 0.5 + abs(sin(v_world_pos.z * 1.5708)) * 0.5);
		vec3 bp_col = vec3(0.14, 0.28, 0.48) * (0.45 + 0.55 * luma) + vec3(0.18, 0.48, 0.78) * rim_grid * 0.35;
		final_alb = mix(final_alb, bp_col, bp_w * 0.72);
		final_emit += vec3(0.05, 0.14, 0.26) * bp_w * (0.4 + 0.6 * abs(v_world_norm.y));
	}

	// Subtle cool ambient bounce inside unexplored dark margins so silhouettes feel dimensional, never harsh black cutouts
	float expl_w = smoothstep(0.05, 0.5, expl);
	ALBEDO = final_alb;
	NORMAL_MAP = nrm_map;
	NORMAL_MAP_DEPTH = normal_depth * (1.0 - seam_bury * 0.92) * mix(0.35, 1.0, expl_w);
	AO = ao;
	AO_LIGHT_AFFECT = 0.84;
	ROUGHNESS = mix(0.92, rough, expl_w);
	METALLIC = metal * smoothstep(0.1, 0.6, expl);
	SPECULAR = spec_val * mix(0.35, 1.0, expl_w);
	EMISSION = final_emit;
}
