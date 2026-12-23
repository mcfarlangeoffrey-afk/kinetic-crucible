shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded, fog_disabled;

// Kinetic Crucible — Enclosing Subterranean Foundry Caldera / Cavern Shell Shader
// Renders foundry_cavern_shell.glb (r = 112..148 m, y = -26..+52 m, inward-facing normals,
// slots ["basalt", "furnace_arch"]). Strictly early-Z opaque, zero cutout, zero light loop
// (saves Forward+ clustered lighting across massive horizon-filling pixels on Iris Xe).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_albedo_tex = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal_tex = false;
uniform float normal_scale : hint_range(0.0, 2.5) = 1.65;
uniform float uv_scale = 0.045;

// Calibrated tint: cliff_basalt albedo is already dark, restrained to moody volcanic charcoal
uniform vec3 rock_color : source_color = vec3(0.68, 0.68, 0.72);
uniform vec3 magma_glow_color : source_color = vec3(0.88, 0.24, 0.04);
uniform float magma_glow_strength : hint_range(0.0, 12.0) = 3.8;
uniform float lava_y = -18.5;
uniform float underlight_height = 60.0;

// Optional recessed giant subterranean furnace-arch slot glow ("furnace_arch" surface)
uniform bool is_furnace_arch = false;
uniform sampler2D emission_tex : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_emission_tex = false;
uniform vec3 arch_glow_color : source_color = vec3(1.0, 0.28, 0.03);
uniform float arch_glow_energy : hint_range(0.0, 6.0) = 1.25;
uniform sampler2D arch_flipbook_tex : source_color, hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float arch_flipbook_weight : hint_range(0.0, 1.0) = 0.0;

// Distance, lava-line & upper caldera volcanic-smoke haze (matches diorama_3d_abyss.gdshader)
uniform vec2 cavern_center_xz = vec2(50.0, 32.0);
uniform float cavern_fade_start = 42.0;
uniform float cavern_fade_end = 128.0;
uniform vec3 cavern_haze_color : source_color = vec3(0.085, 0.078, 0.082);
uniform float haze_strength : hint_range(0.0, 1.0) = 0.52;
uniform float roof_fade_start = 18.0;
uniform float roof_fade_end = 52.0;
uniform vec3 roof_rock_color : source_color = vec3(0.14, 0.15, 0.19);
uniform float ceiling_fissure_strength : hint_range(0.0, 2.0) = 0.0;
uniform float sky_oculus_strength : hint_range(0.0, 1.0) = 0.0;
uniform float siege_flash : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D moon_surface_tex : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform bool has_moon_surface_tex = false;
uniform sampler2D sky_clouds_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform bool has_sky_clouds_tex = false;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying float v_vcol_ao;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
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

vec3 decode_normal_xy(vec2 rg, float scale) {
	vec2 xy = (rg * 2.0 - 1.0) * scale;
	float z = sqrt(max(0.0, 1.0 - clamp(dot(xy, xy), 0.0, 0.999)));
	return vec3(xy, z);
}

// Physically grounded Moffat (beta=2) optical PSF: sub-pixel bright core + silky wing, zero SFU calls
float star_psf(vec3 dir, vec3 sdir, float core_r, float px_r) {
	vec3 dv = dir - sdir;
	float d2 = dot(dv, dv);
	float r = max(core_r, px_r * 0.62);
	float r2 = r * r;
	float inv = r2 / (r2 + d2);
	float wing = inv * inv;
	float pin = (r2 * 0.35) / (r2 * 0.35 + d2);
	return pin * pin * 0.65 + wing * 0.45;
}

float star_beacon(vec3 dir, vec3 sdir, float core_r, float px_r) {
	vec3 dv = dir - sdir;
	float d2 = dot(dv, dv);
	float r = max(core_r, px_r * 0.68);
	float r2 = r * r;
	float inv = r2 / (r2 + d2);
	float pin = (r2 * 0.30) / (r2 * 0.30 + d2);
	vec3 right_s = normalize(cross(sdir, vec3(0.0, 1.0, 0.0)));
	vec3 up_s = cross(right_s, sdir);
	float u_s = abs(dot(dv, right_s));
	float v_s = abs(dot(dv, up_s));
	float sp_w = max(r * 0.42, px_r * 0.55);
	float sp_l = r * 5.8;
	float sp_h = (sp_w * sp_w / (sp_w * sp_w + v_s * v_s)) * (sp_l * sp_l / (sp_l * sp_l + u_s * u_s * 3.0));
	float sp_v = (sp_w * sp_w / (sp_w * sp_w + u_s * u_s)) * (sp_l * sp_l / (sp_l * sp_l + v_s * v_s * 3.0));
	return pin * pin * 0.85 + inv * inv * 0.50 + (sp_h + sp_v) * 0.085;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Static GLB COLOR_0 stores baked AO in R (defaults to 1.0 on uncolored meshes)
	v_vcol_ao = COLOR.r;
}

