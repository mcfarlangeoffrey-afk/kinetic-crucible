shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible — Gothic Cathedral Stained-Glass Rose Window & Floor Light Projection Shader
// projection_mode = 0 -> Backlit jewel-toned stained-glass rose window pane with dark leaded iron tracery!
// projection_mode = 1 -> Soft additive stained-glass light mosaic projected diagonally onto flagstones!
uniform vec3 primary_color : source_color = vec3(1.0, 0.72, 0.24);
uniform vec3 accent_color : source_color = vec3(0.95, 0.26, 0.16);
uniform float intensity : hint_range(0.1, 4.0) = 1.35;
uniform int projection_mode = 1; // 0 = window glass, 1 = projected floor mosaic

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// Subtle perspective stretch on projected floor light (angled clerestory sunlight)
	if (projection_mode == 1) {
		p.y *= 0.86;
	}
	float r = length(p);
	float ang = atan(p.y, p.x);

	// 8-fold Gothic Cathedral Rose Window geometry: outer lancet petals, inner trefoil oculus & leaded iron ribs!
	float petals8 = abs(sin(ang * 4.0));
	float sub_petals16 = abs(sin(ang * 8.0));
	float spoke_lead = smoothstep(0.06, 0.14, petals8);
	float fine_lead = smoothstep(0.03, 0.09, sub_petals16);

	// Concentric gothic stone rings (oculus ring r=0.28, tracery wheel r=0.62, outer rim r=0.92)
	float ring_oculus = smoothstep(0.035, 0.08, abs(r - 0.28));
	float ring_mid = smoothstep(0.04, 0.09, abs(r - 0.62));
	float ring_outer = 1.0 - smoothstep(0.84, 0.98, r);

	// Pointed lancet arches inside outer ring (r in 0.62..0.90)
	float arch_wave = 0.76 + 0.14 * pow(petals8, 0.65);
	float arch_cut = 1.0 - smoothstep(arch_wave - 0.03, arch_wave + 0.06, r);
	float glass_mask = ring_outer * ring_oculus * ring_mid;
	float tracery = mix(spoke_lead, spoke_lead * (0.55 + 0.45 * fine_lead), smoothstep(0.30, 0.62, r));
	glass_mask *= mix(0.28, 1.0, tracery);

	// Jewel color gradient: glowing bright core oculus -> alternating primary & jewel-accent petals -> rich rim!
	float jewel_mix = smoothstep(0.26, 0.74, r) * (0.35 + 0.65 * smoothstep(0.25, 0.75, sub_petals16));
	vec3 glass_col = mix(primary_color * 1.32, accent_color * 1.15, jewel_mix);
	glass_col += vec3(0.26, 0.24, 0.20) * (1.0 - smoothstep(0.0, 0.28, r));

	// Gentle living cathedral dust shimmer across light panes
	float shimmer = 0.90 + 0.10 * sin(TIME * 1.15 + r * 6.0 + ang * 2.0);

	if (projection_mode == 0) {
		// Backlit glowing window glass mounted inside the 3D stone rose-window frame
		float w_alpha = ring_outer * clamp(glass_mask * 0.92 + 0.14, 0.0, 1.0);
		if (w_alpha < 0.02) {
			discard;
		}
		ALBEDO = glass_col * intensity * shimmer * (0.35 + 0.85 * arch_cut);
		ALPHA = w_alpha * 0.92;
	} else {
		// Soft luminous stained-glass mosaic projected onto dungeon flagstones
		float soft_edge = 1.0 - smoothstep(0.64, 1.0, r);
		float mosaic = clamp(glass_mask * (0.48 + 0.52 * arch_cut), 0.0, 1.0);
		float glow_halo = (1.0 - smoothstep(0.0, 0.98, r)) * 0.24;
		float a = (mosaic * soft_edge * 0.44 + glow_halo * 0.30) * intensity * shimmer;
		if (a < 0.008) {
			discard;
		}
		ALBEDO = glass_col * (0.78 + mosaic * 0.55) * intensity;
		ALPHA = clamp(a, 0.0, 0.58);
	}
}
