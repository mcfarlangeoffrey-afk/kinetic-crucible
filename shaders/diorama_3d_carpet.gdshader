shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.1 — Tier 1 Frayed, Tattered Woven Cathedral Rug Shader
// Renders rich oxblood-velvet tapestry rugs & doorway runners with:
//  - Seamless world-space tapestry UVs (zero tile seams across welded carpets!)
//  - Exact per-quad exposed-edge distances from UV (0..1) + COLOR (has_W, has_E, has_N, has_S)
//  - Tarnished antique-gold woven cathedral inner border (subtle diamond fretwork)
//  - Noise-warped organic tattered/frayed edges, individual tassel fringe strands & soft ground shadow
//  - Ash-worn battle-trampled pile patina & full 3D Fog of War / Blueprint integration

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform sampler2D carpet_burn_tex : hint_default_black, filter_linear, repeat_disable;

uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float uv_scale = 0.28;
uniform float normal_depth : hint_range(0.0, 2.5) = 1.35;
uniform vec3 biome_tint : source_color = vec3(0.96, 0.96, 1.0);
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec4 v_flags; // r=has_west, g=has_east, b=has_north, a=has_south (1.0=welded, 0.0=exposed edge)

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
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
	v_flags = COLOR;
}

void fragment() {
	// 1. Exact distance from exposed outer carpet edges (0.0 at outer quad rim -> 0.5+ inside!)
	float d_w = (v_flags.r < 0.5) ? UV.x : 2.0;
	float d_e = (v_flags.g < 0.5) ? (1.0 - UV.x) : 2.0;
	float d_n = (v_flags.b < 0.5) ? UV.y : 2.0;
	float d_s = (v_flags.a < 0.5) ? (1.0 - UV.y) : 2.0;
	float edge_x = min(d_w, d_e);
	float edge_z = min(d_n, d_s);
	float edge_d = min(edge_x, edge_z);
	// Coordinate running parallel to whichever outer edge is closest (for woven border & fringe threads)
	float along = (edge_x < edge_z) ? v_world_pos.z : v_world_pos.x;

	// 2. Organic world-space tattering, frayed notches & woven fringe strands
	vec2 wp = v_world_pos.xz;
	float n_macro = vnoise(wp * 1.15 + vec2(7.3, -4.1));
	float n_tear = vnoise(wp * 4.6 + vec2(-11.4, 9.2));
	float n_fine = vnoise(wp * 18.0 + vec2(3.7, 15.1));
	float n_ash = vnoise(wp * 0.52 + vec2(-5.2, 13.8));

	// 2b. Per-Tile Permanent Carpet Burn Mask (0.0=intact, 0.5=actively burning/charring, 1.0=burned to ash!)
	vec2 burn_uv = clamp(wp / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	float burn_v = texture(carpet_burn_tex, burn_uv).r;
	float burn_warped = burn_v + (n_tear - 0.5) * 0.28 + (n_fine - 0.5) * 0.12;
	float ash_cut = smoothstep(0.60, 0.80, burn_warped);
	if (ash_cut > 0.86) {
		discard;
	}
	float char_w = clamp(smoothstep(0.22, 0.68, burn_warped), 0.0, 1.0);
	float ember_rim = smoothstep(0.32, 0.54, burn_warped) * (1.0 - smoothstep(0.56, 0.78, burn_warped)) * smoothstep(0.30, 0.65, burn_v) * (1.0 - smoothstep(0.75, 0.96, burn_v));

	// Tattered edge offset: gentle organic waviness + occasional deeper worn notches
	float notch = smoothstep(0.62, 0.92, n_tear) * 0.048;
	float warp_d = edge_d - (n_macro - 0.5) * 0.028 - notch;
	float burn_fade = 1.0 - ash_cut;

	// Individual woven tassel fringe threads protruding ~4-6cm past the hem along exposed edges
	float thread_wave = sin(along * 74.0 + n_macro * 5.0) * 0.5 + 0.5;
	float thread_len = (0.032 + 0.028 * n_fine) * smoothstep(0.24, 0.72, thread_wave);
	float fabric_edge = 0.048; // inner cloth hem line inside the quad margin
	float cloth_mask = smoothstep(fabric_edge - 0.010, fabric_edge + 0.012, warp_d);
	float fringe_mask = smoothstep(fabric_edge - thread_len - 0.008, fabric_edge - thread_len + 0.006, warp_d) * (1.0 - cloth_mask) * smoothstep(0.24, 0.68, thread_wave);
	float rug_body = clamp(cloth_mask + fringe_mask * 0.86, 0.0, 1.0);

	// Soft dark grounding drop-shadow just outside the frayed edge onto stone flagstones
	float shadow_mask = smoothstep(fabric_edge - 0.044, fabric_edge - 0.004, warp_d) * (1.0 - rug_body);
	// Rare small moth/battle-worn thin hole near edges (strictly restrained so carpet reads intact & regal)
	float edge_wear = smoothstep(0.06, 0.24, edge_d);
	float thin_spot = (1.0 - edge_wear) * smoothstep(0.82, 0.96, n_tear * 0.65 + n_fine * 0.35) * 0.45;
	float alpha_raw = clamp(rug_body * (1.0 - thin_spot) + shadow_mask * 0.62, 0.0, 1.0);
	if (alpha_raw < 0.03) {
		discard;
	}

	// 3. Seamless World-Space Tapestry PBR Maps (oxblood velvet pile + metallic gold griffin filigree)
	vec2 sample_uv = wp * uv_scale;
	vec3 alb = texture(albedo_tex, sample_uv).rgb;
	vec3 nrm_map = texture(normal_tex, sample_uv).rgb;
	vec3 orm = texture(orm_tex, sample_uv).rgb;

	// Warm regal oxblood lift + subtle biome harmony + centuries-old battle-dust / foot-traffic patina
	vec3 b_tint = mix(vec3(1.0), biome_tint, 0.35);
	alb *= b_tint * vec3(1.24, 1.02, 0.96) * mix(0.84, 1.12, n_macro);
	// Subtle ash & stone-dust wear smudges across heavily walked patches
	float dust_w = smoothstep(0.56, 0.88, n_ash * 0.65 + n_tear * 0.35) * 0.28;
	alb = mix(alb, vec3(0.14, 0.13, 0.135), dust_w);

	float ao = orm.r;
	float rough = clamp(orm.g + dust_w * 0.25, 0.30, 0.98);
	float metal = orm.b;

	// 4. Woven Cathedral Inner Border (dark braided hem + tarnished antique-gold geometric diamond trim!)
	float outer_hem = smoothstep(0.045, 0.060, warp_d) * (1.0 - smoothstep(0.078, 0.094, warp_d));
	float gold_band_o = smoothstep(0.092, 0.104, warp_d) * (1.0 - smoothstep(0.114, 0.126, warp_d));
	float gold_band_i = smoothstep(0.162, 0.172, warp_d) * (1.0 - smoothstep(0.180, 0.192, warp_d));
	float mid_strip = smoothstep(0.116, 0.128, warp_d) * (1.0 - smoothstep(0.158, 0.170, warp_d));
	// Repeating woven diamond / chevron filigree inside the border channel
	float pat_u = abs(fract(along * 3.4) - 0.5) * 2.0;
	float pat_v = abs((warp_d - 0.143) / 0.022);
	float diamond = 1.0 - smoothstep(0.62, 0.92, pat_u + pat_v);
	float border_wear = 1.0 - smoothstep(0.68, 0.92, n_tear * 0.7 + n_ash * 0.3) * 0.65;
	float gold_trim = clamp((gold_band_o + gold_band_i * 0.85 + mid_strip * diamond * 0.88) * border_wear, 0.0, 1.0) * cloth_mask;

	// Darken hem and inner border channel for deep woven tapestry contrast
	alb *= mix(1.0, 0.58, outer_hem * 0.85 + mid_strip * 0.45);
	// Tarnished antique cathedral gold embroidery (warm low-sat gold catching torchlight — zero neon!)
	vec3 antique_gold = vec3(0.46, 0.34, 0.15) * mix(0.78, 1.16, n_fine);
	alb = mix(alb, antique_gold, gold_trim * 0.88);
	rough = mix(rough, 0.40, gold_trim * 0.78);
	metal = max(metal, gold_trim * 0.64);

	// Frayed tassel fringe threads (aged dusky gold & darkened oxblood wool threads)
	vec3 fringe_col = mix(vec3(0.18, 0.09, 0.08), vec3(0.36, 0.27, 0.14), smoothstep(0.35, 0.78, n_fine));
	alb = mix(fringe_col, alb, cloth_mask);
	rough = mix(0.92, rough, cloth_mask);
	metal *= cloth_mask;

	// Dark grounding drop-shadow rim underneath the frayed border
	vec3 shadow_col = vec3(0.014, 0.015, 0.020);
	alb = mix(shadow_col, alb, rug_body);
	// Singed charcoal blackening along burning & burned carpet margins
	alb = mix(alb, vec3(0.028, 0.024, 0.022), char_w * 0.92);
	rough = mix(rough, 0.98, char_w);
	metal *= (1.0 - char_w);
	ao *= mix(0.45, 1.0, smoothstep(0.04, 0.14, warp_d));

	// 5. Real-Time Smooth 3D Fog of War + Hitman Blueprint Memory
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
	vec3 final_emit = vec3(1.15, 0.42, 0.08) * ember_rim * smoothstep(0.08, 0.60, vis);
	if (bp > 0.05 && expl < 0.55 && pan_reveal < 0.5) {
		float bp_w = bp * (1.0 - smoothstep(0.15, 0.55, expl));
		final_alb = mix(final_alb, vec3(0.14, 0.28, 0.48) * 0.55, bp_w * 0.65);
		final_emit += vec3(0.04, 0.11, 0.22) * bp_w;
	}

	ALBEDO = final_alb;
	NORMAL_MAP = nrm_map;
	NORMAL_MAP_DEPTH = normal_depth * rug_body * (1.0 - char_w * 0.65) * mix(0.35, 1.0, smoothstep(0.05, 0.5, expl));
	AO = ao;
	AO_LIGHT_AFFECT = 0.84;
	ROUGHNESS = mix(0.94, rough, smoothstep(0.05, 0.5, expl));
	METALLIC = metal * smoothstep(0.1, 0.6, expl);
	EMISSION = final_emit;
	ALPHA = alpha_raw * burn_fade * smoothstep(0.01, 0.18, max(expl, bp * 0.6));
}
