shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.3 — Zero-Screen-Blit Turbulent Molten-Iron, Fire-Oil & Crude-Oil Cascade Shader
// Dedicated non-refractive cascade shader (zero screen-copy blit, zero cutout, SFU-light).
// Exact drop-in uniform contract matching diorama_3d_waterfall.gdshader (fluid_mode 1=OIL, 2=FIRE_OIL, 3=MOLTEN_SLAG).
// IMPORTANT: keep the render_mode line ONLY on line 2 and NEVER write fog/shading mode keywords in comments
// because Diorama3DBuilder._get_abyss_molten_cascade_mat() inspects raw shader source via .contains()/.replace()!

uniform sampler2D water_ns_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D molten_flipbook_tex : source_color, hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float molten_flipbook_weight : hint_range(0.0, 1.0) = 0.0;

uniform int fluid_mode = 3; // 1 = OIL, 2 = FIRE_OIL, 3 = MOLTEN_SLAG
uniform float fall_speed : hint_range(0.5, 6.0) = 1.65;
uniform float alpha_mult : hint_range(0.0, 1.5) = 0.94;
// Set true when caller injects self-lit abyss mode (routes blazing HDR emit to ALBEDO instead of dark lit base).
uniform bool abyss_unshaded = false;

varying vec3 v_world_pos;
varying float v_inst_seed;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_inst_seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float y = UV.y;
	float spd = (fluid_mode == 1) ? fall_speed * 0.48 : ((fluid_mode == 3) ? fall_speed * 0.58 : fall_speed);

	// Smooth physical-world vertical coordinate avoids top compression / bottom spaghetti stretching on parabolic drop meshes
	float flow_y = -v_world_pos.y * 0.19 + y * 0.22;
	float y_accel = y * (0.84 + y * 0.26);
	float u_off = v_inst_seed * 0.73;

	vec2 uv_f1 = vec2(UV.x * 2.05 + u_off, flow_y * 0.62 - TIME * spd * 0.46);
	vec2 uv_f2 = vec2(UV.x * 3.45 + 0.31 - u_off * 0.6, flow_y * 1.08 - TIME * spd * 0.74);
	vec4 n1 = texture(water_ns_tex, uv_f1);
	vec4 n2 = texture(water_ns_tex, uv_f2);

	vec2 rush_n = (n1.rg * 2.0 - 1.0) * 0.62 + (n2.rg * 2.0 - 1.0) * 0.42;
	float lace = clamp(n1.a * 0.56 + n2.a * 0.52, 0.0, 1.0);
	float sr_raw = clamp(n1.b * 0.62 + n2.b * 0.48, 0.0, 1.0);
	float streak_ribs = sr_raw * mix(1.0, sr_raw, 0.35);

	// Centered against vfx_water_ns_512.png actual range (R/G mean=0.498 std~0.08, A mean=0.285)
	float edge_wob = (n1.r - 0.498) * 0.58 + (n2.g - 0.498) * 0.40 + (n2.a - 0.285) * 0.34;
	float quad_guard = 1.0 - smoothstep(0.86, 1.0, x);
	float side_mask = (1.0 - smoothstep(0.58, 0.98, x + edge_wob * 0.85)) * quad_guard;
	float top_lip = smoothstep(0.0, 0.09 + (n1.r - 0.498) * 0.06, y);
	float bot_fade = 1.0 - smoothstep(0.80, 0.995, y);

	float lip_crest = smoothstep(0.015, 0.075, y) * (1.0 - smoothstep(0.075, 0.20, y)) * smoothstep(0.28, 0.84, lace + 0.16) * 0.65;
	float plunge_spray = smoothstep(0.68, 0.96, y) * smoothstep(0.24, 0.82, lace * 0.82 + streak_ribs * 0.44);

	vec3 col;
	vec3 emit = vec3(0.0);
	float rough = 0.06;
	float alpha = 0.0;

	if (fluid_mode == 1) {
		// Thick obsidian tar-oil cascade with glossy petrol ridges
		float irid = sin(streak_ribs * 7.0 + y_accel * 5.0) * 0.5 + 0.5;
		col = mix(vec3(0.018, 0.016, 0.022), vec3(0.09, 0.07, 0.12), streak_ribs * 0.60 + irid * 0.24);
		col += vec3(0.14, 0.12, 0.18) * lip_crest * 0.35;
		rough = 0.06;
		alpha = clamp(side_mask * top_lip * (0.82 + streak_ribs * 0.18) * bot_fade, 0.0, 0.96);
	} else if (fluid_mode == 2) {
		// Blazing ignited Fire-Oil waterfall (clamped vs AgX whiteout)
		float hot = clamp(streak_ribs * 1.12 + lace * 0.44 + plunge_spray * 0.36, 0.0, 1.0);
		col = mix(vec3(0.22, 0.02, 0.005), vec3(1.42, 0.32, 0.02), smoothstep(0.18, 0.66, hot));
		col = mix(col, vec3(1.88, 0.82, 0.14), smoothstep(0.68, 0.96, hot));
		emit = min(col * 1.08, vec3(1.86, 0.78, 0.13));
		rough = 0.24;
		alpha = clamp(side_mask * top_lip * (0.76 + hot * 0.24) * bot_fade, 0.0, 0.96);
	} else {
		// Turbulent Molten-Iron & Cooling Obsidian Slag Cascade (cohesive weighty stream, organic undulating edges!)
		vec2 rope_uv = vec2(UV.x * 1.65 + rush_n.x * 0.16 + u_off * 0.5, flow_y * 0.48 - TIME * spd * 0.34 + rush_n.y * 0.07);
		vec2 crust_uv = vec2(UV.x * 1.25 - rush_n.x * 0.11 + u_off * 0.9, flow_y * 0.36 - TIME * spd * 0.22);
		vec4 r_s = texture(water_ns_tex, rope_uv);
		vec4 c_s = texture(water_ns_tex, crust_uv);

		// Bold organic undulating edges (wob_scale 0.85..1.15) with viscous swell — zero ruler-straight edges, zero mid-drop pinch!
		float side_sign = (UV.x < 0.5) ? -1.0 : 1.0;
		float swell = sin(flow_y * 3.1 - TIME * spd * 2.4 + n1.b * 2.2) * 0.5 + 0.5;
		float edge_wave = sin(flow_y * 5.2 - TIME * spd * 3.6 + side_sign * 1.9 + u_off * 6.283) * 0.085
			+ cos(flow_y * 9.4 - TIME * spd * 5.1 - side_sign * 2.7) * 0.042;
		float grav_taper = 0.96 - smoothstep(0.0, 0.70, y) * 0.06 + (swell - 0.5) * 0.08;
		float plunge_widen = smoothstep(0.68, 0.98, y) * 0.34;
		float x_prof = x / max(grav_taper + plunge_widen, 0.78);
		float wob_scale = mix(0.85, 1.15, smoothstep(0.08, 0.88, y));
		float molten_wob = (edge_wob + edge_wave + (c_s.a - 0.285) * 0.24) * wob_scale;
		float molten_side = (1.0 - smoothstep(0.54, 0.98, x_prof + molten_wob)) * quad_guard;

		// Cylindrical curvature normal + core-to-edge cooling rolloff
		vec3 cyl_n = normalize(NORMAL + vec3((UV.x - 0.5) * 1.15 + rush_n.x * 0.38, rush_n.y * 0.20, 0.0));
		NORMAL = cyl_n;
		float ndv_m = clamp(abs(dot(cyl_n, normalize(VIEW))), 0.0, 1.0);
		float edge_cool = smoothstep(0.24, 0.92, x_prof + (r_s.a - 0.285) * 0.42) * (1.0 - ndv_m * 0.28);

		// Restrained curved glowing spout-lip rollover crest (dark torn obsidian ropes remain visible from y = 0.04 onward!)
		float spout_y = y - (1.0 - x * x) * 0.028;
		float spout_crest = smoothstep(0.0, 0.035, y) * (1.0 - smoothstep(0.045, 0.13, spout_y));
		float spout_hot = spout_crest * (0.16 + 0.09 * (1.0 - x * x));
		float molten_top = smoothstep(0.0, 0.035, y);

		// Flared turbulent churning impact mist / splash flare at bottom (y > 0.72, calibrated to water_ns_tex.a p50=0.255)
		float impact_t = smoothstep(0.72, 0.97, y);
		float churn = smoothstep(0.10, 0.52, c_s.a * 0.48 + r_s.a * 0.34 + n1.a * 0.18);
		float impact_pulse = 0.84 + 0.16 * sin(TIME * 5.2 + UV.x * 8.5 + c_s.b * 3.0);
		float impact_flare = impact_t * (0.50 + 0.50 * churn * impact_pulse) * (1.0 - smoothstep(0.38, 0.99, x * 0.86));

		// Calibrated to vfx_water_ns_512.png actual percentiles (B p50=0.008 caustic ribbons, A p50=0.255/p80=0.478 lace):
		// B drives blazing incandescent molten core ropes; upper tail of A drives ~24-28% dark torn obsidian crust clots.
		float rope_hot = smoothstep(0.02, 0.66, clamp(r_s.b * 0.72 + n1.b * 0.52 + n2.b * 0.30, 0.0, 1.0));
		float flow_var = clamp((c_s.r - 0.498) * 2.2 + (r_s.g - 0.498) * 1.4, -0.5, 0.5);
		float crust_field = c_s.a * 0.72 + n2.a * 0.28;
		float crust_suppress = spout_crest * 0.06 + impact_t * 0.24;
		float clot_lo = abyss_unshaded ? 0.25 : 0.32;
		float clot_hi = abyss_unshaded ? 0.45 : 0.49;
		float crust_clot = smoothstep(clot_lo, clot_hi, crust_field + edge_cool * 0.14 - rope_hot * 0.12 - crust_suppress);

		// Blazing continuous obsidian -> crimson -> vivid orange -> restrained amber torrent all the way down to y = 0.92
		float core_base = abyss_unshaded ? mix(0.30, 0.62, 1.0 - edge_cool * 0.66) : mix(0.36, 0.68, 1.0 - edge_cool * 0.62);
		float core_heat = core_base + rope_hot * 0.30 + (swell - 0.5) * 0.08 + flow_var * 0.16;
		float clot_pull = abyss_unshaded ? 0.72 : 0.60;
		float magma = clamp(core_heat - crust_clot * clot_pull + spout_hot + impact_flare * 0.34, 0.0, 1.0);

		// Deep fiery AgX-calibrated blackbody ramp (richer deeper orange-crimson core on abyss_unshaded; zero golden-peach wash!)
		vec3 c_obsidian = abyss_unshaded ? vec3(0.036, 0.006, 0.002) : vec3(0.052, 0.009, 0.004);
		vec3 c_crimson  = abyss_unshaded ? vec3(0.58, 0.038, 0.004)  : vec3(0.72, 0.052, 0.005);
		vec3 c_orange   = abyss_unshaded ? vec3(1.16, 0.185, 0.010) : vec3(1.55, 0.30, 0.014);
		vec3 c_amber    = abyss_unshaded ? vec3(1.52, 0.42, 0.028)  : vec3(1.95, 0.68, 0.060);

		col = mix(c_obsidian, c_crimson, smoothstep(0.14, 0.38, magma));
		col = mix(col, c_orange, smoothstep(0.38, 0.68, magma));
		col = mix(col, c_amber, smoothstep(abyss_unshaded ? 0.72 : 0.66, 0.96, magma));

		// Torn dark obsidian crust clots retain faint deep cherry edge glow for crisp fiery rope contrast
		float emit_mask = smoothstep(0.16, 0.42, magma);
		vec3 crust_bleed = (abyss_unshaded ? vec3(0.072, 0.009, 0.002) : vec3(0.11, 0.014, 0.003)) * (1.0 - edge_cool * 0.35);
		float breathe = 1.02 + 0.10 * sin(TIME * 3.4 + flow_y * 2.2);
		emit = mix(crust_bleed, col, emit_mask) * (breathe + spout_crest * 0.12 + impact_flare * 0.32);

		// Uniform-control-flow unwrapped derivatives BEFORE branching on molten_flipbook_weight
		float u_c = clamp(UV.x, 0.02, 0.98);
		float v_tile = y * 2.6;
		vec2 fb_duv_dx = dFdx(vec2(u_c, abyss_unshaded ? v_tile : clamp(y, 0.02, 0.98))) / 6.0;
		vec2 fb_duv_dy = dFdy(vec2(u_c, abyss_unshaded ? v_tile : clamp(y, 0.02, 0.98))) / 6.0;
		float magma_eff = magma;

		if (molten_flipbook_weight > 0.01) {
			float fb_fpos = mod(TIME * 9.0 + v_inst_seed * 36.0, 36.0);
			float f0 = floor(fb_fpos);
			float f1 = mod(f0 + 1.0, 36.0);
			float f_frac = fract(fb_fpos);
			vec2 cell0 = vec2(mod(f0, 6.0), floor(f0 / 6.0));
			vec2 cell1 = vec2(mod(f1, 6.0), floor(f1 / 6.0));

			vec3 fb_col;
			if (abyss_unshaded) {
				// 2-phase soft-feathered vertical tiling eliminates mip seam bands on tall 18m abyss waterfalls
				float va = mix(0.03, 0.97, fract(v_tile));
				float vb = mix(0.03, 0.97, fract(v_tile + 0.5));
				float w_ab = smoothstep(0.20, 0.80, abs(fract(v_tile) - 0.5) * 2.0);
				vec2 uva = vec2(u_c, va);
				vec2 uvb = vec2(u_c, vb);
				vec3 fba = mix(
					textureGrad(molten_flipbook_tex, (cell0 + uva) / 6.0, fb_duv_dx, fb_duv_dy).rgb,
					textureGrad(molten_flipbook_tex, (cell1 + uva) / 6.0, fb_duv_dx, fb_duv_dy).rgb,
					f_frac
				);
				vec3 fbb = mix(
					textureGrad(molten_flipbook_tex, (cell0 + uvb) / 6.0, fb_duv_dx, fb_duv_dy).rgb,
					textureGrad(molten_flipbook_tex, (cell1 + uvb) / 6.0, fb_duv_dx, fb_duv_dy).rgb,
					f_frac
				);
				fb_col = mix(fba, fbb, w_ab);
			} else {
				vec2 c_uv = vec2(u_c, clamp(y, 0.02, 0.98));
				vec3 fb0 = textureGrad(molten_flipbook_tex, (cell0 + c_uv) / 6.0, fb_duv_dx, fb_duv_dy).rgb;
				vec3 fb1 = textureGrad(molten_flipbook_tex, (cell1 + c_uv) / 6.0, fb_duv_dx, fb_duv_dy).rgb;
				fb_col = mix(fb0, fb1, f_frac);
			}

			// Linear-space luma calibration (: source_color decoded to linear ~0.01 slag vs ~0.20+ molten core)
			float fb_luma = dot(fb_col, vec3(0.2126, 0.7152, 0.0722));
			float fb_heat = smoothstep(0.015, 0.18, fb_luma);
			float fw = clamp(molten_flipbook_weight, 0.0, 1.0);
			vec3 fb_core = fb_col * mix(0.80, abyss_unshaded ? 2.25 : 2.60, fb_heat) * (1.0 - edge_cool * 0.32) + c_orange * (spout_hot * 0.35);
			vec3 fb_base = mix(c_obsidian, fb_core, smoothstep(0.008, 0.045, fb_luma) * 0.85 + 0.15);
			col = mix(col, fb_base, fw);
			vec3 fb_emit = mix(crust_bleed, fb_core, fb_heat) * (breathe + spout_crest * 0.12 + impact_flare * 0.32);
			emit = mix(emit, fb_emit, fw);
			magma_eff = mix(magma, fb_heat, fw * 0.75);
		}

		// Luminous glowing churning impact splash mist blending smoothly into the -18.5 m lava sea (alpha -> 0 at y = 1.0)
		float bot_dissolve = 1.0 - smoothstep(0.82 + churn * 0.10, 0.995, y);
		vec3 splash_col = abyss_unshaded ? vec3(1.24, 0.27, 0.018) : vec3(1.55, 0.38, 0.028);
		emit += splash_col * impact_flare * (0.55 + 0.45 * churn);
		// Strictly clamp peak HDR output -> bw <= 0.05% under AgX (zero pale butter-cream!)
		emit = min(emit, abyss_unshaded ? vec3(1.58, 0.46, 0.036) : vec3(2.05, 0.72, 0.080));

		rough = mix(0.86, 0.18, smoothstep(0.22, 0.80, magma_eff));
		float mist_skirt = impact_t * (0.34 + 0.66 * churn) * (1.0 - smoothstep(0.46, 1.0, x)) * 0.72;
		alpha = clamp(max(molten_side * (0.90 + magma * 0.10), mist_skirt) * molten_top * bot_dissolve, 0.0, 0.98);
	}

	ALBEDO = (fluid_mode == 3) ? (abyss_unshaded ? emit : col * 0.26) : ((fluid_mode == 2 && abyss_unshaded) ? emit : col);
	ROUGHNESS = rough;
	METALLIC = (fluid_mode == 1) ? 0.35 : 0.02;
	SPECULAR = (fluid_mode == 1) ? 0.96 : 0.08;
	EMISSION = emit;
	ALPHA = alpha * alpha_mult;
}
