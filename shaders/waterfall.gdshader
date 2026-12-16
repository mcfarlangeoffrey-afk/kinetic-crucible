shader_type canvas_item;

// AAA Seamless Wide Gravity-Accelerated Waterfall & Viscous Oil-Fall Shader (OpenGL 3.3)
// - side_connect (x=left, y=right) merges adjacent cliff pours into ONE sweeping continuous curtain!
// - Soft-shoulder light() prevents plunge foam from blowing out into bright white headlight blobs!

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform int liquid_mode = 0;
uniform float speed = 2.6;
uniform float seed_offset = 0.0;
uniform float flow_strength : hint_range(0.0, 1.2) = 1.0;
uniform vec2 side_connect = vec2(0.0, 0.0); // x=connected left, y=connected right
uniform float electrified : hint_range(0.0, 1.0) = 0.0;
uniform float ignited : hint_range(0.0, 1.0) = 0.0;

varying vec2 world_pos;
varying vec4 v_modulate;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	v_modulate = COLOR;
}

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float voronoi_streak(vec2 p, float anim_t) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 nb = vec2(float(x), float(y));
			vec2 rnd = hash22(i + nb);
			vec2 pt = nb + 0.5 + 0.40 * sin(anim_t + 6.28318 * rnd) - f;
			float d = dot(pt, pt);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return sqrt(f2) - sqrt(f1);
}

