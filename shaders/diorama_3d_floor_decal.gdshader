shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.1 — Batched World-Space Storytelling Floor Decals (1 Draw Call!)
// Vertex COLOR packs: R = Archetype (0.0 Soot, 0.33 Cracks/Dust, 0.66 Moss/Seepage, 1.0 Scuff/Ichor),
//                     G = Opacity, B = Deterministic Seed.

uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float pan_reveal = 0.0;

varying vec3 v_world_pos;
varying vec4 v_col;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_col = COLOR;
}

void fragment() {
	vec2 fov_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 fov_s = texture(fov_tex, fov_uv).rgb;
	float vis = max(fov_s.r, max(fov_s.g * 0.62, max(fov_s.b * 0.42, pan_reveal * 0.90)));
	if (vis < 0.04) {
		discard;
	}

	float kind = v_col.r;
	float op_mult = v_col.g;
	float seed = v_col.b * 37.0;

	vec2 p = (UV - 0.5) * 2.0;
	vec2 wp = v_world_pos.xz * 0.22 + vec2(seed * 0.073, seed * 0.107);
	vec4 s1 = texture(noise_lut, wp);
	float lut_ok = step(s1.r + s1.b, 1.98);
	float n1 = mix(0.5, s1.r, lut_ok);
	vec4 s2 = texture(noise_lut, wp * 2.25 + vec2(n1 * 0.24, -n1 * 0.18));
	float n2 = mix(0.5, s2.r * 0.62 + s2.g * 0.38, lut_ok);

	// Domain-warped organic radial falloff (zero circular sticker edges!)
	vec2 p_warp = p + (vec2(n1, n2) - 0.5) * 0.58;
	float r = length(p_warp);
	float mask = 1.0 - smoothstep(0.32, 0.98, r);

	vec3 alb = vec3(0.05);
	float rough = 0.92;
	float alpha = 0.0;

	if (kind < 0.17) {
		// 0: Charred Soot & Ash Halo (under Braziers, Sconces, Forge Anvils)
		float core = 1.0 - smoothstep(0.08, 0.62, r);
		float ash_ring = smoothstep(0.28, 0.72, r) * mask * smoothstep(0.36, 0.74, n2);
		alb = mix(vec3(0.16, 0.145, 0.135), vec3(0.025, 0.024, 0.028), core);
		alb = mix(alb, vec3(0.24, 0.22, 0.20), ash_ring * 0.45);
		alpha = (core * 0.74 + mask * n1 * 0.36) * op_mult;
		rough = 0.95;
	} else if (kind < 0.50) {
		// 1: Weathered Flagstone Cracks & Settled Stone Dust (crisp Voronoi LUT.b vs 2x 3-oct FBM loops!)
		vec2 cp = p * 0.22 + vec2(n1 * 0.075, n2 * 0.075) + vec2(seed * 0.037, -seed * 0.029);
		float ed1 = mix(0.5, texture(noise_lut, cp).b, lut_ok);
		float ed2 = mix(0.5, texture(noise_lut, cp * 1.85 + vec2(0.31, 0.57)).b, lut_ok);
		float crack = (1.0 - smoothstep(0.012, 0.082, min(ed1, ed2 * 1.15))) * (1.0 - smoothstep(0.45, 0.96, length(p)));
		float dust = smoothstep(0.42, 0.78, n2) * mask * 0.44;
		alb = mix(vec3(0.28, 0.26, 0.23), vec3(0.022, 0.022, 0.028), clamp(crack * 1.35, 0.0, 1.0));
		alpha = max(crack * 0.88, dust) * op_mult;
		rough = 0.94;
	} else if (kind < 0.83) {
		// 2: Damp Moss & Mineral Seepage Stains (near Water Grates, Chasms, Sunken Basins, damp corners)
		float seep = mask * smoothstep(0.30, 0.72, n1);
		float moss_tuft = mask * smoothstep(0.52, 0.78, n2);
		vec3 seep_col = vec3(0.055, 0.068, 0.064);
		vec3 moss_col = mix(vec3(0.075, 0.115, 0.052), vec3(0.145, 0.195, 0.082), n1);
		alb = mix(seep_col, moss_col, smoothstep(0.18, 0.65, moss_tuft));
		alpha = max(seep * 0.54, moss_tuft * 0.82) * op_mult;
		rough = mix(0.32, 0.92, smoothstep(0.15, 0.65, moss_tuft));
	} else {
		// 3: Dark Battle-Worn Scuffs & Dried Ichor / Oil Stains (guardrooms & Boss arena)
		float stain = mask * smoothstep(0.34, 0.72, n1 * 0.6 + n2 * 0.4);
		float core_d = smoothstep(0.55, 0.82, n2) * mask;
		alb = mix(vec3(0.07, 0.042, 0.040), vec3(0.16, 0.036, 0.036), core_d);
		alpha = stain * 0.72 * op_mult;
		rough = mix(0.68, 0.36, core_d);
	}

	alpha = clamp(alpha * vis, 0.0, 0.90);
	if (alpha < 0.02) {
		discard;
	}

	ALBEDO = alb * mix(0.55, 1.0, vis);
	ROUGHNESS = rough;
	METALLIC = 0.0;
	ALPHA = alpha;
}
