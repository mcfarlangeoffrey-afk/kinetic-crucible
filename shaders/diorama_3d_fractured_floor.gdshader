shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible — Grounded Fractured Stone Floor Slab Shader
// Used for CRUMBLING_SLAB obstacles and Weak Fractured Ledges (W):
//  - Samples the real dungeon floor PBR albedo/normal/ORM so the stone blends seamlessly with adjacent flagstones
//  - Carves sharp multi-branching Voronoi stone fractures + hairline spiderweb stress cracks + chipped stone bevel edges
//  - Pure dark abyssal fissures when intact (zero tacky neon bars); warm dust/stress undertone pulses only when SHAKING

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float uv_scale = 0.19;
uniform float normal_depth : hint_range(0.0, 2.5) = 1.65;
uniform vec3 biome_tint : source_color = vec3(0.95, 0.97, 1.04);
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;
uniform float shake_heat : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_norm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 an = abs(v_world_norm);
	vec2 sample_uv = (an.y >= an.x && an.y >= an.z)
		? (v_world_pos.xz * uv_scale)
		: ((an.x >= an.z) ? vec2(v_world_pos.z, -v_world_pos.y) * uv_scale : vec2(v_world_pos.x, -v_world_pos.y) * uv_scale);

	vec3 alb = texture(albedo_tex, sample_uv).rgb;
	vec3 nrm_map = texture(normal_tex, sample_uv).rgb;
	vec4 orm_s = texture(orm_tex, sample_uv);
	vec3 orm = orm_s.rgb;

	// World-space macro stone breakup & fracture network via cached 256px noise_lut (0 Voronoi loops!)
	vec2 wp = v_world_pos.xz;
	vec4 wn = texture(noise_lut, wp * 0.036);
	float lut_ok = step(wn.r + wn.b, 1.98);
	float m1 = mix(0.5, wn.r, lut_ok);
	float m2 = mix(0.5, wn.g, lut_ok);
	alb *= biome_tint * mix(0.84, 1.08, m1 * 0.6 + m2 * 0.4);

	float ao = orm.r;
	float rough = clamp(orm.g + 0.08, 0.35, 0.98);
	float metal = orm.b * 0.5;

	// Multi-scale jagged stone fracture pattern on top face (and fractured side lips) via tileable Voronoi LUT.b
	vec4 s_warp = texture(noise_lut, wp * 0.26 + vec2(0.19, 0.46));
	vec2 warp = (vec2(s_warp.r, s_warp.g) - 0.5) * 0.032 * lut_ok;
	float fine_j = (s_warp.a - 0.5) * 0.065 * lut_ok;

	// Primary deep fracture network + secondary hairline spiderweb stress cracks (2 fast LUT taps vs 18 Voronoi cells!)
	float ed_main = mix(0.35, texture(noise_lut, wp * 0.182 + warp).b, lut_ok) + fine_j;
	float ed_hair = mix(0.35, texture(noise_lut, wp * 0.394 + warp * 1.35 + vec2(0.37, -0.21)).b, lut_ok) + fine_j * 0.65;

	float top_mask = smoothstep(0.35, 0.75, an.y);
	// Local tile edge darkening so the broken slab silhouette reads cleanly against neighboring intact stone
	vec2 tile_f = abs(fract(wp * 0.5) - 0.5) * 2.0; // 0 at tile center -> 1 at 2.0m tile boundary
	float rim_d = max(tile_f.x, tile_f.y);
	float outer_seam = smoothstep(0.88, 0.99, rim_d + fine_j * 0.8) * top_mask;

	// Main deep fissure trench + crisp light-catching chipped stone bevel along each crack edge
	float crack_deep = (1.0 - smoothstep(0.018, 0.085, ed_main)) * top_mask;
	float crack_bevel = smoothstep(0.055, 0.095, ed_main) * (1.0 - smoothstep(0.095, 0.165, ed_main)) * top_mask;
	float crack_hair = (1.0 - smoothstep(0.008, 0.044, ed_hair)) * top_mask * 0.78;
	float total_crack = clamp(crack_deep + crack_hair * 0.72 + outer_seam * 0.88, 0.0, 1.0);

	// Slightly weathered/dusty fractured stone body with pale chipped stone highlights flanking cracks
	vec3 chipped_stone = alb * 1.42 + vec3(0.07, 0.068, 0.064);
	alb = mix(alb * 0.92, chipped_stone, crack_bevel * 0.65);

	// Deep recessed fissure interior (near-black stone void shadow)
	vec3 crack_void = vec3(0.015, 0.017, 0.022);
	alb = mix(alb, crack_void, total_crack * 0.96);
	ao = mix(ao, 0.08, total_crack);
	rough = mix(rough, 0.98, clamp(total_crack + crack_bevel * 0.4, 0.0, 1.0));
	metal *= (1.0 - total_crack);

	// Subtle warm abyssal stress pulse ONLY deep inside fissures when slab is actively shaking/failing!
	vec3 stress_emit = vec3(0.95, 0.46, 0.14) * crack_deep * shake_heat * 1.35;

	// Real-time 3D Fog of War + Hitman Blueprint Memory
	vec2 fov_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 fov = texture(fov_tex, fov_uv).rgb;
	float vis = max(fov.r, pan_reveal);
	float expl = max(fov.g, vis);
	float bp = fov.b;

	float vis_mult = mix(0.04, mix(0.38, 1.0, smoothstep(0.05, 0.60, vis)), smoothstep(0.02, 0.42, expl));
	vec3 final_alb = alb * vis_mult;
	if (expl > 0.05 && vis < 0.85) {
		float mem_w = smoothstep(0.05, 0.45, expl) * (1.0 - smoothstep(0.15, 0.80, vis));
		float ml = dot(final_alb, vec3(0.299, 0.587, 0.114));
		final_alb = mix(final_alb, vec3(ml * 0.78, ml * 0.88, ml * 1.12), mem_w * 0.45);
	}
	vec3 final_emit = stress_emit * smoothstep(0.05, 0.55, vis);
	if (bp > 0.05 && expl < 0.55 && pan_reveal < 0.5) {
		float bp_w = bp * (1.0 - smoothstep(0.15, 0.55, expl));
		final_alb = mix(final_alb, vec3(0.14, 0.28, 0.48) * 0.55, bp_w * 0.65);
		final_emit += vec3(0.04, 0.11, 0.22) * bp_w;
	}

	float mortar_cav = smoothstep(0.08, 0.48, orm_s.a);
	float expl_w = smoothstep(0.05, 0.5, expl);
	ALBEDO = final_alb;
	NORMAL_MAP = nrm_map;
	NORMAL_MAP_DEPTH = normal_depth * (1.0 - crack_deep * 0.65) * mix(0.35, 1.0, expl_w);
	AO = ao;
	AO_LIGHT_AFFECT = 0.88;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = mix(0.14, 0.60, mortar_cav * (1.0 - total_crack)) * mix(0.35, 1.0, expl_w);
	EMISSION = final_emit;
}