void fragment() {
	vec3 n_base = normalize(v_world_nrm);
	vec3 an = abs(n_base);
	vec3 tri_w = an * an;
	tri_w *= tri_w;
	tri_w /= max(tri_w.x + tri_w.y + tri_w.z, 0.0001);

	vec2 uv_x = vec2(v_world_pos.z, -v_world_pos.y) * uv_scale;
	vec2 uv_y = v_world_pos.xz * uv_scale;
	vec2 uv_z = vec2(v_world_pos.x, -v_world_pos.y) * uv_scale;

	// Macro world-space variation breaks up tiling across colossal 112-148 m caldera cliffs
	float macro_n = vnoise(v_world_pos.xz * 0.018 + vec2(v_world_pos.y * 0.024, -v_world_pos.y * 0.016));
	float strata_n = vnoise(vec2(v_world_pos.y * 0.14 + macro_n * 1.8, (v_world_pos.x + v_world_pos.z) * 0.012));

	vec3 base_alb = vec3(0.048, 0.050, 0.056) * rock_color;
	if (has_albedo_tex) {
		base_alb = (texture(albedo_tex, uv_x) * tri_w.x + texture(albedo_tex, uv_y) * tri_w.y + texture(albedo_tex, uv_z) * tri_w.z).rgb * rock_color;
	}
	// Keep caldera rock desaturated cool obsidian-charcoal so warm magma under-light pops without muddy brown saturation
	float ba_l = dot(base_alb, vec3(0.2126, 0.7152, 0.0722));
	base_alb = mix(vec3(ba_l) * vec3(0.92, 0.96, 1.06), base_alb, 0.45);
	base_alb *= mix(0.78, 1.48, macro_n * 0.56 + strata_n * 0.44);

	vec3 wn = n_base;
	if (has_normal_tex) {
		vec3 nx = decode_normal_xy(texture(normal_tex, uv_x).rg, normal_scale);
		vec3 ny = decode_normal_xy(texture(normal_tex, uv_y).rg, normal_scale);
		vec3 nz = decode_normal_xy(texture(normal_tex, uv_z).rg, normal_scale);
		vec3 wn_x = vec3(n_base.x, n_base.y + nx.y, n_base.z + nx.x);
		vec3 wn_y = vec3(n_base.x + ny.x, n_base.y, n_base.z - ny.y);
		vec3 wn_z = vec3(n_base.x + nz.x, n_base.y + nz.y, n_base.z);
		wn = normalize(wn_x * tri_w.x + wn_y * tri_w.y + wn_z * tri_w.z);
	}

	// 2-octave procedural geological relief (vertical columnar cleavage + stepped horizontal strata ledges)
	float col_n = vnoise(vec2((v_world_pos.x + v_world_pos.z) * 0.22, v_world_pos.y * 0.045));
	float col_dx = vnoise(vec2((v_world_pos.x + v_world_pos.z) * 0.22 + 0.12, v_world_pos.y * 0.045)) - col_n;
	float st_raw = vnoise(vec2(v_world_pos.y * 0.34 + macro_n * 2.2, (v_world_pos.x - v_world_pos.z) * 0.055));
	float st_raw_dy = vnoise(vec2(v_world_pos.y * 0.34 + macro_n * 2.2 + 0.14, (v_world_pos.x - v_world_pos.z) * 0.055));
	float st_step = smoothstep(0.24, 0.76, st_raw);
	float st_dy = smoothstep(0.24, 0.76, st_raw_dy) - st_step;
	float st_d_xz = vnoise(vec2(v_world_pos.y * 0.34 + macro_n * 2.2, (v_world_pos.x - v_world_pos.z) * 0.055 + 0.12)) - st_raw;
	float col_crag = clamp(col_n * 0.54 + st_step * 0.46, 0.0, 1.0);
	vec3 strata_grad = clamp(vec3(
		col_dx * 4.8 + st_d_xz * 1.2,
		st_dy * 3.8,
		col_dx * 4.8 - st_d_xz * 1.2
	), vec3(-1.0), vec3(1.0));
	wn = normalize(wn + strata_grad * 0.36);

	float ao = mix(0.42, 1.0, clamp(v_vcol_ao, 0.0, 1.0));
	ao *= mix(0.84, 1.06, col_crag);
	float h_above = max(0.0, v_world_pos.y - lava_y);
	float h_norm = clamp(h_above / max(underlight_height, 1.0), 0.0, 1.0);
	float h_inv = 1.0 - h_norm;
	float under_env = h_inv * h_inv * (0.42 + 0.58 * h_inv);

	// Keep recessed vent bezel iron/stone deep dark so glowing ember interiors read brighter than their frames
	if (is_furnace_arch) {
		base_alb *= 0.42;
	}

	// Strong warm molten-magma under-lighting from y = lava_y with subtle slow convective flicker
	float flicker = 0.88 + 0.12 * sin(TIME * 1.35 + v_world_pos.x * 0.042 - v_world_pos.z * 0.036 + v_world_pos.y * 0.085);
	float down_face = clamp(-wn.y * 0.72 + 0.54, 0.18, 1.0);
	vec3 under_lit = base_alb * magma_glow_color * magma_glow_strength * under_env * down_face * flicker * ao;

	// Brooding cool dark charcoal-slate caldera ambient + oblique facet rake so cliff crags & buttresses read clearly
	float up_face = clamp(wn.y * 0.55 + 0.48, 0.18, 1.0);
	float side_rake = clamp(dot(wn, normalize(vec3(-0.48, 0.36, 0.80))) * 0.5 + 0.5, 0.0, 1.0);
	vec3 cool_amb = mix(base_alb * 0.82, roof_rock_color, 0.42) * (0.48 + 0.52 * up_face) * (0.72 + 0.56 * side_rake) * ao;

	// Textured cubic-grazing Fresnel crag rims (multiplied by base_alb so buttresses/vent frames never wash flat pale-salmon!)
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float graze = 1.0 - clamp(abs(dot(wn, view_dir)), 0.0, 1.0);
	float g3 = graze * graze * graze;
	vec3 rim_warm = base_alb * magma_glow_color * g3 * (0.025 + 0.065 * under_env) * flicker * ao;
	vec3 rim_cool = base_alb * vec3(0.65, 0.78, 1.05) * g3 * (0.14 + 0.28 * h_norm) * ao;

	vec3 col = cool_amb + under_lit + rim_warm + rim_cool;
	vec3 arch_emit_keep = vec3(0.0);

	// Distant recessed subterranean furnace-arch glow: modulated unevenly per-bay (some nearly sealed dark,
	// some dim smoldering cherry, some pulsing hotter ember — never identical uniform bright windows!)
	if (is_furnace_arch || has_emission_tex) {
		vec2 n_xz = normalize(n_base.xz + vec2(1e-5, 0.0));
		float bay_w = 17.2;
		float bay_h = 13.3;
		float bay_y_mid = -9.35;
		float bay_phase = 0.85;
		if (dot(n_xz, vec2(-0.777, 0.629)) > 0.90) {
			bay_w = 24.0; bay_h = 7.9; bay_y_mid = -11.55; bay_phase = 0.00;
		} else if (dot(n_xz, vec2(-0.156, 0.988)) > 0.90) {
			bay_w = 5.0; bay_h = 29.4; bay_y_mid = 1.20; bay_phase = 0.17;
		} else if (dot(n_xz, vec2(0.500, 0.866)) > 0.90) {
			bay_w = 13.6; bay_h = 15.9; bay_y_mid = -3.55; bay_phase = 0.34;
		} else if (dot(n_xz, vec2(0.966, 0.259)) > 0.90) {
			bay_w = 18.4; bay_h = 6.9; bay_y_mid = 6.45; bay_phase = 0.51;
		} else if (dot(n_xz, vec2(0.242, -0.970)) > 0.90) {
			bay_w = 5.6; bay_h = 23.8; bay_y_mid = -4.10; bay_phase = 0.68;
		}
		vec2 rel_b = v_world_pos.xz - cavern_center_xz;
		vec2 tang = vec2(-n_xz.y, n_xz.x);
		float tang_m = dot(rel_b, tang);
		float bay_u = clamp(0.5 + tang_m / bay_w, 0.0, 1.0);
		float bay_v = clamp(0.5 + (bay_y_mid - v_world_pos.y) / bay_h, 0.0, 1.0);
		float bay_span = max(bay_w, bay_h);
		float arch_u = clamp(0.5 + tang_m / bay_span, 0.015, 0.985);
		float arch_v = clamp(0.5 + (bay_y_mid - v_world_pos.y) / bay_span, 0.015, 0.985);
		vec2 arch_duv_dx = dFdx(vec2(arch_u, arch_v)) / 6.0;
		vec2 arch_duv_dy = dFdy(vec2(arch_u, arch_v)) / 6.0;

		float arch_mask = 0.0;
		if (is_furnace_arch && arch_flipbook_weight > 0.01) {
			vec2 ap_b = vec2(bay_u, bay_v) * 2.0 - 1.0;
			float edge_b = (1.0 - smoothstep(0.68, 0.98, abs(ap_b.x))) * (1.0 - smoothstep(0.74, 0.99, abs(ap_b.y)));
			float heat_b = 0.62 + 0.38 * smoothstep(-0.70, 0.75, ap_b.y);
			arch_mask = clamp(edge_b * heat_b, 0.0, 1.0);
		} else if (has_emission_tex) {
			float raw_e = clamp(texture(emission_tex, UV).r, 0.0, 1.0);
			arch_mask = sqrt(raw_e);
		} else {
			vec2 ap = UV * 2.0 - 1.0;
			float arch_r = length(vec2(ap.x * 1.18, max(-ap.y, 0.0) * 1.25));
			float arch_shape = 1.0 - smoothstep(0.52, 0.94, arch_r);
			float arch_base = 1.0 - smoothstep(0.76, 0.98, ap.y);
			float bars = smoothstep(0.16, 0.40, abs(fract(UV.x * 5.0) - 0.5));
			float heat_grad = smoothstep(-0.75, 0.65, ap.y);
			arch_mask = arch_shape * arch_base * (0.30 + 0.70 * bars) * (0.55 + 0.45 * heat_grad);
		}
		if (arch_mask > 0.005) {
			vec2 rel = v_world_pos.xz - cavern_center_xz;
			vec2 rdir = rel / max(length(rel), 0.001);
			float bay_n1 = vnoise(rdir * 5.5 + vec2(3.7, -8.2));
			float bay_n2 = vnoise(v_world_pos.xz * 0.022 + vec2(0.0, v_world_pos.y * 0.018));
			float bay_raw = bay_n1 * 0.68 + bay_n2 * 0.32;
			float bay_heat = mix(0.08, 1.35, smoothstep(0.24, 0.80, bay_raw));
			float arch_smoke = 0.38 + 0.62 * vnoise(v_world_pos.xz * 0.065 + vec2(v_world_pos.y * 0.09, TIME * 0.08));
			float arch_h_fade = 0.30 + 0.70 * (1.0 - smoothstep(-6.0, 22.0, v_world_pos.y + (bay_n2 - 0.5) * 8.0));
			float a_flick = 0.84 + 0.16 * sin(TIME * (1.2 + bay_n1 * 1.6) + bay_n1 * 12.5 + v_world_pos.y * 0.08);
			vec3 c_deep = vec3(0.42, 0.032, 0.006);
			vec3 a_col = mix(c_deep, arch_glow_color, smoothstep(0.18, 0.88, arch_mask * (0.55 + 0.45 * bay_heat)));
			float bay_h_fb = bay_heat;
			float arch_hf_fb = arch_h_fade;
			if (is_furnace_arch && arch_flipbook_weight > 0.01) {
				float f_pos = mod(TIME * 8.0 + bay_phase * 36.0, 36.0);
				float f0 = floor(f_pos);
				float f1 = mod(f0 + 1.0, 36.0);
				float f_frac = fract(f_pos);
				vec2 cell_uv = clamp(vec2(arch_u, arch_v), vec2(0.015), vec2(0.985));
				vec2 uv0 = (vec2(mod(f0, 6.0), floor(f0 / 6.0)) + cell_uv) / 6.0;
				vec2 uv1 = (vec2(mod(f1, 6.0), floor(f1 / 6.0)) + cell_uv) / 6.0;
				vec3 fb_col = mix(
					textureGrad(arch_flipbook_tex, uv0, arch_duv_dx, arch_duv_dy).rgb,
					textureGrad(arch_flipbook_tex, uv1, arch_duv_dx, arch_duv_dy).rgb,
					f_frac
				);
				vec3 fb_lifted = min(fb_col * 4.8, vec3(1.12, 0.44, 0.10));
				a_col = mix(a_col, fb_lifted, clamp(arch_flipbook_weight, 0.0, 1.0));
				bay_h_fb = max(bay_heat, 0.68);
				arch_hf_fb = max(arch_h_fade, 0.62);
			}
			vec3 arch_add = a_col * smoothstep(0.015, 0.18, arch_mask) * bay_h_fb * arch_smoke * arch_hf_fb * arch_glow_energy * a_flick;
			if (is_furnace_arch && arch_flipbook_weight > 0.01) {
				arch_emit_keep = arch_add;
			}
			col += arch_add;
		}
	}

	float roof_mix_scale = 0.72;
	if (ceiling_fissure_strength > 0.01) {
		// Charred-basalt caldera vault: multi-scale radial ribbing, craggy slag-crust stalactite
		// facets, obsidian rib recesses, and restrained crimson-ember raking on downward ribs.
		float dome_w = smoothstep(20.0, 44.0, v_world_pos.y);
		col *= mix(1.0, 0.42, dome_w);
		vec2 dom_rel = v_world_pos.xz - cavern_center_xz;
		float dom_r = length(dom_rel);
		vec2 dom_dir = dom_rel / max(dom_r, 0.001);
		float rib_warp = (vnoise(v_world_pos.xz * 0.032 + vec2(3.1, -4.7)) - 0.5) * 0.34;
		float az_lo = vnoise(dom_dir * 6.5 + vec2(dom_r * 0.006 + rib_warp, 2.3));
		float az_hi = vnoise(dom_dir * 15.5 + vec2(-dom_r * 0.009 - rib_warp * 0.8, 7.1));
		float rib_ridge = smoothstep(0.24, 0.76, az_lo * 0.68 + az_hi * 0.32);

		float fac_1 = vnoise(v_world_pos.xz * 0.068 + vec2(v_world_pos.y * 0.042, -v_world_pos.y * 0.036));
		float fac_2 = vnoise(v_world_pos.xz * 0.165 - vec2(v_world_pos.y * 0.055, v_world_pos.y * 0.048));
		float stalactite = clamp(1.0 - abs(fac_1 * 2.0 - 1.0) * 0.68 - abs(fac_2 * 2.0 - 1.0) * 0.32, 0.0, 1.0);
		float slag_facet = smoothstep(0.22, 0.88, stalactite);
		float vault_relief = clamp(rib_ridge * 0.64 + slag_facet * 0.36, 0.0, 1.0);
		float rib_recess = 1.0 - smoothstep(0.08, 0.46, vault_relief);

		vec2 p1 = v_world_pos.xz * 0.014 + vec2(TIME * 0.018, -TIME * 0.012);
		vec2 p2 = v_world_pos.xz * 0.032 - vec2(TIME * 0.024, TIME * 0.019) + vec2(v_world_pos.y * 0.015, -v_world_pos.y * 0.012);
		float n1 = vnoise(p1);
		float n2 = vnoise(p2);
		float plume = smoothstep(0.22, 0.88, n1 * 0.62 + n2 * 0.38);
		float breath = 0.80 + 0.20 * sin(TIME * 0.65 + n1 * 5.0);
		float down_catch = clamp(-wn.y * 1.15 + 0.28, 0.0, 1.0);
		down_catch *= down_catch;
		float h_fade = smoothstep(76.0, 22.0, v_world_pos.y);

		// Brooding charcoal-slate basalt ribs vs deep obsidian rib recesses
		vec3 slate_rib = vec3(0.044, 0.048, 0.062) * (0.50 + 0.78 * slag_facet) * (0.40 + 0.60 * ao);
		col = mix(col * 0.34, mix(col * 0.75, slate_rib, 0.62), vault_relief);
		col *= mix(1.0, 0.26, rib_recess);

		// Restrained crimson-ember raking on downward-facing craggy ribs (strictly bounded)
		vec3 ember_rake = mix(vec3(0.28, 0.032, 0.008), vec3(0.62, 0.13, 0.018), plume * slag_facet);
		float rake_w = down_catch * plume * breath * h_fade * (0.24 + 0.76 * vault_relief) * (1.0 - rib_recess * 0.82);
		col += ember_rake * (0.32 + 0.68 * base_alb * 4.2) * rake_w * ceiling_fissure_strength * (0.35 + 0.65 * ao);

		float smk = vnoise(v_world_pos.xz * 0.020 + vec2(TIME * 0.014, TIME * 0.009) + vec2(n1 * 1.2, -n2 * 0.8));
		float crown_smk = smoothstep(30.0, 68.0, v_world_pos.y) * mix(0.32, 0.74, smk) * mix(0.92, 0.42, vault_relief);
		col = mix(col, vec3(0.010, 0.011, 0.016), crown_smk * clamp(ceiling_fissure_strength, 0.0, 1.0));
		roof_mix_scale = mix(0.24, 0.56, rib_recess);
	}

	// Fade high upper caldera rock into brooding dark charcoal roof smoke (y = +18..+52 m)
	float roof_t = smoothstep(roof_fade_start, max(roof_fade_end, roof_fade_start + 1.0), v_world_pos.y + (macro_n - 0.5) * 6.0);
	col = mix(col, roof_rock_color, roof_t * roof_mix_scale);

	// Distance & widened 12.5 m organic lava-line volcanic-smoke haze matching diorama_3d_abyss.gdshader (zero harsh shoreline curve!)
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	float dist_haze = smoothstep(cavern_fade_start, max(cavern_fade_end * 1.75, cavern_fade_start + 1.0), cam_dist) * haze_strength;
	float base_seam = 1.0 - smoothstep(-1.5, 12.5, (v_world_pos.y - lava_y) + (macro_n - 0.5) * 3.8);
	float seam_mix = clamp(max(dist_haze, base_seam * 0.86), 0.0, 0.94);
	col = mix(col, cavern_haze_color, seam_mix);
	if (is_furnace_arch && arch_flipbook_weight > 0.01) {
		col += arch_emit_keep * (1.0 - seam_mix * 0.45);
	}

	// Open northern caldera sky-breach (Depth 1 outer kilns only; sky_oculus_strength = 0.0 on sealed depths)
	float sky_mask_out = 0.0;
	if (sky_oculus_strength > 0.01) {
		vec3 sky_dir = normalize(v_world_pos - CAMERA_POSITION_WORLD);
		float px_r = clamp(length(fwidth(sky_dir)), 0.0012, 0.006);
		vec2 sky_uv = sky_dir.xz / (max(sky_dir.y, 0.05) + 0.55);
		float bg_fw1 = clamp(length(fwidth(sky_uv * 18.0)), 0.012, 0.16);
		float bg_fw2 = clamp(length(fwidth(sky_uv * 42.0)), 0.018, 0.22);
		float bg_fw3 = clamp(length(fwidth(sky_uv * 82.0)), 0.025, 0.32);

		// Sample seamless volumetric cloud & galactic dust-rift texture in uniform control flow
		vec2 uv_cir = sky_uv * 0.52 + vec2(TIME * 0.0042, -TIME * 0.0020);
		vec2 uv_plume = sky_uv * 0.72 + vec2(-TIME * 0.0068, TIME * 0.0032);
		vec2 uv_erode = sky_uv * 1.65 + vec2(-TIME * 0.0095, -TIME * 0.0040);
		vec3 gal_n = normalize(vec3(0.46, 0.68, 0.57));
		vec3 gal_u_ax = normalize(cross(vec3(0.0, 1.0, 0.0), gal_n));
		vec3 gal_v_ax = cross(gal_n, gal_u_ax);
		float gal_lat = dot(sky_dir, gal_n);
		vec2 gal_uv = vec2(dot(sky_dir, gal_u_ax) * 0.85, gal_lat * 1.45 + 0.5);
		float c_cir_raw = has_sky_clouds_tex ? texture(sky_clouds_tex, uv_cir).r : 0.0;
		float c_plume_raw = has_sky_clouds_tex ? texture(sky_clouds_tex, uv_plume).g : 0.0;
		float c_erode_raw = has_sky_clouds_tex ? texture(sky_clouds_tex, uv_erode).b : 0.5;
		float c_gal_raw = has_sky_clouds_tex ? texture(sky_clouds_tex, gal_uv).a : 0.0;

		vec3 rel_c = v_world_pos - vec3(cavern_center_xz.x, 6.0, cavern_center_xz.y);
		vec3 rdir = normalize(rel_c);
		float crag_lo = vnoise(rdir.xz * 4.2 + vec2(3.1, -1.7)) - 0.5;
		float crag_hi = vnoise(rdir.xz * 11.5 - vec2(5.4, 2.3)) - 0.5;
		float crag_fine = vnoise(rdir.xz * 26.0 + vec2(1.9, 7.4)) - 0.5;
		float crag_tot = crag_lo * 0.60 + crag_hi * 0.28 + crag_fine * 0.12;

		// Lower northern volcanic cliff ridge: y ~ 28..44 m (clear of 18 m viaduct banner, below 54 m shell lip)
		float rim_el = 0.245 + crag_tot * 0.12;
		float above_rim = smoothstep(rim_el - 0.010, rim_el + 0.012, rdir.y);

		// Southern cavern vault roof overhang: seals South/flanks as ominous obsidian rock while opening North & upper crown
		float south_coord = rdir.z + abs(rdir.x) * 0.16;
		float south_edge = 0.05 + crag_tot * 0.18;
		float inside_north_mouth = 1.0 - smoothstep(south_edge - 0.024, south_edge + 0.028, south_coord);

		float sky_mask = above_rim * inside_north_mouth * clamp(sky_oculus_strength, 0.0, 1.0);
		sky_mask_out = sky_mask;

		// Subtle sculpted cold moonlight grazing dark upper basalt crags & fractured breach lip
		float crag_moon = smoothstep(0.06, 0.24, rdir.y) * clamp(sky_oculus_strength, 0.0, 1.0);
		col += vec3(0.016, 0.022, 0.034) * up_face * (0.35 + 0.65 * base_alb * 4.0) * crag_moon * (1.0 - sky_mask);
		float rim_lip = smoothstep(rim_el - 0.035, rim_el - 0.004, rdir.y) * (1.0 - above_rim) * inside_north_mouth * clamp(sky_oculus_strength, 0.0, 1.0);
		col += vec3(0.038, 0.052, 0.078) * base_alb * 3.8 * rim_lip;

		if (sky_mask > 0.002) {
			float horizon_w = 1.0 - smoothstep(0.14, 0.48, sky_dir.y);
			float ext_space = smoothstep(0.10, 0.36, sky_dir.y);
			float airmass = 1.0 / (max(sky_dir.y, 0.08) + 0.18);
			float therm_w = 1.0 - smoothstep(0.20, 0.62, sky_dir.y);

			// Lunar geometry (Vael at NNE az=+20 deg, el=+38.2 deg, natural photographic radius 0.043)
			vec3 moon_dir = normalize(vec3(0.2688, 0.6184, -0.7385));
			const float MOON_R = 0.043;
			vec3 m_right = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0)));
			vec3 m_up = cross(m_right, moon_dir);
			float m_front = step(0.0, dot(sky_dir, moon_dir));
			vec3 m_dv = sky_dir - moon_dir;
			vec2 m_uv = vec2(dot(m_dv, m_right), dot(m_dv, m_up)) / MOON_R;
			float m_r2 = dot(m_uv, m_uv);
			// Layered Mie lunar aureole (tight warm-ivory corona + broad cool steel-blue scatter)
			float mie_inner = m_front * (0.085 / (1.0 + m_r2 * 1.55));
			float mie_outer = m_front * (0.028 / (1.0 + m_r2 * 0.13));
			float m_glare_suppress = 1.0 - clamp(mie_inner * 4.5 + mie_outer * 3.2, 0.0, 0.86);

			// 1. DEEP SPACE LAYER: Monochrome-cool Galactic Dust-Rift ("The Ashen Drift") + 3-Tier Moffat-2 Stars
			vec3 space_col = vec3(0.0);
			float gal_band = 1.0 / (1.0 + gal_lat * gal_lat * 28.0);
			if (has_sky_clouds_tex && ext_space > 0.02) {
				float rift_core = 1.0 - smoothstep(0.015, 0.075, abs(gal_lat));
				float gal_d = gal_band * c_gal_raw * (1.0 - rift_core * 0.45) * ext_space * m_glare_suppress;
				space_col += vec3(0.015, 0.018, 0.025) * gal_d;
			}

			// 3-Tier Moffat-2 pinpoint background starfield (with volcanic horizon scintillation)
			float m_rough_occ = m_front * (1.0 - smoothstep(0.95, 1.08, m_r2));
			float bg_vis = (1.0 - m_rough_occ) * ext_space * m_glare_suppress;
			if (bg_vis > 0.01) {
				vec3 stars_col = vec3(0.0);
				// Tier 1: Sparse 3rd-4th mag field stars
				vec2 g1 = sky_uv * 18.0;
				vec2 i1 = floor(g1);
				vec2 f1 = fract(g1);
				float e1 = hash21(i1 + vec2(7.3, 19.1));
				if (e1 > 0.90) {
					vec2 sc1 = vec2(0.20 + 0.60 * hash21(i1 + vec2(13.7, 4.1)), 0.20 + 0.60 * hash21(i1 + vec2(2.9, 29.3)));
					vec2 dv1 = f1 - sc1;
					float d12 = dot(dv1, dv1);
					float sr1 = max(0.016, bg_fw1 * 0.56);
					float sr12 = sr1 * sr1;
					float iv1 = sr12 / (sr12 + d12);
					float psf1 = iv1 * iv1;
					float tw_s1 = sin(TIME * (1.2 + therm_w * 3.0 + e1 * 1.6) + e1 * 43.0);
					float tw1 = mix(0.88 + 0.12 * tw_s1, 0.68 + 0.32 * tw_s1, therm_w);
					vec3 tc1 = mix(vec3(0.68, 0.80, 1.00), vec3(1.00, 0.80, 0.60), hash21(i1 + vec2(41.2, 11.8)));
					tc1 += vec3(0.08, -0.02, -0.08) * (tw_s1 * therm_w * 0.65);
					stars_col += tc1 * psf1 * tw1 * mix(0.24, 0.66, (e1 - 0.90) / 0.10);
				}
				// Tier 2: Crisp 5th-6th mag pinpoints (slightly richer along the galactic rift!)
				vec2 g2 = sky_uv * 42.0 + vec2(11.4, -6.7);
				vec2 i2 = floor(g2);
				vec2 f2 = fract(g2);
				float e2 = hash21(i2 + vec2(31.9, 8.7));
				float thr2 = 0.905 - gal_band * 0.08;
				if (e2 > thr2) {
					vec2 sc2 = vec2(0.18 + 0.64 * hash21(i2 + vec2(5.3, 17.9)), 0.18 + 0.64 * hash21(i2 + vec2(23.1, 3.7)));
					vec2 dv2 = f2 - sc2;
					float d22 = dot(dv2, dv2);
					float sr2 = max(0.018, bg_fw2 * 0.54);
					float sr22 = sr2 * sr2;
					float iv2 = sr22 / (sr22 + d22);
					float psf2 = iv2 * iv2;
					float tw2 = 0.82 + 0.18 * sin(TIME * (1.6 + therm_w * 3.4 + e2 * 2.0) + e2 * 67.0);
					vec3 tc2 = mix(vec3(0.70, 0.80, 0.96), vec3(0.96, 0.86, 0.72), hash21(i2 + vec2(19.5, 53.2)));
					stars_col += tc2 * psf2 * tw2 * mix(0.06, 0.22, clamp((e2 - thr2) / max(1.0 - thr2, 0.05), 0.0, 1.0));
				}
				// Tier 3: Faint zenith stardust (concentrated near galactic band)
				vec2 g3 = sky_uv * 82.0 + vec2(-5.2, 23.1);
				vec2 i3 = floor(g3);
				vec2 f3 = fract(g3);
				float e3 = hash21(i3 + vec2(47.1, 13.3));
				float thr3 = 0.905 - gal_band * 0.09;
				if (e3 > thr3) {
					vec2 sc3 = vec2(0.20 + 0.60 * hash21(i3 + vec2(9.1, 31.7)), 0.20 + 0.60 * hash21(i3 + vec2(17.3, 6.2)));
					vec2 dv3 = f3 - sc3;
					float d32 = dot(dv3, dv3);
					float sr3 = max(0.025, bg_fw3 * 0.58);
					float sr32 = sr3 * sr3;
					float iv3 = sr32 / (sr32 + d32);
					float psf3 = iv3 * iv3;
					stars_col += vec3(0.76, 0.82, 0.92) * psf3 * mix(0.02, 0.08, clamp((e3 - thr3) / max(1.0 - thr3, 0.05), 0.0, 1.0)) * ext_space;
				}
				space_col += stars_col * bg_vis;
			}

			// The 4 Canon Observatory Constellations (23 unit-sphere stars: 4 HDR beacons + 19 crisp 2nd-mag companions)
			float cst_vis = (1.0 - m_rough_occ) * ext_space;
			if (cst_vis > 0.01) {
				vec3 c_col = vec3(0.0);
				// 1. The Great Anvil (7 stars, NNW over Iron Colossus)
				c_col += vec3(0.78, 0.85, 0.98) * star_psf(sky_dir, vec3(-0.2711, 0.8290, -0.4891), 0.00142, px_r) * 1.42;
				c_col += vec3(0.88, 0.92, 1.00) * star_psf(sky_dir, vec3(-0.1773, 0.8387, -0.5150), 0.00148, px_r) * 1.50;
				c_col += vec3(0.74, 0.84, 1.00) * star_psf(sky_dir, vec3(-0.0897, 0.8192, -0.5665), 0.00134, px_r) * 1.24;
				c_col += vec3(0.95, 0.88, 0.78) * star_psf(sky_dir, vec3(-0.3443, 0.7880, -0.5104), 0.00126, px_r) * 1.04;
				c_col += vec3(0.72, 0.80, 0.94) * star_psf(sky_dir, vec3(-0.2926, 0.6947, -0.6571), 0.00132, px_r) * 1.18;
				c_col += vec3(0.86, 0.90, 0.98) * star_psf(sky_dir, vec3(-0.1740, 0.6947, -0.6980), 0.00138, px_r) * 1.32;
				c_col += vec3(1.00, 0.64, 0.30) * star_beacon(sky_dir, vec3(-0.2093, 0.7660, -0.6078), 0.00158, px_r) * 2.02;

				// 2. The Severed Crown (6 stars, NNE arching above Vael & Outer Siege Viaduct)
				c_col += vec3(0.92, 0.86, 0.78) * star_psf(sky_dir, vec3(-0.0107, 0.7880, -0.6156), 0.00128, px_r) * 1.10;
				c_col += vec3(0.72, 0.82, 0.98) * star_psf(sky_dir, vec3(0.0569, 0.8387, -0.5417), 0.00145, px_r) * 1.46;
				c_col += vec3(0.82, 0.88, 0.98) * star_psf(sky_dir, vec3(0.1388, 0.8192, -0.5565), 0.00130, px_r) * 1.14;
				c_col += vec3(0.74, 0.84, 1.00) * star_psf(sky_dir, vec3(0.2539, 0.8290, -0.4982), 0.00140, px_r) * 1.36;
				c_col += vec3(0.94, 0.86, 0.74) * star_psf(sky_dir, vec3(0.3594, 0.7660, -0.5329), 0.00128, px_r) * 1.08;
				c_col += vec3(0.88, 0.93, 1.00) * star_beacon(sky_dir, vec3(0.1658, 0.8746, -0.4556), 0.00154, px_r) * 1.94;

				// 3. The Tether (5 stars, ENE descending plumb-line)
				c_col += vec3(0.74, 0.88, 1.00) * star_beacon(sky_dir, vec3(0.2933, 0.8988, -0.3258), 0.00150, px_r) * 1.84;
				c_col += vec3(0.76, 0.86, 0.98) * star_psf(sky_dir, vec3(0.3851, 0.8387, -0.3851), 0.00130, px_r) * 1.10;
				c_col += vec3(0.84, 0.90, 0.98) * star_psf(sky_dir, vec3(0.4677, 0.7771, -0.4211), 0.00136, px_r) * 1.26;
				c_col += vec3(0.70, 0.82, 0.96) * star_psf(sky_dir, vec3(0.5590, 0.6947, -0.4527), 0.00124, px_r) * 0.98;
				c_col += vec3(0.88, 0.92, 1.00) * star_psf(sky_dir, vec3(0.6375, 0.6157, -0.4632), 0.00145, px_r) * 1.48;

				// 4. The Watcher's Prism (5 stars, zenith overhead through Gothic iron trusses)
				c_col += vec3(0.74, 0.86, 1.00) * star_psf(sky_dir, vec3(0.0133, 0.9816, -0.1903), 0.00138, px_r) * 1.32;
				c_col += vec3(0.80, 0.88, 1.00) * star_psf(sky_dir, vec3(-0.0642, 0.9511, -0.3023), 0.00130, px_r) * 1.16;
				c_col += vec3(0.76, 0.86, 1.00) * star_psf(sky_dir, vec3(0.1057, 0.9511, -0.2904), 0.00132, px_r) * 1.22;
				c_col += vec3(0.72, 0.84, 0.98) * star_psf(sky_dir, vec3(0.0284, 0.9135, -0.4057), 0.00142, px_r) * 1.40;
				c_col += vec3(0.56, 0.84, 1.00) * star_beacon(sky_dir, vec3(0.0210, 0.9537, -0.3000), 0.00156, px_r) * 2.08;

				space_col += c_col * cst_vis;
			}

			// 2. LUNAR LAYER (Vael): Lommel-Seeliger regolith + crater relief terminator + jagged limb + earthshine
			if (m_front > 0.5 && m_r2 < 1.12) {
				vec2 moon_uv = clamp(vec2(m_uv.x * 0.485 + 0.5, 0.5 - m_uv.y * 0.485), vec2(0.0), vec2(1.0));
				float m_lod = clamp(px_r * 220.0, 0.0, 3.0);
				vec4 m_tex = has_moon_surface_tex ? textureLod(moon_surface_tex, moon_uv, m_lod) : vec4(0.72, 0.5, 0.5, 0.5);
				float m_alb = m_tex.r * m_tex.r;
				float h_moon = m_tex.a;
				float limb_r = 1.0 + (h_moon - 0.5) * 0.015;
				float r2_lim = limb_r * limb_r;
				float moon_disc = 1.0 - smoothstep(r2_lim - 0.055, r2_lim + 0.025, m_r2);

				float m_z = sqrt(max(0.0, 1.0 - min(m_r2, 1.0)));
				vec3 m_nrm = normalize(vec3(m_uv.x, m_uv.y, m_z));
				vec2 tn = (m_tex.gb * 2.0 - 1.0) * 0.65;
				float t_z = sqrt(max(0.0, 1.0 - clamp(dot(tn, tn), 0.0, 0.98)));
				vec3 n_lunar = normalize(vec3(m_nrm.x + tn.x, m_nrm.y + tn.y, m_nrm.z + (t_z - 1.0) * 0.65));

				vec3 sun_l = normalize(vec3(-0.78, 0.34, -0.52));
				float ndl_raw = dot(n_lunar, sun_l);
				float ndl_macro = dot(m_nrm, sun_l);
				float term_sh = smoothstep(-0.05, 0.16, ndl_macro + (h_moon - 0.5) * 0.24);
				float ndl = max(ndl_raw, 0.0);
				float ndv = max(n_lunar.z, 0.08);
				float lommel = (ndl / (ndl + ndv * 0.52 + 0.08)) * 1.48 * term_sh;

				vec3 moon_tint = mix(vec3(1.18, 1.24, 1.36), vec3(1.22, 1.09, 0.98), horizon_w * 0.28);
				vec3 lit_rgb = m_alb * lommel * moon_tint;
				vec3 earth_rgb = vec3(0.013, 0.017, 0.024) * (0.45 + 0.55 * m_alb);
				// Composite over space_col so dark disc blocks 100% of stars BEFORE foreground sky scatter!
				space_col = mix(space_col, earth_rgb + lit_rgb, moon_disc);
			}

			// 3. FOREGROUND ATMOSPHERE + LAYERED MIE AUREOLE (eliminates dark cutout sticker edge!)
			float atmo_t = clamp((airmass - 0.85) * 0.36, 0.0, 1.0);
			vec3 atmo_zenith = vec3(0.004, 0.007, 0.016);
			vec3 atmo_mid = vec3(0.013, 0.018, 0.030);
			vec3 atmo_col = mix(atmo_zenith, atmo_mid, atmo_t);
			float flash_dir = smoothstep(0.45, 0.96, dot(sky_dir, normalize(vec3(0.15, 0.22, -0.96))));
			float sf = clamp(siege_flash, 0.0, 1.0);
			vec3 siege_horizon = vec3(0.026, 0.008, 0.006) * (0.55 + 0.45 * c_plume_raw) * (1.0 + sf * (1.2 + 1.6 * flash_dir));
			atmo_col = mix(atmo_col, siege_horizon, horizon_w * horizon_w * 0.88);
			vec3 aureole = vec3(0.95, 0.90, 0.82) * mie_inner * 0.65 + vec3(0.46, 0.60, 0.86) * mie_outer;
			vec3 sky_col = space_col * mix(0.62, 1.0, ext_space) + atmo_col + aureole;

			// 4. DUAL-LIT VOLUMETRIC VOLCANIC CLOUDS (hardware-bilinear, composited IN FRONT of moon & stars!)
			if (has_sky_clouds_tex) {
				// Layer 1: High-altitude wind-sheared cirrus catching moonlight forward scatter
				float cir_d = smoothstep(0.40, 0.92, c_cir_raw - (1.0 - c_erode_raw) * 0.22);
				vec3 cir_col = vec3(0.020, 0.026, 0.038) + vec3(0.36, 0.44, 0.58) * (mie_inner * 2.2 + mie_outer * 3.0);
				sky_col = mix(sky_col, cir_col, cir_d * 0.36 * mix(0.65, 1.0, ext_space));

				// Layer 2: Mid-altitude billowing volcanic ash plumes with silver-lining & crimson under-glow
				float plume_cov = mix(0.30, 0.72, horizon_w);
				float plume_raw = c_plume_raw * plume_cov + 0.14 * horizon_w - (1.0 - c_erode_raw) * 0.24;
				float plume_d = smoothstep(0.18, 0.66, plume_raw);
				float thin_edge = plume_d * (1.0 - plume_d) * 4.0;
				vec3 plume_dark = vec3(0.008, 0.009, 0.014);
				vec3 silver_lining = vec3(0.44, 0.54, 0.70) * thin_edge * (mie_inner * 2.4 + mie_outer * 3.8 + 0.04);
				vec3 crimson_belly = vec3(0.20, 0.038, 0.012) * smoothstep(0.14, 0.74, plume_d) * (0.35 + 0.65 * thin_edge) * horizon_w * (1.0 + sf * (1.5 + 2.4 * flash_dir));
				crimson_belly += vec3(0.34, 0.085, 0.022) * sf * flash_dir * smoothstep(0.14, 0.72, plume_d) * (0.4 + 0.6 * thin_edge) * horizon_w;
				vec3 plume_col = plume_dark + silver_lining + crimson_belly;
				sky_col = mix(sky_col, plume_col, plume_d * 0.80);
			}

			col = mix(col, sky_col, sky_mask);
		}
	}

	// Strictly clamped vs blown white under AgX (lets only Vael highlands & 4 beacons fire cinema bloom!)
	vec3 max_clamp = mix(vec3(1.05, 0.42, 0.09), vec3(2.20, 2.15, 2.30), sky_mask_out);
	ALBEDO = min(col, max_clamp);
}
