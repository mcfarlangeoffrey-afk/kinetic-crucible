shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible v2.1 — AAA Photorealistic Burning Floor Soot, Translucent Char & Fluid Ember Bed (Pass 3)
// Eliminates opaque flat-black Voronoi "lava plates" in favor of:
//  - Translucent, finely textured matte charcoal soot & subtle calcined ash letting carved flagstones show through
//  - Curl-advected fluid incandescent firelight pools & glowing micro-coal pockets (via 512px fluid_tex)
//  - Soft crimson-amber radiant heat bleed kissing the edges of every charred soot patch & warm floor bounce halo!

uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform sampler2D liquid_extra_tex : filter_linear, repeat_disable;
uniform sampler2D fluid_tex : filter_linear_mipmap, repeat_enable;

uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;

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

float fbm3(vec2 p) {
	float v = vnoise(p) * 0.54;
	v += vnoise(p * 2.18 + vec2(7.3, -4.1)) * 0.30;
	v += vnoise(p * 4.55 + vec2(-3.6, 9.7)) * 0.16;
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 grid_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 fov = texture(fov_tex, grid_uv).rgb;
	float vis = max(fov.r, pan_reveal);
	float expl = max(fov.g, vis);
	if (expl < 0.04) {
		discard;
	}

	float vis_mult = mix(0.28, 1.0, smoothstep(0.05, 0.65, vis));
	float field_d = texture(liquid_extra_tex, grid_uv).r;

	// Soft organic irregular shoreline (ZERO tile-grid corners!)
	float edge_n = fbm3(v_world_pos.xz * 0.95) - 0.5;
	float d_org = field_d + edge_n * 0.34;
	if (d_org < 0.12) {
		discard;
	}

	// 1. Soft outer warm firelight bounce apron + irregular translucent soot staining
	float glow_apron = smoothstep(0.12, 0.44, d_org) * (1.0 - smoothstep(0.42, 0.72, d_org));
	float soot_env = smoothstep(0.22, 0.56, d_org);
	float heat_core = smoothstep(0.36, 0.74, d_org);

	// 2. Multi-scale realistic soot & ash texture anchored to the stone floor (static char + fine soot grit!)
	float char_macro = fbm3(v_world_pos.xz * 1.15);
	float char_grit = fbm3(v_world_pos.xz * 4.6 + vec2(char_macro * 1.4, -char_macro * 1.1));
	float ash_dust = smoothstep(0.56, 0.88, char_grit) * smoothstep(0.20, 0.60, d_org) * (1.0 - heat_core * 0.65);

	// 3. Living curl-advected burning fluid pools & glowing ember pockets (NO chunky Voronoi lava plates!)
	float flicker = 0.84 + 0.12 * sin(TIME * 6.8 + v_world_pos.x * 1.9 - v_world_pos.z * 1.5)
	              + 0.06 * cos(TIME * 11.4 - v_world_pos.x * 2.8 + v_world_pos.z * 2.2);
	vec2 f_uv = v_world_pos.xz * 0.19;
	vec2 flow = texture(fluid_tex, f_uv * 0.85 + vec2(TIME * 0.045, -TIME * 0.055)).rg - 0.5;
	vec4 fl1 = texture(fluid_tex, f_uv * 1.25 + flow * 0.22 + vec2(-TIME * 0.065, TIME * 0.050));
	vec4 fl2 = texture(fluid_tex, f_uv * 2.15 - flow.yx * 0.18 + vec2(TIME * 0.095, -TIME * 0.080));

	float ember_wash = (fl1.r * 0.56 + fl2.r * 0.44) * heat_core;
	float hot_filaments = (fl1.b * 0.62 + fl2.b * 0.38) * smoothstep(0.28, 0.78, fl1.a * 0.6 + char_macro * 0.4) * heat_core;
	// Delicate pinpoint glowing embers nestled inside charred soot patches!
	vec2 c_grid = v_world_pos.xz * 4.2;
	vec2 c_id = floor(c_grid);
	vec2 c_f = fract(c_grid) - 0.5;
	float c_rnd = hash21(c_id);
	float coal_speck = 0.0;
	if (c_rnd > 0.70) {
		vec2 c_off = (vec2(hash21(c_id + vec2(3.1, 7.4)), hash21(c_id + vec2(9.2, 1.8))) - 0.5) * 0.58;
		float cd = length(c_f - c_off);
		float c_flk = 0.55 + 0.45 * sin(TIME * (4.0 + c_rnd * 6.0) + c_rnd * 45.0);
		coal_speck = (1.0 - smoothstep(0.03, 0.14, cd)) * c_flk * soot_env;
	}

	float fire_heat = clamp((ember_wash * 0.54 + hot_filaments * 0.88 + coal_speck * 0.75) * flicker, 0.0, 1.0);
	float bright_lick = smoothstep(0.68, 0.98, fire_heat * (0.76 + 0.24 * field_d));

	// 4. Photorealistic Soot Palette: warm charred charcoal + dusty slate ash + subtle deep-red heat bleed!
	// NEVER solid flat #000 tar — stays textured, matte, and semi-translucent so real flagstones show through!
	vec3 char_deep   = vec3(0.024, 0.018, 0.019);
	vec3 char_mid    = vec3(0.058, 0.044, 0.042);
	vec3 ash_fleck   = vec3(0.145, 0.132, 0.128);
	vec3 soot_col = mix(char_deep, char_mid, smoothstep(0.20, 0.85, char_grit * 0.65 + char_macro * 0.35));
	soot_col = mix(soot_col, ash_fleck, ash_dust * 0.42);
	// Warm dull crimson subsurface glow bleeding gently into soot right around hot flame bases
	float heat_bleed = smoothstep(0.10, 0.58, ember_wash + hot_filaments * 0.5) * soot_env;
	soot_col += vec3(0.28, 0.032, 0.004) * heat_bleed * flicker;

	// 5. AgX-calibrated molten furnace glow blending organically over the textured soot
	vec3 ember_crimson = vec3(0.78, 0.072, 0.004);
	vec3 ember_orange  = vec3(1.58, 0.32, 0.016);
	vec3 ember_gold    = vec3(2.35, 1.12, 0.16);

	vec3 glow_col = mix(ember_crimson, ember_orange, smoothstep(0.22, 0.64, fire_heat));
	glow_col = mix(glow_col, ember_gold, bright_lick);

	float fire_blend = smoothstep(0.16, 0.72, fire_heat);
	vec3 bed_col = mix(soot_col, glow_col, fire_blend);

	// Soft warm radiant bounce halo around the outer rim of the burning zone
	vec3 halo_col = vec3(0.95, 0.22, 0.020) * flicker;
	vec3 col = mix(halo_col, bed_col, smoothstep(0.18, 0.52, d_org));

	// Translucent organic soot opacity (0.36..0.58 in cool soot pockets -> real carved flagstones show through!)
	// Rising cleanly to ~0.88 strictly where blazing liquid fire & bright embers dominate!
	float soot_alpha = soot_env * mix(0.32, 0.58, char_macro * 0.60 + char_grit * 0.40);
	float fire_alpha = smoothstep(0.14, 0.78, fire_heat) * 0.86;
	float alpha = clamp(max(glow_apron * 0.28, max(soot_alpha, fire_alpha)), 0.0, 0.90) * smoothstep(0.04, 0.30, expl);

	ALBEDO = col * vis_mult;
	ALPHA = alpha;
}
