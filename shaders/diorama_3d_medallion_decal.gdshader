shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible — Phase 3B ("Foundry Grandeur") 2x2 PBR Floor Medallion & Inlay Decals
// Strictly 1 MultiMeshInstance3D draw call, ZERO discard, ZERO exp()/pow() in light().
// INSTANCE_CUSTOM packs (u0, v0, du, dv) in top-left UV space (0..1):
//   Q(0,0) (0.0, 0.0, 0.5, 0.5) — Foundry Crucible Compass/Anvil Medallion
//   Q(1,0) (0.5, 0.0, 0.5, 0.5) — Foundry Forged Cast-Iron Ember Drain Grate
//   Q(0,1) (0.0, 0.5, 0.5, 0.5) — Foundry Cracked Slag Anchor Plate
//   Q(1,1) (0.5, 0.5, 0.5, 0.5) — Ch. I-IV Abbey Limestone & Bronze Quatrefoil Seal

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D fov_tex : hint_default_white, filter_linear, repeat_disable;
uniform sampler2D gi_tex : hint_default_black, filter_linear, repeat_disable;

uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;
uniform float gi_strength : hint_range(0.0, 2.5) = 0.85;
uniform float decal_opacity : hint_range(0.0, 1.0) = 0.94;
uniform float atlas_inset : hint_range(0.0, 0.04) = 0.004;
uniform float normal_depth : hint_range(0.0, 2.0) = 1.05;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.85;
uniform float rough_bias : hint_range(-0.3, 0.3) = 0.02;
uniform float ember_glow_strength : hint_range(0.0, 1.5) = 0.65;
uniform vec3 albedo_tint : source_color = vec3(0.92, 0.90, 0.88);

varying vec3 v_world_pos;
varying vec4 v_uv_rect;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Guard against unset custom data (fallback to Q(1,1) neutral seal).
	vec4 cr = INSTANCE_CUSTOM;
	bool valid_rect = (cr.z > 0.05 && cr.w > 0.05);
	v_uv_rect = valid_rect ? cr : vec4(0.5, 0.5, 0.5, 0.5);
}

void fragment() {
	// Inset-padded quadrant UV lookup prevents mip/anisotropic cross-quadrant atlas bleed.
	vec2 pad = vec2(atlas_inset);
	vec2 inner_span = max(v_uv_rect.zw - pad * 2.0, vec2(0.001));
	vec2 atlas_uv = v_uv_rect.xy + pad + clamp(UV, vec2(0.0), vec2(1.0)) * inner_span;

	vec4 alb_s = texture(albedo_tex, atlas_uv);
	vec3 orm_s = texture(orm_tex, atlas_uv).rgb;
	vec3 nrm_s = texture(normal_tex, atlas_uv).rgb;

	// Fog-of-war visibility & cool explored memory parity with diorama_3d_world.gdshader (no discard!).
	vec2 fov_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 fov = texture(fov_tex, fov_uv).rgb;
	float vis = max(fov.r, pan_reveal);
	float expl = max(fov.g, vis);
	float vis_mult = mix(0.04, mix(0.38, 1.0, smoothstep(0.05, 0.60, vis)), smoothstep(0.02, 0.42, expl));
	float vis_fade = smoothstep(0.02, 0.35, expl);

	vec3 alb = alb_s.rgb * albedo_tint * vis_mult;
	if (expl > 0.05 && vis < 0.85) {
		float mem_w = smoothstep(0.05, 0.45, expl) * (1.0 - smoothstep(0.15, 0.80, vis));
		float ml = dot(alb, vec3(0.299, 0.587, 0.114));
		alb = mix(alb, vec3(ml * 0.78, ml * 0.88, ml * 1.12), mem_w * 0.45);
	}

	float ao = mix(1.0, orm_s.r, ao_strength);
	vec3 em = vec3(0.0);

	if (gi_strength > 0.001) {
		vec4 gi_s = texture(gi_tex, fov_uv);
		vec3 gi_col = gi_s.rgb * 2.0 * gi_strength;
		float gi_ao = mix(0.46, 1.0, clamp((gi_s.a - 0.25) * 1.333333, 0.0, 1.0));
		ao *= gi_ao;
		vec3 gi_emit = gi_col * max(alb, vec3(0.055) * vis_mult) * vis_mult * 0.72 * ao;
		em += gi_emit / (vec3(1.0) + gi_emit * 0.55);
	}

	// Subtle amber ember warmth strictly inside Foundry Q(1,0) drain grate recess (0 blown white).
	float is_grate = step(0.25, v_uv_rect.x) * (1.0 - step(0.25, v_uv_rect.y));
	if (is_grate > 0.5 && ember_glow_strength > 0.001) {
		float warm_dom = alb_s.r - max(alb_s.g * 1.35, alb_s.b * 2.2);
		float ember_mask = smoothstep(0.035, 0.18, warm_dom) * smoothstep(0.045, 0.22, alb_s.r);
		float pulse = 0.88 + 0.12 * sin(TIME * 2.6 + dot(v_world_pos.xz, vec2(0.73, 1.19)));
		vec3 ember_col = vec3(1.10, 0.30, 0.045) * (ember_mask * ember_glow_strength * pulse * alb_s.a * vis_mult);
		em += min(ember_col, vec3(0.72, 0.22, 0.04));
	}

	ALBEDO = alb;
	ROUGHNESS = clamp(orm_s.g + rough_bias, 0.24, 0.96);
	METALLIC = clamp(orm_s.b, 0.0, 0.82);
	SPECULAR = 0.42;
	AO = clamp(ao, 0.28, 1.0);
	AO_LIGHT_AFFECT = 0.72;
	NORMAL_MAP = nrm_s;
	NORMAL_MAP_DEPTH = normal_depth;
	EMISSION = em;
	ALPHA = clamp(alb_s.a * decal_opacity * vis_fade, 0.0, 0.96);
}
