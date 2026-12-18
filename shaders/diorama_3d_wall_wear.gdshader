shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never;

// Organic procedural fracture fissures, acid corrosion drips & superheated mortar glow
// overlaid on damaged/corroded/superheated walls without looking like a flat neon cube!

uniform vec3 wear_color : source_color = vec3(0.95, 0.72, 0.28);
uniform float damage_frac : hint_range(0.0, 1.0) = 0.4;
uniform int wear_mode = 0; // 0 = Fracture Cracks, 1 = Acid Corrosion Drips, 2 = Superheated Mortar Glow

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Triplanar-style masonry coordinate using dominant wall face
	vec2 uv_f = abs(v_world_nrm.x) > 0.65 ? v_world_pos.zy : (abs(v_world_nrm.y) > 0.65 ? v_world_pos.xz : v_world_pos.xy);
	float is_top = smoothstep(0.55, 0.85, v_world_nrm.y);

	float n1 = noise2(uv_f * 2.4);
	float n2 = noise2(uv_f * 6.2 + vec2(n1 * 1.4, -n1 * 1.1));
	// Sharp jagged fracture lines via ridged noise
	float ridge = 1.0 - abs(n2 * 2.0 - 1.0);
	float crack_mask = smoothstep(0.76 - damage_frac * 0.24, 0.94 - damage_frac * 0.14, ridge);

	float alpha = 0.0;
	vec3 col = wear_color;

	if (wear_mode == 1) {
		// Acid corrosion: dripping lime-emerald streaks & pitted edges (dimmer on flat wall cap!)
		float drips = noise2(vec2(uv_f.x * 4.5, uv_f.y * 1.1 + TIME * 0.25));
		float pits = smoothstep(0.50 - damage_frac * 0.18, 0.86, drips * 0.65 + ridge * 0.45);
		alpha = (pits * 0.46 + crack_mask * 0.35) * mix(1.0, 0.32, is_top);
		col = mix(vec3(0.20, 0.56, 0.08), wear_color, clamp(crack_mask + 0.35, 0.0, 1.0));
	} else if (wear_mode == 2) {
		// Superheated stone/iron: subtle charred red-amber hairline mortar cracks (vertical walls only)
		float pulse = 0.80 + 0.20 * sin(TIME * 3.8 + n1 * 4.0);
		float heat_veins = smoothstep(0.84 - damage_frac * 0.08, 0.965, ridge) * pulse;
		float fine_core = smoothstep(0.92, 0.985, ridge) * pulse;
		float wall_only = 1.0 - is_top;
		alpha = (heat_veins * 0.26 + fine_core * 0.14) * wall_only;
		col = mix(vec3(0.32, 0.045, 0.008), vec3(0.78, 0.22, 0.025), fine_core);
	} else {
		// Structural fractures: dark chasm crack cores rimmed with warm dust/amber edges
		float core = smoothstep(0.82 - damage_frac * 0.18, 0.96, ridge);
		alpha = (crack_mask * 0.52 + core * 0.35) * mix(1.0, 0.40, is_top);
		col = mix(wear_color * 0.55, vec3(0.06, 0.05, 0.07), core * 0.85);
	}

	ALBEDO = col;
	float max_a = (wear_mode == 2) ? 0.32 : 0.78;
	ALPHA = clamp(alpha * clamp(damage_frac + 0.28, 0.28, 1.0), 0.0, max_a);
}
