shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Kinetic Crucible v2.1 — Smooth Feathered Eyebrows, Wispy Eyelashes & Delicate Wet Tear-Film Meniscus Shader
// Eliminates solid-black marker alpha-cutout edges AND opaque white corner artifacts completely!

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_albedo_tex = true;
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_scale : hint_range(0.0, 1.5) = 0.94;
uniform bool is_tearline = false;
uniform float u_blink_fade : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_val : hint_range(0.02, 1.0) = 0.82;

void fragment() {
	if (is_tearline) {
		// Razor-delicate transparent wet lacrimal tear-film meniscus tapering smoothly to zero at corners!
		float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float fres = pow(1.0 - ndv, 2.8);
		float end_fade = sin(clamp(UV.x, 0.0, 1.0) * 3.14159265);
		float edge_v = sin(clamp(UV.y, 0.0, 1.0) * 3.14159265);
		ALBEDO = vec3(0.92, 0.80, 0.82);
		ALPHA = clamp((0.03 + fres * 0.24) * end_fade * edge_v * (1.0 - u_blink_fade), 0.0, 0.26);
		ROUGHNESS = 0.015;
		METALLIC = 0.0;
		SPECULAR = 1.0;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.012;
	} else {
		vec4 tex_c = has_albedo_tex ? texture(albedo_tex, UV) : vec4(1.0);
		ALBEDO = tex_c.rgb * albedo_color.rgb;
		ALPHA = clamp(tex_c.a * alpha_scale, 0.0, 0.98);
		ROUGHNESS = roughness_val;
		METALLIC = 0.0;
		SPECULAR = 0.14;
	}
}
