shader_type canvas_item;

// Silky-Smooth 4x4 Volumetric VFX Flipbook Shader (OpenGL 3.3 / gl_compatibility — 1 draw call!)
// Cross-fades frame N and N+1 so 16 Blender Cycles frames animate like locked 60 FPS fluid video!

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float grid_cols = 4.0;
uniform float grid_rows = 4.0;
uniform float hdr_boost : hint_range(0.5, 2.5) = 1.25;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

vec2 frame_uv(vec2 uv, float frame_idx) {
	float total = grid_cols * grid_rows;
	float f = clamp(floor(frame_idx), 0.0, total - 1.0);
	float col = mod(f, grid_cols);
	float row = floor(f / grid_cols);
	return (vec2(col, row) + uv) / vec2(grid_cols, grid_rows);
}

void fragment() {
	float total = grid_cols * grid_rows;
	float f_exact = clamp(progress, 0.0, 0.999) * (total - 1.0);
	float f0 = floor(f_exact);
	float f1 = min(f0 + 1.0, total - 1.0);
	float frac = fract(f_exact);

	vec4 c0 = texture(TEXTURE, frame_uv(UV, f0));
	vec4 c1 = texture(TEXTURE, frame_uv(UV, f1));
	vec4 c = mix(c0, c1, frac);

	if (c.a < 0.01) {
		discard;
	}
	// Smooth tail fade on the final 10% so even the last wisp dissolves cleanly
	float tail_fade = 1.0 - smoothstep(0.88, 1.0, progress);
	COLOR = vec4(c.rgb * tint.rgb * hdr_boost, c.a * tint.a * tail_fade);
}
