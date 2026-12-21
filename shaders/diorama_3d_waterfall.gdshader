shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.1 — AAA Refractive Cascading 3D Waterfall Shader (Vulkan 1.3 Forward+)
// Supports Crystal-Clear Refractive Water Cascade (0), Viscous Iridescent Crude Oil (1), & Blazing Fire-Oil (2)!
// Replaces flat cyan stripes with screen-space refractive falling water, Phillips rushing normals,
// lacy breaking whitewater foam streaks, specular moonlight sheen & Reversed-Z soft plunge intersection!

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D water_ns_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform int fluid_mode = 0; // 0 = WATER, 1 = OIL, 2 = FIRE_OIL, 3 = MOLTEN_SLAG
uniform float fall_speed : hint_range(0.5, 6.0) = 2.6;
uniform float alpha_mult : hint_range(0.0, 1.5) = 0.94;

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float y = UV.y;
	float spd = (fluid_mode == 1) ? fall_speed * 0.48 : ((fluid_mode == 3) ? fall_speed * 0.58 : fall_speed);

	// Gravity-accelerated stretched rushing water streams (falls faster & stretches vertically!)
	float y_accel = y * (0.68 + y * 0.56);
	vec2 uv_f1 = vec2(UV.x * 2.10, y_accel * 0.42 - TIME * spd * 0.48);
	vec2 uv_f2 = vec2(UV.x * 3.60 + 0.31, y_accel * 0.78 - TIME * spd * 0.76);
	vec4 n1 = texture(water_ns_tex, uv_f1);
	vec4 n2 = texture(water_ns_tex, uv_f2);

	vec2 rush_n = (n1.rg * 2.0 - 1.0) * 0.65 + (n2.rg * 2.0 - 1.0) * 0.45;
	float lace = clamp(n1.a * 0.55 + n2.a * 0.55, 0.0, 1.0);
	float sr_raw = clamp(n1.b * 0.62 + n2.b * 0.48, 0.0, 1.0);
	float streak_ribs = sr_raw * mix(1.0, sr_raw, 0.35);

	// Irregular ragged stream sides + organic feathered top stone lip (eliminates straight horizontal lip seam!)
	float edge_wob = (n1.r - 0.5) * 0.24 + (n2.a - 0.5) * 0.14;
	float side_mask = 1.0 - smoothstep(0.60, 0.98, x + edge_wob);
	float top_lip = smoothstep(0.0, 0.14 + (n1.r - 0.5) * 0.08, y);
	float bot_fade = 1.0 - smoothstep(0.84, 1.0, y);

	float frag_lin = -VERTEX.z;
	float scene_lin = linearize_depth(texture(depth_tex, SCREEN_UV).r, SCREEN_UV, INV_PROJECTION_MATRIX);
	float depth_diff = max(0.0, scene_lin - frag_lin);
	float soft_int = smoothstep(0.0, 0.22, depth_diff);

	// Soft broken aerated tumbling over the stone lip + lacy whitewater impact at plunge!
	float lip_crest = smoothstep(0.02, 0.09, y) * (1.0 - smoothstep(0.09, 0.24, y)) * smoothstep(0.32, 0.86, lace + 0.14) * 0.65;
	float plunge_spray = smoothstep(0.68, 0.95, y) * smoothstep(0.26, 0.82, lace * 0.85 + streak_ribs * 0.45);
	float edge_foam = smoothstep(0.58, 0.94, x) * smoothstep(0.32, 0.85, lace) * 0.52;

	vec3 col;
	vec3 emit = vec3(0.0);
	float rough = 0.06;
	float alpha = side_mask * top_lip;

	if (fluid_mode == 1) {
		// Thick obsidian tar-oil cascade with glossy petrol ridges
		float irid = sin(streak_ribs * 7.0 + y * 5.0) * 0.5 + 0.5;
		col = mix(vec3(0.018, 0.016, 0.022), vec3(0.09, 0.07, 0.12), streak_ribs * 0.60 + irid * 0.24);
		col += vec3(0.14, 0.12, 0.18) * lip_crest * 0.35;
		rough = 0.06;
		alpha = clamp(side_mask * top_lip * (0.82 + streak_ribs * 0.18) * bot_fade, 0.0, 0.96);
	} else if (fluid_mode == 2) {
		// Blazing ignited Fire-Oil waterfall!
		float hot = clamp(streak_ribs * 1.15 + lace * 0.45 + plunge_spray * 0.35, 0.0, 1.0);
		col = mix(vec3(0.24, 0.02, 0.005), vec3(1.55, 0.34, 0.02), smoothstep(0.18, 0.66, hot));
		col = mix(col, vec3(2.35, 1.35, 0.32), smoothstep(0.68, 0.96, hot));
		emit = col * 1.15;
		rough = 0.24;
		alpha = clamp(side_mask * top_lip * (0.76 + hot * 0.24) * bot_fade, 0.0, 0.96);
	} else if (fluid_mode == 3) {
		// AAA Turbulent Molten-Iron & Cooling Slag Cascade (5-stop AgX blackbody + dark volcanic crust clots + SFU-free!)
		vec2 rope_uv = vec2(UV.x * 1.65 + rush_n.x * 0.18, y_accel * 0.34 - TIME * spd * 0.36 + rush_n.y * 0.09);
		vec4 r_s = texture(water_ns_tex, rope_uv);
		float vr_raw = clamp(r_s.b * 0.64 + streak_ribs * 0.48, 0.0, 1.0);
		float viscous_ropes = vr_raw * mix(1.0, vr_raw, 0.25);

		// Descending heavy molten flow knots + gravity narrowing mid-fall + flared churning impact base
		float knot = 0.5 + 0.5 * sin(y * 9.5 - TIME * spd * 3.8 + n1.b * 4.2);
		float grav_taper = 1.0 - y * 0.14 + knot * 0.12;
		float plunge_widen = smoothstep(0.62, 0.96, y) * 0.26;
		float x_prof = x / max(grav_taper + plunge_widen, 0.55);
		float molten_side = 1.0 - smoothstep(0.58, 0.98, x_prof + edge_wob * 0.95);

		// Cylindrical normal curvature + edge cooling & core-to-crust Fresnel rolloff
		vec3 cyl_n = normalize(NORMAL + vec3((UV.x - 0.5) * 1.15 + rush_n.x * 0.42, rush_n.y * 0.22, 0.0));
		NORMAL = cyl_n;
		float ndv_m = clamp(abs(dot(cyl_n, normalize(VIEW))), 0.0, 1.0);
		float edge_cool = smoothstep(0.24, 0.92, x_prof + (r_s.a - 0.5) * 0.30) * (1.0 - ndv_m * 0.32);

		// Dark torn volcanic slag crust ribbons clinging to cooler edges & drifting down the pour
		float crust_raw = (1.0 - r_s.b) * 0.58 + (1.0 - n2.a) * 0.42;
		float crust_clot = smoothstep(0.42, 0.78, crust_raw + edge_cool * 0.34 - knot * 0.16);

		// Un-clipped full-range blackbody temperature: hot knots, spout exit lip & churning wheel-impact flare!
		float spout_hot = (1.0 - smoothstep(0.02, 0.13, y)) * 0.36;
		float impact_pulse = 0.78 + 0.22 * sin(TIME * 6.8 + UV.x * 11.0);
		float impact_flare = smoothstep(0.62, 0.92, y) * (0.30 + 0.44 * plunge_spray * impact_pulse);
		float core_heat = (1.0 - edge_cool * 0.76) * (0.40 + 0.36 * viscous_ropes + 0.22 * knot);
		float magma = clamp(core_heat - crust_clot * 0.62 + spout_hot + impact_flare, 0.0, 1.0);

		// 5-Stop AgX-Calibrated Foundry Iron Blackbody Ramp (matches diorama_3d_molten_hearth!)
		vec3 c_crust   = vec3(0.055, 0.022, 0.018);
		vec3 c_crimson = vec3(0.72, 0.070, 0.008);
		vec3 c_orange  = vec3(1.65, 0.34, 0.018);
		vec3 c_amber   = vec3(2.35, 0.96, 0.10);
		vec3 c_wgold   = vec3(3.10, 2.05, 0.68);
		col = mix(c_crust, c_crimson, smoothstep(0.14, 0.34, magma));
		col = mix(col, c_orange, smoothstep(0.34, 0.62, magma));
		col = mix(col, c_amber, smoothstep(0.62, 0.86, magma));
		col = mix(col, c_wgold, smoothstep(0.86, 0.99, magma));

		// Strictly ZERO emission on dark cooled obsidian slag crust clots -> crisp dark-crust vs incandescent-core contrast!
		float emit_mask = smoothstep(0.18, 0.42, magma);
		emit = col * emit_mask * (1.05 + 0.14 * sin(TIME * 3.8 + y * 5.0) + impact_flare * 0.55);
		rough = mix(0.86, 0.16, smoothstep(0.22, 0.82, magma));
		float molten_bot = 1.0 - smoothstep(0.90, 1.0, y);
		alpha = clamp(molten_side * top_lip * (0.88 + magma * 0.12) * max(molten_bot, impact_flare * 0.85), 0.0, 0.98);
	} else {
		// Broad cohesive tumbling liquid curtains & rolling cool aqua-slate surge waves (ZERO tinsel streaks, ZERO warm peach mud!)
		vec2 w_uv1 = vec2(UV.x * 0.64, y_accel * 0.34 - TIME * spd * 0.42);
		vec4 w1 = texture(water_ns_tex, w_uv1);
		vec2 w_warp = (w1.rg - 0.5) * 0.28;
		vec2 w_uv2 = vec2(UV.x * 1.05 + 0.19, y_accel * 0.52 - TIME * spd * 0.62) + w_warp;
		vec4 w2 = texture(water_ns_tex, w_uv2);

		vec2 smooth_n = (w1.rg - 0.5) * 0.62 + (w2.rg - 0.5) * 0.38;
		// Calibrated to vfx_water_ns_512.png A channel (p10=0.000, p50=0.255, p90=0.604) with soft gravity-elongated blend
		float surge = 0.5 + 0.5 * sin(y_accel * 7.4 - TIME * spd * 4.2 + (w1.a - 0.3) * 3.0 + sin(UV.x * 4.2) * 0.65);
		float billow = clamp((w1.a * 0.52 + w2.a * 0.48) * 1.02 + surge * 0.36, 0.0, 1.0);
		float wf_edge = (w1.r - 0.5) * 0.16 + (w2.r - 0.5) * 0.09;
		float wf_side = 1.0 - smoothstep(0.62, 0.96, x + wf_edge);
		float wf_top = smoothstep(0.0, 0.06, y);
		float wf_bot = 1.0 - smoothstep(0.92, 1.0, y);
		float wf_soft = smoothstep(0.0, 0.14, depth_diff);
		// Vertex alpha fades concentric catch-basin boil disc cleanly into dark water (stays 1.0 on waterfall curtain!)
		float v_fade = clamp(COLOR.a, 0.0, 1.0);

		// Cohesive aerated zones: weir lip roll-over, smooth flowing streaks, plunge boil & ragged edge spray
		float wf_lip = (1.0 - smoothstep(0.03, 0.24, y)) * smoothstep(0.14, 0.78, billow + 0.20) * 0.66;
		float wf_mid = smoothstep(0.18, 0.88, billow) * 0.56;
		float wf_plunge = smoothstep(0.66, 0.90, y) * smoothstep(0.14, 0.74, billow + 0.28) * 0.78;
		float wf_side_spray = smoothstep(0.60, 0.94, x) * smoothstep(0.16, 0.80, billow) * 0.36;
		float foam = clamp(wf_mid + wf_lip + wf_plunge + wf_side_spray, 0.0, 0.90);

		// Gentle broad cylindrical liquid normal (one cohesive highlight shoulder, zero glitter hairs!)
		NORMAL = normalize(NORMAL + vec3((UV.x - 0.5) * 0.36 + smooth_n.x * 0.14, smooth_n.y * 0.12, 0.0));
		float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
		float f1 = 1.0 - ndv;
		float fres = f1 * f1 * f1;

		// Cool skylight-balanced refraction & internal aqua-slate scattering (resists warm furnace orange muddying!)
		vec2 ref_uv = clamp(SCREEN_UV + smooth_n * 0.010 * wf_side, vec2(0.002), vec2(0.998));
		vec3 bg_behind = texture(screen_tex, ref_uv).rgb;
		vec3 vol_water = mix(vec3(0.04, 0.10, 0.15), vec3(0.11, 0.24, 0.32), 0.35 + surge * 0.45 + fres * 0.30);
		vec3 glass_water = mix(bg_behind * vec3(0.32, 0.56, 0.74), vol_water, 0.74);

		// Cool natural aerated whitewater foam (keeps falling sheet & horizontal basin matched!)
		vec3 foam_c = mix(vec3(0.28, 0.42, 0.52), vec3(0.56, 0.68, 0.76), clamp(0.30 + surge * 0.45 + wf_plunge * 0.30, 0.0, 1.0));
		col = mix(glass_water, foam_c, foam) * 0.45;
		emit = mix(vec3(0.05, 0.11, 0.16), vec3(0.22, 0.32, 0.38), foam) * (0.68 + surge * 0.22);
		rough = mix(0.26, 0.64, foam);
		alpha = clamp(wf_side * wf_top * mix(0.76, 0.94, foam) * mix(0.35, 1.0, wf_bot) * mix(0.55, 1.0, wf_soft) * v_fade, 0.0, 0.94);
	}

	if (alpha < 0.03) {
		discard;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = (fluid_mode == 1) ? 0.35 : ((fluid_mode == 0) ? 0.0 : 0.02);
	SPECULAR = (fluid_mode == 0) ? 0.34 : 0.96;
	EMISSION = emit;
	ALPHA = alpha * alpha_mult;
}
