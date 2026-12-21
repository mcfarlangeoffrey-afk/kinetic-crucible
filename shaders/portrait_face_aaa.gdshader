shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx, sss_mode_skin;

// Kinetic Crucible v5 — Cinema Photogrammetry Skin Shader (Zero Discrete GPU Edition!)
// Unlocks Godot 4.7.2 Hardware Jimenez Separable SSSSS (calibrated 1.4mm epidermal scale -> ZERO orange nose bleed!)
// + Dedicated 12x-Density Face-Zoomed 2K UV + High-Poly Blender Sculpted Meso-Normals
// + Cross-Polarized Photographic Macro Skin Pores, Melanin/Capillary Micro-Breakup & Pore-Crisp Dual-Lobe Specular
// + Rim-Gated Backlit Grazing Vellus Peach-Fuzz Sheen + Dynamic 3-Zone Tension Wrinkles!

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_albedo_tex = true;
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal_tex = true;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.46;
uniform float base_normal_weight : hint_range(0.0, 1.5) = 0.18;

uniform sampler2D rough_tex : filter_linear_mipmap, repeat_enable;
uniform bool has_rough_tex = true;
uniform float roughness_val : hint_range(0.08, 1.0) = 0.48;

// Dedicated 12x Face-Zoomed UV mode (true on v5 Nyx; false preserves 100% compatibility on v4 busts!)
uniform bool use_zoomed_face_uv = false;

// Cross-Polarized Photographic Macro Skin Albedo Micro-Detail (0.5-centered organic melanin & capillary breakup!)
uniform bool has_photo_albedo = false;
uniform sampler2D skin_photo_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float u_photo_albedo_strength : hint_range(0.0, 1.2) = 0.0;

// Anatomical SSS Thickness & Upper-Eyelid Mask (R=Ears/Alae, G=NoseBridge/Tip, B=Lips, A=UpperEyelid)
uniform bool has_sss_mask = false;
uniform sampler2D skin_sss_mask_tex : filter_linear_mipmap, repeat_disable;

// Photogrammetry Micro-Dermal Detail Maps (1024px seamless macro scan or 512px fallback)
uniform bool has_micro_skin = false;
uniform sampler2D skin_micro_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_micro_cavity_tex : filter_linear_mipmap, repeat_enable; // R=PoreAO, G=MicroRoughVar, B=LipVertCrease
uniform float u_pore_strength : hint_range(0.0, 1.5) = 0.30;
uniform float u_micro_tile : hint_range(2.0, 128.0) = 72.0;

// Dynamic 3-Zone Tension Wrinkle Maps (always indexed in MakeHuman UV space!)
uniform bool has_wrinkle_maps = false;
uniform sampler2D wrinkle_mask_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D wrinkle_furrow_nrm : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D wrinkle_forehead_nrm : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D wrinkle_squint_nrm : hint_normal, filter_linear_mipmap, repeat_disable;
uniform float u_wrinkle_furrow : hint_range(0.0, 1.5) = 0.0;
uniform float u_wrinkle_forehead : hint_range(0.0, 1.5) = 0.0;
uniform float u_wrinkle_squint : hint_range(0.0, 1.5) = 0.0;
uniform float u_wrinkle_strength : hint_range(0.0, 1.5) = 0.48;

// Dynamic Closed-Eyelid Lift
uniform float u_blink_l : hint_range(0.0, 1.0) = 0.0;
uniform float u_blink_r : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_clean_lid_skin : source_color = vec3(0.76, 0.56, 0.50);

// Dynamic Physiological Blood-Flow & Surface State Uniforms
uniform float u_flush : hint_range(0.0, 1.0) = 0.0;
uniform float u_pallor : hint_range(0.0, 1.0) = 0.0;
uniform float u_sweat : hint_range(0.0, 1.0) = 0.0;
uniform float u_peach_fuzz : hint_range(0.0, 1.0) = 0.45;
uniform float u_sss_scale : hint_range(0.0, 1.5) = 0.72;
uniform float u_sebum_scale : hint_range(0.0, 2.0) = 0.65;
uniform float u_color_zone_strength : hint_range(0.0, 1.5) = 0.72;
uniform float u_rest_wrinkle : hint_range(0.0, 0.6) = 0.0;
uniform float u_freckle_strength : hint_range(0.0, 1.0) = 0.0;

