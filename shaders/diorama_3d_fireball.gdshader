shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded, fog_disabled;

// Kinetic Crucible v2.1 — AAA Fast-Eroding 3D Pyroclastic Plasma Fireball Shader (Pass 3)
// Strictly handles the violent hot detonation eruption (0.00s..0.38s) and tears apart cleanly into
// ragged luminous curl wisps as it hands off to translucent atmospheric smoke — ZERO opaque clay balls
// and ZERO dark cartoon rim outlines!

uniform sampler2D fluid_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float seed_val : hint_range(0.0, 100.0) = 1.0;
uniform float hdr_energy : hint_range(0.5, 4.5) = 1.85;
uniform float disp_strength : hint_range(0.0, 0.65) = 0.36;
uniform float soft_depth : hint_range(0.05, 1.5) = 0.38;
uniform vec3 plasma_tint : source_color = vec3(1.0, 0.94, 0.84);
uniform vec3 smoke_tint : source_color = vec3(0.042, 0.044, 0.054);

varying vec3 v_obj_pos;
varying vec3 v_world_n;
varying float v_disp;

float linearize_depth(float raw_d, vec2 suv, mat4 inv_proj) {
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -(vp.z / max(abs(vp.w), 0.0001));
}

vec4 sample_triplanar_fluid(vec3 p, vec3 n, float scale, vec2 scroll) {
	vec3 w = abs(n);
	w = pow(w, vec3(3.0));
	w /= max(0.0001, w.x + w.y + w.z);
	vec4 cx = texture(fluid_tex, p.zy * scale + scroll);
	vec4 cy = texture(fluid_tex, p.xz * scale + scroll * vec2(0.8, 1.1));
	vec4 cz = texture(fluid_tex, p.xy * scale + scroll * vec2(-0.9, 1.0));
	return cx * w.x + cy * w.y + cz * w.z;
}

void vertex() {
	vec3 n = normalize(NORMAL);
	vec3 p = VERTEX;
	float t = progress * 1.9 + seed_val * 0.37;
	float b1 = sin(p.x * 4.4 + t * 3.0 + seed_val) * cos(p.y * 4.2 - t * 2.4) * sin(p.z * 4.5 + t * 2.2);
	float b2 = sin((p.x + p.z) * 7.6 - t * 4.4 + seed_val * 1.7) * cos((p.y - p.x) * 7.0 + t * 3.5);
	float billow = abs(b1) * 0.65 + abs(b2) * 0.35;
	float disp = (billow - 0.30) * disp_strength * (0.45 + progress * 0.85);
	VERTEX += n * disp;
	v_obj_pos = VERTEX;
	v_world_n = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	v_disp = clamp(billow, 0.0, 1.0);
}

void fragment() {
	vec3 n_obj = normalize(v_obj_pos);
	vec3 n_view = normalize(NORMAL);
	float ndv = clamp(dot(n_view, normalize(VIEW)), 0.0, 1.0);

	vec2 scroll1 = vec2(seed_val * 0.13 + progress * 0.24, -progress * 0.78);
	vec2 scroll2 = vec2(-seed_val * 0.21 - progress * 0.28, -progress * 1.18);
	vec4 f1 = sample_triplanar_fluid(v_obj_pos, n_obj, 0.62, scroll1);
	vec4 f2 = sample_triplanar_fluid(v_obj_pos + vec3(f1.r - 0.5, f1.g - 0.5, f1.a - 0.5) * 0.44, n_obj, 1.12, scroll2);

	float curl_body = f1.r * 0.56 + f2.r * 0.44;
	float magma_veins = f1.b * 0.64 + f2.b * 0.36;
	float erode_n = f1.a * 0.54 + f2.a * 0.46;

	float frag_lin = -VERTEX.z;
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float scene_lin = linearize_depth(raw_d, SCREEN_UV, INV_PROJECTION_MATRIX);
	float depth_diff = max(0.0, scene_lin - frag_lin);
	float depth_fade = smoothstep(0.0, soft_depth, depth_diff);

	// Silky Fresnel feathering (pow(ndv, 1.75)) + early ragged curl erosion -> ZERO solid clay-ball edge or ink rim!
	float fres_soft = pow(clamp(ndv * 1.12 + (erode_n - 0.48) * 0.46, 0.0, 1.0), 1.65);
	float dissolve_t = smoothstep(0.24, 0.96, progress);
	float cloud_mask = smoothstep(dissolve_t * 0.92, dissolve_t * 0.92 + 0.28, erode_n * 0.58 + magma_veins * 0.52);
	float alpha = clamp(fres_soft * cloud_mask * depth_fade * (1.0 - smoothstep(0.68, 1.0, progress)) * 0.92, 0.0, 0.92);
	if (alpha < 0.015) {
		discard;
	}

	// Keep the rapid fireball strictly blazing incandescent plasma + crisp obsidian-crimson internal turbulence (ZERO flat cream blowout!)
	float cooling = smoothstep(0.08, 0.86, progress);
	float crevice = clamp((1.0 - v_disp * 0.85) * 0.44 + pow(magma_veins, 1.32) * 0.86, 0.0, 1.0);
	float heat_val = clamp((0.46 - cooling * 0.62) + crevice * (0.92 - cooling * 0.28), 0.0, 1.0);
	float fire_mask = smoothstep(0.22, 0.58, heat_val);

	// Cool obsidian-charcoal soot accent only (never muddy terracotta brown!)
	vec3 moon_dir = normalize(vec3(0.42, 0.84, 0.34));
	float moon_lit = clamp(dot(v_world_n, moon_dir) * 0.5 + 0.5, 0.0, 1.0);
	vec3 soot_col = mix(smoke_tint * 0.42, smoke_tint * vec3(1.4, 1.5, 1.8), moon_lit * curl_body);

	// Rich AgX-calibrated molten crimson -> scarlet -> orange -> razor solar-gold filaments (no pale butter clipping!)
	vec3 c_crimson = vec3(0.46, 0.014, 0.001);
	vec3 c_orange  = vec3(1.52, 0.24, 0.008);
	vec3 c_amber   = vec3(2.15, 0.82, 0.056);
	vec3 c_gold    = vec3(2.85, 1.88, 0.52);

	vec3 fire_col = mix(c_crimson, c_orange, smoothstep(0.24, 0.56, heat_val));
	fire_col = mix(fire_col, c_amber, smoothstep(0.56, 0.82, heat_val));
	fire_col = mix(fire_col, c_gold, smoothstep(0.84, 0.99, heat_val));
	fire_col *= plasma_tint * (hdr_energy / 1.85);

	ALBEDO = mix(soot_col, fire_col, fire_mask);
	ALPHA = alpha;
}
