shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v7 — MetaHuman-Architecture Pure-Shadow 3D EyeOcclusion Shell
// Casts a rich, sculptural curved upper-eyelid & lash overhang shadow across the top ~26% of the eyeball
// and softens medial/lateral eye-socket corners (100% pure shadow — ZERO white cheek-crescent artifact!).
// UV.x = horizontal across eye [0=medial corner .. 1=lateral corner]
// UV.y = vertical [0=lower lid crease .. 0.5=iris midline .. 1=upper lash overhang]

uniform vec3 shadow_tint : source_color = vec3(0.075, 0.036, 0.048);
uniform float shadow_opacity : hint_range(0.0, 0.92) = 0.66;
uniform float lower_wet_line : hint_range(0.0, 1.2) = 0.0;
uniform float u_blink_fade : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float horiz_env = sin(clamp(UV.x, 0.0, 1.0) * 3.14159265);
	// Broad natural curved upper-lid & eyelash cast shadow dipping softly across top ~26% of iris & sclera!
	float arch_dip = 0.48 + 0.14 * (1.0 - horiz_env);
	float upper_sh = smoothstep(arch_dip, 0.94, UV.y) * smoothstep(0.0, 0.14, horiz_env);
	// Soft natural warm-plum medial & lateral canthus ambient corner depth (kills sterile bright white edges!)
	float corner_sh = (1.0 - smoothstep(0.04, 0.28, horiz_env)) * smoothstep(0.16, 0.86, UV.y) * 0.52;
	// Feather cleanly to 0 near the bottom margin (UV.y < 0.12) so squint/snarl NEVER projects shadows onto lower skin!
	float lower_fade = smoothstep(0.08, 0.22, UV.y);

	float occ_a = clamp((upper_sh * 0.94 + corner_sh * lower_fade) * shadow_opacity, 0.0, 0.78);
	// Fade smoothly out as eyelid closes during blinks/winces so closed lids stay 100% sunlit!
	float open_gate = 1.0 - smoothstep(0.36, 0.86, u_blink_fade);

	// v9 Razor-subtle glossy lower waterline tear-film meniscus strictly inside UV.y [0.11..0.17] (ZERO bright line!)
	float wet_a = 0.0;
	if (lower_wet_line > 0.01) {
		float band_y = smoothstep(0.11, 0.138, UV.y) * (1.0 - smoothstep(0.144, 0.17, UV.y));
		float lower_wet = band_y * pow(max(horiz_env, 0.0), 1.35) * lower_wet_line * open_gate;
		wet_a = clamp(lower_wet * 0.18, 0.0, 0.10);
	}

	float occ_eff = occ_a * open_gate;
	float wet_ratio = clamp(wet_a / max(occ_eff + wet_a, 0.001), 0.0, 1.0);
	vec3 col = mix(shadow_tint, vec3(0.56, 0.42, 0.44), wet_ratio);
	ALBEDO = col;
	ROUGHNESS = mix(0.76, 0.014, wet_ratio);
	METALLIC = 0.0;
	SPECULAR = mix(0.04, 0.96, wet_ratio);
	CLEARCOAT = wet_ratio;
	CLEARCOAT_ROUGHNESS = 0.010;
	EMISSION = vec3(0.0);
	ALPHA = clamp(occ_eff + wet_a, 0.0, 0.80);
}