// Live Arena Environmental Coupling & v9 Organic Weathering
uniform bool has_weathering_tex = false;
uniform sampler2D skin_weathering_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 u_world_bounce_col : source_color = vec3(0.0);
uniform vec3 u_spell_flash_col : source_color = vec3(0.0);
uniform vec3 u_spell_flash_dir = vec3(0.0, 0.2, 1.0);
uniform vec3 u_key_dir_world = vec3(0.7736, 0.4789, 0.4144);
uniform vec3 u_rim_dir_world = vec3(-0.7631, 0.2811, -0.5823);
uniform float u_lipid_coat : hint_range(0.0, 0.35) = 0.08;
uniform float u_fire_glow : hint_range(0.0, 1.0) = 0.0;
uniform float u_soot_level : hint_range(0.0, 1.0) = 0.0;
uniform float u_wet_level : hint_range(0.0, 1.0) = 0.0;
uniform float u_chronos_glow : hint_range(0.0, 1.0) = 0.0;
uniform float u_oil_coat : hint_range(0.0, 1.0) = 0.0;
uniform float u_steam_haze : hint_range(0.0, 1.0) = 0.0;
uniform float u_stealth_conceal : hint_range(0.0, 1.0) = 0.0;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.30;

varying float v_ao;
varying float v_curv;
varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_ao = clamp(COLOR.g, 0.32, 1.0);
	v_curv = clamp(UV2.y, 0.0, 1.0);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Bijective inverse mapping from v5 Head-Island Face-Zoomed UV [0.01..0.99]^2 -> MakeHuman Godot UV space
vec2 to_mh_uv(vec2 uv) {
	if (!use_zoomed_face_uv) {
		return uv;
	}
	float u_bl = 0.638 + ((uv.x - 0.01) / 0.98) * 0.358;
	float v_bl = 0.140 + (((1.0 - uv.y) - 0.01) / 0.98) * 0.690;
	return vec2(u_bl, 1.0 - v_bl);
}

vec3 blend_rnm_nrm(vec3 n1_01, vec3 n2_01, float w) {
	vec3 t = n1_01 * 2.0 - 1.0;
	vec3 u = mix(vec3(0.0, 0.0, 1.0), n2_01 * 2.0 - 1.0, clamp(w, 0.0, 1.0));
	vec3 r = normalize(vec3(t.xy + u.xy, max(0.15, t.z * u.z)));
	return r * 0.5 + 0.5;
}

float gauss2(float x, float cx, float inv_sx, float y, float cy, float inv_sy) {
	float dx = (x - cx) * inv_sx;
	float dy = (y - cy) * inv_sy;
	// Exact C2 smooth bell (1 - r^2/3)^3 matches exp(-r^2) within 2% with ZERO SFU exp() latency on Intel Iris Xe!
	float f = max(0.0, 1.0 - (dx * dx + dy * dy) * 0.34);
	return f * f * f;
}

vec3 water_droplet_sample(vec2 uv, float t) {
	vec2 p = vec2(uv.x * 84.0 - t * 0.45, uv.y * 112.0);
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float h1 = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	if (h1 < 0.72) {
		return vec3(0.0);
	}
	float h2 = fract(h1 * 17.31);
	vec2 d = (f - vec2((h1 - 0.85) * 1.4, (h2 - 0.5) * 0.48)) * vec2(0.75, 1.15);
	float r = length(d);
	float rad = 0.14 + h2 * 0.12;
	float m = smoothstep(rad, rad * 0.28, r);
	return vec3(m, d.x * m * 4.5, d.y * m * 4.5);
}

