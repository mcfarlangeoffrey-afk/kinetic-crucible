shader_type canvas_item;

// AAA 2D-Lit Chiaroscuro 3D-to-2D Character & Prop Shader (Godot 4.7 gl_compatibility)
// - Receives real 2D PointLight2D torchlight, LightOccluder2D wall shadows, & AmbientDarkness
// - Soft-shoulder highlight compression prevents nearby lanterns from blowing out pre-lit 3D armor/wood!
// - Crisp unlit 1px dark ink silhouette outline + warm chiaroscuro wrap + selective HDR emissives!

uniform vec4 outline_color : source_color = vec4(0.03, 0.035, 0.06, 0.96);
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float rim_boost : hint_range(0.0, 1.0) = 0.22;
uniform float emissive_strength : hint_range(0.0, 2.5) = 0.0;
uniform vec3 emissive_tint : source_color = vec3(1.0, 0.85, 0.65);

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 px = TEXTURE_PIXEL_SIZE;
	if (c.a < 0.25) {
		float a = max(
			max(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
			max(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a)
		);
		if (a > 0.35) {
			NORMAL = vec3(0.0, 0.0, 1.0);
			COLOR = outline_color * vec4(1.0, 1.0, 1.0, v_modulate.a);
		} else {
			discard;
		}
	} else {
		// Sculpted pseudo-3D cylindrical normal so adjacent 2D torchlight wraps naturally across the figurine
		NORMAL = normalize(vec3((UV.x - 0.5) * 1.1, (UV.y - 0.5) * 0.85 - 0.20, 0.85));
		vec3 rgb = c.rgb * v_modulate.rgb;
		rgb = mix(rgb, vec3(1.0, 0.96, 0.90), hit_flash);
		if (emissive_strength > 0.001) {
			float peak = max(rgb.r, max(rgb.g, rgb.b));
			float sat = peak - min(rgb.r, min(rgb.g, rgb.b));
			float em_mask = smoothstep(0.70, 0.96, peak) * smoothstep(0.18, 0.52, sat);
			vec3 self_col = mix(emissive_tint, rgb, 0.65);
			rgb += self_col * emissive_strength * em_mask;
		}
		COLOR = vec4(rgb, c.a * v_modulate.a);
	}
}

void light() {
	// Keep 1px dark ink outline razor-crisp and unblown even directly next to bright torches
	float base_luma = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	if (base_luma < 0.065) {
		LIGHT = vec4(0.0, 0.0, 0.0, LIGHT_COLOR.a);
	} else {
		float ndl = max(0.0, dot(NORMAL, LIGHT_DIRECTION));
		float wrap = clamp((ndl + 0.45) / 1.45, 0.0, 1.0);
		float rim = pow(clamp(1.0 - max(0.0, NORMAL.z), 0.0, 1.0), 2.2) * rim_boost;
		// Soft-shoulder energy compression: since 3D rigs already carry internal 3D shading,
		// compress close-range PointLight2D energy so the Hero/Props warm up richly without blowing out!
		float e_comp = (LIGHT_ENERGY * 0.52) / (1.0 + LIGHT_ENERGY * 0.52);
		// Preserve true painted material hues (steel, leather, gold) while blending warm/cool torch tint
		float l_lum = dot(LIGHT_COLOR.rgb, vec3(0.299, 0.587, 0.114));
		vec3 tinted_light = mix(vec3(l_lum), LIGHT_COLOR.rgb, 0.60);
		LIGHT = vec4(tinted_light * COLOR.rgb * e_comp * (wrap + rim * 0.55), LIGHT_COLOR.a);
	}
}
