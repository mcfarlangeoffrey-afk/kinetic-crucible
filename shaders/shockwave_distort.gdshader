shader_type canvas_item;
render_mode unshaded;

// Screen-Space Refracting Shockwave Ring (OpenGL 3.3 / gl_compatibility)
// Expands radially from center over ~0.28s on explosions, boulder slams, seismic pulses, and waterfall deluges.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 0.08) = 0.026;
uniform float ring_width : hint_range(0.02, 0.35) = 0.14;
uniform vec4 rim_color : source_color = vec4(1.0, 0.82, 0.48, 0.55);

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered) * 2.0; // 0 at center -> 1 at quad edge
	float radius = mix(0.06, 0.94, progress);
	float delta = abs(dist - radius);

	// Strictly ascending smoothstep (GLSL ES 3.00 compliant!)
	float ring_mask = 1.0 - smoothstep(0.0, ring_width, delta);
	float edge_fade = 1.0 - smoothstep(0.74, 1.0, dist);
	float life_fade = (1.0 - progress) * (1.0 - progress * 0.35);
	float wave = ring_mask * edge_fade * life_fade;

	if (wave < 0.004) {
		discard;
	}

	vec2 dir = (dist > 0.001) ? (centered / max(0.001, length(centered))) : vec2(0.0);
	float signed_disp = sin(clamp((dist - radius) / max(0.01, ring_width), -1.0, 1.0) * 3.14159);
	vec2 disp = dir * signed_disp * strength * life_fade * edge_fade;

	// Subtle RGB dispersion along shock crest for crisp AAA punch
	vec2 suv = clamp(SCREEN_UV - disp, vec2(0.002), vec2(0.998));
	float r = texture(screen_tex, clamp(suv - disp * 0.25, vec2(0.002), vec2(0.998))).r;
	float g = texture(screen_tex, suv).g;
	float b = texture(screen_tex, clamp(suv + disp * 0.25, vec2(0.002), vec2(0.998))).b;
	vec3 refracted = vec3(r, g, b);

	float crest = (1.0 - smoothstep(0.0, ring_width * 0.42, delta)) * life_fade * edge_fade;
	vec3 final_rgb = refracted + rim_color.rgb * rim_color.a * crest * 0.75;
	COLOR = vec4(final_rgb, clamp(wave * 1.4, 0.0, 1.0));
}
