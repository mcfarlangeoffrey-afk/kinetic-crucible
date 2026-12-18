shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible v2.1 — AAA 3-Channel Raytraced Relightable Mantaflow Volumetric Smoke & Shock-Dust Shader
// Plays back Blender 5.3 Mantaflow 3D Navier-Stokes fluid simulations rendered from our exact 39.5-deg
// camera pitch with 3 independent directional light channels:
//   R = Upper-Left Cathedral Moonlight Key + deep 3D billow self-shadowing
//   G = Bottom-Up Blast-Hearth Bounce Light (blazes warm amber on early frames, cools naturally!)
//   B = Upper-Right Rim & Ambient Sky Fill
//   A = True Raytraced Volumetric Optical Density (smooth frame-blending + Reversed-Z soft depth fade!)

uniform sampler2D smoke_sheet : filter_linear_mipmap, repeat_disable;
uniform sampler2D fluid_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

uniform float grid_n : hint_range(1.0, 8.0) = 6.0;
uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float seed_val : hint_range(0.0, 100.0) = 1.0;
uniform float max_opacity : hint_range(0.05, 1.0) = 0.92;
uniform float soft_depth : hint_range(0.05, 2.5) = 0.70;
uniform float smoke_mode : hint_range(0.0, 2.0) = 0.0; // 0=Mantaflow rising plume (6x6), 1=Mantaflow shock-dust (4x4), 2=silky smoldering floor wisp
uniform float flip_x : hint_range(0.0, 1.0) = 0.0;
uniform float ember_heat : hint_range(0.0, 2.0) = 1.0;
uniform vec3 smoke_dark : source_color = vec3(0.022, 0.023, 0.029);
uniform vec3 smoke_lit : source_color = vec3(0.19, 0.19, 0.22);
uniform vec3 ember_col : source_color = vec3(1.65, 0.56, 0.09);

// 6-Way Directional Lightmap & Wall-Occluded 2D GI Coupling (Contract 4F)
uniform bool use_6way_light = false;
uniform sampler2D light_pos_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D light_neg_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D gi_tex : hint_default_black, filter_linear, repeat_disable;
uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float gi_smoke_strength : hint_range(0.0, 2.5) = 1.0;
uniform vec3 smoke_key_dir = vec3(-0.42, 0.78, -0.46);
uniform vec3 smoke_key_col : source_color = vec3(0.72, 0.84, 1.0);
uniform vec3 smoke_amb_col : source_color = vec3(0.16, 0.19, 0.26);

varying vec3 v_world_pos;
varying vec2 v_origin_xz;
varying vec3 v_bb_x;
varying vec3 v_bb_y;
varying vec3 v_bb_z;
varying vec3 v_gi_grad;

float eval_6way(vec3 dir_bb, vec3 lp, vec3 ln) {
	vec3 w = dir_bb * dir_bb;
	vec3 pos_mask = step(vec3(0.0), dir_bb);
	return dot(mix(ln, lp, pos_mask), w);
}

