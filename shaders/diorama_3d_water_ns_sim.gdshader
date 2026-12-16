shader_type canvas_item;
render_mode blend_disabled, unshaded;

// Kinetic Crucible v2.2 — AAA 512x512 Camera-Centered Unified Multi-Fluid Navier-Stokes PDE Solver (RGBA16F)
// Covers a crisp 28m x 28m world window around the camera (~5.5cm/texel — 6x finer than map-wide sim!)
// simulating Water (R), Heavy Viscous Crude Oil (G), and Reactive Corrosive Acid (B) in ONE shared pass
// with texel-snapped zero-blur scrolling, 9-tap isotropic Laplacian (ZERO diagonal washboard ringing!),
// Neumann solid-wall reflections off liquid_tex, per-fluid wave-speed/viscosity/foam physics, and up to
// 16 live world-space impulses (boot-scale alternating wading wakes, waterfall plunges, splashes, blasts!).
//
// Channel encoding (bias-encoded around 0.5 with blend_disabled + transparent_bg=true):
//   R = wave height h       (0.5 = calm, [0..1] -> [-1..+1])
//   G = flow velocity vx    (0.5 = still, [0..1] -> [-1..+1])
//   B = flow velocity vz    (0.5 = still, [0..1] -> [-1..+1])
//   A = high-energy splash/plunge/sizzle foam ([0..1])

uniform sampler2D prev_sim_tex : filter_linear, repeat_disable;
uniform sampler2D liquid_tex : filter_linear, repeat_disable;

uniform vec2 sim_size = vec2(512.0, 512.0);
uniform vec2 ns_origin_xz = vec2(0.0, 0.0);
uniform float ns_span_m = 28.0;
uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform vec2 scroll_delta_uv = vec2(0.0, 0.0);

uniform float dt : hint_range(0.001, 0.03) = 0.016;
uniform float reset_sim : hint_range(0.0, 1.0) = 0.0;
uniform int impulse_count = 0;
uniform vec4 impulse_pos_rad[16];  // xy = local sim uv [0..1], z = radius_uv, w = foam_inject
uniform vec4 impulse_vel_amp[16];  // xy = vel_xz, z = height_push, w = radial_push

vec4 decode_state(vec4 raw) {
	return vec4((raw.r - 0.5) * 2.0, (raw.g - 0.5) * 2.0, (raw.b - 0.5) * 2.0, raw.a);
}

vec4 sample_prev(vec2 uv) {
	if (uv.x < 0.002 || uv.x > 0.998 || uv.y < 0.002 || uv.y > 0.998) {
		return vec4(0.0);
	}
	return decode_state(texture(prev_sim_tex, uv));
}

vec3 sample_liquid_rgb(vec2 local_uv) {
	vec2 world_xz = ns_origin_xz + local_uv * ns_span_m;
	vec2 map_uv = world_xz / max(map_size_3d, vec2(1.0));
	if (map_uv.x < 0.001 || map_uv.x > 0.999 || map_uv.y < 0.001 || map_uv.y > 0.999) {
		return vec3(0.0);
	}
	return texture(liquid_tex, map_uv).rgb;
}

float sample_liquid_mask(vec2 local_uv) {
	vec3 liq = sample_liquid_rgb(local_uv);
	return max(liq.r, max(liq.g, liq.b));
}

