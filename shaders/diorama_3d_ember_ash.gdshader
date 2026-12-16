shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible v2.1 — Realistic Blackbody-Cooling Pinpoint Cinder & Fluttering Charred Ash Flake Shader
// Replaces uniform glowing orange polka dots with jagged tumbling micro-embers that wink, cool from
// molten orange -> deep cherry-red coal -> dark drifting charred ash flake, and vanish naturally!

uniform float life_u : hint_range(0.0, 1.0) = 0.0;
uniform float seed_val : hint_range(0.0, 100.0) = 1.0;
uniform float ash_only : hint_range(0.0, 1.0) = 0.0; // 0.0 = cooling ember->ash, 1.0 = dark charred soot flake

void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);
	// Tumbling spin + aspect flutter mimics flat charred ash flakes spinning in hot rising drafts!
	float spin = seed_val * 6.283 + TIME * (2.6 + fract(seed_val * 0.37) * 4.5);
	float flutter = 0.32 + 0.68 * abs(sin(TIME * (5.2 + fract(seed_val * 0.71) * 6.8) + seed_val * 19.0));
	float ca = cos(spin);
	float sa = sin(spin);
	vec3 rx = INV_VIEW_MATRIX[0].xyz * ca + INV_VIEW_MATRIX[1].xyz * sa;
	vec3 ry = -INV_VIEW_MATRIX[0].xyz * sa + INV_VIEW_MATRIX[1].xyz * ca;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(rx * sx * flutter, 0.0),
		vec4(ry * sy, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * sz, 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	// Asymmetric angular jagged cinder/ash shard (NEVER a smooth round polka dot!)
	float ang = atan(p.y, p.x);
	float jag = 0.72 + 0.24 * sin(ang * 3.0 + seed_val * 5.3) + 0.14 * cos(ang * 5.0 - seed_val * 9.1);
	float d = length(p * vec2(1.32, 0.84)) / max(0.35, jag);
	if (d >= 0.98) {
		discard;
	}

	float core = 1.0 - smoothstep(0.28, 0.94, d);
	float fade = smoothstep(0.0, 0.08, life_u) * (1.0 - smoothstep(0.68, 1.0, life_u));

	// Turbulent tumble wink (embers catch oxygen gusts and flare sharply before cooling to black ash!)
	float wink = 0.46 + 0.54 * pow(abs(sin(TIME * (6.2 + fract(seed_val * 0.53) * 7.2) + seed_val * 23.0)), 1.35);
	float temp = clamp((1.0 - pow(life_u, 0.92)) * (0.72 + 0.42 * wink) * (1.0 - ash_only), 0.0, 1.0);

	// True blackbody cooling ramp: razor solar-amber -> molten orange -> cherry coal -> dark charred soot flake
	vec3 c_soot    = vec3(0.025, 0.024, 0.029);
	vec3 c_cherry  = vec3(1.05, 0.09, 0.006);
	vec3 c_orange  = vec3(2.55, 0.72, 0.050);
	vec3 c_gold    = vec3(3.35, 1.95, 0.45);

	vec3 col = mix(c_soot, c_cherry, smoothstep(0.10, 0.42, temp));
	col = mix(col, c_orange, smoothstep(0.40, 0.74, temp));
	col = mix(col, c_gold, smoothstep(0.74, 0.98, temp) * (1.0 - smoothstep(0.0, 0.60, d)));

	// Subtle moonlight catch on tumbling charred ash flakes so they read softly inside grey smoke
	col += vec3(0.085, 0.090, 0.105) * (1.0 - smoothstep(0.05, 0.35, temp)) * (1.0 - d * 0.45);

	float alpha = clamp(core * fade * mix(0.78, 0.98, smoothstep(0.10, 0.50, temp)), 0.0, 0.98);
	if (alpha < 0.02) {
		discard;
	}
	ALBEDO = col;
	ALPHA = alpha;
}
