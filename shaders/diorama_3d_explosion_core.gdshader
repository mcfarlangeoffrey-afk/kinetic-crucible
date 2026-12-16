shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// Kinetic Crucible v2.1 — Blinding Ignition Flash Core Sphere Shader (Explosion Frames 0..6!)
// Soft Fresnel-feathered incandescent plasma sphere with turbulent radial fissures for punchy AgX bloom!

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec3 core_color : source_color = vec3(1.0, 0.96, 0.84);
uniform vec3 rim_color : source_color = vec3(1.0, 0.44, 0.06);
uniform float hdr_energy : hint_range(1.0, 12.0) = 6.2;

varying vec3 v_obj_pos;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1, 0, 0));
	float n010 = hash31(i + vec3(0, 1, 0));
	float n110 = hash31(i + vec3(1, 1, 0));
	float n001 = hash31(i + vec3(0, 0, 1));
	float n101 = hash31(i + vec3(1, 0, 1));
	float n011 = hash31(i + vec3(0, 1, 1));
	float n111 = hash31(i + vec3(1, 1, 1));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z
	);
}

void vertex() {
	v_obj_pos = VERTEX;
	float n = noise3(VERTEX * 3.8 + vec3(0.0, -progress * 4.5, progress * 2.5));
	VERTEX += NORMAL * (n - 0.5) * 0.18 * (0.4 + progress * 0.9);
}

void fragment() {
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float n1 = noise3(v_obj_pos * 4.6 + vec3(progress * 2.4, -progress * 5.2, 1.3));
	float n2 = noise3(v_obj_pos * 9.2 - vec3(progress * 3.8, progress * 2.1, -2.7));
	float turb = n1 * 0.65 + n2 * 0.35;

	// Soft luminous plasma orb that erodes into crackling hot tendrils as progress approaches 1.0!
	float body = pow(ndv, mix(1.35, 2.8, progress));
	float erode = smoothstep(progress * 0.85, progress * 0.85 + 0.34, turb * 0.72 + body * 0.62);
	float fade = pow(1.0 - progress, 1.55);
	float alpha = clamp(body * erode * fade, 0.0, 1.0);
	if (alpha < 0.01) {
		discard;
	}

	vec3 col = mix(rim_color, core_color, clamp(pow(ndv, 1.8) * (1.15 - progress * 0.65) + turb * 0.25, 0.0, 1.0));
	ALBEDO = col * hdr_energy * (1.25 - progress * 0.65);
	ALPHA = alpha;
}
