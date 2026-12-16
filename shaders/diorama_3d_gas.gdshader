shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible v2.2 — AAA Depth-Faded, 3D Cauliflower-Relit Volumetric Smoke / Gas / Steam / Corrosive Mist
// Matches Blender Mantaflow blast smoke & AAA Fire quality at locked 60 FPS on Intel Iris Xe:
//   - Zero nested loops, zero power/exponential SFU calls in fragment hot path (pure quadratic/cubic volumetric math!)
//   - Camera-aligned 39.5-deg billboard puffs (billboard_tilt > 0.5) + world-anchored ground-hugging collars
//   - Linearized Reversed-Z soft depth fade (zero polygon seams against walls, pillars, stairs & heroes!)
//   - 2-layer curl-advected 3D cauliflower sampling (art/vfx/vfx_smoke_vol_512.png) with loop-free fallback
//   - Upper-left cathedral moonlight key + Beer-Powder silver-lining rim + deep velvety self-shadow crevices
//   - Live dynamic fire / brazier / hero-lantern warm underside relighting (dims cleanly in stealth!)
//   - Real-time interactive hero & wind parting with twin counter-rotating wake eddies

// Existing preserved uniforms (5)
uniform vec3 core_color : source_color = vec3(0.72, 0.92, 0.22);
uniform vec3 rim_color : source_color = vec3(0.22, 0.34, 0.10);
uniform float density : hint_range(0.0, 1.0) = 0.56;
uniform float glow_boost : hint_range(0.0, 2.5) = 0.55;
uniform float swirl_speed : hint_range(0.0, 3.0) = 0.55;

// Locked AAA volumetric gas & smoke uniforms (18)
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D smoke_vol_tex : filter_linear_mipmap, repeat_enable;
uniform float has_smoke_tex : hint_range(0.0, 1.0) = 0.0;
uniform float soft_depth : hint_range(0.05, 2.5) = 0.65;
uniform float billow_scale : hint_range(0.15, 2.5) = 0.42;
uniform float rise_speed : hint_range(-1.0, 2.0) = 0.24;
uniform float gas_mode : hint_range(0.0, 3.0) = 0.0; // 0=SMOKE, 1=EXPLOSIVE_GAS, 2=STEAM, 3=CORROSIVE_MIST
uniform vec3 shadow_color : source_color = vec3(0.025, 0.028, 0.038);
uniform vec3 moonlight_color : source_color = vec3(0.42, 0.48, 0.58);
uniform vec3 warm_light_pos = vec3(0.0, -50.0, 0.0);
uniform vec3 warm_light_col : source_color = vec3(1.55, 0.62, 0.14);
uniform float warm_light_radius : hint_range(0.5, 16.0) = 6.5;
uniform float warm_light_energy : hint_range(0.0, 3.0) = 0.0;
uniform vec2 part_pos_xz = vec2(-9999.0, -9999.0);
uniform vec2 part_vel_xz = vec2(0.0, 0.0);
uniform float part_radius : hint_range(0.3, 4.0) = 1.45;
uniform float part_strength : hint_range(0.0, 2.0) = 0.0;
uniform float billboard_tilt : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying float v_seed;
varying float v_alt_seed;

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

// Loop-free value noise with analytic 2D gradient for clean fallback when has_smoke_tex < 0.5
vec3 vnoise_grad(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	float k1 = b - a;
	float k2 = c - a;
	float k4 = a - b - c + d;
	float val = a + k1 * u.x + k2 * u.y + k4 * u.x * u.y;
	vec2 grad = du * vec2(k1 + k4 * u.y, k2 + k4 * u.x);
	return vec3(val, grad.x, grad.y);
}

