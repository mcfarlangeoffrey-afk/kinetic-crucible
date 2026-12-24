shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible — Chapter V-VI Heavy Iron Foundry Multi-Mode Shader (Godot 4.7 Forward+ / AgX)
// mode = 0 (FURNACE_CORE): Turbulent incandescent molten iron hearth, slag crust veins & bellows-driven blast flare
// mode = 1 (HOT_CASTING_BED): Soot-blackened foundry molding sand with branching pig-iron & armor casting trenches (cool_blend 0->1 quenches to blue-black steel!)
// mode = 2 (IRON_DECK_PLATE): Bolted soot-scuffed cast-iron diamond-tread walkway deck plates (metallic 0.72, roughness 0.48)

uniform int mode = 0; // 0 = FURNACE_CORE, 1 = HOT_CASTING_BED, 2 = IRON_DECK_PLATE
uniform float cool_blend : hint_range(0.0, 1.0) = 0.0; // 0=molten hot, 1=quenched dark obsidian steel
uniform float bellows_pulse : hint_range(0.0, 1.5) = 0.5; // rhythmic furnace blast flare
uniform float coal_hearth_mode : hint_range(0.0, 1.0) = 0.0; // 1=dark soot kiln backwall + glowing heaped coal bed (pairs with live 3D furnace flames)
uniform sampler2D furnace_flipbook_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float furnace_flipbook_weight : hint_range(0.0, 1.0) = 0.0;

// Optional world-space traveling molten slag surge wave (mode 0 only; default OFF -> zero visual change at rest!)
uniform float slag_wave_active : hint_range(0.0, 1.0) = 0.0;
uniform vec2 slag_wave_head_xz = vec2(0.0, 0.0);
uniform float slag_wave_radius = 2.6;
// Optional normalized XZ travel direction for elongated trailing wake (vec2(0.0) falls back to soft radial wake skirt)
uniform vec2 slag_wave_dir_xz = vec2(0.0, 0.0);

// Optional Fog of War / Blueprint Memory integration (defaults to white = fully lit when unbound!)
uniform sampler2D fov_tex : hint_default_white, filter_linear, repeat_disable;
uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;
uniform float fp_view : hint_range(0.0, 1.0) = 0.0;
uniform float ots_view : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D gi_tex : hint_default_black, filter_linear, repeat_disable;
uniform float gi_strength : hint_range(0.0, 2.5) = 0.0;
uniform sampler2D history_tex : hint_default_black, filter_linear, repeat_disable;
uniform float history_strength : hint_range(0.0, 1.5) = 0.0;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying vec3 v_local_norm;
varying vec4 v_flags; // st_carpet weld flags (r=has_W, g=has_E, b=has_N, a=has_S); defaults to vec4(1.0) on standard meshes

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm3(vec2 p) {
	const mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	float v = vnoise(p) * 0.54;
	p = rot * p * 2.06 + vec2(7.3, -4.1);
	v += vnoise(p) * 0.30;
	p = rot * p * 2.08 + vec2(-3.6, 9.7);
	v += vnoise(p) * 0.16;
	return v;
}

