shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible v2.1 — AAA Vulkan 1.3 Forward+ Curl-Advected Volumetric Fire & Backlit Smoke Shader (Pass 2)
// AgX-calibrated Dark-Fantasy Blackbody Plasma:
//  - Deep blood-crimson & fiery vermilion outer licking tongues (silky translucent layering!)
//  - Rich saturated molten foundry-orange body (ZERO butter-yellow/white AgX blowout!)
//  - Razor-sharp glowing solar-gold inner curl veins & tall elongated multi-tongue silhouettes
//  - Cylindrical Y-billboard + Linearized Reversed-Z Soft Depth Fade + Gale Thrust wind shear

uniform sampler2D fluid_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

uniform float speed : hint_range(0.2, 4.0) = 1.32;
uniform float hdr_intensity : hint_range(0.3, 3.0) = 0.90;
uniform float soft_depth : hint_range(0.02, 1.5) = 0.28;
uniform float wind_lean : hint_range(-1.5, 1.5) = 0.0;
uniform float billboard_y : hint_range(0.0, 1.0) = 1.0;
uniform float cam_tilt : hint_range(0.0, 0.6) = 0.22;
uniform float alpha_mult : hint_range(0.1, 1.5) = 0.96;
uniform float smoke_mode : hint_range(0.0, 1.0) = 0.0;
uniform float multi_tongue : hint_range(0.0, 1.0) = 1.0;
uniform float arch_clip : hint_range(0.0, 1.0) = 0.0;
uniform float bellows_boost : hint_range(0.0, 1.5) = 0.0;
uniform vec3 tint_color : source_color = vec3(1.0, 0.96, 0.90);

varying float v_seed;
varying float v_flip_x;

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

void vertex() {
	vec3 w_origin = MODEL_MATRIX[3].xyz;
	v_seed = hash13(w_origin * 1.73 + vec3(0.37, 1.19, 2.41));
	v_flip_x = step(0.5, hash13(w_origin * 3.11 + vec3(5.2, 1.7, 8.3)));

	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float sway = sin(TIME * (3.8 + v_seed * 2.0) + v_seed * 25.0 + h * 3.6) * 0.095;
	VERTEX.x += (wind_lean * 0.52 + sway * mix(0.42, 1.0, step(0.5, billboard_y))) * h * h;

	if (billboard_y > 0.5) {
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		float sz = length(MODEL_MATRIX[2].xyz);
		vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
		vec3 to_cam = cam_pos - w_origin;
		vec3 fwd_h = normalize(vec3(to_cam.x, 0.0, to_cam.z) + vec3(0.0, 0.0, 0.0001));
		vec3 right_h = normalize(cross(vec3(0.0, 1.0, 0.0), fwd_h));
		vec3 up_tilted = normalize(mix(vec3(0.0, 1.0, 0.0), normalize(to_cam), cam_tilt));
		vec3 fwd_tilted = normalize(cross(right_h, up_tilted));
		mat4 bb_model = mat4(
			vec4(right_h * sx, 0.0),
			vec4(up_tilted * sy, 0.0),
			vec4(fwd_tilted * sz, 0.0),
			vec4(w_origin, 1.0)
		);
		MODELVIEW_MATRIX = VIEW_MATRIX * bb_model;
	}
}