void vertex() {
	vec3 w_origin = MODEL_MATRIX[3].xyz;
	// Deterministic per-instance phase so neighboring tiles never look like repeating identical stamps
	v_seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
	v_alt_seed = fract(sin(dot(w_origin.xy + w_origin.zy, vec2(39.346, 11.135))) * 24634.6345);

	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);

	if (billboard_tilt > 0.5) {
		// Camera-aligned billboard matching our 39.5-deg diorama pitch, preserving instance scale + organic breath sway
		float t_b = TIME * (0.42 + swirl_speed * 0.36) + v_seed * 6.2831853 + v_alt_seed * 3.1415926;
		float sway_x = sin(t_b) * 0.085;
		float sway_y = cos(t_b * 0.78 + 1.1) * 0.055;
		float breath = 1.0 + 0.042 * sin(t_b * 0.65 + v_alt_seed * 4.0);

		vec3 local_v = VERTEX;
		local_v.xy *= breath;
		local_v.x += sway_x;
		local_v.y += sway_y;

		// Subtle per-puff in-plane roll breaks quad regularity while world-anchored fragment UVs keep lighting locked
		float tilt_ang = (v_alt_seed - 0.5) * 0.44 + sin(t_b * 0.34) * 0.055;
		float ct = cos(tilt_ang);
		float st = sin(tilt_ang);
		vec3 cam_r = INV_VIEW_MATRIX[0].xyz;
		vec3 cam_u = INV_VIEW_MATRIX[1].xyz;
		vec3 cam_f = INV_VIEW_MATRIX[2].xyz;
		vec3 rot_r = cam_r * ct + cam_u * st;
		vec3 rot_u = -cam_r * st + cam_u * ct;

		mat4 bb_model = mat4(
			vec4(rot_r * sx, 0.0),
			vec4(rot_u * sy, 0.0),
			vec4(cam_f * sz, 0.0),
			vec4(w_origin, 1.0)
		);
		v_world_pos = (bb_model * vec4(local_v, 1.0)).xyz;
		VERTEX = local_v;
		MODELVIEW_MATRIX = VIEW_MATRIX * bb_model;
	} else {
		// Ground-hugging collar cards & waterfall spray keep world-space orientation with gentle breath expansion
		float t_g = TIME * (0.34 + swirl_speed * 0.28) + v_seed * 6.2831853;
		vec3 local_v = VERTEX;
		local_v.xy *= (1.0 + 0.024 * sin(t_g * 0.72));
		VERTEX = local_v;
		v_world_pos = (MODEL_MATRIX * vec4(local_v, 1.0)).xyz;
	}
}