void fragment() {
	vec2 uv = UV;
	float eff_speed = (liquid_mode == 0) ? speed : (speed * 0.58);
	// Pure world-space horizontal coordinate so adjacent merged waterfalls share unbroken continuous streaks!
	float wx = world_pos.x * 0.032;
	float t = TIME * eff_speed;

	// Parabolic gravity acceleration: cohesive roll over top cliff lip -> fast stretched ribbons below!
	float y_accel = pow(max(0.0001, uv.y), 1.36);

	// Independent left/right edge masking: connected sides fill 100% seamlessly to edge; exposed sides taper organically!
	float edge_wobble = (noise2d(vec2(uv.y * 4.8 - t * 1.3, wx * 2.0)) - 0.5) * 0.08;
	float exposed_margin = mix(0.32, 0.08, clamp(flow_strength, 0.0, 1.0)) + edge_wobble;
	float left_m = (side_connect.x > 0.5) ? 1.0 : smoothstep(max(0.01, exposed_margin), max(0.06, exposed_margin + 0.16), uv.x);
	float right_m = (side_connect.y > 0.5) ? 1.0 : (1.0 - smoothstep(min(0.94, 1.0 - exposed_margin - 0.16), min(0.99, 1.0 - exposed_margin), uv.x));
	float edge_x = left_m * right_m;
	// Organic world-space noise wobble along top cliff roll-over lip & bottom plunge apron (zero straight quad edges!)
	float lip_wob = (noise2d(vec2(wx * 7.2, t * 0.95)) - 0.5) * 0.11;
	float bot_wob = (noise2d(vec2(wx * 6.2 + 4.3, -t * 1.45)) - 0.5) * 0.16;
	float edge_y = smoothstep(0.0, 0.16, uv.y + lip_wob) * (1.0 - smoothstep(0.76, 0.99, uv.y + bot_wob));
	float silhouette = edge_x * edge_y;
	if (silhouette < 0.005) {
		discard;
	}

	float top_lip = (1.0 - smoothstep(0.03, 0.22, uv.y));
	float bot_plunge = smoothstep(0.68, 0.94, uv.y);

	if (liquid_mode == 0) {
		// === AAA SEAMLESS WIDE REFRACTIVE WATERFALL ===
		float s1 = noise2d(vec2(wx * 5.8, y_accel * 3.0 - t * 1.55));
		float s2 = noise2d(vec2(wx * 11.4 + 3.1, y_accel * 5.2 - t * 2.40));
		float s3 = noise2d(vec2(wx * 19.0 - 2.4, y_accel * 7.2 - t * 3.20));
		float streaks = smoothstep(0.26, 0.88, s1 * 0.52 + s2 * 0.33 + s3 * 0.15);

		// Behind-curtain screen-space cliff refraction
		vec2 ref_off = vec2((s2 - 0.5) * 0.0042, (s1 - 0.3) * 0.0060) * silhouette;
		vec3 cliff_behind = texture(screen_tex, clamp(SCREEN_UV + ref_off, vec2(0.002), vec2(0.998))).rgb;

		vec3 water_deep = vec3(0.04, 0.26, 0.44);
		vec3 water_mid = vec3(0.18, 0.56, 0.76);
		vec3 foam_soft = vec3(0.76, 0.92, 0.98);

		vec3 sheet = mix(cliff_behind * vec3(0.54, 0.76, 0.90), mix(water_deep, water_mid, streaks), 0.62);
		float lip_spec = top_lip * smoothstep(0.38, 0.88, s2 + 0.24);
		float lacy_foam = pow(max(0.0001, streaks), 2.8) * 0.52;
		float plunge_foam = bot_plunge * (0.38 + s1 * 0.42);
		vec3 col = mix(sheet, foam_soft, clamp(lip_spec * 0.52 + lacy_foam + plunge_foam * 0.58, 0.0, 0.85));

		// LIVE ELECTRIFIED WATERFALL MODE: Vertical cyan-white HDR plasma veins racing down the curtain!
		if (electrified > 0.01) {
			float bolt_d = voronoi_streak(vec2(wx * 3.8 + sin(uv.y * 10.0 - TIME * 18.0) * 0.22, uv.y * 4.5 - TIME * 8.5), TIME * 12.0);
			float bolt_core = 1.0 - smoothstep(0.0, 0.10, bolt_d);
			float bolt_glow = 1.0 - smoothstep(0.04, 0.32, bolt_d);
			float strobe = 0.74 + 0.26 * sin(TIME * 44.0 + seed_offset * 4.0);
			col += (vec3(0.24, 0.72, 1.0) * bolt_glow * 0.92 + vec3(0.88, 0.98, 1.0) * bolt_core * 1.90) * electrified * strobe;
		}

		float alpha = silhouette * clamp(0.56 + streaks * 0.30 + plunge_foam * 0.22 + electrified * 0.20, 0.0, 0.92) * clamp(0.42 + flow_strength * 0.58, 0.0, 1.0) * v_modulate.a;
		COLOR = vec4(col * v_modulate.rgb, alpha);

	} else {
		// === AAA HEAVY VISCOUS IRIDESCENT OIL-FALL ===
		float rope1 = noise2d(vec2(wx * 4.6, y_accel * 2.4 - t * 1.15));
		float rope2 = noise2d(vec2(wx * 8.4 + 2.3, y_accel * 4.2 - t * 1.65));
		float glob = smoothstep(0.52, 0.86, noise2d(vec2(wx * 5.2 + sin(y_accel * 5.0) * 0.32, y_accel * 3.8 - t * 1.85)));
		float ridge = clamp(rope1 * 0.55 + rope2 * 0.45 + glob * 0.24, 0.0, 1.0);

		float film = ridge * 1.25 + uv.y * 0.65 - t * 0.18;
		vec3 spectrum = 0.5 + 0.5 * cos(6.28318 * (film + vec3(0.06, 0.36, 0.70)));
		vec3 irid = spectrum * vec3(0.68, 0.84, 1.02);

		float spec = pow(max(0.0001, smoothstep(0.44, 0.94, ridge)), 3.2);
		float lip_gloss = top_lip * (0.42 + 0.52 * rope2);
		vec3 oil_pitch = vec3(0.022, 0.018, 0.034);
		vec3 col = mix(oil_pitch, irid * 0.68, smoothstep(0.46, 0.86, ridge) * 0.54 + lip_gloss * 0.28);
		col += mix(vec3(0.80, 0.88, 1.0), irid + vec3(0.18), 0.5) * (spec * 0.72 + lip_gloss * 0.30);

		if (ignited > 0.01) {
			float f_noise = noise2d(vec2(wx * 5.5 + sin(uv.y * 9.0 + TIME * 6.0) * 0.32, uv.y * 4.5 - TIME * 4.2));
			float f_cell = 1.0 - smoothstep(0.0, 0.22, voronoi_streak(vec2(wx * 3.6, uv.y * 4.0 - TIME * 4.8), TIME * 5.0));
			float heat = clamp((0.45 + f_noise * 0.55 + f_cell * 0.35) * ignited, 0.0, 1.0);
			vec3 fire_c = mix(vec3(0.68, 0.08, 0.01), vec3(1.0, 0.44, 0.04), smoothstep(0.15, 0.55, heat));
			fire_c = mix(fire_c, vec3(1.0, 0.92, 0.60) * 1.40, smoothstep(0.58, 0.92, heat));
			col = mix(col, fire_c, clamp(heat * 0.94, 0.0, 1.0));
		}

		float thick_edge = smoothstep(0.08, 0.38, silhouette);
		float alpha = thick_edge * clamp(0.76 + ridge * 0.22 + ignited * 0.16, 0.0, 0.96) * clamp(0.46 + flow_strength * 0.54, 0.0, 1.0) * v_modulate.a;
		COLOR = vec4(col * v_modulate.rgb, alpha);
	}
}

void light() {
	// Soft-shoulder lighting so torches warm waterfall spray gracefully without turning foam into white searchlights!
	float e = (LIGHT_ENERGY * 0.42) / (1.0 + LIGHT_ENERGY * 0.68);
	LIGHT = vec4(LIGHT_COLOR.rgb * COLOR.rgb * e * 0.78, LIGHT_COLOR.a);
}