vec3 sample_gi_grad(vec2 xz) {
	vec2 inv_map = vec2(1.0) / max(map_size_3d, vec2(1.0));
	vec2 uv = clamp(xz * inv_map, vec2(0.002), vec2(0.998));
	vec2 eps = clamp(vec2(1.75) * inv_map, vec2(0.002), vec2(0.08));
	float gxp = dot(textureLod(gi_tex, clamp(uv + vec2(eps.x, 0.0), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.30, 0.59, 0.11));
	float gxn = dot(textureLod(gi_tex, clamp(uv - vec2(eps.x, 0.0), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.30, 0.59, 0.11));
	float gzp = dot(textureLod(gi_tex, clamp(uv + vec2(0.0, eps.y), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.30, 0.59, 0.11));
	float gzn = dot(textureLod(gi_tex, clamp(uv - vec2(0.0, eps.y), vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.30, 0.59, 0.11));
	vec2 gv = vec2(gxp - gxn, gzp - gzn);
	float gl = length(gv);
	return vec3(gl > 0.001 ? gv / gl : vec2(0.0), clamp(gl * 5.0, 0.0, 1.0));
}

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

vec2 sheet_frame_uv(vec2 local_uv, float frame_idx, float gn) {
	float col_i = mod(frame_idx, gn);
	float row_i = floor(frame_idx / gn);
	// Slight inset avoids mip bleed across flipbook tile boundaries!
	vec2 pad_uv = clamp(local_uv, vec2(0.004), vec2(0.996));
	return (vec2(col_i, row_i) + pad_uv) / gn;
}

void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);

	vec3 w_origin = MODEL_MATRIX[3].xyz;
	v_origin_xz = w_origin.xz;
	v_gi_grad = use_6way_light ? sample_gi_grad(w_origin.xz) : vec3(0.0);

	if (smoke_mode > 1.5) {
		// Mode 2: Upright cylindrical Y-billboard for silky lingering smoldering crater wisps!
		vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
		vec3 to_cam = cam_pos - w_origin;
		vec3 fwd_h = normalize(vec3(to_cam.x, 0.0, to_cam.z) + vec3(0.0, 0.0, 0.0001));
		vec3 right_h = normalize(cross(vec3(0.0, 1.0, 0.0), fwd_h));
		vec3 up_tilted = normalize(mix(vec3(0.0, 1.0, 0.0), normalize(to_cam), 0.28));
		vec3 fwd_tilted = normalize(cross(right_h, up_tilted));
		float h_v = clamp(1.0 - UV.y, 0.0, 1.0);
		VERTEX.x += sin(TIME * 1.25 + seed_val * 3.1 + h_v * 3.2) * 0.22 * h_v;
		v_bb_x = right_h;
		v_bb_y = up_tilted;
		v_bb_z = fwd_tilted;
		v_world_pos = w_origin + right_h * (VERTEX.x * sx) + up_tilted * (VERTEX.y * sy) + fwd_tilted * (VERTEX.z * sz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(right_h * sx, 0.0),
			vec4(up_tilted * sy, 0.0),
			vec4(fwd_tilted * sz, 0.0),
			vec4(w_origin, 1.0)
		);
	} else {
		// Mode 0 & 1: Camera-aligned billboard matching our exact 39.5-deg Mantaflow Cycles camera angle!
		// Keeps simulated floor horizontal and upper-left moonlight direction 100% locked to the diorama!
		vec3 bx = normalize(INV_VIEW_MATRIX[0].xyz);
		vec3 by = normalize(INV_VIEW_MATRIX[1].xyz);
		vec3 bz = normalize(INV_VIEW_MATRIX[2].xyz);
		v_bb_x = bx;
		v_bb_y = by;
		v_bb_z = bz;
		v_world_pos = w_origin + bx * (VERTEX.x * sx) + by * (VERTEX.y * sy) + bz * (VERTEX.z * sz);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(INV_VIEW_MATRIX[0].xyz * sx, 0.0),
			vec4(INV_VIEW_MATRIX[1].xyz * sy, 0.0),
			vec4(INV_VIEW_MATRIX[2].xyz * sz, 0.0),
			MODEL_MATRIX[3]
		);
	}
}

void fragment() {
	float frag_lin = -VERTEX.z;
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float scene_lin = linearize_depth(raw_d, SCREEN_UV, INV_PROJECTION_MATRIX);
	float depth_diff = max(0.0, scene_lin - frag_lin);
	float depth_fade = smoothstep(0.0, soft_depth, depth_diff);

	if (smoke_mode > 1.5) {
		// MODE 2: Ultra-smooth silky smoldering smoke tendril curling lazily off the scorched crater!
		float h = clamp(1.0 - UV.y, 0.0, 1.0);
		float t_s = progress * 0.95 + TIME * 0.22 + seed_val * 0.19;
		vec2 flow = texture(fluid_tex, vec2(UV.x * 0.55 + seed_val * 0.13, h * 0.35 - t_s * 0.28)).rg - 0.5;
		vec4 f1 = texture(fluid_tex, vec2(UV.x * 0.65 + seed_val * 0.31, h * 0.44 - t_s * 0.40) + flow * (0.14 + h * 0.24));

		float sway = sin(t_s * 1.9 + h * 3.6 + seed_val * 6.0) * 0.20 * h + flow.x * (0.24 + h * 0.32);
		float dx = abs((UV.x - 0.5) * 2.0 - sway);
		float w_env = mix(0.24, 0.80, pow(h, 0.68));
		float ribbon = (1.0 - smoothstep(w_env * 0.08, w_env, dx)) * smoothstep(0.02, 0.22, h) * (1.0 - smoothstep(0.55, 0.98, h));
		float silky = smoothstep(0.16, 0.86, f1.a * 0.65 + f1.r * 0.35);
		float fade_w = smoothstep(0.0, 0.16, progress) * pow(1.0 - smoothstep(0.50, 1.0, progress), 1.3);
		float a_w = clamp(ribbon * silky * fade_w * max_opacity * depth_fade, 0.0, max_opacity);
		if (a_w < 0.008) {
			discard;
		}
		float top_l = clamp(0.35 + h * 0.45 + (0.5 - UV.x) * 0.35, 0.0, 1.0);
		vec3 w_col = mix(smoke_dark, smoke_lit, top_l);
		if (use_6way_light) {
			vec2 gi_uv_w = clamp(v_origin_xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
			vec3 gi_w_c = texture(gi_tex, gi_uv_w).rgb * 2.0;
			w_col += max(smoke_lit, vec3(0.14)) * (gi_w_c * gi_smoke_strength * (1.0 - h * 0.72) * 0.55 + smoke_amb_col * 0.22);
		}
		ALBEDO = w_col;
		ALPHA = a_w;
	} else {
		// MODE 0 & 1: Smooth Frame-Blended 3-Channel Raytraced Mantaflow Volumetric Smoke / Shock-Dust!
		vec2 luv = vec2(mix(UV.x, 1.0 - UV.x, flip_x), UV.y);

		// Non-linear playback curve: snappy explosive bloom early, lingering graceful drift late!
		float p_curve = pow(clamp(progress, 0.0, 0.999), 0.82);
		float total_f = max(1.0, grid_n * grid_n);
		float f_pos = p_curve * (total_f - 1.0);
		float f0 = floor(f_pos);
		float f1 = min(total_f - 1.0, f0 + 1.0);
		float f_frac = fract(f_pos);

		vec2 uv0 = sheet_frame_uv(luv, f0, grid_n);
		vec2 uv1 = sheet_frame_uv(luv, f1, grid_n);
		vec4 s0 = texture(smoke_sheet, uv0);
		vec4 s1 = texture(smoke_sheet, uv1);
		vec4 s = mix(s0, s1, f_frac);

		// Soft outer envelope guard + smooth birth/fade envelope
		float fade_in = smoothstep(0.0, 0.06, progress);
		float fade_out = 1.0 - smoothstep(0.76, 1.0, progress);
		float alpha = clamp(s.a * max_opacity * fade_in * fade_out * depth_fade, 0.0, max_opacity);
		if (alpha < 0.008) {
			discard;
		}

		float density = clamp(s.a, 0.0, 1.0);
		float h_up = clamp(1.0 - luv.y, 0.0, 1.0);
		float is_plume = 1.0 - step(0.5, smoke_mode);
		float dens_gate = smoothstep(0.42, 0.86, density);
		float height_gate = 1.0 - smoothstep(0.18, 0.56, h_up);
		float radial_dist = length((luv - vec2(0.5, 0.62)) * vec2(1.48, 1.12));
		float radial_gate = 1.0 - smoothstep(0.18, 0.58, radial_dist);
		// Gate ember glow strictly to the dense inner/bottom core so wispy outer rims stay charcoal-soot with no pale-peach halo.
		float core_gate = dens_gate * height_gate * radial_gate;
		float rim_soot = mix(1.0, mix(0.22, 1.0, smoothstep(0.22, 0.72, density)), is_plume);

		vec3 col;
		if (use_6way_light) {
			vec3 lp = mix(texture(light_pos_tex, uv0).rgb, texture(light_pos_tex, uv1).rgb, f_frac);
			vec3 ln = mix(texture(light_neg_tex, uv0).rgb, texture(light_neg_tex, uv1).rgb, f_frac);
			// Mirror +X/-X lightmap channels when billboard UV is horizontally flipped
			float lpr = mix(lp.r, ln.r, flip_x);
			float lnr = mix(ln.r, lp.r, flip_x);
			lp.r = lpr;
			ln.r = lnr;

			vec3 bx = normalize(v_bb_x);
			vec3 by = normalize(v_bb_y);
			vec3 bz = normalize(v_bb_z);
			float k_len = length(smoke_key_dir);
			vec3 k_dir_w = k_len > 0.001 ? smoke_key_dir / k_len : vec3(-0.42, 0.78, -0.46);
			vec3 k_bb = vec3(dot(k_dir_w, bx), dot(k_dir_w, by), dot(k_dir_w, bz));
			float key_w = eval_6way(k_bb, lp, ln);
			float avg_l = dot(lp + ln, vec3(1.0 / 6.0));
			float rim_back = ln.b * 0.28 + lp.b * 0.14;

			vec2 gi_uv = clamp(mix(v_origin_xz, v_world_pos.xz, 0.55) / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
			vec3 gi_c = texture(gi_tex, gi_uv).rgb * 2.0;
			vec3 down_bb = vec3(-bx.y, -by.y, -bz.y);
			vec3 gi_dir_w = normalize(vec3(v_gi_grad.x * 1.15, -0.74, v_gi_grad.y * 1.15));
			vec3 gi_dir_bb = vec3(dot(gi_dir_w, bx), dot(gi_dir_w, by), dot(gi_dir_w, bz));
			float gi_w = mix(eval_6way(down_bb, lp, ln), eval_6way(gi_dir_bb, lp, ln), v_gi_grad.z) * 0.85 + avg_l * 0.22;

			vec3 base_col = max(smoke_lit, vec3(0.022)) * mix(1.0, 0.44, is_plume);
			vec3 direct = smoke_key_col * (key_w * mix(1.95, 1.40, is_plume) + rim_back * 0.24 * rim_soot);
			vec3 bounce = gi_c * gi_smoke_strength * gi_w * mix(1.85, 1.10, is_plume) * rim_soot;
			// Note: smoke_amb_col is source_color (sRGB->linear ~0.035 default), keep wrap low for dark charcoal-soot plumes
			vec3 amb_floor = mix(vec3(0.04, 0.048, 0.065), vec3(0.015, 0.016, 0.020), is_plume);
			vec3 amb = (smoke_amb_col * mix(2.8, 1.45, is_plume) + amb_floor) * mix(0.45, 1.05, avg_l);
			col = smoke_dark * (0.45 + 0.55 * avg_l) + base_col * (direct + bounce + amb);

			// Preserve warm internal blast-hearth flash strictly inside the dense lower core on early frames
			float fire_t = pow(1.0 - smoothstep(0.0, 0.24, progress), 2.1) * ember_heat;
			float ember_luma = ln.g * 1.05 + ln.b * 0.14 * dens_gate;
			vec3 core_ember = mix(ember_col, ember_col * vec3(1.0, 0.46, 0.22), is_plume * (1.0 - core_gate * 0.35));
			col += core_ember * min(ember_luma * core_gate * fire_t, 1.05);
		} else {
			// Decode linear 3-channel raytraced volumetric irradiance (encoded with pow 0.72 in Cycles!)
			// Also smoothly supports neutral warm-grey albedo sheets (e.g. vfx_shock_dust_6x6.png) if use_6way_light is off!
			vec3 L = pow(clamp(s.rgb, 0.0, 1.0), vec3(1.38));
			float l_chroma = max(L.r, max(L.g, L.b)) - min(L.r, min(L.g, L.b));
			float is_neutral = 1.0 - smoothstep(0.06, 0.22, l_chroma);
			float n_scale = mix(1.0, 0.54, is_neutral);
			// If horizontally mirrored, blend R/B slightly so upper-left cathedral key stays consistent!
			float key_moon = mix(L.r, L.b * 0.85 + L.r * 0.35, flip_x * 0.65) * n_scale;
			float rim_fill = mix(L.b, L.r * 0.85 + L.b * 0.35, flip_x * 0.65) * n_scale;
			float bottom_up = L.g * n_scale;

			// Physically relit dark-fantasy volumetric smoke (deep charcoal-soot shadows + sculpted billows)
			float occ = clamp(key_moon * 0.55 + rim_fill * 0.35 + bottom_up * 0.20, 0.0, 1.0);
			col = smoke_dark * (0.45 + 0.55 * occ);
			vec3 lit_fb = smoke_lit * mix(1.0, 0.68, is_plume);
			col += lit_fb * (key_moon * 1.40 + rim_fill * 0.44 * rim_soot + bottom_up * 0.18 * rim_soot);

			// Warm internal blast-hearth light strictly in dense lower core while fireball burns (progress < 0.24)
			float fire_t = pow(1.0 - smoothstep(0.0, 0.24, progress), 2.1) * ember_heat;
			vec3 core_ember_fb = mix(ember_col, ember_col * vec3(1.0, 0.46, 0.22), is_plume * (1.0 - core_gate * 0.35));
			col += core_ember_fb * min((bottom_up * 1.15 + key_moon * 0.10 * dens_gate) * core_gate * fire_t, 1.05);
		}

		ALBEDO = col;
		ALPHA = alpha;
	}
}