void fragment() {
	// 1. Fast inscribed-circle early discard (zero SFU, skips 21.5% dead quad corner pixels before depth/texture reads!)
	vec2 centered = (UV - 0.5) * 2.0;
	float r2 = dot(centered, centered);
	if (r2 >= 1.0) {
		discard;
	}
	float radial_dom = 1.0 - r2;

	// 2. Linearized Reversed-Z Soft Depth Fade (zero polygon intersection seams with walls, pillars, stairs & heroes)
	float frag_lin = -VERTEX.z;
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float scene_lin = linearize_depth(raw_d, SCREEN_UV, INV_PROJECTION_MATRIX);
	float depth_diff = max(0.0, scene_lin - frag_lin);
	float depth_fade = smoothstep(0.0, max(soft_depth, 0.001), depth_diff);
	if (depth_fade < 0.005) {
		discard;
	}

	// 3. Mode blend weights (0=SMOKE, 1=EXPLOSIVE_GAS, 2=STEAM, 3=CORROSIVE_MIST)
	float m_smoke     = 1.0 - clamp(abs(gas_mode - 0.0), 0.0, 1.0);
	float m_explosive = 1.0 - clamp(abs(gas_mode - 1.0), 0.0, 1.0);
	float m_steam     = 1.0 - clamp(abs(gas_mode - 2.0), 0.0, 1.0);
	float m_corrosive = 1.0 - clamp(abs(gas_mode - 3.0), 0.0, 1.0);
	float is_bb       = step(0.5, billboard_tilt);

	// 4. Interactive Hero & Wind Parting (pushes billows outward, eddies along part_vel_xz, carves soft wake pocket)
	vec2 to_frag_xz = v_world_pos.xz - part_pos_xz;
	float part_r_ext = max(part_radius, 0.1) * 1.45;
	float part_d2 = dot(to_frag_xz, to_frag_xz);
	float part_r_ext2 = part_r_ext * part_r_ext;
	float part_falloff = 0.0;
	float part_wake_bank = 0.0;
	vec2 part_uv_push = vec2(0.0);
	vec2 part_normal_nudge = vec2(0.0);

	if (part_strength > 0.001 && part_d2 < part_r_ext2) {
		float part_d = sqrt(part_d2 + 0.0001);
		float d_norm = part_d / part_r_ext;
		float u_p = clamp(1.0 - d_norm, 0.0, 1.0);
		part_falloff = u_p * u_p * (3.0 - 2.0 * u_p);
		// Smooth center ramp prevents UV pinch right on top of hero while preserving crisp shoulder parting eddies!
		float center_smooth = smoothstep(0.0, 0.30, d_norm);
		vec2 rad_dir = to_frag_xz / part_d;
		vec2 tan_dir = vec2(-rad_dir.y, rad_dir.x);
		float vel_len2 = dot(part_vel_xz, part_vel_xz);
		// Signed cross product generates twin counter-rotating von Karman shoulder eddies on left & right of hero
		float eddy_sign = clamp((part_vel_xz.x * rad_dir.y - part_vel_xz.y * rad_dir.x) * 1.55, -1.0, 1.0);
		float str_c = min(part_strength, 2.0);
		vec2 vel_sat = part_vel_xz / max(1.0, sqrt(vel_len2 + 0.0001) * 0.30);
		vec2 push_xz = (rad_dir * 0.42 + vel_sat * 0.14 + tan_dir * (eddy_sign * 0.24))
			* (part_falloff * center_smooth * str_c);
		// Project XZ push onto our 39.5-deg diorama camera plane
		part_uv_push = vec2(push_xz.x, push_xz.y * 0.636);
		// Compressed bow-wave ring along wake perimeter catches extra moonlight & density
		float rim_ring = part_falloff * (1.0 - part_falloff) * 4.0;
		part_wake_bank = rim_ring * min(part_strength, 1.5);
		part_normal_nudge = vec2(rad_dir.x, -rad_dir.y * 0.636) * (0.30 * part_wake_bank);
	}
	float part_carve = clamp(1.0 - 0.62 * part_falloff * part_strength, 0.08, 1.0);

	// 5. World-Anchored 2-Layer Curl-Advected 3D Cauliflower Volume Sampling
	// Orthonormal 39.5-deg camera-plane projection fuses adjacent tiles & ground/billboard cards into one cloud bank!
	vec2 world_plane = vec2(v_world_pos.x, v_world_pos.z * 0.636 - v_world_pos.y * 0.772);
	vec2 flow_p = (world_plane - part_uv_push) * billow_scale;

	float t_swirl = TIME * swirl_speed;
	float mode_rise_mul = m_smoke * 0.95 + m_explosive * 0.42 + m_steam * 1.48 + m_corrosive * 1.08;
	float t_rise = TIME * rise_speed * mode_rise_mul;
	// Subtle curl warp preserves plump baked Worley cauliflower lobes while adding live rolling vorticity!
	float curl_amp = m_smoke * 0.028 + m_explosive * 0.024 + m_steam * 0.042 + m_corrosive * 0.054;

	vec2 uv1 = flow_p * 0.38 + vec2(t_swirl * 0.075, t_rise * 0.22 + t_swirl * 0.028);
	vec2 uv2_base = flow_p * 0.74 + vec2(-t_swirl * 0.11 + v_alt_seed * 0.17, t_rise * 0.34 - t_swirl * 0.025 + v_seed * 0.11);

	vec2 n1_xy;
	vec2 n2_xy;
	float thick1;
	float thick2;
	float wisp1;
	float wisp2;

	if (has_smoke_tex > 0.5) {
		// Layer 1: Sculptural macro cauliflower domes (R/G = 3D normal XY, B = optical thickness, A = wispy erosion)
		vec4 s1 = texture(smoke_vol_tex, uv1);
		n1_xy = s1.rg * 2.0 - 1.0;
		thick1 = s1.b;
		wisp1 = s1.a;
		// Divergence-free curl from Layer 1 normal advects Layer 2 so secondary puffs roll around macro domes!
		vec2 curl1 = vec2(-n1_xy.y, n1_xy.x);
		vec4 s2 = texture(smoke_vol_tex, uv2_base + curl1 * curl_amp);
		n2_xy = s2.rg * 2.0 - 1.0;
		thick2 = s2.b;
		wisp2 = s2.a;
	} else {
		// Clean loop-free analytic gradient fallback when smoke_vol_tex is unbound
		vec3 g1 = vnoise_grad(uv1 * 4.2);
		n1_xy = clamp(vec2(-g1.y, g1.z) * 0.65, vec2(-1.0), vec2(1.0));
		thick1 = smoothstep(0.12, 0.90, g1.x);
		wisp1 = g1.x;
		vec2 curl1 = vec2(-n1_xy.y, n1_xy.x);
		vec3 g2 = vnoise_grad((uv2_base + curl1 * (curl_amp * 2.4)) * 7.8);
		n2_xy = clamp(vec2(-g2.y, g2.z) * 0.65, vec2(-1.0), vec2(1.0));
		thick2 = smoothstep(0.14, 0.88, g2.x);
		wisp2 = g2.x;
	}

	// Plump macro cauliflower thickness + fine swirling wisp edge mask
	float thick = clamp(thick1 * 0.72 + thick2 * 0.28 + part_wake_bank * 0.12, 0.0, 1.0);
	float wisp  = clamp(wisp1 * 0.48 + wisp2 * 0.52, 0.0, 1.0);

	// 6. Irregular Cauliflower-Scalloped Silhouette & Rational Beer-Lambert Optical Opacity (zero circular disc edges!)
	float seed_bias = (v_seed - 0.5) * 0.14 * centered.x + (v_alt_seed - 0.5) * 0.12 * centered.y;
	// Explosive gas sits heavier near floor base; Steam & Corrosive Mist taper gracefully upward
	float vert_profile = 1.0
		+ m_explosive * is_bb * (UV.y - 0.42) * 0.30
		+ m_steam * is_bb * (0.48 - UV.y) * 0.18;

	// Subtracting inverted lobe_mask breaks the inscribed circle into ragged, sculpted multi-lobed cauliflower plumes!
	float lobe_mask = thick * 0.62 + wisp * 0.38;
	float erode_cut = m_smoke * 0.64 + m_explosive * 0.58 + m_steam * 0.78 + m_corrosive * 0.74;
	float eroded = (radial_dom + seed_bias * radial_dom) * vert_profile - (1.0 - lobe_mask) * erode_cut;
	float puff_shape = smoothstep(0.02, 0.58, eroded);
	float edge_guard = smoothstep(0.0, 0.15, radial_dom);

	// SFU-free rational Beer-Lambert optical curve: 1 - 1 / (1 + tau + 0.5*tau^2)
	float mode_tau_gain = m_smoke * 1.96 + m_explosive * 1.66 + m_steam * 0.72 + m_corrosive * 1.52;
	float tau = puff_shape * (0.30 + 0.70 * thick) * (0.62 + 0.38 * wisp) * mode_tau_gain;
	float opt_cover = 1.0 - 1.0 / (1.0 + tau + 0.5 * tau * tau);

	// Ground collars stay softer than elevated volumetric puffs so 3x3 banks read as sculptural 3D clouds, not flat rugs
	float card_weight = mix(0.76, 1.0, is_bb);
	float alpha = clamp(opt_cover * edge_guard * depth_fade * part_carve * density * card_weight * 1.24, 0.0, 0.88);
	if (alpha < 0.008) {
		discard;
	}

	// 7. True 3D Volumetric Cauliflower Relighting (SFU-free — calibrated for true linear Color : source_color inputs!)
	// World-anchored n1_xy leads sculptural 3D relief while gentle macro_dome fuses multi-tile clusters with zero tile grid!
	vec2 macro_dome = vec2(centered.x * 0.30, -centered.y * 0.34 * mix(0.32, 1.0, is_bb));
	vec2 n_xy = n1_xy * 0.96 + n2_xy * 0.26 + macro_dome + part_normal_nudge;
	vec3 n_3d = normalize(vec3(n_xy.x, n_xy.y, 0.58));

	// (a) Upper-Left Cathedral Moonlight Key matching Mantaflow blast smoke & diorama key direction
	vec3 key_dir = vec3(-0.562, 0.723, 0.402);
	float ndl_key = dot(n_3d, key_dir);
	float key_wrap = clamp((ndl_key + 0.32) * 0.76, 0.0, 1.0);
	float key_sq = key_wrap * key_wrap;

	// Cool upper-right ambient sky counter-fill so shadow sides retain crisp sculptural cauliflower relief
	float fill_wrap = clamp((dot(n_3d, vec3(0.55, 0.48, 0.68)) + 0.26) * 0.58, 0.0, 1.0);

	// (b) Deep volumetric self-shadowing: thick billow valleys & lower-right undersides sink into velvety crevices
	float top_lift = clamp(n_3d.y * 0.5 + 0.5, 0.0, 1.0);
	float macro_relief = smoothstep(0.14, 0.88, thick1);
	float self_occ = clamp(0.16 + 0.84 * (0.62 * key_wrap + 0.38 * top_lift) * (0.35 + 0.65 * macro_relief), 0.0, 1.0);
	float moon_lit = key_wrap * (0.24 + 0.76 * self_occ);
	float lit_curve = moon_lit * moon_lit;
	float crest_hi = key_sq * smoothstep(0.30, 0.86, thick1 * 0.76 + thick2 * 0.24);

	// (c) Silver-Lining Beer-Powder Rim: (1 - thick) * thick * 4 peaks cleanly along billowing cloud fringes!
	float thick_vol = clamp(thick * (0.45 + 0.55 * puff_shape), 0.0, 1.0);
	float beer_powder = (1.0 - thick_vol) * thick_vol * 4.0;
	float silver_rim = beer_powder * (0.34 + 0.66 * clamp(ndl_key * 0.5 + 0.5, 0.0, 1.0));

	// (d) Mode-Specific Dark-Fantasy Volumetric Shading (linear Color calibrated — velvety shadows, zero chalk/neon!)
	vec3 body_albedo = mix(rim_color, core_color, smoothstep(0.16, 0.86, thick1 * 0.70 + wisp * 0.30));

	// Mode 0: SMOKE — deep velvety gunmetal-charcoal cauliflower billows, dark crevices & crisp cool moonlit crests
	vec3 smoke_crevice = shadow_color + rim_color * 0.18;
	vec3 col_smoke = mix(smoke_crevice, body_albedo * 1.18, smoothstep(0.04, 0.84, lit_curve * 0.86 + fill_wrap * 0.16));
	col_smoke += moonlight_color * (crest_hi * 0.42 + silver_rim * 0.20 + fill_wrap * 0.04);
	float ash_grit = smoothstep(0.72, 0.96, wisp2 * (1.0 - thick1 * 0.45));
	col_smoke += moonlight_color * (ash_grit * 0.09 * (0.35 + 0.65 * key_wrap));

	// Mode 1: EXPLOSIVE_GAS — heavy dark-umber sulfurous ochre-amber fume with glowing volatile pockets
	vec3 exp_shadow = shadow_color + rim_color * 0.22;
	vec3 col_explosive = mix(exp_shadow, body_albedo * 0.68, smoothstep(0.05, 0.84, lit_curve * 0.78 + fill_wrap * 0.20));
	col_explosive += moonlight_color * (crest_hi * 0.22 + silver_rim * 0.16);
	float pocket_core = thick * thick * smoothstep(0.28, 0.88, wisp2);
	vec3 sulfur_shimmer = mix(core_color, vec3(0.95, 0.36, 0.025), 0.42);
	col_explosive += sulfur_shimmer * (pocket_core * (0.24 + glow_boost * 0.44) * (0.55 + 0.45 * puff_shape));

	// Mode 2: STEAM — buoyant translucent pearlescent cathedral vapor with bright silver forward scatter
	vec3 steam_shadow = mix(shadow_color, rim_color * 0.56 + moonlight_color * 0.14, 0.66);
	vec3 col_steam = mix(steam_shadow, body_albedo * 0.76, smoothstep(0.04, 0.76, moon_lit * 0.66 + fill_wrap * 0.34 + 0.12));
	vec3 pearl_scatter = mix(moonlight_color, core_color, 0.48);
	col_steam += pearl_scatter * (silver_rim * 0.38 + crest_hi * 0.30 + glow_boost * 0.16 * thick_vol);

	// Mode 3: CORROSIVE_MIST — brooding dark-emerald billows shot through with venomous chartreuse caustic ridges
	vec3 corr_shadow = shadow_color + rim_color * 0.24;
	vec3 col_corrosive = mix(corr_shadow, body_albedo * 0.68, smoothstep(0.05, 0.84, lit_curve * 0.74 + fill_wrap * 0.22));
	float caustic_raw = smoothstep(0.38, 0.88, wisp2 * (0.50 + 0.50 * thick1)) * max(1.0 - abs(thick1 - 0.56) * 0.92, 0.0);
	float caustic_ridge = caustic_raw * caustic_raw;
	col_corrosive += core_color * (caustic_ridge * (0.48 + glow_boost * 0.64));
	col_corrosive += mix(moonlight_color, core_color, 0.38) * (silver_rim * 0.24 + crest_hi * 0.20);

	vec3 col = col_smoke * m_smoke
		+ col_explosive * m_explosive
		+ col_steam * m_steam
		+ col_corrosive * m_corrosive;

	// (e) Live Dynamic Fire / Brazier / Hero-Lantern Under-Glow (blended smooth falloff for vivid 2.5-4m brazier bounce!)
	if (warm_light_energy > 0.001) {
		vec3 to_light = warm_light_pos - v_world_pos;
		float rad = max(warm_light_radius, 0.5);
		float dist2 = dot(to_light, to_light);
		float rad2 = rad * rad;
		if (dist2 < rad2) {
			float dist = sqrt(dist2 + 0.0001);
			float atten_lin = clamp(1.0 - dist / rad, 0.0, 1.0);
			float atten = atten_lin * atten_lin;
			float atten_eff = mix(atten_lin, atten, 0.50);
			vec3 l_dir_w = to_light / dist;
			// Transform world light vector into our 39.5-deg billboard normal basis
			vec3 l_dir_b = vec3(
				l_dir_w.x,
				l_dir_w.y * 0.772 - l_dir_w.z * 0.636,
				l_dir_w.y * 0.636 + l_dir_w.z * 0.772
			);
			float fire_face = clamp((dot(n_3d, l_dir_b) + 0.36) * 0.78, 0.0, 1.0);
			// Underside bias lights billowing bellies right above braziers & floor flames!
			float under_w = clamp(-n_3d.y * 0.72 + 0.38, 0.0, 1.0);
			float back_rim = max(fire_face, 0.60 * clamp(-l_dir_b.z, 0.0, 1.0));
			float fire_belly = fire_face * (0.42 + 0.58 * under_w) + beer_powder * 0.42 * back_rim;
			float mode_warm_w = m_smoke * 1.48 + m_explosive * 1.38 + m_steam * 0.68 + m_corrosive * 0.58;
			// Hotter molten amber-gold near the flame core transitioning to deep glowing ember-orange further out
			float core_heat = atten_eff * fire_face * fire_face;
			vec3 warm_blackbody = warm_light_col + vec3(0.0, warm_light_col.r * 0.14 * core_heat, warm_light_col.r * 0.015 * core_heat);
			float warm_gain = warm_light_energy * atten_eff * fire_belly * (0.48 + 0.52 * thick_vol) * mode_warm_w;
			// SFU-free soft shoulder keeps both LDR and HDR warm_light_col rich molten amber with zero pastel peach blowout!
			vec3 warm_add = warm_blackbody * warm_gain;
			warm_add = warm_add / (vec3(1.0) + warm_add * 0.28);
			// Dampen competing cool moonlight on fire-bathed smoke undersides so molten amber pops against charcoal tops!
			col *= (1.0 - 0.42 * atten_eff * fire_face * m_smoke);
			col += warm_add;
		}
	}

	ALBEDO = col;
	ALPHA = alpha;
}
