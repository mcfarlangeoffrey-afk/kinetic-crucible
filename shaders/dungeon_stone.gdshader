shader_type canvas_item;

// World-Space Anti-Tiling HD-2D Dungeon Stone & Biome Material Shader (OpenGL 3.3 / gl_compatibility)
// Eliminates tile grid repetition via 3-scale world-space mineral weathering, softens high-frequency
// mortar clutter ("Quiet Ground / Loud Focal Hierarchy"), and adds grazing normal-mapped torch sheen!

uniform vec3 biome_stone_tint : source_color = vec3(0.95, 0.97, 1.02);
uniform vec3 biome_moss_tint : source_color = vec3(0.22, 0.38, 0.25);
uniform vec3 biome_crevice_tint : source_color = vec3(0.06, 0.08, 0.13);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.30;
uniform float contrast_soften : hint_range(0.0, 0.5) = 0.30;
uniform float wet_sheen : hint_range(0.0, 1.0) = 0.0;
uniform float spec_strength : hint_range(0.0, 0.6) = 0.06;

varying vec2 world_p;
varying vec4 v_modulate;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	v_modulate = COLOR;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	if (base.a < 0.01) {
		discard;
	}
	vec3 rgb = base.rgb;
	float luma = dot(rgb, vec3(0.299, 0.587, 0.114));

	// 1. Quiet harsh high-frequency cobblestone grout static so props, cracks, ramps & actors POP!
	vec3 quiet_mid = vec3(0.44, 0.43, 0.46);
	rgb = mix(rgb, mix(quiet_mid, rgb, 0.64), contrast_soften);

	// 2. Seamless 2-scale world-space mineral & weathering variation (completely erases 48px seams; 96px normal-mapped texture supplies fine grain!)
	float macro1 = vnoise(world_p * 0.0075);
	float macro2 = vnoise(world_p * 0.022 + vec2(17.4, -9.2));
	float patch_n = macro1 * 0.64 + macro2 * 0.36;

	// Subtle warm-ochre vs cool-slate geological temperature shift across rooms (Diablo II:R / Octopath craft)
	vec3 temp_shift = mix(vec3(0.96, 0.98, 1.03), vec3(1.05, 1.01, 0.95), macro1);
	vec3 weathered = rgb * biome_stone_tint * temp_shift * mix(0.90, 1.12, patch_n);

	// 3. Soft recessed ambient occlusion in deep flagstone joints (never crushes into black speckles!)
	float crevice_mask = 1.0 - smoothstep(0.08, 0.22, luma);
	weathered = mix(weathered, biome_crevice_tint, crevice_mask * 0.16);

	// 4. Biome moss / volcanic ash / frost accumulation nestled in damp shaded stone pockets
	float moss_mask = smoothstep(0.56, 0.85, macro2 * 0.62 + (1.0 - macro1) * 0.38) * smoothstep(0.10, 0.46, 1.0 - luma);
	weathered = mix(weathered, biome_moss_tint * (0.70 + luma * 0.68), moss_mask * moss_amount * 0.52);

	// 5. Damp stone sheen for Flooded Cisterns / sunken basins
	if (wet_sheen > 0.01) {
		float puddle_patch = smoothstep(0.42, 0.78, macro1);
		float sheen = puddle_patch * wet_sheen;
		weathered *= mix(1.0, 0.84, sheen * 0.48);
		float glint = smoothstep(0.45, 0.78, luma) * sheen * 0.24;
		weathered += vec3(0.55, 0.78, 0.96) * glint;
	}

	COLOR = vec4(weathered * v_modulate.rgb, base.a * v_modulate.a);
}

void light() {
	vec3 n = normalize(NORMAL);
	vec3 l = normalize(LIGHT_DIRECTION);
	float ndotl = max(dot(n, l), 0.0);
	// Sculpted half-Lambert wrap keeps flagstones rich & dimensional under torchlight without flat washout
	float diff = mix(0.56, 1.08, ndotl);
	// True per-material specular response driven by CanvasTexture.specular_texture (SPECULAR_SHININESS.rgb)
	// Matte mortar stays dark, chiseled bevels & damp cisterns catch crisp highlights, bronze inlays gleam!
	vec3 h = normalize(l + vec3(0.0, 0.0, 1.0));
	float shin = mix(18.0, 42.0, clamp(SPECULAR_SHININESS.a, 0.0, 1.0));
	float spec = pow(max(dot(n, h), 0.0), shin);
	vec3 spec_col = SPECULAR_SHININESS.rgb * spec * (0.34 + spec_strength + wet_sheen * 0.45) * smoothstep(0.10, 0.50, ndotl);
	LIGHT = vec4(LIGHT_COLOR.rgb * LIGHT_ENERGY * (COLOR.rgb * diff + spec_col), LIGHT_COLOR.a);
}