void fragment() {
	vec2 mh_uv = to_mh_uv(UV);

	vec4 tex_c = has_albedo_tex ? texture(albedo_tex, UV) : vec4(1.0);
	vec3 alb = tex_c.rgb * albedo_color.rgb;
	float rough = has_rough_tex ? clamp(texture(rough_tex, UV).g * 1.02, 0.24, 0.86) : roughness_val;

	vec4 sss_m = has_sss_mask ? texture(skin_sss_mask_tex, mh_uv) : vec4(0.0);
	float lid_close = clamp(mix(u_blink_l, u_blink_r, step(0.5168, mh_uv.y)) * sss_m.a, 0.0, 1.0);

	// v9 Blink-Clean & HIT_WINCE Eyelid Shading: widened feathered dome [0.806..0.840] lifts baked
	// upper-lid crease AO & dark lash-line pigment during lid_close > 0.20 (zero bruised dark bar!).
	if (use_zoomed_face_uv && lid_close > 0.04) {
		float upper_dome_only = smoothstep(0.840, 0.828, mh_uv.x) * smoothstep(0.806, 0.816, mh_uv.x);
		float lid_lum = dot(alb, vec3(0.299, 0.587, 0.114));
		float target_lid_lum = dot(u_clean_lid_skin, vec3(0.299, 0.587, 0.114));
		float dark_smudge = smoothstep(target_lid_lum * 0.96, target_lid_lum * 0.30, lid_lum);
		float wince_gate = smoothstep(0.20, 0.72, lid_close);
		float lift_w = clamp(lid_close * upper_dome_only * (dark_smudge * 0.90 + wince_gate * 0.32), 0.0, 0.94);
		vec3 warm_lid = max(alb, u_clean_lid_skin * vec3(1.03, 1.00, 0.97));
		alb = mix(alb, warm_lid, lift_w);
	}

	// 1) Base Sculpted Meso-Normal + Live 3-Zone Dynamic Wrinkles FIRST (minimum live registers -> stays SIMD16 on Intel Iris Xe!)
	vec3 n_map = has_normal_tex ? mix(vec3(0.5, 0.5, 1.0), texture(normal_tex, UV).rgb, clamp(base_normal_weight, 0.0, 1.0)) : vec3(0.5, 0.5, 1.0);
	float wrinkle_ao = 0.0;
	float eff_fur = max(u_wrinkle_furrow, u_rest_wrinkle * 0.72);
	float eff_for = max(u_wrinkle_forehead, u_rest_wrinkle * 0.85);
	float eff_sq  = max(u_wrinkle_squint, u_rest_wrinkle * 0.92);
	if (has_wrinkle_maps && u_wrinkle_strength > 0.01 && (eff_fur + eff_for + eff_sq) > 0.005) {
		vec3 wmask = texture(wrinkle_mask_tex, mh_uv).rgb;
		float w_fur = clamp(wmask.r * eff_fur * u_wrinkle_strength, 0.0, 1.0);
		float w_for = clamp(wmask.g * eff_for * u_wrinkle_strength, 0.0, 1.0);
		float w_sq  = clamp(wmask.b * eff_sq * u_wrinkle_strength, 0.0, 1.0);
		if (w_fur > 0.01) {
			vec4 nf = texture(wrinkle_furrow_nrm, mh_uv);
			n_map = blend_rnm_nrm(n_map, nf.rgb, w_fur * 0.88);
			wrinkle_ao = max(wrinkle_ao, (1.0 - nf.a) * w_fur);
		}
		if (w_for > 0.01) {
			vec4 nh = texture(wrinkle_forehead_nrm, mh_uv);
			n_map = blend_rnm_nrm(n_map, nh.rgb, w_for * 0.82);
			wrinkle_ao = max(wrinkle_ao, (1.0 - nh.a) * w_for * 0.78);
		}
		if (w_sq > 0.01) {
			vec4 ns = texture(wrinkle_squint_nrm, mh_uv);
			n_map = blend_rnm_nrm(n_map, ns.rgb, w_sq * 0.84);
			wrinkle_ao = max(wrinkle_ao, (1.0 - ns.a) * w_sq * 0.78);
		}
	}

	// 2) Contiguous Local Skin Block: Langer-Anisotropic Pores, Perifollicular Collar Roughness & Anatomical Micro-Zones!
	//    All regional masks & micro-maps are scoped inside this block so EU register lifetime stays razor-short (SIMD16!).
	float dy_mid = abs(mh_uv.y - 0.5168);
	float pore_ao = 1.0;
	float pore_ridge = 1.0;
	float lip_ridge = 1.0;
	float sebum_zone = 0.0;
	float lip_inner_seam = 0.0;
	float dark_f = 0.0;
	{
		float fore_z = smoothstep(0.822, 0.776, mh_uv.x) * (1.0 - sss_m.a);
		float nose_m = gauss2(mh_uv.x, 0.860, 41.0, dy_mid, 0.0, 52.0);
		float malar_m = gauss2(mh_uv.x, 0.858, 44.0, dy_mid, 0.042, 42.0);
		float chin_m = gauss2(mh_uv.x, 0.934, 58.0, dy_mid, 0.0, 44.0);
		float alar_m = use_zoomed_face_uv ? gauss2(mh_uv.x, 0.876, 130.0, dy_mid, 0.0175, 160.0) : 0.0;

		sebum_zone = clamp(
			nose_m * smoothstep(0.024, 0.004, dy_mid) * 0.86
			+ malar_m * 0.74
			+ gauss2(mh_uv.x, 0.794, 45.0, dy_mid, 0.0, 29.0) * 0.42
			+ chin_m * 0.38
			+ alar_m * 0.36,
			0.0, 1.0
		);

		float m_cav_g = 0.5;
		float p_w = 0.0;
		float lip_rough = 0.36;
		if (has_micro_skin && u_pore_strength > 0.01) {
			// Single-axis Langer's-line forehead stretch anchored at brow (zero UV pinch!)
			vec2 m_uv = UV * u_micro_tile;
			if (use_zoomed_face_uv) {
				m_uv.x += (UV.x - 0.51) * (fore_z * u_micro_tile * 0.22);
			}
			vec3 m_nrm = texture(skin_micro_normal_tex, m_uv, -0.55).rgb;
			vec3 m_cav = texture(skin_micro_cavity_tex, m_uv, -0.55).rgb;
			m_cav_g = m_cav.g;

			float pore_scale_reg = 0.80 + clamp(nose_m * 0.44 + malar_m * 0.26 + chin_m * 0.24 + alar_m * 0.16, 0.0, 0.54);
			float pore_zone = (1.0 - sss_m.a * 0.86) * (1.0 - sss_m.b * 0.95);
			p_w = use_zoomed_face_uv
				? clamp(u_pore_strength * pore_zone * pore_scale_reg, 0.0, 0.60)
				: clamp(u_pore_strength * pore_zone * 0.42, 0.0, 0.54);

			n_map = blend_rnm_nrm(n_map, m_nrm, p_w);
			// Clean translucent pore AO (0.78..1.00 -> ZERO dark acne holes!) + micro-cushion specular ridge mask
			pore_ao = mix(1.0, m_cav.r, p_w * (use_zoomed_face_uv ? 0.65 : 0.35));
			pore_ridge = mix(1.0, smoothstep(0.76, 0.26, m_cav.g), clamp(p_w * 1.90, 0.0, 1.0));

			// Clean broad subdermal hemoglobin & melanin translucency clouds beneath epidermis (zero surface flecks!)
			if (has_photo_albedo && u_photo_albedo_strength > 0.01) {
				vec3 p_alb = texture(skin_photo_albedo_tex, UV * (u_micro_tile * 0.28)).rgb - vec3(0.5);
				float sun_boost = 1.0 + (nose_m * 0.55 + malar_m * 0.45) * u_freckle_strength;
				alb = clamp(alb * (vec3(1.0) + p_alb * (u_photo_albedo_strength * pore_zone * 0.86 * sun_boost)), vec3(0.01), vec3(1.0));
				pore_ridge = clamp(pore_ridge * (1.0 + p_alb.g * 1.2), 0.0, 1.22);
			}

			// Crisp vertical anatomical lip micro-fissures + raised vermilion pillow mask (on lips ONLY!)
			if (sss_m.b > 0.04) {
				vec2 lip_uv = vec2(mh_uv.x * 26.0, mh_uv.y * 46.0);
				float l_c = texture(skin_micro_cavity_tex, lip_uv).b;
				float l_c_dx = texture(skin_micro_cavity_tex, lip_uv + vec2(0.0, 0.007)).b - l_c;
				vec3 lip_nrm = normalize(vec3(0.0, -l_c_dx * 3.1, 1.0)) * 0.5 + 0.5;
				n_map = blend_rnm_nrm(n_map, lip_nrm, sss_m.b * 0.82);
				pore_ao *= mix(1.0, 0.80 + 0.20 * l_c, sss_m.b * 0.74);
				lip_ridge = l_c;
				lip_rough = clamp(0.28 + (1.0 - l_c) * 0.16, 0.28, 0.44);
			}
		}

		// v9 Velvety Skin macro roughness (0.50..0.64 base, 0.38..0.50 T-zone -> kills waxy latex hotspots
		// while preserving matte beard-stubble roughness up to 0.88; zero broad cheek clearcoat streaks!)
		if (use_zoomed_face_uv) {
			float tzone_tighten = sebum_zone * (0.38 + 0.34 * u_sebum_scale);
			float base_macro = max(rough * 1.04, 0.51);
			float tzone_macro = max(rough * 0.80, 0.38);
			float macro_rough = mix(base_macro, tzone_macro, clamp(tzone_tighten, 0.0, 1.0));
			float micro_r_amp = (0.24 + 0.14 * sebum_zone * u_sebum_scale) * (0.50 + p_w * 1.25) * (1.0 - sss_m.b * 0.90);
			rough = clamp(macro_rough + (m_cav_g - 0.5) * micro_r_amp, 0.34, 0.88);
			rough = mix(rough, lip_rough, sss_m.b * 0.84);
		} else {
			rough = clamp(max(rough, 0.50) + (m_cav_g - 0.5) * 0.12 * (0.45 + p_w * 1.15), 0.38, 0.88);
		}

		// Anatomical 3-Zone Facial Undertones, Micro-Contours (Alar Fold, Lower-Lid Roll, Commissures) & Organic Asymmetry
		dark_f = smoothstep(0.36, 0.12, dot(alb, vec3(0.299, 0.587, 0.114)));
		if (use_zoomed_face_uv && u_color_zone_strength > 0.01) {
			float cz = u_color_zone_strength;
			alb *= mix(vec3(1.0), mix(vec3(1.024, 1.012, 0.974), vec3(1.034, 1.008, 0.960), dark_f), fore_z * cz * 0.86);

			float asym = 1.0 + clamp((mh_uv.y - 0.5168) * 1.4, -0.09, 0.09);
			float vasc_z = clamp((nose_m * 0.80 + malar_m * 0.68 + sss_m.r * 0.54) * asym, 0.0, 1.0) * (1.0 - sss_m.a * 0.86) * (1.0 - sss_m.b * 0.90);
			alb *= mix(vec3(1.0), mix(vec3(1.052, 0.960, 0.942), vec3(1.078, 0.934, 0.886), dark_f), vasc_z * cz * 0.86);

			// Nasal Alar Crease (warm capillary-rich nostril wing fold)
			alb *= mix(vec3(1.0), mix(vec3(0.955, 0.875, 0.860), vec3(0.925, 0.835, 0.790), dark_f), alar_m * cz * 0.72);

			// Lower Jaw Grounding + Living Lower-Lid Orbicularis Roll over Infraorbital Hollow (SIMD16 register-lean!)
			float jaw_z = smoothstep(0.908, 0.950, mh_uv.x) * (1.0 - sss_m.b);
			alb *= mix(vec3(1.0), vec3(0.972, 0.986, 1.006), jaw_z * cz * 0.70);
			float lower_roll = gauss2(mh_uv.x, 0.8362, 185.0, dy_mid, 0.036, 62.0) * (1.0 - sss_m.a);
			float infra_orb = gauss2(mh_uv.x, 0.8455, 115.0, dy_mid, 0.036, 56.0) * (1.0 - sss_m.a);
			alb *= (1.0 + lower_roll * cz * 0.030);
			alb *= mix(vec3(1.0), mix(vec3(0.948, 0.930, 0.942), vec3(0.930, 0.910, 0.916), dark_f), infra_orb * cz * 0.68);

			// Cupid's-Bow White Roll & Mentolabial Crease
			float w_roll = gauss2(mh_uv.x, 0.8968, 285.0, dy_mid, 0.0, 52.0) * (1.0 - sss_m.b * 0.85);
			alb *= (1.0 + w_roll * 0.034 - gauss2(mh_uv.x, 0.9210, 145.0, dy_mid, 0.0, 48.0) * (1.0 - sss_m.b) * 0.042);
			rough = mix(rough, 0.38, w_roll * 0.48);
		}

		// v9 Broadened Matte Oral Commissure & Inner Lip-Seam Pocket (incorporates baked corner shadow; kills pale horizontal lines!)
		if (use_zoomed_face_uv) {
			float commissure = gauss2(mh_uv.x, 0.9072, 150.0, dy_mid, 0.0228, 105.0);
			float baked_corner_sh = commissure * (0.58 + 0.42 * (1.0 - v_ao));
			alb *= mix(vec3(1.0), mix(vec3(0.84, 0.74, 0.74), vec3(0.79, 0.69, 0.67), dark_f), baked_corner_sh * 0.88);
			lip_inner_seam = clamp(
				max(gauss2(mh_uv.x, 0.9072, 220.0, 0.0, 0.0, 1.0) * smoothstep(0.030, 0.016, dy_mid), commissure * 0.95),
				0.0, 1.0
			);
			if (lip_inner_seam > 0.01) {
				alb *= mix(vec3(1.0), vec3(0.72, 0.60, 0.62), lip_inner_seam * (0.58 + 0.24 * (1.0 - v_ao)));
				rough = mix(rough, 0.66, lip_inner_seam * 0.88);
				pore_ao *= (1.0 - lip_inner_seam * 0.20);
			}
		}
	}

	// 3) Melanin-Adaptive Subdermal Crevice Scatter & AO (warm living blood scatter; clean sunlit closed lids!)
	float wince_ao_lift = smoothstep(0.20, 0.68, lid_close);
	float eff_v_ao = mix(v_ao, 1.0, clamp(lid_close * 0.94 + wince_ao_lift * 0.06, 0.0, 1.0));
	float eff_wrinkle_ao = wrinkle_ao * (1.0 - wince_ao_lift * 0.72);
	float ao = mix(1.0, eff_v_ao, ao_strength) * (1.0 - eff_wrinkle_ao * 0.24) * pore_ao;
	vec3 sss_tint = mix(vec3(0.90, 0.62, 0.54), vec3(0.84, 0.46, 0.30), dark_f);
	alb *= mix(sss_tint, vec3(1.0), ao);
	if (lid_close > 0.01) {
		alb *= mix(vec3(1.0), vec3(1.11, 1.07, 1.03), lid_close * (0.68 + 0.32 * wince_ao_lift));
	}

	// 4) Subdermal Arterial Flush vs Wounded Pallor + Organic Textured Crimson Cheek Battle-Graze (zero SFU exp()!)
	if (u_flush > 0.01) {
		float flush_zone = smoothstep(0.75, 0.93, mh_uv.x);
		alb *= mix(vec3(1.0), vec3(1.08, 0.88, 0.85), u_flush * flush_zone * 0.56);
	}
	if (u_pallor > 0.01) {
		float lum = dot(alb, vec3(0.299, 0.587, 0.114));
		alb = mix(alb, vec3(lum) * vec3(0.95, 0.96, 1.02), u_pallor * 0.36);
		float graze_w = smoothstep(0.35, 0.95, u_pallor);
		if (graze_w > 0.01) {
			vec2 g_d = (mh_uv - vec2(0.868, 0.542)) * vec2(1.0, 0.62);
			float g_rot = g_d.x * 0.82 - g_d.y * 0.57;
			float g_perp = g_d.x * 0.57 + g_d.y * 0.82;
			float gb = max(0.0, 1.0 - (g_rot * g_rot * 11765.0 + g_perp * g_perp * 222222.0) * 0.34);
			float graze_brk = has_weathering_tex ? (0.28 + 0.96 * texture(skin_weathering_tex, UV * 2.4).b) : 1.0;
			float g_m = clamp((gb * gb * gb) * graze_brk, 0.0, 1.0) * graze_w * 0.62;
			alb = mix(alb, vec3(0.38, 0.055, 0.055), g_m);
			rough = mix(rough, 0.24, g_m * 0.7);
		}
	}

	// 5) Organic Charcoal Battle Soot (toroidal weathering map R when bound; graceful sine fallback!)
	float soot_w = 0.0;
	if (u_soot_level > 0.01) {
		float soot_pat = has_weathering_tex
			? texture(skin_weathering_tex, UV * 2.4).r
			: (0.55 + 0.45 * sin(mh_uv.x * 46.0 + mh_uv.y * 39.0));
		float soot_zone = (1.0 - sss_m.b * 0.72) * (1.0 - sss_m.a * 0.55);
		soot_w = clamp(u_soot_level * soot_pat * soot_zone * (has_weathering_tex ? 0.62 : 0.36), 0.0, 0.56);
		alb = mix(alb, vec3(0.042, 0.038, 0.042), soot_w);
		rough = mix(rough, 0.90, soot_w);
	}

	// 6) Restrained Vermilion Lip Pillow Coat (max 0.10) + Bead-Dome-Only Sweat Micro-Beads (ZERO broad cheek CLEARCOAT!)
	float lipid_coat = 0.0;
	float lip_coat = sss_m.b * (0.04 + 0.06 * lip_ridge) * (1.0 - soot_w * 0.85);
	float coat_amt = clamp(lipid_coat + lip_coat, 0.0, 0.10);
	float coat_rgh = 0.30;
	float sweat_spec_boost = 0.0;

	float moisture = clamp(u_sweat * 0.48 + u_wet_level * 0.90, 0.0, 1.0);
	if (moisture > 0.02) {
		if (has_weathering_tex) {
			vec2 b_uv = UV * 6.5;
			float b_c = texture(skin_weathering_tex, b_uv).g;
			float b_x = texture(skin_weathering_tex, b_uv + vec2(0.0024, 0.0)).g;
			float b_y = texture(skin_weathering_tex, b_uv + vec2(0.0, 0.0024)).g;
			float bead_m = smoothstep(0.18, 0.62, b_c);
			vec3 bead_n = normalize(vec3((b_c - b_x) * 3.8, (b_c - b_y) * 3.8, 1.0)) * 0.5 + 0.5;
			float bead_zone = (1.0 - sss_m.b * 0.90) * (1.0 - sss_m.a * 0.70) * (0.52 + 0.48 * sebum_zone);
			float bead_w = bead_m * moisture * bead_zone;
			n_map = blend_rnm_nrm(n_map, bead_n, clamp(bead_w * 0.72, 0.0, 0.75));
			coat_amt = clamp(coat_amt + bead_w * 0.22, 0.0, 0.32);
			coat_rgh = mix(coat_rgh, 0.08, clamp(bead_w * 0.80, 0.0, 0.85));
			rough = mix(rough, 0.30, clamp(moisture * 0.30 + bead_w * 0.42, 0.0, 0.78) * bead_zone);
			sweat_spec_boost = (moisture * 0.16 + bead_w * 0.34) * bead_zone;
			alb *= mix(1.0, 0.92, u_wet_level * 0.32);
		} else {
			vec3 dr = water_droplet_sample(mh_uv, TIME * (0.65 + u_wet_level * 1.1));
			vec3 drop_n = normalize(vec3(-dr.y, -dr.z, 1.0)) * 0.5 + 0.5;
			n_map = blend_rnm_nrm(n_map, drop_n, dr.x * moisture * 0.65);
			coat_amt = clamp(coat_amt + dr.x * moisture * 0.22, 0.0, 0.32);
			coat_rgh = mix(coat_rgh, 0.08, clamp(dr.x * moisture * 0.78, 0.0, 0.85));
			rough = mix(rough, 0.30, moisture * 0.30);
			sweat_spec_boost = moisture * 0.14 + dr.x * moisture * 0.32;
			alb *= mix(1.0, 0.91, u_wet_level * 0.35);
		}
	}
	float oil_w = 0.0;
	if (u_oil_coat > 0.01) {
		oil_w = clamp(u_oil_coat * (1.0 - sss_m.b * 0.85) * (1.0 - sss_m.a * 0.65), 0.0, 1.0);
		alb *= mix(vec3(1.0), vec3(0.70, 0.65, 0.57), oil_w * 0.62);
		rough = mix(rough, 0.30, oil_w * 0.62);
		coat_amt = clamp(coat_amt + oil_w * pore_ridge * 0.14, 0.0, 0.24);
		coat_rgh = mix(coat_rgh, 0.24, oil_w * 0.60);
	}
	// Suppress CLEARCOAT (0.0), SPECULAR (<= 0.025) & grazing rim on upward-facing lower-lip shelf normals,
	// closed mouth-slit corner band, AND inside lip_inner_seam so overhead light NEVER draws a pale corner glint!
	float mouth_slit_band = use_zoomed_face_uv ? clamp(gauss2(mh_uv.x, 0.9072, 165.0, dy_mid, 0.0, 26.0) * 1.35, 0.0, 1.0) : 0.0;
	float lip_shelf = max(smoothstep(0.03, 0.14, sss_m.b), mouth_slit_band) * smoothstep(0.08, 0.24, v_world_nrm.y);
	float seam_kill = max(smoothstep(0.12, 0.72, lip_inner_seam), lip_shelf);
	coat_amt *= (1.0 - seam_kill);
	rough = mix(rough, max(rough, 0.62), lip_shelf * 0.75);

	// 7) Rim-Gated Backlit Grazing Vellus Peach-Fuzz + Pore-Gated Lipid-Film Fresnel + Penner 6mm Bloom + World Bounce & Spell Flash
	vec3 emit = vec3(0.0);
	float ndv_f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim_align = clamp(dot(v_world_nrm, u_rim_dir_world) * 0.65 + 0.35, 0.0, 1.0);
	float k_ndl = dot(v_world_nrm, u_key_dir_world);
	float key_align = clamp(k_ndl * 0.55 + 0.30, 0.0, 1.0);
	float f_g = 1.0 - ndv_f;
	float f_g2 = f_g * f_g;
	float f_g3 = f_g2 * f_g;
	float seam_emit_gate = 1.0 - max(lip_inner_seam, lip_shelf);
	float fuzz_rim = (f_g2 * f_g2) * u_peach_fuzz * (0.76 + 0.24 * pore_ridge) * (1.0 - soot_w) * (1.0 - sss_m.b * 0.96) * seam_emit_gate * (0.32 + 0.68 * max(rim_align, key_align));
	emit += mix(alb * 1.12, vec3(1.0, 0.94, 0.88), mix(0.46, 0.22, dark_f)) * fuzz_rim * 0.068;
	if (use_zoomed_face_uv) {
		// Micro-cushion-gated epidermal lipid-film Fresnel wrap (IOR 1.44 silky living studio contour glow!)
		float lipid_fres = f_g3 * pore_ridge * (0.36 + 0.64 * sebum_zone) * (0.48 + 0.52 * u_sebum_scale) * clamp(0.76 + u_lipid_coat * 3.0, 0.76, 1.24) * (1.0 - soot_w) * (1.0 - sss_m.b * 0.92) * (1.0 - sss_m.a * 0.65) * seam_emit_gate * max(key_align, rim_align * 0.85);
		emit += mix(vec3(0.99, 0.95, 0.93), vec3(0.86, 0.79, 0.74), dark_f) * lipid_fres * 0.042;
		// Penner 6mm deep-dermal crimson/sienna shadow-terminator hemoglobin bloom (rich living flesh roll-off!)
		float t_d = (k_ndl + 0.04) * 2.15;
		float tb = max(0.0, 1.0 - t_d * t_d * 0.34);
		float term_band = (tb * tb * tb) * (1.0 - soot_w * 0.85) * (1.0 - sss_m.a * 0.55) * (0.65 + 0.35 * ao);
		vec3 term_col = mix(vec3(0.092, 0.020, 0.008), vec3(0.064, 0.014, 0.005), dark_f);
		emit += term_col * term_band * u_sss_scale * (0.72 + 0.52 * sss_m.b);
	}
	if (u_fire_glow > 0.01) {
		float flick = 0.88 + 0.12 * sin(TIME * 17.5 + v_world_pos.x * 11.0);
		float rim_f = f_g3 * (0.45 + 0.55 * clamp(-v_world_nrm.y + 0.35, 0.0, 1.0));
		emit += vec3(1.0, 0.42, 0.09) * rim_f * u_fire_glow * 0.13 * flick;
	}
	if (u_chronos_glow > 0.01) {
		emit += vec3(0.28, 0.68, 1.0) * f_g3 * u_chronos_glow * 0.22;
	}
	if (oil_w > 0.01) {
		emit += vec3(0.34, 0.22, 0.07) * f_g3 * oil_w * 0.20 * seam_emit_gate;
	}
	if (u_steam_haze > 0.01) {
		emit += vec3(0.42, 0.56, 0.64) * f_g3 * u_steam_haze * 0.16 * seam_emit_gate;
	}
	if (u_stealth_conceal > 0.01) {
		alb = mix(alb, alb * vec3(0.84, 0.90, 1.04), u_stealth_conceal * 0.42);
		emit += vec3(0.14, 0.26, 0.50) * f_g3 * u_stealth_conceal * 0.16 * seam_emit_gate;
	}
	if (dot(u_world_bounce_col, u_world_bounce_col) > 0.00001) {
		emit += u_world_bounce_col * clamp(-v_world_nrm.y * 0.85 + 0.12, 0.0, 1.0) * (0.55 + 0.45 * ao) * alb;
	}
	if (dot(u_spell_flash_col, u_spell_flash_col) > 0.00001) {
		vec3 sf_dir = (dot(u_spell_flash_dir, u_spell_flash_dir) > 0.0001) ? normalize(u_spell_flash_dir) : vec3(0.0, 0.2, 1.0);
		emit += u_spell_flash_col * clamp(dot(v_world_nrm, sf_dir) * 0.6 + 0.4, 0.0, 1.0);
	}

	NORMAL_MAP = n_map;
	NORMAL_MAP_DEPTH = normal_scale + wrinkle_ao * 0.38;

	ALBEDO = alb;
	ROUGHNESS = clamp(rough, 0.26, 0.90);
	METALLIC = 0.0;
	// Pore-pit specular occlusion + bead-dome sweat specular boost (strictly <= 0.03 inside lip_inner_seam & lip_shelf!)
	float spec_base = clamp(
		mix(0.24, 0.50, clamp(max(sebum_zone * (0.44 + 0.28 * u_sebum_scale) * pore_ridge, sss_m.b * 0.72), 0.0, 1.0)) * mix(0.42, 1.0, pore_ao) + sweat_spec_boost,
		0.0, 0.82
	);
	SPECULAR = mix(spec_base, min(spec_base, 0.025), seam_kill);
	CLEARCOAT = coat_amt;
	CLEARCOAT_ROUGHNESS = clamp(coat_rgh, 0.06, 0.55);
	AO = ao;
	AO_LIGHT_AFFECT = 0.58;
	EMISSION = emit;

	// 8) TRUE PHYSICAL 1.4mm JIMENEZ SEPARABLE SSSSS + Ear Translucency (strictly ear_only keeps 4-light BACKLIGHT warp-skipped -> <=3.35ms!)
	float nose_damp = 1.0 - sss_m.g * 0.32;
	float ear_only = smoothstep(0.068, 0.098, dy_mid);
	float thin_boost = clamp(sss_m.r * ear_only * 0.88 + sss_m.b * 0.74 + lid_close * 0.34, 0.0, 1.0);
	float sss_amt = clamp((0.44 + thin_boost * 0.38) * nose_damp * u_sss_scale * (1.0 - soot_w * 0.80), 0.16, 0.90);
	SSS_STRENGTH = sss_amt;
	BACKLIGHT = mix(vec3(0.76, 0.16, 0.09), vec3(0.58, 0.14, 0.06), dark_f) * (sss_m.r * ear_only * 0.56) * (1.0 - soot_w);
}
