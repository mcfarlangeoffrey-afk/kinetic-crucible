shader_type canvas_item;

uniform float sway_amp = 1.4;
uniform float sway_speed = 4.2;
uniform float phase_offset = 0.0;

void vertex() {
	// Only sway the upper portion of the sprite (UV.y == 0 is top, UV.y == 1 is grounded base!)
	float weight = clamp(1.0 - UV.y, 0.0, 1.0);
	weight = weight * weight;
	VERTEX.x += sin(TIME * sway_speed + phase_offset + UV.y * 4.0) * sway_amp * weight;
}
