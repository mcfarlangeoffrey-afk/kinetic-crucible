shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded, fog_disabled;

// Kinetic Crucible — Campaign 4 Submerged Chasm Omen Shader
// Drives FoundryChasmOmenMI (abyss_colossus_ribs.glb half-submerged at slag_y).
// Strictly opaque early-Z, zero cutout, zero screen-copy taps, zero trig-free noise loops.

uniform float awakening_01 : hint_range(0.0, 1.0) = 0.0;
uniform float act_heat : hint_range(0.0, 1.0) = 0.0;
uniform float slag_y = -18.5;
uniform vec3 ember_col : source_color = vec3(1.0, 0.28, 0.04);
uniform vec3 haze_col : source_color = vec3(0.085, 0.078, 0.082);

varying vec3 v_world_pos;
varying vec3 v_world_nrm;
varying vec3 v_local_pos;
varying vec3 v_local_nrm;
varying vec3 v_vcol;

void vertex() {
	v_local_pos = VERTEX;
	v_local_nrm = NORMAL;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_vcol = COLOR.rgb;
}

void fragment() {
	vec3 wn = normalize(v_world_nrm);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float ao = mix(0.32, 1.0, clamp(v_vcol.r, 0.0, 1.0));
	float curv = clamp(v_vcol.g, 0.0, 1.0);
	float dust = clamp(v_vcol.b, 0.0, 1.0);

	// Awakening intensity combines overlook pause reveal with Foundry act heat
	float wake = clamp(max(awakening_01, act_heat * 0.72) + awakening_01 * act_heat * 0.28, 0.0, 1.0);
	float pulse = 0.5 + 0.5 * sin(TIME * (0.72 + act_heat * 0.48) - v_world_pos.y * 0.28);
	float breath = 0.5 + 0.5 * sin(TIME * 0.34 + 1.1);

	// Height relative to molten slag river line
	float h_above = v_world_pos.y - slag_y;
	float emerg_t = smoothstep(-2.4, 2.8, h_above);

	// Obsidian ribbed mass: deep charcoal iron with subtle slate dust & ridge highlight
	vec3 obsidian = vec3(0.028, 0.027, 0.033);
	float ridge = smoothstep(0.50, 0.80, curv);
	vec3 base_alb = mix(obsidian, vec3(0.072, 0.068, 0.078), ridge * 0.62 + dust * 0.24) * ao;

	// Subtle cool upper-cavern rake + SFU-free cubic grazing rim tinted by base_alb
	float up_face = clamp(wn.y * 0.55 + 0.45, 0.14, 1.0);
	float graze = 1.0 - clamp(abs(dot(wn, view_dir)), 0.0, 1.0);
	float g3 = graze * graze * graze;
	vec3 cool_rake = base_alb * (0.48 + 0.68 * up_face);
	vec3 rim_cool = base_alb * vec3(0.62, 0.76, 1.04) * g3 * 0.55;

	// Slag under-glow kissing lower downward-facing obsidian ribs
	float under_band = 1.0 - smoothstep(-0.6, 5.8, h_above);
	float down_face = clamp(-wn.y * 0.65 + 0.48, 0.12, 1.0);
	vec3 under_glow = base_alb * ember_col * under_band * down_face * (0.85 + 0.55 * wake + 0.25 * pulse) * 3.8;

	// Rib-cleft ember veins emerging from deep AO recesses as awakening/heat rises
	float cleft = (1.0 - smoothstep(0.32, 0.68, v_vcol.r)) * (0.45 + 0.55 * smoothstep(0.05, 0.85, 1.0 - curv));
	float rib_wave = 0.5 + 0.5 * sin(v_local_pos.y * 2.15 + v_local_pos.x * 0.45 - TIME * (0.45 + act_heat * 0.35));
	float cleft_mask = cleft * smoothstep(0.18, 0.88, rib_wave) * emerg_t;

	// Faint twin recessed visor-slit ember eyes oriented across the upper front rib vault
	float ax = abs(v_local_pos.x);
	float eye_x = smoothstep(0.45, 1.35, ax) * (1.0 - smoothstep(2.05, 3.05, ax));
	float eye_y = smoothstep(1.2, 2.3, v_local_pos.y) * (1.0 - smoothstep(2.8, 3.7, v_local_pos.y));
	float eye_front = smoothstep(0.15, 0.75, abs(normalize(v_local_nrm).z));
	float slit_slant = 1.0 - smoothstep(0.18, 0.56, abs((v_local_pos.y - 2.35) + (ax - 1.55) * 0.42));
	float visor_mask = eye_x * eye_y * eye_front * slit_slant;

	// Low-frequency drifting slag haze bands (simple trig waves, no heavy noise loops)
	float w1 = sin(v_world_pos.x * 0.14 + TIME * 0.26 + sin(v_world_pos.y * 0.21) * 1.4);
	float w2 = cos(v_world_pos.z * 0.11 - TIME * 0.19 + v_world_pos.y * 0.33);
	float haze_band = smoothstep(-0.35, 0.85, 0.55 * w1 + 0.45 * w2);
	float low_veil = (1.0 - smoothstep(-1.4, 4.6, h_above)) * (0.34 + 0.52 * haze_band);
	float drift_veil = smoothstep(0.35, 0.95, haze_band) * (0.14 + 0.18 * (1.0 - emerg_t));
	float total_haze = clamp(max(low_veil, drift_veil) * (1.0 - visor_mask * 0.55), 0.0, 0.88);

	// Ember emission strictly modulated by awakening_01 & act_heat, calm at idle
	float ember_strength = (0.14 + 0.58 * wake + 0.28 * act_heat) * (0.76 + 0.24 * pulse);
	float visor_strength = (0.08 + 0.82 * wake + 0.35 * act_heat) * (0.70 + 0.30 * breath);
	vec3 cleft_glow = ember_col * cleft_mask * ember_strength * 0.92;
	vec3 visor_glow = mix(ember_col, vec3(1.0, 0.46, 0.12), 0.35) * visor_mask * visor_strength * 1.15;

	vec3 col = cool_rake + rim_cool + under_glow + cleft_glow + visor_glow;
	// Submerge smoothly into obsidian slag haze below slag_y and behind drifting bands
	col = mix(col, haze_col, total_haze);
	float sub_fade = 1.0 - smoothstep(-3.8, -0.4, h_above);
	col = mix(col, haze_col * 0.88 + ember_col * 0.06, sub_fade * 0.86);

	// Hard ceiling <= 1.35 (strictly clamped against white blowout under AgX)
	ALBEDO = min(col, vec3(1.35, 0.58, 0.18));
}
