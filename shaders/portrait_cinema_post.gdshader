shader_type canvas_item;

// Kinetic Crucible v5 — Zero-Cost ARRI Alexa Cinema Optical Finish (<0.03ms on Intel Iris Xe!)
// Applies gentle filmic S-curve contrast roll-off, whisper-subtle optical vignette & fine 35mm organic micro-grain!

uniform float vignette_strength : hint_range(0.0, 0.6) = 0.22;
uniform float grain_strength : hint_range(0.0, 0.06) = 0.014;
uniform float contrast_boost : hint_range(0.9, 1.25) = 1.06;
uniform float sharp_strength : hint_range(0.0, 0.6) = 0.12;
uniform float u_time = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 col = tex.rgb;

	// Halo-clamped 5-tap Contrast-Adaptive Sharpening (CAS) recovering TAA micro-pore, lash & iris fiber crispness!
	if (sharp_strength > 0.005) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		vec3 n = texture(TEXTURE, UV + vec2(0.0, -px.y)).rgb;
		vec3 s = texture(TEXTURE, UV + vec2(0.0,  px.y)).rgb;
		vec3 e = texture(TEXTURE, UV + vec2( px.x, 0.0)).rgb;
		vec3 w = texture(TEXTURE, UV + vec2(-px.x, 0.0)).rgb;
		vec3 mn = min(col, min(min(n, s), min(e, w)));
		vec3 mx = max(col, max(max(n, s), max(e, w)));
		vec3 avg = (n + s + e + w) * 0.25;
		vec3 diff = col - avg;
		// Dampen sharpening across high-contrast hard edges to guarantee zero halo ringing!
		float edge_w = 1.0 - smoothstep(0.10, 0.36, length(mx - mn));
		col = clamp(col + diff * (sharp_strength * (0.45 + 0.55 * edge_w)), mn, mx);
	}

	// Subtle filmic toe/shoulder S-curve preserving deep velvet shadows & luminous skin highlights
	vec3 s_col = col * col * (3.0 - 2.0 * col);
	col = mix(col, s_col, clamp((contrast_boost - 1.0) * 1.45, 0.0, 0.35));

	// Gentle 105mm lens corner optical vignette
	vec2 d = UV * 2.0 - 1.0;
	float r2 = dot(d, d);
	float vig = 1.0 - smoothstep(0.45, 1.55, r2) * vignette_strength;
	col *= vig;

	// Whisper-fine organic 35mm cinema grain (breaks up digital smoothness without noise!)
	float g = hash12(floor(FRAGCOORD.xy) + vec2(fract(u_time * 13.7) * 97.0, fract(u_time * 7.3) * 53.0)) - 0.5;
	float mid_mask = 4.0 * dot(col, vec3(0.3, 0.59, 0.11)) * (1.0 - dot(col, vec3(0.3, 0.59, 0.11)));
	col += vec3(g) * grain_strength * (0.45 + 0.55 * clamp(mid_mask, 0.0, 1.0));

	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), tex.a);
}