// Fast cellular Voronoi returning (f1 = nearest center distance, f2 - f1 = crisp slag-crust crack distance)
vec2 voronoi_cracks(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			o = 0.5 + 0.42 * sin(TIME * 0.65 + 6.28318 * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	float d1 = sqrt(f1);
	float d2 = sqrt(f2);
	return vec2(d1, d2 - d1);
}

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// Recessed foundry pig-iron sow-runner & armor-plate sand-casting trench SDF (negative inside trench)
float casting_trench_sdf(vec2 p, float flip_x) {
	vec2 q = vec2(p.x * flip_x, p.y);
	// Main central vertical pour gate & cross sow-runner trunk
	float d = sd_round_box(q - vec2(0.0, 0.0), vec2(0.84, 0.068), 0.022);
	d = min(d, sd_round_box(q - vec2(0.0, -0.02), vec2(0.074, 0.84), 0.022));

	// Left wing: 4 horizontal branching pig-iron ingot mold bars + narrow feeder necks
	float d_p1 = sd_round_box(q - vec2(-0.49, -0.58), vec2(0.28, 0.068), 0.022);
	float d_p2 = sd_round_box(q - vec2(-0.49, -0.30), vec2(0.28, 0.068), 0.022);
	float d_p3 = sd_round_box(q - vec2(-0.49,  0.30), vec2(0.28, 0.068), 0.022);
	float d_p4 = sd_round_box(q - vec2(-0.49,  0.58), vec2(0.28, 0.068), 0.022);
	float d_n1 = sd_round_box(q - vec2(-0.14, -0.58), vec2(0.14, 0.032), 0.012);
	float d_n2 = sd_round_box(q - vec2(-0.14, -0.30), vec2(0.14, 0.032), 0.012);
	float d_n3 = sd_round_box(q - vec2(-0.14,  0.30), vec2(0.14, 0.032), 0.012);
	float d_n4 = sd_round_box(q - vec2(-0.14,  0.58), vec2(0.14, 0.032), 0.012);
	d = min(d, min(min(d_p1, d_p2), min(d_p3, d_p4)));
	d = min(d, min(min(d_n1, d_n2), min(d_n3, d_n4)));

	// Right wing: twin recessed war-foundry armor-plate casting cavities + horizontal feed runners
	float d_arm_u = sd_round_box(q - vec2(0.49, -0.45), vec2(0.24, 0.19), 0.055);
	float d_arm_l = sd_round_box(q - vec2(0.49,  0.45), vec2(0.24, 0.19), 0.055);
	// Raised central boss island inside each armor-plate cavity (authentic embossed cuirass mold!)
	float d_boss_u = sd_round_box(q - vec2(0.49, -0.45), vec2(0.085, 0.065), 0.025);
	float d_boss_l = sd_round_box(q - vec2(0.49,  0.45), vec2(0.085, 0.065), 0.025);
	d_arm_u = max(d_arm_u, -d_boss_u);
	d_arm_l = max(d_arm_l, -d_boss_l);
	float d_rf_u = sd_round_box(q - vec2(0.16, -0.45), vec2(0.16, 0.036), 0.012);
	float d_rf_l = sd_round_box(q - vec2(0.16,  0.45), vec2(0.16, 0.036), 0.012);
	float d_rf_v = sd_round_box(q - vec2(0.49,  0.0),  vec2(0.042, 0.30), 0.014);
	d = min(d, min(min(d_arm_u, d_arm_l), min(min(d_rf_u, d_rf_l), d_rf_v)));

	return d;
}

// Raised diamond-tread cast-iron lug height at world XZ position (analytic, alias-free!)
float iron_deck_height(vec2 wp, float seam_d, float edge_d, float aa_fade) {
	vec2 plate_uv = fract(wp);
	float tread_mask = smoothstep(0.068, 0.105, seam_d) * smoothstep(0.070, 0.110, edge_d);

	// Alternating 45-deg / -45-deg raised industrial checker-plate diamond lugs (6 cells/m)
	vec2 t_grid = wp * 6.0;
	vec2 t_id = floor(t_grid);
	vec2 t_f = fract(t_grid) - 0.5;
	float parity = mod(t_id.x + t_id.y, 2.0);
	vec2 rot_f = (parity < 0.5)
		? vec2(t_f.x + t_f.y, t_f.y - t_f.x) * 0.70710678
		: vec2(t_f.x - t_f.y, t_f.y + t_f.x) * 0.70710678;
	float lug_d = length(vec2(rot_f.x * 1.18, rot_f.y * 3.15));
	float lug_h = (1.0 - smoothstep(0.22, 0.42, lug_d)) * tread_mask * aa_fade;

	// Corner rivets + midpoint seam bolts (8 per 1m plate)
	vec2 r_cor = abs(plate_uv - 0.5) - vec2(0.425);
	float d_cor = length(r_cor);
	vec2 r_mx = vec2(abs(plate_uv.x - 0.5), abs(abs(plate_uv.y - 0.5) - 0.425));
	vec2 r_my = vec2(abs(abs(plate_uv.x - 0.5) - 0.425), abs(plate_uv.y - 0.5));
	float d_riv = min(d_cor, min(length(r_mx), length(r_my)));
	float rivet_h = (1.0 - smoothstep(0.015, 0.032, d_riv)) * smoothstep(0.025, 0.045, edge_d);

	// Recessed inter-plate bevel seam groove
	float seam_groove = 1.0 - smoothstep(0.010, 0.032, seam_d);
	return lug_h * 0.48 + rivet_h * 0.85 - seam_groove * 0.55;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_local_norm = normalize(NORMAL);
	v_flags = COLOR;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	vec2 fov_uv = clamp(wp / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 alb = vec3(0.08);
	vec3 emit = vec3(0.0);
	float rough = 0.50;
	float metal = 0.0;
	float ao = 1.0;
	float spec_out = 0.50;

	if (mode == 0) {
		// ======================================================================
		// MODE 0 — FURNACE_CORE: Turbulent Bubbling Molten Iron & Blast Flare
		// ======================================================================
		float pulse = clamp(bellows_pulse, 0.0, 1.5);
		float cool = clamp(cool_blend, 0.0, 1.0);
		float seed_off = fract(sin(dot(floor(v_world_pos.xz * 0.5), vec2(12.9898, 78.233))) * 43758.5453) * 13.7;

		// Rising convection coordinates (+TIME on UV.y lifts flame tongues upward toward top of furnace arch)
		float conv_spd = 0.58 + pulse * 0.42;
		vec2 flow_uv = UV * vec2(2.75, 3.20) + vec2(seed_off, 0.0);
		vec2 warp = vec2(
			fbm3(flow_uv * 1.35 + vec2(0.0, TIME * conv_spd * 0.85)),
			fbm3(flow_uv * 1.35 + vec2(5.7, TIME * conv_spd * 1.15))
		) - 0.5;

		// Boiling magma convection cells + dark drifting volcanic slag-crust plates (organic domain warp -> zero angular polygons!)
		vec2 cell_warp = warp * 1.45 + vec2(fbm3(flow_uv * 2.8 + vec2(3.1, TIME * conv_spd)) - 0.5) * 0.55;
		vec2 cell = voronoi_cracks(flow_uv * 1.55 + cell_warp + vec2(0.0, TIME * conv_spd * 0.65));
		float crust_veins = 1.0 - smoothstep(0.015, 0.24, cell.y);
		// Multi-scale sculpted charcoal/slag crust lump mask for close-up 1P firebox depth
		vec2 coal_cells = voronoi_cracks(flow_uv * 2.35 + warp * 0.85 + vec2(0.0, TIME * conv_spd * 0.22));
		float coal_fissure = 1.0 - smoothstep(0.018, 0.16, coal_cells.y);
		float coal_grit = fbm3(UV * 7.5 + warp * 1.2 + vec2(seed_off * 0.7, TIME * conv_spd * 0.18));
		float coal_island = smoothstep(0.10, 0.28, coal_cells.y) * smoothstep(0.28, 0.74, coal_grit) * (0.52 + 0.48 * (1.0 - smoothstep(0.0, 0.45, coal_cells.x)));
		float bubble_boil = fbm3(flow_uv * 2.45 + warp * 1.75 + vec2(sin(TIME * 1.4) * 0.15, TIME * conv_spd * 1.35));
		// Rising convection flame tongues licking up the hearth mouth
		float flame_tongues = fbm3(vec2(UV.x * 5.2 + warp.x * 1.85, UV.y * 2.7 + TIME * (1.25 + pulse * 0.90)));
		float flame_lick = smoothstep(0.36, 0.86, flame_tongues) * smoothstep(0.95, 0.10, UV.y);

		// Radial tuyere air-blast heat pocket centered near the lower-middle hearth floor
		vec2 hearth_c = (UV - vec2(0.5, 0.58)) * vec2(1.85, 1.55);
		float hearth_r = length(hearth_c);
		float tuyere_core = 1.0 - smoothstep(0.14, 1.05, hearth_r - (warp.x * 0.16));
		float rim_crust = smoothstep(0.42, 0.98, hearth_r + (bubble_boil - 0.5) * 0.42);

		// Combine convection boil, incandescent crust fissures, charcoal lumps, and bellows-stoked flame surge
		float flicker = 0.91 + 0.06 * sin(TIME * 7.4 + seed_off) + 0.03 * cos(TIME * 13.1 - UV.x * 5.0);
		float raw_heat = tuyere_core * (0.44 + 0.46 * bubble_boil)
			+ crust_veins * (0.38 + 0.22 * pulse)
			+ coal_fissure * (0.34 + 0.18 * pulse)
			+ flame_lick * (0.22 + 0.30 * pulse)
			- coal_island * (0.58 - 0.16 * clamp(pulse, 0.0, 1.0))
			- rim_crust * 0.62;
		float heat = clamp(raw_heat * (0.72 + 0.34 * pulse) * flicker, 0.0, 1.0);
		heat *= (1.0 - cool * 0.92);

		// Dark porous volcanic slag crust & charcoal islands vs rich cherry-red, orange & tight amber-gold molten fissures (AgX-tuned!)
		float molten_mask = smoothstep(0.20, 0.68, heat);
		vec3 slag_crust = vec3(0.032, 0.017, 0.015) * (0.62 + 0.62 * coal_grit);
		vec3 cherry_iron = vec3(0.95, 0.062, 0.004);
		vec3 molten_orange = vec3(1.98, 0.38, 0.016);
		vec3 white_gold = vec3(2.05, 0.96, 0.17);

		vec3 hot_col = mix(cherry_iron, molten_orange, smoothstep(0.24, 0.66, heat));
		hot_col = mix(hot_col, white_gold, smoothstep(0.74, 0.99, heat));

		float hdr_boost = mix(0.84, 1.62, clamp(pulse / 1.35, 0.0, 1.0));
		alb = mix(slag_crust * 0.72, vec3(0.010, 0.004, 0.002), molten_mask);
		// Smooth rational AgX highlight shoulder preserves inner coal-to-ember tonal separation while bounding bw98 <= 0.05%
		vec3 e_raw = hot_col * molten_mask * hdr_boost * 1.12 * (1.0 - cool);
		vec3 e_soft = (e_raw / (vec3(1.0) + e_raw * vec3(0.42, 0.52, 0.65))) * 1.32;
		emit = min(e_soft, vec3(1.42, 0.58, 0.08));
		rough = mix(0.92, 0.88, molten_mask);
		metal = 0.0;
		ao = mix(0.52, 1.0, molten_mask);
		spec_out = 0.0;
		if (coal_hearth_mode > 0.01) {
			// Separate heaped 3D coal/coke bed from concave vertical refractory brick kiln backwall
			float bed_mask = smoothstep(0.18, 0.50, v_local_norm.y);
			// Weathered soot-blackened refractory firebrick courses behind real 3D furnace flames
			vec2 br_warp = (warp * 0.14) + vec2(fbm3(UV * 6.5) - 0.5, fbm3(UV * 8.2 + vec2(4.1, -2.3)) - 0.5) * 0.16;
			vec2 br_uv = (UV + br_warp * 0.28) * vec2(6.5, 10.5);
			float br_row = floor(br_uv.y);
			br_uv.x += mod(br_row, 2.0) * 0.5 + (hash21(vec2(br_row, 2.7)) - 0.5) * 0.28;
			vec2 br_id = floor(br_uv);
			vec2 br_f = fract(br_uv);
			float m_jit = (coal_grit - 0.5) * 0.08;
			float mortar_x = smoothstep(0.02, 0.11 + m_jit, br_f.x) * (1.0 - smoothstep(0.89 - m_jit, 0.98, br_f.x));
			float mortar_y = smoothstep(0.03, 0.14 + m_jit, br_f.y) * (1.0 - smoothstep(0.86 - m_jit, 0.97, br_f.y));
			float brick_mask = clamp(mortar_x * mortar_y, 0.0, 1.0);
			float br_var = hash21(br_id + vec2(3.1, 7.7));
			float br_chip = smoothstep(0.28, 0.80, fbm3(UV * 11.5 + br_id * 1.9));
			vec3 brick_dark = vec3(0.014, 0.008, 0.007);
			vec3 brick_warm = vec3(0.036, 0.018, 0.012);
			vec3 wall_alb = mix(brick_dark * 0.35, mix(brick_dark, brick_warm, 0.25 + 0.75 * br_var) * (0.48 + 0.62 * br_chip), brick_mask);
			// Soft bottom-up radiant firelight under-glow fading into heavy soot beneath the arch crown (Godot UV.y=0 top -> 1 bottom)
			float kiln_glow = smoothstep(0.18, 0.96, UV.y) * (0.36 + 0.64 * br_chip) * (0.48 + 0.44 * clamp(pulse, 0.0, 1.5)) * flicker;
			float wall_side_vig = 1.0 - smoothstep(0.32, 0.54, abs(UV.x - 0.5)) * 0.45;
			vec3 wall_emit = vec3(0.28, 0.048, 0.005) * kiln_glow * wall_side_vig * mix(0.25, 1.0, brick_mask) * (1.0 - cool);
			float wall_ao = mix(0.28, 0.66, brick_mask) * mix(0.55, 1.0, kiln_glow);

			// Matte charred black-ash coke lumps with tight recessed ember crevices in the heaped coal bed
			float lump_n = fbm3(UV * 11.0 + warp * 0.95 + vec2(seed_off * 0.5, 0.0));
			float ash_ridge = smoothstep(0.62, 0.92, lump_n) * coal_island;
			vec3 coke_alb = mix(vec3(0.016, 0.011, 0.010), vec3(0.042, 0.026, 0.020), lump_n * 0.75);
			coke_alb = mix(coke_alb, vec3(0.095, 0.088, 0.086), ash_ridge * 0.32);
			// Tighter broken glowing cracks nestled between dark craggy lumps (no wide smooth orange ribbons!)
			float tight_crack = (1.0 - smoothstep(0.010, 0.085, coal_cells.y + (lump_n - 0.5) * 0.09)) * smoothstep(0.18, 0.72, coal_grit);
			float deep_core = tuyere_core * (1.0 - smoothstep(0.18, 0.62, coal_island + lump_n * 0.38)) * 0.58;
			float ember_seam = clamp((tight_crack * 0.92 + crust_veins * 0.24 * (1.0 - coal_island) + deep_core), 0.0, 1.0);
			ember_seam *= (0.58 + 0.44 * clamp(pulse, 0.0, 1.5)) * flicker * (1.0 - cool);
			vec3 coal_em_raw = mix(cherry_iron * 0.85, molten_orange * 0.92, smoothstep(0.28, 0.76, ember_seam));
			coal_em_raw = mix(coal_em_raw, white_gold * 0.52, smoothstep(0.84, 0.99, ember_seam));
			vec3 bed_emit = min(coal_em_raw * smoothstep(0.22, 0.68, ember_seam) * 0.88, vec3(1.18, 0.36, 0.035));
			float bed_ao = mix(0.36, 0.88, ember_seam);

			vec3 ch_alb = mix(wall_alb, coke_alb, bed_mask);
			vec3 ch_emit = mix(wall_emit, bed_emit, bed_mask);
			float ch_rough = mix(0.93, 0.95, bed_mask);
			float ch_ao = mix(wall_ao, bed_ao, bed_mask);
			if (furnace_flipbook_weight > 0.01) {
				float fb_rate = 10.0 + clamp(pulse, 0.0, 1.5) * 3.0;
				float f_pos = mod(TIME * fb_rate + seed_off * 2.13, 36.0);
				float f0 = floor(f_pos);
				float f1 = mod(f0 + 1.0, 36.0);
				float f_frac = fract(f_pos);
				vec2 cell_uv = clamp(UV, vec2(0.015), vec2(0.985));
				vec2 uv0 = (vec2(mod(f0, 6.0), floor(f0 / 6.0)) + cell_uv) / 6.0;
				vec2 uv1 = (vec2(mod(f1, 6.0), floor(f1 / 6.0)) + cell_uv) / 6.0;
				vec3 fb_col = mix(texture(furnace_flipbook_tex, uv0).rgb, texture(furnace_flipbook_tex, uv1).rgb, f_frac);
				float fb_luma = dot(fb_col, vec3(0.2126, 0.7152, 0.0722));
				vec3 fb_alb = fb_col * 0.22 * (1.0 - cool * 0.65);
				vec3 fb_em_raw = fb_col * (0.85 + 0.72 * clamp(pulse, 0.0, 1.5)) * flicker * smoothstep(0.03, 0.22, fb_luma) * (1.0 - cool);
				vec3 fb_emit = min((fb_em_raw / (vec3(1.0) + fb_em_raw * vec3(0.32, 0.42, 0.55))) * 1.48, vec3(1.36, 0.54, 0.07));
				float fw = clamp(furnace_flipbook_weight, 0.0, 1.0);
				ch_alb = mix(ch_alb, fb_alb, fw);
				ch_emit = mix(ch_emit, fb_emit, fw);
				ch_rough = mix(ch_rough, 0.92, fw);
				ch_ao = mix(ch_ao, 0.85, fw);
			}
			alb = mix(alb, ch_alb, coal_hearth_mode);
			emit = mix(emit, ch_emit, coal_hearth_mode);
			rough = mix(rough, ch_rough, coal_hearth_mode);
			ao = mix(ao, ch_ao, coal_hearth_mode);
		}
		if (slag_wave_active > 0.01 && cool < 0.999) {
			float sw_r = max(slag_wave_radius, 0.25);
			vec2 to_frag = wp - slag_wave_head_xz;
			float d_wave = length(to_frag);
			float sw_front = 1.0 - smoothstep(sw_r * 0.28, sw_r, d_wave);
			float dir_len = length(slag_wave_dir_xz);
			float sw_wake = 0.0;
			if (dir_len > 0.01) {
				vec2 wd = slag_wave_dir_xz / dir_len;
				float along = dot(to_frag, wd);
				float across = length(to_frag - wd * along);
				float behind = smoothstep(sw_r * 0.25, -sw_r * 0.20, along) * (1.0 - smoothstep(sw_r * 0.65, sw_r * 2.10, -along));
				sw_wake = behind * (1.0 - smoothstep(sw_r * 0.25, sw_r * 0.92, across));
			} else {
				sw_wake = smoothstep(sw_r * 0.42, sw_r * 0.85, d_wave) * (1.0 - smoothstep(sw_r * 0.85, sw_r * 1.55, d_wave));
			}
			float sw_crest = (1.0 - smoothstep(0.0, sw_r * 0.55, d_wave)) * (0.78 + 0.22 * bubble_boil);
			float sw_env = clamp(max(sw_front, sw_wake * 0.58) * slag_wave_active, 0.0, 1.0);
			if (sw_env > 0.001) {
				vec3 wake_col = vec3(1.08, 0.14, 0.010);
				vec3 crest_col = vec3(1.82, 0.48, 0.028);
				vec3 wave_col = mix(wake_col, crest_col, clamp(sw_front * 0.72 + sw_crest * 0.45, 0.0, 1.0));
				// Keep dark volcanic slag-crust plates legible while blazing intensely through molten veins & surge core
				float vein_open = clamp(max(molten_mask, crust_veins * 0.82), 0.0, 1.0);
				float crust_break = clamp(0.10 + 0.90 * vein_open + sw_crest * 0.16 * vein_open, 0.0, 1.0);
				vec3 wave_emit = wave_col * crust_break * sw_env * (1.0 - cool);
				// Strictly clamp wave-boosted emission <= 1.85 HDR with saturated fiery ratio (zero AgX peach/whiteout)
				emit = max(emit, min(emit + wave_emit, vec3(1.85, 0.76, 0.09)));
				alb = mix(alb, vec3(0.36, 0.09, 0.018), sw_crest * vein_open * slag_wave_active * 0.55 * (1.0 - cool));
			}
		}

	} else if (mode == 1) {
		// ======================================================================
		// MODE 1 — HOT_CASTING_BED: Soot Molding Sand + Branching Molten Trenches
		// ======================================================================
		float cool = clamp(cool_blend, 0.0, 1.0);
		float hot_w = 1.0 - smoothstep(0.0, 0.96, cool); // strictly 0.0 when quenched!
		float bed_seed = hash21(floor(wp * 0.5));
		float flip_x = (bed_seed > 0.5) ? -1.0 : 1.0;

		// Subtle hand-raked sand edge organic wobble around casting trench walls
		vec2 p = UV * 2.0 - 1.0;
		float wob_x = (vnoise(UV * 13.0 + vec2(bed_seed * 9.0, 1.7)) - 0.5) * 0.014;
		float wob_y = (vnoise(UV * 13.0 + vec2(4.3, bed_seed * 11.0)) - 0.5) * 0.014;
		float d_trench = casting_trench_sdf(p + vec2(wob_x, wob_y), flip_x);

		// Analytic SDF gradient for crisp beveled recessed trench walls in molding sand
		const float eps = 0.008;
		float dx_sdf = casting_trench_sdf(p + vec2(wob_x + eps, wob_y), flip_x) - casting_trench_sdf(p + vec2(wob_x - eps, wob_y), flip_x);
		float dy_sdf = casting_trench_sdf(p + vec2(wob_x, wob_y + eps), flip_x) - casting_trench_sdf(p + vec2(wob_x, wob_y - eps), flip_x);
		vec2 sdf_grad = normalize(vec2(dx_sdf, dy_sdf) + vec2(1e-5));

		// Granular dark soot-blackened foundry molding sand texture (multi-scale grit + raked compaction)
		float sand_macro = fbm3(wp * 3.8 + vec2(bed_seed * 7.0, -bed_seed * 5.0));
		float sand_grain = vnoise(wp * 28.0 + vec2(sand_macro * 1.4, -sand_macro * 1.2));
		float sand_micro = vnoise(wp * 74.0 + vec2(3.1, 8.7));
		float grit = sand_macro * 0.45 + sand_grain * 0.35 + sand_micro * 0.20;

		vec3 sand_deep = vec3(0.022, 0.021, 0.023);
		vec3 sand_mid = vec3(0.060, 0.056, 0.054);
		vec3 sand_baked = vec3(0.105, 0.082, 0.066);
		vec3 sand_col = mix(sand_deep, sand_mid, smoothstep(0.18, 0.85, grit));

		// Subtle outer frame recessed perimeter bevel inside the 1.84m iron molding flask
		float rim_box = max(abs(p.x), abs(p.y));
		float flask_ao = 1.0 - smoothstep(0.84, 0.99, rim_box) * 0.55;

		// Trench interior mask & beveled sand shoulder lip
		float trench_fill = 1.0 - smoothstep(-0.015, 0.012, d_trench);
		float trench_lip = smoothstep(-0.010, 0.022, d_trench) * (1.0 - smoothstep(0.022, 0.095, d_trench));
		float trench_core = clamp(-d_trench / 0.066, 0.0, 1.0); // 0 at sand wall -> 1 at trench centerline
		sand_col = mix(sand_col, sand_baked, trench_lip * (0.42 * hot_w + 0.08));
		// Dampen molding sand slightly when quenched by water/steam
		sand_col *= mix(1.0, 0.76, cool * 0.85);

		// Flowing viscous molten pig-iron skin ripples vs quenched matte blue-black forged steel
		float slag_skin = fbm3(wp * 4.6 + vec2(TIME * 0.12 * hot_w, -TIME * 0.08 * hot_w));
		float fine_ripple = vnoise(wp * 16.0 + vec2(slag_skin * 2.0, -TIME * 0.06 * hot_w));
		float pulse_breathe = 0.90 + 0.10 * sin(TIME * 2.3 + wp.x * 1.4 - wp.y * 1.1) + clamp(bellows_pulse, 0.0, 1.5) * 0.14;

		// Cool outer trench edges first, die out centerline embers last -> 0.0 strictly at cool_blend = 1.0!
		float slag_crust_vein = smoothstep(0.62, 0.88, slag_skin) * (1.0 - trench_core * 0.55);
		float base_molten_heat = clamp((0.26 + 0.66 * trench_core + (slag_skin - 0.50) * 0.36 - slag_crust_vein * 0.35) * pulse_breathe, 0.0, 1.0);
		float local_heat = clamp((base_molten_heat - cool * 1.12) / max(0.001, 1.0 - cool * 0.50), 0.0, 1.0) * hot_w;

		// Thermal-shock steam-flash crack frontier as cool_blend crosses 0.15..0.75 (sizzling micro-cracks before cooling!)
		float shock_env = smoothstep(0.14, 0.32, cool) * (1.0 - smoothstep(0.58, 0.78, cool));
		float frontier_band = 1.0 - smoothstep(0.0, 0.24, abs(base_molten_heat - cool * 1.06));
		float micro_crack = pow(1.0 - abs(vnoise(wp * 22.0 + vec2(slag_skin * 2.8, -fine_ripple * 2.2)) * 2.0 - 1.0), 4.0);
		float shock_cracks = shock_env * frontier_band * micro_crack * trench_fill * (0.82 + 0.18 * sin(TIME * 19.0 + wp.x * 7.0));
		float steam_glint = shock_env * trench_lip * smoothstep(0.35, 0.85, fine_ripple) * 0.38;

		// Molten iron blackbody gradient (deep cherry-red walls -> rich molten orange -> tight amber centerline)
		vec3 cherry_red = vec3(1.15, 0.068, 0.006);
		vec3 molten_or = vec3(2.05, 0.42, 0.022);
		vec3 molten_amber = vec3(2.68, 1.14, 0.15);
		vec3 hot_iron_emit = mix(cherry_red, molten_or, smoothstep(0.24, 0.72, local_heat));
		hot_iron_emit = mix(hot_iron_emit, molten_amber, smoothstep(0.76, 0.99, local_heat));

		// Quenched matte blue-black forged steel / dark obsidian iron (when cool_blend -> 1.0)
		vec3 steel_dark = vec3(0.032, 0.044, 0.068);
		vec3 steel_slate = vec3(0.092, 0.126, 0.182);
		vec3 quenched_steel = mix(steel_dark, steel_slate, smoothstep(0.26, 0.84, fine_ripple * 0.50 + trench_core * 0.50));
		// Subtle cool blue-black forge scale contrast along solidified ingot ridges
		vec3 trench_alb = mix(quenched_steel, vec3(0.18, 0.05, 0.015), local_heat * 0.75);

		// Soft warm radiant heat bleed kissing adjacent sand trench walls (vanishes cleanly when quenched!)
		float radiant_bleed = (1.0 - smoothstep(0.0, 0.10, max(0.0, d_trench))) * (1.0 - trench_fill) * hot_w * (0.45 + 0.55 * slag_skin);
		vec3 bleed_emit = vec3(0.90, 0.14, 0.010) * radiant_bleed * 0.42 * pulse_breathe;
		vec3 shock_emit = vec3(3.10, 1.95, 0.88) * shock_cracks * 1.15 + vec3(0.75, 0.84, 0.92) * steam_glint * 0.35;

		// Perturb normal along recessed sand trench walls & granular sand grit (supports PlaneMesh, BoxMesh & rotated QuadMesh!)
		float wall_slope = smoothstep(-0.020, 0.032, d_trench) * (1.0 - smoothstep(0.032, 0.085, d_trench));
		vec3 local_tilt = (abs(v_local_norm.y) > 0.5)
			? vec3(-sdf_grad.x, 0.0, -sdf_grad.y)
			: vec3(-sdf_grad.x, sdf_grad.y, 0.0);
		vec3 world_tilt = (MODEL_MATRIX * vec4(local_tilt, 0.0)).xyz;
		vec3 n_world = normalize(v_world_norm + world_tilt * (wall_slope * 0.65) + vec3(
			(sand_grain - 0.5) * (1.0 - trench_fill) * 0.24,
			0.0,
			(sand_micro - 0.5) * (1.0 - trench_fill) * 0.24
		));
		NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

		alb = mix(sand_col, trench_alb, trench_fill);
		emit = (hot_iron_emit * trench_fill * smoothstep(0.04, 0.44, local_heat) * 1.08 + bleed_emit + shock_emit) * hot_w;
		float sand_rough = mix(0.93, 0.56, smoothstep(0.18, 0.92, cool) * 0.85);
		float iron_rough = mix(0.52, 0.30, local_heat);
		rough = mix(sand_rough, iron_rough, trench_fill);
		metal = mix(0.04, mix(0.68, 0.22, local_heat), trench_fill);
		ao = clamp(flask_ao * (1.0 - trench_lip * 0.58) * mix(1.0, 0.68 + 0.32 * trench_core, trench_fill), 0.28, 1.0);

	} else {
		// ======================================================================
		// MODE 2 — IRON_DECK_PLATE: Bolted Soot-Scuffed Cast-Iron Diamond Tread
		// ======================================================================
		vec2 plate_uv = fract(wp);
		vec2 plate_id = floor(wp);
		float plate_var = hash21(plate_id);

		// Plate seam distance inside each 1.0m x 1.0m bolted cast-iron deck module
		vec2 d_p = min(plate_uv, 1.0 - plate_uv);
		float seam_d = min(d_p.x, d_p.y);

		// Exposed outer catwalk edge distance (reads st_carpet weld flags when present; 2.0 on standard meshes)
		float d_w = (v_flags.r < 0.5) ? UV.x : 2.0;
		float d_e = (v_flags.g < 0.5) ? (1.0 - UV.x) : 2.0;
		float d_n = (v_flags.b < 0.5) ? UV.y : 2.0;
		float d_s = (v_flags.a < 0.5) ? (1.0 - UV.y) : 2.0;
		float edge_d = min(min(d_w, d_e), min(d_n, d_s));

		// Distance-based anti-aliasing fade for fine diamond tread lugs (sharper at OTS/FP grazing angles!)
		float close_view = max(fp_view, ots_view);
		float aa_fade = 1.0 - smoothstep(mix(0.06, 0.10, close_view), mix(0.20, 0.42, close_view), length(fwidth(wp)));

		// Heightfield + central-difference analytic normal for crisp diamond treads, rivets & beveled seams
		float h_c = iron_deck_height(wp, seam_d, edge_d, aa_fade);
		const float dh = 0.008;
		vec2 dp_x = min(fract(wp + vec2(dh, 0.0)), 1.0 - fract(wp + vec2(dh, 0.0)));
		vec2 dp_z = min(fract(wp + vec2(0.0, dh)), 1.0 - fract(wp + vec2(0.0, dh)));
		float h_x = iron_deck_height(wp + vec2(dh, 0.0), min(dp_x.x, dp_x.y), edge_d, aa_fade);
		float h_z = iron_deck_height(wp + vec2(0.0, dh), min(dp_z.x, dp_z.y), edge_d, aa_fade);
		vec2 grad_h = clamp((vec2(h_x - h_c, h_z - h_c) / dh) * 0.036, vec2(-0.92), vec2(0.92));
		vec3 n_world = normalize(v_world_norm + vec3(-grad_h.x, 0.0, -grad_h.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

		// Extract clean masks for tread highlights, corner rivets, seam grooves & catwalk flange
		float tread_mask = smoothstep(0.068, 0.105, seam_d) * smoothstep(0.070, 0.110, edge_d);
		vec2 t_grid = wp * 6.0;
		vec2 t_id = floor(t_grid);
		vec2 t_f = fract(t_grid) - 0.5;
		float parity = mod(t_id.x + t_id.y, 2.0);
		vec2 rot_f = (parity < 0.5)
			? vec2(t_f.x + t_f.y, t_f.y - t_f.x) * 0.70710678
			: vec2(t_f.x - t_f.y, t_f.y + t_f.x) * 0.70710678;
		float lug_top = (1.0 - smoothstep(0.20, 0.40, length(vec2(rot_f.x * 1.18, rot_f.y * 3.15)))) * tread_mask * aa_fade;

		vec2 r_cor = abs(plate_uv - 0.5) - vec2(0.425);
		float d_cor = length(r_cor);
		vec2 r_mx = vec2(abs(plate_uv.x - 0.5), abs(abs(plate_uv.y - 0.5) - 0.425));
		vec2 r_my = vec2(abs(abs(plate_uv.x - 0.5) - 0.425), abs(plate_uv.y - 0.5));
		float d_riv = min(d_cor, min(length(r_mx), length(r_my)));
		float rivet_cap = (1.0 - smoothstep(0.015, 0.030, d_riv)) * smoothstep(0.025, 0.045, edge_d);
		float rivet_ring = smoothstep(0.022, 0.034, d_riv) * (1.0 - smoothstep(0.034, 0.052, d_riv)) * smoothstep(0.025, 0.045, edge_d);

		float seam_groove = 1.0 - smoothstep(0.010, 0.030, seam_d);
		float seam_bevel = smoothstep(0.024, 0.042, seam_d) * (1.0 - smoothstep(0.046, 0.075, seam_d));
		float outer_shadow = 1.0 - smoothstep(0.0, 0.032, edge_d);
		float outer_flange = smoothstep(0.026, 0.048, edge_d) * (1.0 - smoothstep(0.068, 0.095, edge_d));

		// Macro foundry soot, grease grime, cross-tile ash drifts & multi-tile (3x3-6x6 plate) battle-wear masks (0 extra taps!)
		vec2 wp_rot = vec2(wp.x * 0.7986 - wp.y * 0.6018, wp.x * 0.6018 + wp.y * 0.7986);
		vec2 wp_rot2 = vec2(wp.x * 0.6018 + wp.y * 0.7986, -wp.x * 0.7986 + wp.y * 0.6018);
		vec4 wn_d = texture(noise_lut, wp * 0.030);
		float lut_d_ok = step(wn_d.r + wn_d.b, 1.98);
		float dm1;
		float dm2;
		float dm_crk;
		float n_soot;
		float n_scuff;
		float temper_n;
		float macro_band_a;
		float macro_band_b;
		if (lut_d_ok > 0.5) {
			vec4 wn_hi = texture(noise_lut, wp_rot * 0.092 + (wn_d.rg - 0.5) * 0.28 + vec2(0.17, -0.31));
			dm1 = wn_d.r;
			dm2 = wn_d.g;
			dm_crk = wn_d.b;
			n_soot = wn_hi.r * 0.62 + wn_d.r * 0.38;
			n_scuff = wn_hi.g;
			temper_n = smoothstep(0.34, 0.82, wn_hi.b * 0.65 + dm2 * 0.35);
			macro_band_a = clamp(0.5 + 0.30 * sin(wp_rot.x * 0.34 + wn_d.r * 3.8) * cos(wp_rot.y * 0.29 - wn_hi.r * 3.2) + 0.20 * sin(wp_rot2.x * 0.56 + wn_d.g * 2.7), 0.0, 1.0);
			macro_band_b = clamp(0.5 + 0.30 * cos(wp_rot2.x * 0.38 + wn_hi.g * 3.6) * sin(wp_rot2.y * 0.33 - wn_d.b * 3.4) + 0.20 * cos(wp_rot.y * 0.62 + wn_hi.b * 2.5), 0.0, 1.0);
		} else {
			dm1 = fbm3(wp * 0.42 + vec2(4.1, -9.3));
			dm2 = vnoise(wp * 1.15 + vec2(-2.7, 5.4));
			dm_crk = 0.5;
			n_soot = fbm3(wp * 0.68 + vec2(4.1, -9.3));
			n_scuff = vnoise(wp * 3.8 + vec2(n_soot * 1.6, -n_soot * 1.2));
			temper_n = smoothstep(0.34, 0.82, fbm3(wp * 0.95 + vec2(plate_var * 7.0, -plate_var * 5.0)) * 0.65 + dm2 * 0.35);
			macro_band_a = clamp(dm1 * 0.65 + dm2 * 0.35, 0.0, 1.0);
			macro_band_b = clamp(n_soot * 0.55 + n_scuff * 0.45, 0.0, 1.0);
		}
		float cluster_var = hash21(floor(wp * 0.25) + vec2(3.7, 9.1));
		float plate_tone = cluster_var * 0.62 + plate_var * 0.38;
		float ash_drift = smoothstep(0.34, 0.78, dm1 * 0.45 + macro_band_a * 0.55) * smoothstep(0.22, 0.74, dm2 * 0.60 + macro_band_b * 0.40);
		float ash_pocket = clamp(ash_drift * 0.74 + smoothstep(0.46, 0.86, n_soot) * 0.42, 0.0, 1.0);
		seam_groove *= (1.0 - ash_pocket * 0.74);
		seam_bevel *= (1.0 - ash_pocket * 0.54);
		float soot_patch = clamp(smoothstep(0.38, 0.84, n_soot * 0.46 + n_scuff * 0.20 + macro_band_a * 0.34), 0.0, 1.0);

		// Dark gunmetal cast-iron palette + multi-tile slag stains, soot drifts, oil slicks & worn boot-traffic lanes
		vec3 iron_base = vec3(0.072, 0.080, 0.096) * mix(0.82, 1.14, plate_tone);
		vec3 iron_worn = vec3(0.148, 0.156, 0.174);
		vec3 iron_soot = vec3(0.032, 0.032, 0.036);
		vec3 ash_col = vec3(0.052, 0.050, 0.052);
		float rust_island = smoothstep(0.54, 0.86, macro_band_b * 0.48 + dm2 * 0.32 + n_scuff * 0.20) * (1.0 - ash_drift * 0.65);
		vec3 heat_blue = mix(vec3(0.064, 0.090, 0.144), vec3(0.118, 0.084, 0.114), smoothstep(0.42, 0.85, n_scuff));
		vec3 rust_slag = mix(vec3(0.122, 0.060, 0.038), vec3(0.082, 0.044, 0.032), n_soot);
		float worn_lane = smoothstep(0.48, 0.84, (1.0 - macro_band_a) * 0.54 + macro_band_b * 0.46) * smoothstep(0.24, 0.76, dm2 * 0.55 + n_scuff * 0.45);
		float oil_slick = smoothstep(0.66, 0.88, macro_band_b * 0.58 + n_scuff * 0.42) * (1.0 - worn_lane * 0.55) * (1.0 - ash_drift * 0.80);

		alb = mix(iron_base, heat_blue, temper_n * 0.30 * (1.0 - soot_patch * 0.68));
		alb = mix(alb, rust_slag, rust_island * 0.44);
		alb = mix(alb, iron_soot, soot_patch * 0.58);
		alb = mix(alb, ash_col, ash_drift * 0.44);
		alb *= mix(1.0, 0.52, oil_slick);
		// Boot-polished steel highlights along raised diamond treads, rivet crowns, chamfered plate lips & cross-seam traffic lanes
		float lug_vis = lug_top * mix(0.32, 1.0, clamp(1.0 - soot_patch * 0.68 + worn_lane * 0.35, 0.0, 1.0));
		float lane_wear = worn_lane * 0.34 * (1.0 - ash_drift * 0.78) * (1.0 - seam_groove * 0.55);
		alb = mix(alb, iron_worn, clamp(lug_vis * 0.46 + rivet_cap * 0.58 + seam_bevel * 0.28 + outer_flange * 0.34 + lane_wear, 0.0, 0.74));
		// Deep grime inside plate seam channels, rivet sockets & outer walkway grounding shadow
		alb *= (1.0 - seam_groove * 0.72 - rivet_ring * 0.42 - outer_shadow * 0.78);

		// Metallic 0.72 & Roughness 0.48 calibrated baseline with physical soot/slag/oil/traffic modulation (bw98-safe)
		metal = clamp(0.72 + lug_vis * 0.10 + rivet_cap * 0.12 + lane_wear * 0.22 - soot_patch * 0.24 - rust_island * 0.34 - ash_drift * 0.26 - oil_slick * 0.36 - seam_groove * 0.45, 0.14, 0.88);
		rough = clamp(0.48 + soot_patch * 0.22 + rust_island * 0.24 + ash_drift * 0.26 + seam_groove * 0.32 - lug_vis * 0.10 - rivet_cap * 0.12 - lane_wear * 0.26, 0.30, 0.94);
		rough = mix(rough, 0.26, oil_slick);
		spec_out = mix(0.50, 0.42, oil_slick);
		ao = clamp(1.0 - seam_groove * 0.62 - rivet_ring * 0.36 - outer_shadow * 0.65 - soot_patch * 0.12, 0.26, 1.0);

		// Persistent Battlefield History on horizontal deck plates (R=scorch, G=wet sheen, B=ash scuffs, A=cooling slag cracks)
		float hist_up = smoothstep(0.55, 0.78, v_world_norm.y);
		vec3 hist_emit = vec3(0.0);
		if (history_strength > 0.001 && hist_up > 0.001) {
			vec4 hist = texture(history_tex, fov_uv);
			float hs = history_strength * hist_up;
			float h_scorch = clamp(hist.r * hs, 0.0, 1.0);
			if (h_scorch > 0.01) {
				float sc_n = h_scorch * (0.72 + 0.28 * dm2);
				alb = mix(alb, vec3(0.028, 0.024, 0.022), sc_n * 0.76);
				rough = mix(rough, 0.94, sc_n * 0.85);
				metal *= (1.0 - sc_n * 0.65);
				spec_out = mix(spec_out, 0.16, sc_n * 0.75);
				ao *= mix(1.0, 0.76, sc_n);
			}
			float h_wet = clamp(hist.g * hs, 0.0, 1.0);
			if (h_wet > 0.01) {
				alb *= mix(1.0, 0.58, h_wet * 0.82);
				rough = mix(rough, 0.11, h_wet * 0.88);
				spec_out = mix(spec_out, 0.90, h_wet * 0.88);
			}
			float h_scuff = clamp(hist.b * hs, 0.0, 1.0);
			if (h_scuff > 0.01) {
				alb = mix(alb, alb * 0.72 + vec3(0.048, 0.046, 0.048), h_scuff * 0.52);
				rough = mix(rough, 0.88, h_scuff * 0.64);
				metal *= (1.0 - h_scuff * 0.45);
				spec_out = mix(spec_out, 0.24, h_scuff * 0.55);
			}
			float h_magma = clamp(hist.a * hs, 0.0, 1.0);
			if (h_magma > 0.01) {
				float crack_m = max(1.0 - smoothstep(0.02, 0.18, dm_crk), seam_groove * 0.75);
				float fissure = clamp(crack_m * (0.68 + 0.32 * (1.0 - dm2)) + smoothstep(0.76, 0.98, h_magma) * 0.16, 0.0, 1.0);
				vec3 mag_col = mix(vec3(0.84, 0.10, 0.014), vec3(1.58, 0.56, 0.075), h_magma);
				hist_emit = min(mag_col * fissure * h_magma * 1.15, vec3(1.38, 0.50, 0.07));
				alb = mix(alb, vec3(0.036, 0.022, 0.018), fissure * h_magma * 0.65);
			}
		}

		// Subtle warm bellows-pulsed forge-light grazing sheen kissing oiled beveled iron edges (strictly restrained -> zero neon!)
		float bp_mod = 0.72 + 0.56 * clamp(bellows_pulse, 0.0, 1.5);
		float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
		float ndv_inv = 1.0 - ndv;
		float fres = ndv_inv * ndv_inv * ndv_inv * ndv_inv;
		if (close_view > 0.01) {
			// Calm directional & sky specular sheet on bolted cast-iron decks across all OTS/FP viewing angles (0 change in Iso!)
			float ots_calm = clamp(1.0 - smoothstep(0.05, 0.85, ndv), 0.25, 1.0) * close_view;
			rough = clamp(mix(rough, max(rough, 0.76), ots_calm * 0.85), 0.46, 0.92);
			metal = mix(metal, clamp(metal, 0.44, 0.66), ots_calm * 0.78);
			spec_out = mix(spec_out, 0.18, ots_calm * 0.85);
		}
		float edge_catch = clamp(seam_bevel * 0.65 + outer_flange * 0.85 + lug_top * 0.35 + rivet_cap * 0.55, 0.0, 1.0);
		vec3 warm_forge_sheen = vec3(0.30, 0.12, 0.035) * (fres * 0.12 + edge_catch * 0.042) * (1.0 - soot_patch * 0.55) * bp_mod;
		alb += warm_forge_sheen * 0.38;
		emit = warm_forge_sheen * 0.18 + hist_emit;

		// Wall-occluded 2D multi-bounce GI with Diablo IV S-curve & rational shoulder (exact no-op when gi_strength == 0.0)
		if (gi_strength > 0.001) {
			vec4 gi_s = texture(gi_tex, fov_uv);
			vec3 gi_raw = gi_s.rgb * 2.0;
			vec3 gi_col = gi_raw * gi_strength;
			float gi_ao = mix(0.45, 1.0, clamp((gi_s.a - 0.25) * 1.333333, 0.0, 1.0));
			ao *= gi_ao;
			float gi_l = dot(gi_col, vec3(0.2126, 0.7152, 0.0722));
			float gi_toe = smoothstep(0.04, 0.42, gi_l);
			float gi_sat = mix(0.76, 0.98, gi_toe);
			vec3 gi_mood = max(vec3(gi_l) + (gi_col - vec3(gi_l)) * gi_sat, vec3(0.0));
			vec3 bounce_alb = max(alb, vec3(0.072) * mix(0.54, 1.0, gi_ao));
			float gi_pulse = 0.85 + 0.15 * clamp(bellows_pulse, 0.0, 1.5);
			vec3 gi_emit = gi_mood * bounce_alb * gi_pulse * 0.72;
			gi_emit *= mix(0.50, 1.05, gi_toe);
			vec3 gi_cool_trough = vec3(0.008, 0.011, 0.018) * (1.0 - gi_toe) * mix(0.58, 1.0, gi_ao);
			emit += (gi_emit / (vec3(1.0) + gi_emit * 0.52) + gi_cool_trough);
		}
	}

	// Real-time 3D Fog of War + Hitman Blueprint Memory (exact no-op when fov_tex is unbound!)
	vec3 fov = texture(fov_tex, fov_uv).rgb;
	float vis = max(fov.r, pan_reveal);
	float expl = max(fov.g, vis);
	float bp = fov.b;

	float vis_mult = mix(0.04, mix(0.38, 1.0, smoothstep(0.05, 0.60, vis)), smoothstep(0.02, 0.42, expl));
	vec3 final_alb = alb * vis_mult;
	vec3 final_emit = emit * vis_mult;

	if (expl > 0.05 && vis < 0.85) {
		float mem_w = smoothstep(0.05, 0.45, expl) * (1.0 - smoothstep(0.15, 0.80, vis));
		float ml = dot(final_alb, vec3(0.299, 0.587, 0.114));
		final_alb = mix(final_alb, vec3(ml * 0.78, ml * 0.88, ml * 1.12), mem_w * 0.45);
	}
	if (bp > 0.05 && expl < 0.55 && pan_reveal < 0.5) {
		float bp_w = bp * (1.0 - smoothstep(0.15, 0.55, expl));
		final_alb = mix(final_alb, vec3(0.14, 0.28, 0.48) * 0.55, bp_w * 0.65);
		final_emit += vec3(0.04, 0.11, 0.22) * bp_w;
	}

	ALBEDO = final_alb;
	ROUGHNESS = mix(0.92, rough, smoothstep(0.05, 0.5, expl));
	METALLIC = metal * smoothstep(0.1, 0.6, expl);
	SPECULAR = spec_out;
	AO = ao;
	AO_LIGHT_AFFECT = 0.82;
	EMISSION = final_emit;
}