void fragment() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float u = mix(UV.x, 1.0 - UV.x, v_flip_x);
	float t = TIME * speed * mix(0.84, 1.18, v_seed) + v_seed * 17.3;

	float frag_lin = -VERTEX.z;
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float scene_lin = linearize_depth(raw_d, SCREEN_UV, INV_PROJECTION_MATRIX);
	float depth_diff = max(0.0, scene_lin - frag_lin);
	float depth_fade = smoothstep(0.0, soft_depth, depth_diff);

	float edge_x = 1.0 - smoothstep(0.41, 0.50, abs(UV.x - 0.5));

	if (smoke_mode > 0.5) {
		// VOLUMETRIC DIRECTIONALLY-LIT RISING SOOT & SMOKE RIBBON (smooth analytical curl normals, ZERO flat dark ovals!)
		vec2 flow_s = texture(fluid_tex, vec2(u * 0.62 + v_seed, h * 0.48 - t * 0.20)).rg - 0.5;
		vec2 suv1 = vec2(u * 0.78 + v_seed * 0.7, h * 0.58 - t * 0.28) + flow_s * (0.16 + h * 0.24);
		vec2 suv2 = vec2(u * 1.32 - v_seed * 0.5, h * 0.92 - t * 0.40) - flow_s * 0.12;
		vec4 s1 = texture(fluid_tex, suv1);
		vec4 s2 = texture(fluid_tex, suv2);
		float billow = s1.a * 0.62 + s2.r * 0.38;

		// Smooth 2-tap analytical billow slope for crisp 3D volumetric cathedral moonlight + fire-tip under-lighting!
		float bx = texture(fluid_tex, suv1 + vec2(0.032, 0.0)).a * 0.62 + texture(fluid_tex, suv2 + vec2(0.032, 0.0)).r * 0.38;
		float by = texture(fluid_tex, suv1 + vec2(0.0, -0.032)).a * 0.62 + texture(fluid_tex, suv2 + vec2(0.0, -0.032)).r * 0.38;
		vec2 slope = vec2(billow - bx, by - billow) * 4.2;

		// Undulating tapered vertical smoke ribbon rising organically out of the flame tips (never a flat round smudge!)
		float sway_s = sin(t * 1.65 + h * 3.4 + v_seed * 8.0) * 0.16 * h + flow_s.x * (0.24 + h * 0.34);
		float dx_s = abs((u - 0.5) * 2.0 - sway_s);
		float w_s = mix(0.38, 0.92, pow(h, 0.55));
		float ribbon_s = (1.0 - smoothstep(w_s * 0.10, max(0.18, w_s + (billow - 0.48) * 0.45), dx_s));
		float vert_s = smoothstep(0.02, 0.24, h) * pow(1.0 - smoothstep(0.54, 0.99, h), 1.25);

		// Beer-Lambert silky optical density
		float opt_s = ribbon_s * vert_s * smoothstep(0.18, 0.84, billow);
		float a_s = clamp((1.0 - exp(-opt_s * 1.75)) * 0.52 * alpha_mult * depth_fade * edge_x, 0.0, 0.56);
		if (a_s < 0.010) {
			discard;
		}

		// World-aligned 3D normal: cool cathedral moonlight on upper-left crests + warm amber firelight on lower undersides!
		vec2 macro_n = vec2((u - 0.5) * 0.85, (h - 0.48) * 0.55);
		vec3 n3 = normalize(vec3(slope.x + macro_n.x, slope.y + macro_n.y, 0.72));
		float moon_l = clamp(dot(n3, normalize(vec3(-0.58, 0.72, 0.38))) * 0.5 + 0.5, 0.0, 1.0);
		float under_n = clamp(-n3.y * 0.75 + 0.25, 0.0, 1.0);
		float fire_under = pow(1.0 - h, 2.0) * under_n * (0.45 + 0.55 * smoothstep(0.24, 0.82, s1.b));

		// Velvety dark charcoal crevices + subtle moonlit ash-slate crests (matches our Mantaflow explosion smoke!)
		vec3 soot_dark = vec3(0.024, 0.025, 0.032) * tint_color;
		vec3 soot_lit  = vec3(0.225, 0.232, 0.265) * tint_color;
		vec3 soot_c = mix(soot_dark, soot_lit, smoothstep(0.18, 0.86, moon_l * (0.45 + 0.55 * billow)));
		// Warm fiery amber-orange glow licking up into the lowest soot curls right above the flames
		soot_c += vec3(1.18, 0.34, 0.038) * fire_under * 0.72;

		ALBEDO = soot_c;
		ALPHA = a_s;
	} else {
		// AAA VERTICALLY-ELONGATED CURL-ADVECTED GOTHIC FLAME CURTAIN
		// Vertically stretched sampling transforms puffy blobs into tall, fierce, whipping liquid flame tongues!
		vec2 flow_uv = vec2(u * 0.95 + v_seed * 0.73, h * 0.42 - t * 0.50);
		vec2 flow = texture(fluid_tex, flow_uv).rg - 0.5;
		float curl_amp = 0.08 + pow(h, 0.88) * 0.28;

		vec2 uv_a = vec2(u * 1.42 + v_seed * 0.37, h * 0.52 - t * 0.84) + flow * curl_amp;
		vec2 uv_b = vec2(u * 2.25 - v_seed * 0.61 + 0.27, h * 0.86 - t * 1.32) + flow.yx * (curl_amp * 0.72);
		vec4 la = texture(fluid_tex, uv_a);
		vec4 lb = texture(fluid_tex, uv_b);

		float fluid_body = la.r * 0.54 + lb.r * 0.46;
		float plasma_veins = la.b * 0.64 + lb.b * 0.36;
		float erode_wisp = la.a * 0.52 + lb.a * 0.48;

		// Multi-tongue irregular flame crown (splits wide curtains into 2-4 whipping spires of varied height!)
		float sway_x = sin(t * 2.2 + h * 4.2 + v_seed * 9.0) * 0.12 * h + flow.x * (0.22 + h * 0.36);
		float dx = abs((u - 0.5) * 2.0 - sway_x);
		float tongue_wave = mix(0.0, sin((u * 3.1 + v_seed * 4.7 + flow.x * 0.85) * 3.14159) * 0.24, multi_tongue);
		float width_env = mix(0.92, 0.10, pow(h, 0.68));
		float horiz_shape = 1.0 - smoothstep(width_env * 0.12, max(0.08, width_env + (erode_wisp - 0.46) * 0.54), dx);

		// Tall ragged licking tongues + fiery detached wisps breaking loose above the tips!
		float base_soft = smoothstep(0.02, 0.22, h);
		float tip_thresh = 0.22 + tongue_wave;
		float tip_cut = 1.0 - smoothstep(tip_thresh, 0.97, h + (0.52 - erode_wisp) * 0.66 - plasma_veins * 0.16);
		float detached_lick = smoothstep(0.66, 0.92, plasma_veins * erode_wisp * 1.42) * smoothstep(0.32, 0.72, h) * (1.0 - smoothstep(0.76, 0.99, h)) * (1.0 - smoothstep(0.14, 0.74, dx));

		float arch_mask = 1.0;
		if (arch_clip > 0.01) {
			vec2 ap = vec2((UV.x - 0.5) * 2.0, max(0.0, (h - 0.44) / 0.56));
			float arch_r = length(ap);
			arch_mask = mix(1.0, 1.0 - smoothstep(0.76, 1.01, arch_r), arch_clip);
			// Gently soften lower sill attachment so flame roots emerge organically out of the coal mound
			arch_mask *= mix(1.0, smoothstep(0.0, 0.14, h), arch_clip);
		}
		float raw_flame = clamp((horiz_shape * base_soft * tip_cut * (0.42 + fluid_body * 0.96) + detached_lick * 0.74) * (1.0 + bellows_boost * 0.14), 0.0, 1.0) * arch_mask;
		float density = smoothstep(0.14, 0.88, raw_flame);
		// Silky translucent outer scarlet/crimson tendrils + rich dense molten interior!
		float alpha = clamp(pow(density, 1.05) * 0.88 * alpha_mult * depth_fade * edge_x * arch_mask, 0.0, 0.92);
		if (alpha < 0.015) {
			discard;
		}

		// AGX-CALIBRATED DARK-FANTASY BLACKBODY RAMP (deep crimson -> scarlet -> rich molten orange -> thin golden veins!)
		// Keeps 80% of the flame rich fiery crimson-orange under AgX exposure=1.24 (ZERO washed-out butter-white!)
		float pulse = 0.91 + 0.10 * sin(TIME * 10.6 + v_seed * 23.0) + 0.05 * cos(TIME * 17.8 - v_seed * 11.0);
		float core_bias = (1.0 - smoothstep(0.06, 0.64, h)) * (1.0 - smoothstep(0.0, 0.52, dx));
		float temp = clamp(density * (0.44 + core_bias * 0.30) + pow(plasma_veins, 1.45) * density * 0.46 - h * 0.26, 0.0, 1.0);
		temp = clamp(temp + bellows_boost * 0.10 * density, 0.0, 1.0);

		vec3 c_crimson = vec3(0.30, 0.006, 0.001);
		vec3 c_scarlet = vec3(0.92, 0.068, 0.002);
		vec3 c_orange  = vec3(1.68, 0.30, 0.010);
		vec3 c_amber   = vec3(2.28, 0.90, 0.070);
		vec3 c_gold    = vec3(2.85, 1.85, 0.52);

		vec3 fire_col = mix(c_crimson, c_scarlet, smoothstep(0.04, 0.28, temp));
		fire_col = mix(fire_col, c_orange, smoothstep(0.28, 0.58, temp));
		fire_col = mix(fire_col, c_amber, smoothstep(0.58, 0.84, temp));
		fire_col = mix(fire_col, c_gold, smoothstep(0.86, 0.99, temp));

		// Electric bright curl filament highlights tracing internal flame vortices
		fire_col += vec3(0.85, 0.32, 0.04) * smoothstep(0.72, 0.97, plasma_veins) * density * (1.0 - h * 0.48);

		vec3 out_col = fire_col * tint_color * hdr_intensity * pulse;
		if (arch_clip > 0.5) {
			out_col = (out_col / (vec3(1.0) + out_col * vec3(0.32, 0.42, 0.55))) * 1.48;
			out_col = min(out_col, vec3(1.62, 0.82, 0.18));
		}
		ALBEDO = out_col;
		ALPHA = alpha;
	}
}
