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
uniform vec3 smoke_lit : source_color = vec3(0.32, 0.33, 0.37);
uniform vec3 ember_col : source_color = vec3(1.65, 0.56, 0.09);

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

vec4 sample_sheet_frame(vec2 local_uv, float frame_idx, float gn) {
	float col_i = mod(frame_idx, gn);
	float row_i = floor(frame_idx / gn);
	// Slight inset avoids mip bleed across flipbook tile boundaries!
	vec2 pad_uv = clamp(local_uv, vec2(0.004), vec2(0.996));
	vec2 uv = (vec2(col_i, row_i) + pad_uv) / gn;
	return texture(smoke_sheet, uv);
}

void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);

	if (smoke_mode > 1.5) {
		// Mode 2: Upright cylindrical Y-billboard for silky lingering smoldering crater wisps!
		vec3 w_origin = MODEL_MATRIX[3].xyz;
		vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
		vec3 to_cam = cam_pos - w_origin;
		vec3 fwd_h = normalize(vec3(to_cam.x, 0.0, to_cam.z) + vec3(0.0, 0.0, 0.0001));
		vec3 right_h = normalize(cross(vec3(0.0, 1.0, 0.0), fwd_h));
		vec3 up_tilted = normalize(mix(vec3(0.0, 1.0, 0.0), normalize(to_cam), 0.28));
		vec3 fwd_tilted = normalize(cross(right_h, up_tilted));
		float h_v = clamp(1.0 - UV.y, 0.0, 1.0);
		VERTEX.x += sin(TIME * 1.25 + seed_val * 3.1 + h_v * 3.2) * 0.22 * h_v;
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(right_h * sx, 0.0),
			vec4(up_tilted * sy, 0.0),
			vec4(fwd_tilted * sz, 0.0),
			vec4(w_origin, 1.0)
		);
	} else {
		// Mode 0 & 1: Camera-aligned billboard matching our exact 39.5-deg Mantaflow Cycles camera angle!
		// Keeps simulated floor horizontal and upper-left moonlight direction 100% locked to the diorama!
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
		ALBEDO = mix(smoke_dark, smoke_lit, top_l);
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

		vec4 s0 = sample_sheet_frame(luv, f0, grid_n);
		vec4 s1 = sample_sheet_frame(luv, f1, grid_n);
		vec4 s = mix(s0, s1, f_frac);

		// Soft outer envelope guard + smooth birth/fade envelope
		float fade_in = smoothstep(0.0, 0.06, progress);
		float fade_out = 1.0 - smoothstep(0.76, 1.0, progress);
		float alpha = clamp(s.a * max_opacity * fade_in * fade_out * depth_fade, 0.0, max_opacity);
		if (alpha < 0.008) {
			discard;
		}

		// Decode linear 3-channel raytraced volumetric irradiance (encoded with pow 0.72 in Cycles!)
		vec3 L = pow(clamp(s.rgb, 0.0, 1.0), vec3(1.38));
		// If horizontally mirrored, blend R/B slightly so upper-left cathedral key stays consistent!
		float key_moon = mix(L.r, L.b * 0.85 + L.r * 0.35, flip_x * 0.65);
		float rim_fill = mix(L.b, L.r * 0.85 + L.b * 0.35, flip_x * 0.65);
		float bottom_up = L.g;

		// Physically relit dark-fantasy volumetric smoke (deep velvety shadows + creamy moonlit billows!)
		float occ = clamp(key_moon * 0.55 + rim_fill * 0.35 + bottom_up * 0.20, 0.0, 1.0);
		vec3 col = smoke_dark * (0.45 + 0.55 * occ);
		col += smoke_lit * (key_moon * 1.48 + rim_fill * 0.58 + bottom_up * 0.22);

		// Warm internal blast-hearth light ONLY while fireball is actively burning (progress < 0.24 -> ZERO red mist later!)
		float fire_t = pow(1.0 - smoothstep(0.0, 0.24, progress), 2.1) * ember_heat;
		col += ember_col * (bottom_up * 1.35 + key_moon * 0.18) * fire_t;

		ALBEDO = col;
		ALPHA = alpha;
	}
}