void fragment() {
	if (reset_sim > 0.5) {
		COLOR = vec4(0.5, 0.5, 0.5, 0.0);
	} else {
		vec2 uv = UV;
		vec2 px = 1.0 / max(sim_size, vec2(32.0));
		vec3 liq_rgb = sample_liquid_rgb(uv);
		float liq_c = max(liq_rgb.r, max(liq_rgb.g, liq_rgb.b));
		float w_c = smoothstep(0.24, 0.42, liq_c);

		if (w_c < 0.02) {
			COLOR = vec4(0.5, 0.5, 0.5, 0.0);
		} else {
			// Per-fluid physical PDE constants cleanly weighted by dominant fluid (R=Water, G=Oil, B=Acid)
			vec3 fw_raw = liq_rgb * liq_rgb;
			vec3 fw = fw_raw / max(fw_raw.r + fw_raw.g + fw_raw.b, 0.0001);

			float c_vel      = dot(fw, vec3(28.0,  12.5,  22.0));
			float c_h        = dot(fw, vec3(26.0,  11.5,  20.5));
			float nu_v       = dot(fw, vec3(0.16,  0.28,  0.19));
			float nu_h       = dot(fw, vec3(0.17,  0.26,  0.19));
			float damp_v     = dot(fw, vec3(0.960, 0.928, 0.952));
			float damp_h     = dot(fw, vec3(0.966, 0.936, 0.958));
			float foam_gain  = dot(fw, vec3(0.85,  0.0,   1.15));
			float foam_decay = dot(fw, vec3(0.895, 0.82,  0.915));
			float foam_allow = clamp(foam_gain / 0.85, 0.0, 1.0);

			// Texel-snapped scrolled previous UV (exact integer texel shift -> ZERO blur/swimming!)
			vec2 p_uv = uv + scroll_delta_uv;
			vec4 s_c = sample_prev(p_uv);

			// 9-tap isotropic neighborhood (cardinal + diagonal -> eliminates all 45-deg washboard striping!)
			vec2 u_l = vec2(-px.x, 0.0);
			vec2 u_r = vec2(px.x, 0.0);
			vec2 u_u = vec2(0.0, -px.y);
			vec2 u_d = vec2(0.0, px.y);

			float wl = step(0.24, sample_liquid_mask(uv + u_l));
			float wr = step(0.24, sample_liquid_mask(uv + u_r));
			float wu = step(0.24, sample_liquid_mask(uv + u_u));
			float wd = step(0.24, sample_liquid_mask(uv + u_d));

			vec4 s_l = mix(vec4(s_c.x, -s_c.y * 0.45, s_c.z, s_c.w), sample_prev(p_uv + u_l), wl);
			vec4 s_r = mix(vec4(s_c.x, -s_c.y * 0.45, s_c.z, s_c.w), sample_prev(p_uv + u_r), wr);
			vec4 s_u = mix(vec4(s_c.x, s_c.y, -s_c.z * 0.45, s_c.w), sample_prev(p_uv + u_u), wu);
			vec4 s_d = mix(vec4(s_c.x, s_c.y, -s_c.z * 0.45, s_c.w), sample_prev(p_uv + u_d), wd);

			vec4 s_lu = mix(s_c, sample_prev(p_uv + u_l + u_u), wl * wu);
			vec4 s_ru = mix(s_c, sample_prev(p_uv + u_r + u_u), wr * wu);
			vec4 s_ld = mix(s_c, sample_prev(p_uv + u_l + u_d), wl * wd);
			vec4 s_rd = mix(s_c, sample_prev(p_uv + u_r + u_d), wr * wd);

			// 1. Semi-Lagrangian Navier-Stokes Advection along live velocity field (vx, vz)
			vec2 back_puv = p_uv - s_c.yz * (dt * 0.14);
			vec2 back_uv = uv - s_c.yz * (dt * 0.14);
			float w_back = step(0.24, sample_liquid_mask(back_uv));
			vec4 s_adv = mix(s_c, sample_prev(back_puv), w_back);

			// 2. Isotropic 9-Tap Pressure Gradient & Viscous Laplacian (silky circular wave rings!)
			float dh_dx = ((s_r.x - s_l.x) * 2.0 + (s_ru.x - s_lu.x) + (s_rd.x - s_ld.x)) * 0.125;
			float dh_dz = ((s_d.x - s_u.x) * 2.0 + (s_ld.x - s_lu.x) + (s_rd.x - s_ru.x)) * 0.125;

			vec4 iso_avg = (s_l + s_r + s_u + s_d) * 0.20 + (s_lu + s_ru + s_ld + s_rd) * 0.05;
			float lap_h = iso_avg.x - s_c.x;
			float lap_vx = iso_avg.y - s_c.y;
			float lap_vz = iso_avg.z - s_c.z;

			float step_dt = clamp(dt, 0.004, 0.020);
			// Per-fluid gravity wave speed & physical viscous damping:
			// Water = silky circular ripples; Oil = slow heavy syrupy tar; Acid = brisk reactive vitriol!
			float vx = (s_adv.y - c_vel * dh_dx * step_dt + nu_v * lap_vx) * damp_v;
			float vz = (s_adv.z - c_vel * dh_dz * step_dt + nu_v * lap_vz) * damp_v;

			// 3. Isotropic Continuity Wave Equation: dh/dt = -c_h * div(u) + nu_h * lap(h)
			float div_x = ((s_r.y - s_l.y) * 2.0 + (s_ru.y - s_lu.y) + (s_rd.y - s_ld.y)) * 0.125;
			float div_z = ((s_d.z - s_u.z) * 2.0 + (s_ld.z - s_lu.z) + (s_rd.z - s_ru.z)) * 0.125;
			float h = (s_adv.x - c_h * (div_x + div_z) * step_dt + nu_h * lap_h) * damp_h;

			// 4. Per-Fluid Turbulent / Sizzling Foam (Water=high-energy froth, Oil=none, Acid=reactive fizz!)
			float curl = (s_r.z - s_l.z) - (s_d.y - s_u.y);
			float steep = length(vec2(dh_dx, dh_dz));
			float foam_gen = smoothstep(0.32, 0.85, abs(curl) * 0.65 + steep * 0.80) * step_dt * foam_gain;
			float foam = clamp(s_adv.w * foam_decay + foam_gen, 0.0, 1.0);

			// 5. Real-Time Interactive Impulses (boot-scale alternating wakes, plunges, splashes, blasts!)
			for (int i = 0; i < 16; i++) {
				if (i >= impulse_count) {
					break;
				}
				vec4 pr = impulse_pos_rad[i];
				vec4 va = impulse_vel_amp[i];
				vec2 d_uv = uv - pr.xy;
				float rad = max(0.004, pr.z);
				float d2 = dot(d_uv, d_uv) / (rad * rad);
				if (d2 < 6.5) {
					float k = exp(-d2);
					float dl = max(0.0005, length(d_uv));
					vec2 rdir = d_uv / dl;
					// Smooth Mexican-hat wave profile (depresses center + gently lifts collar -> zero sharp spikes!)
					float collar = (1.0 - d2 * 0.42) * k;
					vx += (va.x + rdir.x * va.w) * k;
					vz += (va.y + rdir.y * va.w) * k;
					h += va.z * collar;
					foam = clamp(foam + pr.w * k * foam_allow, 0.0, 1.0);
				}
			}

			// Smooth outer window border absorption (prevents reflections off the 28m sliding window boundary!)
			float edge_d = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
			float win_damp = smoothstep(0.0, 0.06, edge_d);
			float shore_damp = mix(0.84, 1.0, smoothstep(0.28, 0.56, liq_c));
			float damp = win_damp * shore_damp;

			h = clamp(h * damp, -0.75, 0.75);
			vx = clamp(vx * damp, -0.75, 0.75);
			vz = clamp(vz * damp, -0.75, 0.75);
			foam = clamp(foam * w_c * win_damp, 0.0, 1.0);

			COLOR = vec4(h * 0.5 + 0.5, vx * 0.5 + 0.5, vz * 0.5 + 0.5, foam);
		}
	}
}
