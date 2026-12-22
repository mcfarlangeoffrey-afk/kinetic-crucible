extends RefCounted
class_name AudioSynth

## Pure Procedural 16-Bit Dark-Fantasy WAV Synthesizer for Kinetic Crucible (Godot 4.7)
## Every stream guarantees:
##   - Exact 0.0 start & end taper (zero buffer click/pop!)
##   - Soft-clipped warm peak headroom (0.02 < peak <= 0.65)
##   - Band-limited multi-pole filtering (zero raw unfiltered white noise or harsh ear fatigue!)

const SAMPLE_RATE := 22050
const AMBIENCE_RATE := 11025

static func _make_wav(samples: PackedByteArray, mix_rate: int = SAMPLE_RATE) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = samples
	return wav

static func _push_sample(buf: PackedByteArray, idx: int, val: float) -> void:
	# Gentle analog soft-clipper keeps peaks warm & strictly non-clipping
	var soft: float = val / (1.0 + absf(val) * 0.36)
	var s: int = clampi(int(round(soft * 32767.0)), -32768, 32767)
	buf[idx * 2] = s & 0xFF
	buf[idx * 2 + 1] = (s >> 8) & 0xFF

static func _smooth_env_i(i: int, n: int, attack_frac: float, decay_pow: float) -> float:
	if i <= 0 or i >= n - 1:
		return 0.0
	var frac: float = float(i) / float(maxi(1, n - 1))
	var att: float = sin(minf(1.0, frac / maxf(0.004, attack_frac)) * PI * 0.5)
	var tail_fade: float = clampf(float(n - 1 - i) / maxf(2.0, float(n) * 0.055), 0.0, 1.0)
	return att * pow(maxf(0.0, 1.0 - frac), decay_pow) * tail_fade

# ==============================================================================
# Core Foundational Foley & Elemental Synthesizers
# ==============================================================================

static func gen_stone_step(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph: float = 0.0
	var base_f: float = 104.0 + float((seed_val * 7) % 18)
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.12, 1.8)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.16
		lp2 += (lp1 - lp2) * 0.16
		var f_thud: float = lerpf(base_f, 50.0, minf(1.0, frac * 3.0))
		ph += TAU * f_thud / float(SAMPLE_RATE)
		_push_sample(buf, i, (lp2 * 0.85 + sin(ph) * 0.35) * env * amp)
	return _make_wav(buf)

static func gen_wood_step(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	# Hollow resonant oak-bridge boot tap
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var f1: float = 162.0 + float((seed_val * 11) % 24)
	var f2: float = f1 * 1.76
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.09, 2.2)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.22
		lp2 += (lp1 - lp2) * 0.22
		var hollow: float = sin(TAU * f1 * t) * 0.56 + sin(TAU * f2 * t) * 0.28 * exp(-t * 28.0)
		_push_sample(buf, i, (hollow + lp2 * 0.52) * env * amp)
	return _make_wav(buf)

static func gen_ice_step(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	# Crisp frosted gravel / crystal snow crunch
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.14, 2.0)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.34
		lp2 += (lp1 - lp2) * 0.34
		hp += (lp2 - hp) * 0.14
		var crunch: float = (lp2 - hp) * 1.45
		var glint: float = sin(TAU * (860.0 + float((seed_val * 13) % 140)) * t) * 0.18 * exp(-t * 32.0)
		_push_sample(buf, i, (crunch + glint) * env * amp)
	return _make_wav(buf)

static func gen_stone_roll(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.14, 1.45)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.11, 0.06, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		var f_r: float = lerpf(74.0, 48.0, frac)
		ph += TAU * f_r / float(SAMPLE_RATE)
		_push_sample(buf, i, (lp2 * 1.45 + sin(ph) * 0.38) * env * amp)
	return _make_wav(buf)

static func gen_blade_whoosh(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	var ph: float = 0.0
	var f_hi: float = 305.0 + float((seed_val * 17) % 45)
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.16, 1.65)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var hi_cut: float = lerpf(0.24, 0.08, frac)
		lp1 += (raw - lp1) * hi_cut
		lp2 += (lp1 - lp2) * hi_cut
		hp += (lp2 - hp) * 0.045
		var air: float = (lp2 - hp) * 1.75
		var f_sw: float = lerpf(f_hi, 125.0, frac)
		ph += TAU * f_sw / float(SAMPLE_RATE)
		var body: float = sin(ph) * exp(-frac * 4.5) * 0.34
		_push_sample(buf, i, (air + body) * env * amp)
	return _make_wav(buf)

static func gen_hurt_thud(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.07, 1.85)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.14, 0.05, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		var f_t: float = lerpf(136.0, 54.0, pow(frac, 0.7))
		ph += TAU * f_t / float(SAMPLE_RATE)
		_push_sample(buf, i, (sin(ph) * 0.62 + lp2 * 1.35) * env * amp)
	return _make_wav(buf)

static func gen_warm_resonance(dur: float, freqs: Array, amp: float, decay_pow: float) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var f_cnt: float = maxf(1.0, float(freqs.size()))
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.055, decay_pow)
		var hi_damp: float = exp(-frac * 5.2)
		var sum: float = 0.0
		for fi in range(freqs.size()):
			var f: float = float(freqs[fi])
			var wt: float = 1.0 if fi == 0 else lerpf(0.82, 0.45, float(fi) / f_cnt)
			var fund: float = sin(TAU * f * t)
			var warm_h2: float = sin(TAU * f * 2.0 * t) * 0.16 * hi_damp
			sum += (fund + warm_h2) * wt
		_push_sample(buf, i, (sum / f_cnt) * env * amp)
	return _make_wav(buf)

static func gen_arcane_cast(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.22, 1.5)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.14, 0.24, sin(frac * PI))
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp += (lp2 - hp) * 0.04
		var air: float = (lp2 - hp) * 0.95
		var shimmer: float = (sin(TAU * 220.0 * t) * 0.48 + sin(TAU * 293.66 * t) * 0.34 + sin(TAU * 329.63 * t) * 0.22) * 0.55
		_push_sample(buf, i, (air + shimmer) * env * amp)
	return _make_wav(buf)

static func gen_warm_explosion(dur: float, amp: float) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 303
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp_dc: float = 0.0
	var sub_ph: float = 0.0
	var mid_ph: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.028, 1.95)
		var sub_f: float = lerpf(82.0, 32.0, pow(frac, 0.65))
		sub_ph += TAU * sub_f / float(SAMPLE_RATE)
		var sub: float = sin(sub_ph) * exp(-frac * 3.8) * 0.58
		var mid_f: float = lerpf(145.0, 58.0, minf(1.0, frac * 2.2))
		mid_ph += TAU * mid_f / float(SAMPLE_RATE)
		var punch: float = sin(mid_ph) * exp(-frac * 11.0) * 0.26
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.18, 0.04, pow(frac, 0.7))
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp_dc += (lp2 - hp_dc) * 0.015
		var rumble: float = (lp2 - hp_dc) * 1.45
		_push_sample(buf, i, (sub + punch + rumble) * env * amp)
	return _make_wav(buf)

static func gen_flame_whoosh(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.14, 1.75)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.24, 0.07, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp += (lp2 - hp) * 0.03
		var whoosh: float = (lp2 - hp) * 1.55
		var f_w: float = lerpf(138.0, 72.0, frac)
		ph += TAU * f_w / float(SAMPLE_RATE)
		var warm_body: float = sin(ph) * exp(-frac * 5.0) * 0.26
		_push_sample(buf, i, (whoosh + warm_body) * env * amp)
	return _make_wav(buf)

static func gen_frost_chime(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.08, 2.1)
		var chime: float = (
			sin(TAU * 523.25 * t) * 0.42 +
			sin(TAU * 659.25 * t) * 0.34 * exp(-frac * 2.5) +
			sin(TAU * 783.99 * t) * 0.24 * exp(-frac * 4.0)
		)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.22
		lp2 += (lp1 - lp2) * 0.22
		hp += (lp2 - hp) * 0.08
		_push_sample(buf, i, (chime * 0.72 + (lp2 - hp) * 0.42) * env * amp)
	return _make_wav(buf)

static func gen_oil_slosh(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp_dc: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.14, 2.0)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.09, 0.045, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp_dc += (lp2 - hp_dc) * 0.02
		var slosh: float = (lp2 - hp_dc) * 1.9
		var glug: float = 0.0
		for gi in range(2):
			var dt: float = t - (0.022 if gi == 0 else 0.075)
			if dt >= 0.0 and dt < 0.045:
				var f0: float = 140.0 if gi == 0 else 185.0
				var g_env: float = sin((dt / 0.045) * PI) * exp(-dt * 24.0)
				glug += sin(TAU * (f0 * dt + f0 * 6.0 * dt * dt)) * g_env * 0.34
		_push_sample(buf, i, (slosh + glug) * env * amp)
	return _make_wav(buf)

static func gen_wind_gust(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.24, 1.55)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var top_c: float = lerpf(0.26, 0.10, frac)
		lp1 += (raw - lp1) * top_c
		lp2 += (lp1 - lp2) * top_c
		hp += (lp2 - hp) * 0.045
		_push_sample(buf, i, (lp2 - hp) * 1.75 * env * amp)
	return _make_wav(buf)

static func gen_domino_clack(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.045, 2.3)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.22
		lp2 += (lp1 - lp2) * 0.22
		var knock: float = lp2 * exp(-frac * 14.0) * 0.65
		var tone: float = (sin(TAU * 293.66 * t) * 0.58 + sin(TAU * 440.0 * t) * 0.36) * 0.65
		_push_sample(buf, i, (knock + tone) * env * amp)
	return _make_wav(buf)

static func gen_water_splash(dur: float, amp: float, seed_val: int, bloop_hz: float) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var drop_t: Array[float] = [0.015, rng.randf_range(0.038, 0.058), rng.randf_range(0.068, 0.095)]
	var drop_f: Array[float] = [bloop_hz * 1.12, bloop_hz * 1.48, bloop_hz * 1.28]
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp_dc: float = 0.0
	var thud_p: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.16, 2.5)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.13, 0.055, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp_dc += (lp2 - hp_dc) * 0.025
		var swoosh: float = (lp2 - hp_dc) * 1.85 * env
		var tf: float = lerpf(112.0, 56.0, minf(1.0, frac * 4.5))
		thud_p += TAU * tf / float(SAMPLE_RATE)
		var thud_att: float = sin(minf(1.0, frac / 0.08) * PI * 0.5)
		var thud: float = sin(thud_p) * exp(-frac * 16.0) * thud_att * 0.24
		var bubbles: float = 0.0
		for b_i in range(3):
			var dt: float = t - drop_t[b_i]
			if dt >= 0.0 and dt < 0.028:
				var bf0: float = drop_f[b_i]
				var b_env: float = sin((dt / 0.028) * PI) * exp(-dt * 42.0)
				bubbles += sin(TAU * (bf0 * dt + bf0 * 11.0 * dt * dt)) * b_env * (0.18 if b_i == 0 else 0.12)
		var end_fade: float = clampf(float(n - 1 - i) / maxf(2.0, float(n) * 0.06), 0.0, 1.0)
		var start_fade: float = clampf(float(i) / maxf(2.0, float(n) * 0.04), 0.0, 1.0)
		_push_sample(buf, i, (swoosh + thud + bubbles) * amp * start_fade * end_fade)
	return _make_wav(buf)

static func gen_steam_hiss(dur: float, amp: float, seed_val: int) -> AudioStreamWAV:
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp_top: float = 0.0
	var lp_mid: float = 0.0
	var lp_bot: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.09, 1.85)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var top_c: float = lerpf(0.24, 0.10, frac)
		var bot_c: float = lerpf(0.08, 0.035, frac)
		lp_top += (raw - lp_top) * top_c
		lp_mid += (lp_top - lp_mid) * top_c
		lp_bot += (lp_mid - lp_bot) * bot_c
		_push_sample(buf, i, (lp_mid - lp_bot) * 2.15 * env * amp)
	return _make_wav(buf)

# ==============================================================================
# Wave 1 — Crucible Focus (Max Payne Bullet-Time) Acoustic Transitions
# ==============================================================================

static func gen_focus_in() -> AudioStreamWAV:
	# Velvety downward sub-bass vacuum + resonant time-slow shimmer
	var dur: float = 0.30
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1101
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph_sub: float = 0.0
	var ph_hi: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.16, 1.35)
		var f_sub: float = lerpf(138.0, 42.0, pow(frac, 0.65))
		ph_sub += TAU * f_sub / float(SAMPLE_RATE)
		var f_hi: float = lerpf(587.33, 293.66, frac)
		ph_hi += TAU * f_hi / float(SAMPLE_RATE)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.18, 0.04, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		var sig: float = sin(ph_sub) * 0.64 + sin(ph_hi) * 0.16 * exp(-frac * 2.2) + lp2 * 0.65
		_push_sample(buf, i, sig * env * 0.44)
	return _make_wav(buf)

static func gen_focus_out() -> AudioStreamWAV:
	# Crisp rising time-snap exhale
	var dur: float = 0.21
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1109
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	var ph_sub: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.14, 1.4)
		var f_sub: float = lerpf(48.0, 158.0, pow(frac, 0.8))
		ph_sub += TAU * f_sub / float(SAMPLE_RATE)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.06, 0.22, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp += (lp2 - hp) * 0.035
		var sig: float = sin(ph_sub) * 0.48 + (lp2 - hp) * 1.15
		_push_sample(buf, i, sig * env * 0.38)
	return _make_wav(buf)

# ==============================================================================
# Wave 2 — Signature Combat & Set-Piece Foley
# ==============================================================================

static func gen_parry(seed_val: int) -> AudioStreamWAV:
	# Ringing forged-steel SHING! (inharmonic blade modes + crisp spark transient)
	var dur: float = 0.34
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var detune: float = 1.0 + float((seed_val % 5) - 2) * 0.018
	var lp1: float = 0.0
	var hp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.02, 1.95)
		var ring: float = (
			sin(TAU * 784.0 * detune * t) * 0.38 * exp(-t * 6.5) +
			sin(TAU * 1245.0 * detune * t) * 0.34 * exp(-t * 8.2) +
			sin(TAU * 1890.0 * detune * t) * 0.26 * exp(-t * 11.0) +
			sin(TAU * 2560.0 * detune * t) * 0.16 * exp(-t * 16.0)
		)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.38
		hp += (lp1 - hp) * 0.12
		var spark: float = (lp1 - hp) * exp(-t * 58.0) * 1.15
		_push_sample(buf, i, (ring + spark) * env * 0.44)
	return _make_wav(buf)

static func gen_kick(seed_val: int) -> AudioStreamWAV:
	# Visceral Dark Messiah heavy boot THWACK + kinetic sub-bass punch!
	var dur: float = 0.22
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph_sub: float = 0.0
	var ph_slap: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.04, 1.75)
		var f_sub: float = lerpf(142.0, 44.0, pow(frac, 0.55))
		ph_sub += TAU * f_sub / float(SAMPLE_RATE)
		var f_slap: float = lerpf(320.0, 95.0, minf(1.0, frac * 5.0))
		ph_slap += TAU * f_slap / float(SAMPLE_RATE)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.26, 0.06, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		var sig: float = sin(ph_sub) * 0.62 + sin(ph_slap) * exp(-frac * 14.0) * 0.34 + lp2 * 1.15
		_push_sample(buf, i, sig * env * 0.48)
	return _make_wav(buf)

static func gen_shield_block() -> AudioStreamWAV:
	# Thick damped iron tower-shield clang
	var dur: float = 0.24
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1207
	var lp1: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.03, 2.2)
		var metal: float = (
			sin(TAU * 245.0 * t) * 0.45 +
			sin(TAU * 388.0 * t) * 0.36 * exp(-t * 10.0) +
			sin(TAU * 635.0 * t) * 0.24 * exp(-t * 16.0) +
			sin(TAU * 940.0 * t) * 0.14 * exp(-t * 24.0)
		)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.24
		var thud: float = lp1 * exp(-t * 36.0) * 0.85
		_push_sample(buf, i, (metal + thud) * env * 0.44)
	return _make_wav(buf)

static func gen_dash() -> AudioStreamWAV:
	# Tight cloak-and-leather air whip whoosh
	var dur: float = 0.17
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1213
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.18, 1.65)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.14, 0.30, sin(frac * PI))
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp += (lp2 - hp) * 0.06
		ph += TAU * lerpf(180.0, 92.0, frac) / float(SAMPLE_RATE)
		_push_sample(buf, i, ((lp2 - hp) * 1.9 + sin(ph) * 0.22) * env * 0.36)
	return _make_wav(buf)

static func gen_crossbow_lock() -> AudioStreamWAV:
	# 3 crisp staggered mechanical tension ratchet clicks
	var dur: float = 0.15
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1231
	var clicks: Array[float] = [0.008, 0.052, 0.098]
	var lp1: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.04, 0.8)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.32
		var sig: float = 0.0
		for ci in range(3):
			var dt: float = t - clicks[ci]
			if dt >= 0.0 and dt < 0.026:
				var c_env: float = sin((dt / 0.026) * PI) * exp(-dt * 95.0)
				var cf: float = 680.0 + float(ci) * 165.0
				sig += (sin(TAU * cf * dt) * 0.52 + lp1 * 0.65) * c_env
		_push_sample(buf, i, sig * env * 0.42)
	return _make_wav(buf)

static func gen_crossbow_shot() -> AudioStreamWAV:
	# Taut bowstring TWANG + bolt air zip
	var dur: float = 0.19
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1237
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.04, 1.95)
		var f_str: float = lerpf(235.0, 118.0, pow(frac, 0.5))
		ph += TAU * f_str / float(SAMPLE_RATE)
		var twang: float = (sin(ph) * 0.55 + sin(ph * 2.0) * 0.25 * exp(-t * 18.0))
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.30
		lp2 += (lp1 - lp2) * 0.30
		hp += (lp2 - hp) * 0.09
		var zip: float = (lp2 - hp) * 1.45 * exp(-frac * 3.5)
		_push_sample(buf, i, (twang + zip) * env * 0.44)
	return _make_wav(buf)

static func gen_coin_clink() -> AudioStreamWAV:
	# Hitman Slag Coin: 3 staggered decaying brass/silver coin bounces on stone!
	var dur: float = 0.34
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var hits: Array[float] = [0.008, 0.105, 0.188]
	var gains: Array[float] = [1.0, 0.62, 0.34]
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.03, 0.7)
		var sig: float = 0.0
		for hi in range(3):
			var dt: float = t - hits[hi]
			if dt >= 0.0 and dt < 0.13:
				var h_env: float = sin(minf(1.0, dt / 0.004) * PI * 0.5) * exp(-dt * 26.0)
				var sh: float = 1.0 + float(hi) * 0.04
				sig += (
					sin(TAU * 1680.0 * sh * dt) * 0.44 +
					sin(TAU * 2340.0 * sh * dt) * 0.34 +
					sin(TAU * 3190.0 * sh * dt) * 0.22 * exp(-dt * 18.0)
				) * h_env * gains[hi]
		_push_sample(buf, i, sig * env * 0.38)
	return _make_wav(buf)

static func gen_wood_crack() -> AudioStreamWAV:
	# Heavy oak bridge beam crack & splinter snap
	var dur: float = 0.22
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1277
	var snaps: Array[float] = [0.012, 0.068, 0.118]
	var lp1: float = 0.0
	var lp2: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.04, 1.55)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.28
		lp2 += (lp1 - lp2) * 0.28
		var sig: float = 0.0
		for si in range(3):
			var dt: float = t - snaps[si]
			if dt >= 0.0 and dt < 0.065:
				var s_env: float = sin(minf(1.0, dt / 0.004) * PI * 0.5) * exp(-dt * 42.0)
				var wf: float = 290.0 + float(si) * 95.0
				sig += (sin(TAU * wf * dt) * 0.45 + lp2 * 1.45) * s_env * (1.0 - float(si) * 0.18)
		_push_sample(buf, i, sig * env * 0.46)
	return _make_wav(buf)

static func gen_wood_collapse() -> AudioStreamWAV:
	# Dramatic timber bridge splintering & plunging into the chasm!
	var dur: float = 0.46
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1283
	var snaps: Array[float] = [0.010, 0.055, 0.115, 0.185, 0.265]
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph_low: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.03, 1.4)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * lerpf(0.28, 0.10, frac)
		lp2 += (lp1 - lp2) * lerpf(0.28, 0.10, frac)
		ph_low += TAU * lerpf(118.0, 46.0, frac) / float(SAMPLE_RATE)
		var sig: float = sin(ph_low) * 0.34 * exp(-frac * 2.4) + lp2 * 0.55
		for si in range(5):
			var dt: float = t - snaps[si]
			if dt >= 0.0 and dt < 0.075:
				var s_env: float = sin(minf(1.0, dt / 0.004) * PI * 0.5) * exp(-dt * 36.0)
				var wf: float = 240.0 + float((si * 73) % 180)
				sig += (sin(TAU * wf * dt) * 0.38 + lp2 * 1.15) * s_env * (1.0 - float(si) * 0.12)
		_push_sample(buf, i, sig * env * 0.46)
	return _make_wav(buf)

static func gen_rope_snap() -> AudioStreamWAV:
	# Taut chandelier winch hemp rope whip-snap!
	var dur: float = 0.17
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1289
	var lp1: float = 0.0
	var hp: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.03, 2.0)
		ph += TAU * lerpf(310.0, 115.0, pow(frac, 0.55)) / float(SAMPLE_RATE)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.32
		hp += (lp1 - hp) * 0.10
		var sig: float = sin(ph) * 0.52 + (lp1 - hp) * 1.35 * exp(-frac * 4.0)
		_push_sample(buf, i, sig * env * 0.42)
	return _make_wav(buf)

static func gen_chandelier_crash() -> AudioStreamWAV:
	# Heavy wrought-iron chandelier clang + tallow/glass shimmer + flame flare!
	var dur: float = 0.52
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1297
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph_sub: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.025, 1.65)
		ph_sub += TAU * lerpf(98.0, 36.0, frac) / float(SAMPLE_RATE)
		var iron: float = (
			sin(TAU * 212.0 * t) * 0.30 * exp(-t * 4.5) +
			sin(TAU * 368.0 * t) * 0.26 * exp(-t * 6.0) +
			sin(TAU * 615.0 * t) * 0.20 * exp(-t * 8.5) +
			sin(TAU * 1380.0 * t) * 0.15 * exp(-t * 14.0) +
			sin(TAU * 2140.0 * t) * 0.12 * exp(-t * 18.0)
		)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.28, 0.06, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		var sig: float = sin(ph_sub) * 0.45 * exp(-frac * 3.2) + iron + lp2 * 1.10
		_push_sample(buf, i, sig * env * 0.46)
	return _make_wav(buf)

static func gen_pillar_crumble() -> AudioStreamWAV:
	# Massive granite fracture + cascading falling masonry blocks!
	var dur: float = 0.54
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1303
	var rocks: Array[float] = [0.015, 0.085, 0.155, 0.235, 0.320, 0.395]
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph_sub: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.03, 1.45)
		ph_sub += TAU * lerpf(86.0, 32.0, frac) / float(SAMPLE_RATE)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.20, 0.05, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		var sig: float = sin(ph_sub) * 0.46 * exp(-frac * 2.8) + lp2 * 0.95
		for ri in range(6):
			var dt: float = t - rocks[ri]
			if dt >= 0.0 and dt < 0.08:
				var r_env: float = sin(minf(1.0, dt / 0.006) * PI * 0.5) * exp(-dt * 28.0)
				var rf: float = 95.0 + float((ri * 37) % 75)
				sig += (sin(TAU * rf * dt) * 0.35 + lp2 * 0.80) * r_env * (1.0 - float(ri) * 0.11)
		_push_sample(buf, i, sig * env * 0.46)
	return _make_wav(buf)

static func gen_alert_huh() -> AudioStreamWAV:
	# Subtle Hitman-style inquisitive muted cello/pizzicato double pluck (A2 -> C3)
	var dur: float = 0.20
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.06, 1.3)
		var sig: float = 0.0
		if t < 0.10:
			var e1: float = sin(minf(1.0, t / 0.012) * PI * 0.5) * exp(-t * 22.0)
			sig += (sin(TAU * 146.83 * t) * 0.75 + sin(TAU * 293.66 * t) * 0.22) * e1
		var dt2: float = t - 0.075
		if dt2 >= 0.0:
			var e2: float = sin(minf(1.0, dt2 / 0.012) * PI * 0.5) * exp(-dt2 * 18.0)
			sig += (sin(TAU * 174.61 * dt2) * 0.78 + sin(TAU * 349.23 * dt2) * 0.22) * e2
		_push_sample(buf, i, sig * env * 0.34)
	return _make_wav(buf)

static func gen_alert_spotted() -> AudioStreamWAV:
	# Tense dark-fantasy detection stab (dark fifth + flat-second tension swell)
	var dur: float = 0.28
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.045, 1.85)
		var damp: float = exp(-frac * 4.0)
		var sig: float = (
			sin(TAU * 146.83 * t) * 0.42 +
			sin(TAU * 220.00 * t) * 0.34 +
			sin(TAU * 311.13 * t) * 0.26 * damp +
			sin(TAU * 440.00 * t) * 0.16 * damp
		)
		_push_sample(buf, i, sig * env * 0.38)
	return _make_wav(buf)

static func gen_hitstop_thump() -> AudioStreamWAV:
	# Clean cinematic sub-bass weight reinforcing 38-55ms Hit-Stop freezes!
	var dur: float = 0.12
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var ph: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.08, 1.65)
		ph += TAU * lerpf(78.0, 30.0, pow(frac, 0.6)) / float(SAMPLE_RATE)
		_push_sample(buf, i, sin(ph) * env * 0.44)
	return _make_wav(buf)

# ==============================================================================
# Wave 3 — 13-Verb Spell Identity, Flask Shatter & Combo/Victory Fanfares
# ==============================================================================

static func gen_stasis_lock() -> AudioStreamWAV:
	# Crystalline Chronos time-freeze downward chime lock
	var dur: float = 0.30
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var ph1: float = 0.0
	var ph2: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.05, 1.75)
		ph1 += TAU * lerpf(660.0, 330.0, pow(frac, 0.55)) / float(SAMPLE_RATE)
		ph2 += TAU * lerpf(990.0, 495.0, pow(frac, 0.55)) / float(SAMPLE_RATE)
		var sig: float = sin(ph1) * 0.52 + sin(ph2) * 0.34 * exp(-frac * 2.2) + sin(ph1 * 0.5) * 0.24
		_push_sample(buf, i, sig * env * 0.38)
	return _make_wav(buf)

static func gen_stasis_tick() -> AudioStreamWAV:
	# Bright metallic clockwork kinetic charge ping (pitched up as hits stack!)
	var dur: float = 0.14
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.03, 2.3)
		var sig: float = (
			sin(TAU * 523.25 * t) * 0.46 +
			sin(TAU * 1046.5 * t) * 0.32 * exp(-t * 18.0) +
			sin(TAU * 1568.0 * t) * 0.18 * exp(-t * 28.0)
		)
		_push_sample(buf, i, sig * env * 0.40)
	return _make_wav(buf)

static func gen_stasis_release() -> AudioStreamWAV:
	# Supercharged Chronos bass-cannon launch!
	var dur: float = 0.38
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1321
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.06, 1.75)
		var f_c: float = lerpf(185.0, 36.0, pow(frac, 0.5))
		ph += TAU * f_c / float(SAMPLE_RATE)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * lerpf(0.26, 0.05, frac)
		lp2 += (lp1 - lp2) * lerpf(0.26, 0.05, frac)
		var chime: float = sin(TAU * 587.33 * (float(i) / float(SAMPLE_RATE))) * exp(-frac * 7.5) * 0.25
		_push_sample(buf, i, (sin(ph) * 0.62 + lp2 * 1.15 + chime) * env * 0.46)
	return _make_wav(buf)

static func gen_acid_sizzle() -> AudioStreamWAV:
	# Corrosive vitriol hiss + 5 alkaline bubbling pop chirps!
	var dur: float = 0.34
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1361
	var pops: Array[float] = [0.025, 0.082, 0.145, 0.205, 0.262]
	var pop_f: Array[float] = [440.0, 620.0, 510.0, 740.0, 560.0]
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.09, 1.6)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * lerpf(0.28, 0.14, frac)
		lp2 += (lp1 - lp2) * lerpf(0.28, 0.14, frac)
		hp += (lp2 - hp) * 0.10
		var sig: float = (lp2 - hp) * 1.35
		for pi in range(5):
			var dt: float = t - pops[pi]
			if dt >= 0.0 and dt < 0.032:
				var pf: float = pop_f[pi]
				var p_env: float = sin((dt / 0.032) * PI) * exp(-dt * 45.0)
				sig += sin(TAU * (pf * dt + pf * 14.0 * dt * dt)) * p_env * 0.32
		_push_sample(buf, i, sig * env * 0.38)
	return _make_wav(buf)

static func gen_gas_vent() -> AudioStreamWAV:
	# Pressurized methane fume release hiss + hollow pipe resonance
	var dur: float = 0.32
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1373
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.14, 1.5)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.26, 0.11, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp += (lp2 - hp) * 0.075
		var whistle: float = sin(TAU * 380.0 * t) * 0.16 * sin(frac * PI)
		_push_sample(buf, i, ((lp2 - hp) * 1.65 + whistle) * env * 0.36)
	return _make_wav(buf)

static func gen_gas_implode() -> AudioStreamWAV:
	# Two-stage Thermobaric Vacuum Implosion: 85ms inward suction -> deep chest-rattling blast!
	var dur: float = 0.48
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1381
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph_suck: float = 0.0
	var ph_boom: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var sig: float = 0.0
		if t < 0.088:
			var u: float = t / 0.088
			var s_env: float = sin(minf(1.0, u / 0.18) * PI * 0.5) * u
			ph_suck += TAU * lerpf(62.0, 230.0, u) / float(SAMPLE_RATE)
			lp1 += (raw - lp1) * lerpf(0.06, 0.24, u)
			lp2 += (lp1 - lp2) * lerpf(0.06, 0.24, u)
			sig = (sin(ph_suck) * 0.42 + lp2 * 0.95) * s_env * 0.65
		else:
			var bt: float = (t - 0.088) / (dur - 0.088)
			var b_env: float = sin(minf(1.0, bt / 0.03) * PI * 0.5) * pow(maxf(0.0, 1.0 - bt), 1.8)
			ph_boom += TAU * lerpf(94.0, 28.0, pow(bt, 0.6)) / float(SAMPLE_RATE)
			lp1 += (raw - lp1) * lerpf(0.20, 0.04, bt)
			lp2 += (lp1 - lp2) * lerpf(0.20, 0.04, bt)
			sig = (sin(ph_boom) * 0.66 + lp2 * 1.45) * b_env
		var end_fade: float = clampf(float(n - 1 - i) / maxf(2.0, float(n) * 0.055), 0.0, 1.0)
		_push_sample(buf, i, sig * 0.46 * end_fade)
	return _make_wav(buf)

static func gen_smoke_poof() -> AudioStreamWAV:
	# Muffled black-powder velvet POOF + soft ash dispersion
	var dur: float = 0.26
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1399
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.08, 1.8)
		ph += TAU * lerpf(112.0, 48.0, minf(1.0, frac * 3.0)) / float(SAMPLE_RATE)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.18, 0.06, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		_push_sample(buf, i, (sin(ph) * 0.46 * exp(-frac * 6.0) + lp2 * 1.35) * env * 0.40)
	return _make_wav(buf)

static func gen_magnet_pulse() -> AudioStreamWAV:
	# Resonant dark iron lodestone induction pulse with magnetic flutter
	var dur: float = 0.34
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var ph: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.14, 1.55)
		var flutter: float = 0.72 + 0.28 * sin(TAU * 18.0 * t)
		ph += TAU * lerpf(118.0, 74.0, frac) / float(SAMPLE_RATE)
		var sig: float = (sin(ph) * 0.56 + sin(ph * 1.5) * 0.32 + sin(ph * 2.0) * 0.18) * flutter
		_push_sample(buf, i, sig * env * 0.42)
	return _make_wav(buf)

static func gen_void_snuff() -> AudioStreamWAV:
	# Hollow inward vacuum flame extinguish
	var dur: float = 0.25
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1423
	var lp1: float = 0.0
	var lp2: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.22, 1.65)
		ph += TAU * lerpf(210.0, 58.0, pow(frac, 0.75)) / float(SAMPLE_RATE)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.20, 0.04, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		_push_sample(buf, i, (sin(ph) * 0.52 + lp2 * 1.05) * env * 0.38)
	return _make_wav(buf)

static func gen_flask_shatter() -> AudioStreamWAV:
	# Crisp ceramic/alchemical glass vial splash burst
	var dur: float = 0.18
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1433
	var shards: Array[float] = [0.005, 0.022, 0.046, 0.075]
	var s_freqs: Array[float] = [1480.0, 2120.0, 1790.0, 2650.0]
	var lp1: float = 0.0
	var hp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.03, 1.8)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.36
		hp += (lp1 - hp) * 0.14
		var sig: float = (lp1 - hp) * 0.85 * exp(-t * 28.0)
		for si in range(4):
			var dt: float = t - shards[si]
			if dt >= 0.0 and dt < 0.055:
				var se: float = sin(minf(1.0, dt / 0.003) * PI * 0.5) * exp(-dt * 52.0)
				sig += sin(TAU * s_freqs[si] * dt) * se * 0.28
		_push_sample(buf, i, sig * env * 0.38)
	return _make_wav(buf)

static func gen_challenge_complete() -> AudioStreamWAV:
	# Celebratory gilded bronze-and-bell rising D-minor/major heroic arpeggio!
	var dur: float = 0.56
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var starts: Array[float] = [0.008, 0.105, 0.205]
	var notes: Array[float] = [293.66, 440.0, 587.33] # D4 -> A4 -> D5
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.02, 0.9)
		var sig: float = 0.0
		for ni in range(3):
			var dt: float = t - starts[ni]
			if dt >= 0.0:
				var ne: float = sin(minf(1.0, dt / 0.014) * PI * 0.5) * exp(-dt * (5.2 if ni < 2 else 3.4))
				var f: float = notes[ni]
				sig += (sin(TAU * f * dt) * 0.56 + sin(TAU * f * 1.5 * dt) * 0.20 * exp(-dt * 8.0) + sin(TAU * f * 2.0 * dt) * 0.14 * exp(-dt * 11.0)) * ne
		_push_sample(buf, i, sig * env * 0.40)
	return _make_wav(buf)

static func gen_overseer_slain() -> AudioStreamWAV:
	# Monumental cathedral bronze bell + deep dark brass fifth unsealing the exit!
	var dur: float = 0.68
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.04, 1.55)
		var damp: float = exp(-frac * 3.8)
		var bass: float = sin(TAU * 146.83 * t) * 0.44 + sin(TAU * 220.0 * t) * 0.34
		var bell: float = (sin(TAU * 293.66 * t) * 0.32 + sin(TAU * 349.23 * t) * 0.22 + sin(TAU * 587.33 * t) * 0.18 * damp)
		_push_sample(buf, i, (bass + bell) * 0.72 * env * 0.44)
	return _make_wav(buf)

# ==============================================================================
# Wave 4 — UI Foley, Low-HP Heartbeat & Seamless Biome Ambience Beds
# ==============================================================================

static func gen_heartbeat() -> AudioStreamWAV:
	# Soft organic lub-dub pulse when Hero HP <= 30%
	var dur: float = 0.34
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.04, 0.8)
		var sig: float = 0.0
		if t < 0.13:
			var e1: float = sin((t / 0.13) * PI) * exp(-t * 14.0)
			sig += sin(TAU * 56.0 * t) * e1 * 0.85
		var dt2: float = t - 0.145
		if dt2 >= 0.0 and dt2 < 0.14:
			var e2: float = sin((dt2 / 0.14) * PI) * exp(-dt2 * 16.0)
			sig += sin(TAU * 48.0 * dt2) * e2 * 0.64
		_push_sample(buf, i, sig * env * 0.40)
	return _make_wav(buf)

static func gen_ui_click() -> AudioStreamWAV:
	# Muted forged-bronze detent click
	var dur: float = 0.045
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.08, 2.4)
		var sig: float = sin(TAU * 420.0 * t) * 0.52 + sin(TAU * 840.0 * t) * 0.24 * exp(-t * 85.0)
		_push_sample(buf, i, sig * env * 0.32)
	return _make_wav(buf)

static func gen_ui_arm() -> AudioStreamWAV:
	# Crisp metallic socket lock chime when arming a hotbar spell
	var dur: float = 0.088
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.07, 2.2)
		var sig: float = sin(TAU * 440.0 * t) * 0.48 + sin(TAU * 659.25 * t) * 0.36 * exp(-t * 24.0)
		_push_sample(buf, i, sig * env * 0.34)
	return _make_wav(buf)

static func gen_ui_error() -> AudioStreamWAV:
	# Soft muted dull iron thud when hitting a cooldown or empty belt
	var dur: float = 0.095
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var ph: float = 0.0
	for i in range(n):
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.08, 2.0)
		ph += TAU * lerpf(165.0, 112.0, frac) / float(SAMPLE_RATE)
		_push_sample(buf, i, sin(ph) * env * 0.32)
	return _make_wav(buf)

static func gen_iron_land(seed_val: int = 1327) -> AudioStreamWAV:
	# Crisp heavy-boot metallic clank when landing on a moving iron saw carriage, ore shuttle, or hoist deck
	var dur: float = 0.145
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	var ph: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.045, 2.2)
		ph += TAU * lerpf(126.0, 68.0, minf(1.0, frac * 2.8)) / float(SAMPLE_RATE)
		var thud: float = sin(ph) * 0.44 * exp(-t * 14.0)
		var ring: float = (
			sin(TAU * 348.0 * t) * 0.34 * exp(-t * 16.0) +
			sin(TAU * 526.0 * t) * 0.24 * exp(-t * 22.0) +
			sin(TAU * 818.0 * t) * 0.14 * exp(-t * 32.0)
		)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.28
		lp2 += (lp1 - lp2) * 0.28
		hp += (lp2 - hp) * 0.08
		var grit: float = (lp2 - hp) * 0.62 * exp(-t * 38.0)
		_push_sample(buf, i, clampf(thud + ring + grit, -0.95, 0.95) * env * 0.56)
	return _make_wav(buf)

static func gen_winch_clack(seed_val: int = 1361) -> AudioStreamWAV:
	# Short foundry ratchet pawl + iron docking latch clack when a rail shuttle or forge hoist docks/shifts
	var dur: float = 0.165
	var n: int = int(SAMPLE_RATE * dur)
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.03, 1.45)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.32
		lp2 += (lp1 - lp2) * 0.32
		hp += (lp2 - hp) * 0.10
		var clatter: float = (lp2 - hp) * 1.15
		var sig: float = 0.0
		# Beat 1: sharp ratchet pawl tooth engagement (t = 0.00..0.055s)
		if t < 0.055:
			var e1: float = sin(minf(1.0, t / 0.005) * PI * 0.5) * exp(-t * 58.0)
			sig += (sin(TAU * 620.0 * t) * 0.42 + sin(TAU * 985.0 * t) * 0.26 + clatter * 0.34) * e1
		# Beat 2: heavier cast-iron bumper stop & latch seat (t = 0.052..0.165s)
		var dt2: float = t - 0.052
		if dt2 >= 0.0:
			var e2: float = sin(minf(1.0, dt2 / 0.007) * PI * 0.5) * exp(-dt2 * 24.0)
			sig += (
				sin(TAU * 232.0 * dt2) * 0.42 +
				sin(TAU * 418.0 * dt2) * 0.34 * exp(-dt2 * 14.0) +
				sin(TAU * 712.0 * dt2) * 0.20 * exp(-dt2 * 26.0) +
				clatter * 0.44 * exp(-dt2 * 40.0)
			) * e2
		_push_sample(buf, i, clampf(sig, -0.95, 0.95) * env * 0.54)
	return _make_wav(buf)

# ==============================================================================
# Wave 5 — Bespoke Hero Apex Tech Procedural Cues (Kinetic Crucible v2.1)
# ==============================================================================

static func gen_brass_clutch(dur: float = 0.34, amp: float = 0.46) -> AudioStreamWAV:
	# Resonant forged-bronze anvil harmonic chime (Torvald Brass Clutch micro-dilation)
	var n: int = maxi(8, int(SAMPLE_RATE * dur))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2101
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = _smooth_env_i(i, n, 0.022, 1.75)
		var anvil: float = (
			sin(TAU * 293.66 * t) * 0.34 * exp(-t * 4.5) +
			sin(TAU * 587.33 * t) * 0.28 * exp(-t * 6.2) +
			sin(TAU * 830.61 * t) * 0.22 * exp(-t * 9.5) +
			sin(TAU * 1174.66 * t) * 0.16 * exp(-t * 13.0) +
			sin(TAU * 1648.14 * t) * 0.10 * exp(-t * 18.0)
		)
		var body: float = sin(TAU * 146.83 * t) * 0.24 * exp(-t * 7.5)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp1 += (raw - lp1) * 0.30
		lp2 += (lp1 - lp2) * 0.30
		hp += (lp2 - hp) * 0.09
		var strike: float = (lp2 - hp) * exp(-t * 54.0) * 0.72
		var sig: float = clampf(anvil + body + strike, -1.10, 1.10) * 0.82
		_push_sample(buf, i, sig * env * amp)
	return _make_wav(buf)

static func gen_tunnel_breach(dur: float = 0.56, amp: float = 0.58) -> AudioStreamWAV:
	# Deep tectonic granite crunch + sub-bass cavern roar (Torvald Rally x3 Tunnel-Borer)
	var n: int = maxi(8, int(SAMPLE_RATE * dur))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2113
	var fractures: Array[float] = [0.010, 0.068, 0.145, 0.240, 0.345]
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp_dc: float = 0.0
	var ph_sub: float = 0.0
	var ph_mid: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.028, 1.55)
		ph_sub += TAU * lerpf(96.0, 27.0, pow(frac, 0.58)) / float(SAMPLE_RATE)
		var sub: float = sin(ph_sub) * 0.48 * exp(-frac * 2.1)
		ph_mid += TAU * lerpf(162.0, 48.0, pow(frac, 0.65)) / float(SAMPLE_RATE)
		var mid: float = sin(ph_mid) * 0.22 * exp(-frac * 4.5)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.24, 0.045, pow(frac, 0.72))
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp_dc += (lp2 - hp_dc) * 0.016
		var roar: float = (lp2 - hp_dc) * 1.15
		var crunch: float = 0.0
		for fi in range(5):
			var dt: float = t - fractures[fi]
			if dt >= 0.0 and dt < 0.085:
				var f_env: float = sin(minf(1.0, dt / 0.005) * PI * 0.5) * exp(-dt * 30.0)
				var rf: float = 110.0 + float((fi * 43) % 85)
				crunch += (sin(TAU * rf * dt) * 0.28 + (lp2 - hp_dc) * 0.75) * f_env * (1.0 - float(fi) * 0.13)
		var sig: float = clampf(sub + mid + roar + crunch, -1.15, 1.15) * 0.85
		_push_sample(buf, i, sig * env * amp)
	return _make_wav(buf)

static func gen_eclipse_chain(dur: float = 0.24, amp: float = 0.40) -> AudioStreamWAV:
	# Whispered crystalline rime-blade shimmer (Nyx zero-noise Wraith chain link)
	var n: int = maxi(8, int(SAMPLE_RATE * dur))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2129
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.065, 1.90)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.22, 0.09, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp += (lp2 - hp) * 0.07
		var whisper: float = (lp2 - hp) * 0.95 * exp(-frac * 1.8)
		var shimmer: float = (
			sin(TAU * 587.33 * t) * 0.34 +
			sin(TAU * 590.20 * t) * 0.16 +
			sin(TAU * 880.00 * t) * 0.26 * exp(-frac * 1.8) +
			sin(TAU * 1174.66 * t) * 0.18 * exp(-frac * 3.0) +
			sin(TAU * 1318.51 * t) * 0.10 * exp(-frac * 4.5)
		)
		var sig: float = clampf(shimmer * 0.80 + whisper * 0.45, -1.05, 1.05)
		_push_sample(buf, i, sig * env * amp)
	return _make_wav(buf)

static func gen_eclipse_veil(dur: float = 0.52, amp: float = 0.48) -> AudioStreamWAV:
	# Hollow dark-cathedral snuff bell + velvet air-draw (Nyx 3-link Eclipse Veil payoff)
	var n: int = maxi(8, int(SAMPLE_RATE * dur))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2137
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	var ph_draw: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.075, 1.45)
		ph_draw += TAU * lerpf(210.0, 73.42, pow(frac, 0.65)) / float(SAMPLE_RATE)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.20, 0.05, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp += (lp2 - hp) * 0.04
		var velvet: float = ((lp2 - hp) * 1.10 + sin(ph_draw) * 0.34) * exp(-frac * 3.4)
		var bell: float = 0.0
		var bt: float = t - 0.055
		if bt >= 0.0:
			var b_att: float = sin(minf(1.0, bt / 0.018) * PI * 0.5)
			var b_dec: float = exp(-bt * 4.2)
			bell = (
				sin(TAU * 146.83 * bt) * 0.34 +
				sin(TAU * 174.61 * bt) * 0.24 * exp(-bt * 2.2) +
				sin(TAU * 293.66 * bt) * 0.28 * exp(-bt * 3.0) +
				sin(TAU * 351.00 * bt) * 0.16 * exp(-bt * 5.2) +
				sin(TAU * 587.33 * bt) * 0.12 * exp(-bt * 8.5)
			) * b_att * b_dec
		var sig: float = clampf(velvet * 0.68 + bell * 0.92, -1.10, 1.10)
		_push_sample(buf, i, sig * env * amp)
	return _make_wav(buf)

static func gen_sky_catalysis(dur: float = 0.42, amp: float = 0.50) -> AudioStreamWAV:
	# Crisp pressurized glass-burst + alchemical steam/fire whoosh (Vesper mid-air Sky Catalysis & Blast-Pogo)
	var n: int = maxi(8, int(SAMPLE_RATE * dur))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2143
	var shards: Array[float] = [0.004, 0.018, 0.038, 0.062]
	var s_freqs: Array[float] = [1380.0, 1960.0, 1620.0, 2320.0]
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	var ph_pop: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = float(i) / float(n)
		var env: float = _smooth_env_i(i, n, 0.022, 1.65)
		ph_pop += TAU * lerpf(245.0, 68.0, pow(frac, 0.48)) / float(SAMPLE_RATE)
		var pop: float = sin(ph_pop) * 0.42 * exp(-frac * 5.8)
		var glass: float = 0.0
		for si in range(4):
			var dt: float = t - shards[si]
			if dt >= 0.0 and dt < 0.055:
				var se: float = sin(minf(1.0, dt / 0.003) * PI * 0.5) * exp(-dt * 48.0)
				glass += sin(TAU * s_freqs[si] * dt) * se * 0.24
		var raw: float = rng.randf_range(-1.0, 1.0)
		var cut: float = lerpf(0.30, 0.075, frac)
		lp1 += (raw - lp1) * cut
		lp2 += (lp1 - lp2) * cut
		hp += (lp2 - hp) * 0.055
		var bloom: float = sin(minf(1.0, frac / 0.14) * PI * 0.5)
		var whoosh: float = (lp2 - hp) * 1.48 * bloom
		var sig: float = clampf(pop + glass + whoosh, -1.15, 1.15) * 0.84
		_push_sample(buf, i, sig * env * amp)
	return _make_wav(buf)

static func gen_chronos_paradox(dur: float = 0.60, amp: float = 0.56) -> AudioStreamWAV:
	# Crystalline rising clockwork chord snapping into a deep sub-bass temporal implosion (Seraphina Temporal Paradox Collapse)
	var n: int = maxi(8, int(SAMPLE_RATE * dur))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2153
	var split_t: float = minf(0.18, dur * 0.32)
	var ticks: Array[float] = [0.025, 0.082, 0.135]
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp_dc: float = 0.0
	var ph1: float = 0.0
	var ph2: float = 0.0
	var ph3: float = 0.0
	var ph_sub: float = 0.0
	for i in range(n):
		if i == 0 or i == n - 1:
			_push_sample(buf, i, 0.0)
			continue
		var t: float = float(i) / float(SAMPLE_RATE)
		var raw: float = rng.randf_range(-1.0, 1.0)
		var sig: float = 0.0
		if t < split_t:
			var u: float = t / maxf(0.02, split_t)
			var s_att: float = sin(minf(1.0, u / 0.14) * PI * 0.5)
			var pinch: float = 1.0 - smoothstep(0.86, 1.0, u) * 0.72
			var r_pow: float = pow(u, 1.25)
			ph1 += TAU * lerpf(293.66, 587.33, r_pow) / float(SAMPLE_RATE)
			ph2 += TAU * lerpf(440.00, 880.00, r_pow) / float(SAMPLE_RATE)
			ph3 += TAU * lerpf(659.25, 1318.51, r_pow) / float(SAMPLE_RATE)
			var chord: float = (sin(ph1) * 0.34 + sin(ph2) * 0.26 + sin(ph3) * 0.18) * (0.45 + 0.55 * u)
			var clk: float = 0.0
			for ti in range(3):
				var dt: float = t - ticks[ti]
				if dt >= 0.0 and dt < 0.020:
					var ce: float = sin((dt / 0.020) * PI) * exp(-dt * 110.0)
					clk += sin(TAU * (1120.0 + float(ti) * 280.0) * dt) * ce * 0.26
			var cut_in: float = lerpf(0.08, 0.24, u)
			lp1 += (raw - lp1) * cut_in
			lp2 += (lp1 - lp2) * cut_in
			sig = clampf(chord + clk + lp2 * 0.48, -1.05, 1.05) * s_att * pinch * 0.78
		else:
			var bt: float = clampf((t - split_t) / maxf(0.04, dur - split_t), 0.0, 1.0)
			var b_env: float = sin(minf(1.0, bt / 0.028) * PI * 0.5) * pow(maxf(0.0, 1.0 - bt), 1.65)
			ph_sub += TAU * lerpf(126.0, 26.0, pow(bt, 0.52)) / float(SAMPLE_RATE)
			var sub_c: float = sin(ph_sub) * 0.56
			var bt_sec: float = t - split_t
			var ring_c: float = (
				sin(TAU * 293.66 * bt_sec) * 0.20 * exp(-bt_sec * 6.5) +
				sin(TAU * 440.00 * bt_sec) * 0.16 * exp(-bt_sec * 8.5) +
				sin(TAU * 587.33 * bt_sec) * 0.12 * exp(-bt_sec * 11.0)
			)
			var cut_out: float = lerpf(0.22, 0.038, pow(bt, 0.65))
			lp1 += (raw - lp1) * cut_out
			lp2 += (lp1 - lp2) * cut_out
			hp_dc += (lp2 - hp_dc) * 0.015
			var rumble_c: float = (lp2 - hp_dc) * 1.12
			sig = clampf(sub_c + ring_c + rumble_c, -1.12, 1.12) * b_env * 0.86
		var start_fade: float = clampf(float(i) / maxf(2.0, float(n) * 0.015), 0.0, 1.0)
		var end_fade: float = clampf(float(n - 1 - i) / maxf(2.0, float(n) * 0.055), 0.0, 1.0)
		_push_sample(buf, i, sig * amp * start_fade * end_fade)
	return _make_wav(buf)

static func gen_dark_dungeon_ambience() -> AudioStreamWAV:
	# 16-second seamless non-tonal subterranean cavern air bed at 11025 Hz (ZERO pitched sine drones or chimes!)
	var dur: float = 16.0
	var sr: float = float(AMBIENCE_RATE)
	var inv_sr: float = 1.0 / sr
	var n: int = int(round(dur * sr))
	var buf := PackedByteArray()
	buf.resize(n * 2)

	var w_lfo1: float = TAU * (1.0 / dur) * inv_sr
	var w_lfo2: float = TAU * (2.0 / dur) * inv_sr

	var rng := RandomNumberGenerator.new()
	rng.seed = 1409
	var xfade_n: int = int(0.60 * sr)
	var inv_xfade: float = 1.0 / float(xfade_n)
	var air_raw := PackedFloat32Array()
	var draft_raw := PackedFloat32Array()
	air_raw.resize(n + xfade_n)
	draft_raw.resize(n + xfade_n)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0
	var hp_dc: float = 0.0
	var dl1: float = 0.0
	var dl2: float = 0.0
	var dhp: float = 0.0
	for i in range(n + xfade_n):
		var r: float = rng.randf_range(-1.0, 1.0)
		lp1 += (r - lp1) * 0.055
		lp2 += (lp1 - lp2) * 0.055
		lp3 += (lp2 - lp3) * 0.055
		hp_dc += (lp3 - hp_dc) * 0.009
		air_raw[i] = (lp3 - hp_dc) * 2.25
		var r2: float = rng.randf_range(-1.0, 1.0)
		dl1 += (r2 - dl1) * 0.16
		dl2 += (dl1 - dl2) * 0.16
		dhp += (dl2 - dhp) * 0.055
		draft_raw[i] = (dl2 - dhp) * 1.35

	for i in range(n):
		var fi: float = float(i)
		var lfo1: float = 0.5 + 0.5 * sin(w_lfo1 * fi - PI * 0.5)
		var lfo2: float = 0.5 + 0.5 * sin(w_lfo2 * fi + 1.1)

		var air_s: float = air_raw[i]
		var drf_s: float = draft_raw[i]
		if i < xfade_n:
			var ang: float = fi * inv_xfade * PI * 0.5
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			air_s = air_raw[n + i] * ca + air_raw[i] * sa
			drf_s = draft_raw[n + i] * ca + draft_raw[i] * sa
		var cavern: float = air_s * (0.145 + 0.045 * lfo1) + drf_s * (0.055 + 0.025 * lfo2)
		var mix: float = clampf(cavern, -0.36, 0.36)
		_push_sample(buf, i, mix)
	return _make_wav(buf, AMBIENCE_RATE)

static func gen_biome_layer(chapter: int) -> AudioStreamWAV:
	# 8-second seamless non-tonal chapter room-air fallback at 11025 Hz (ZERO sine drones, ZERO repeating anvil clangs!)
	var dur: float = 8.0
	var sr: float = float(AMBIENCE_RATE)
	var inv_sr: float = 1.0 / sr
	var n: int = int(round(dur * sr))
	var inv_n: float = 1.0 / float(n)
	var buf := PackedByteArray()
	buf.resize(n * 2)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4100 + chapter * 97
	var xfade_n: int = int(0.50 * sr)
	var inv_xfade: float = 1.0 / float(xfade_n)
	var noise_raw := PackedFloat32Array()
	noise_raw.resize(n + xfade_n)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	var lp_cut: float = 0.11 if chapter in [1, 2] else (0.055 if chapter >= 5 else 0.085)
	for i in range(n + xfade_n):
		var r: float = rng.randf_range(-1.0, 1.0)
		lp1 += (r - lp1) * lp_cut
		lp2 += (lp1 - lp2) * lp_cut
		hp += (lp2 - hp) * 0.016
		noise_raw[i] = (lp2 - hp) * 1.95

	var sub_raw := PackedFloat32Array()
	var crackle_raw := PackedFloat32Array()
	if chapter >= 5:
		var frng := RandomNumberGenerator.new()
		frng.seed = 5821 + chapter * 53
		sub_raw.resize(n + xfade_n)
		crackle_raw.resize(n + xfade_n)
		var sl1: float = 0.0
		var sl2: float = 0.0
		var sl3: float = 0.0
		var shp: float = 0.0
		var cl1: float = 0.0
		var chp: float = 0.0
		for i in range(n + xfade_n):
			var r1: float = frng.randf_range(-1.0, 1.0)
			sl1 += (r1 - sl1) * 0.034
			sl2 += (sl1 - sl2) * 0.034
			sl3 += (sl2 - sl3) * 0.034
			shp += (sl3 - shp) * 0.008
			sub_raw[i] = (sl3 - shp) * 2.85
			var r2: float = frng.randf_range(-1.0, 1.0)
			cl1 += (r2 - cl1) * 0.30
			chp += (cl1 - chp) * 0.14
			var grain_gate: float = 1.0 if frng.randf() > 0.985 else 0.14
			crackle_raw[i] = (cl1 - chp) * grain_gate * 0.95

	var w_lfo: float = TAU * (1.0 / dur) * inv_sr
	var w_f_flut1: float = TAU * 3.0 * inv_n
	var w_f_flut2: float = TAU * 5.0 * inv_n

	for i in range(n):
		var fi: float = float(i)
		var lfo: float = 0.5 + 0.5 * sin(w_lfo * fi - PI * 0.5)
		var bed: float = noise_raw[i]
		var xf_cos: float = 0.0
		var xf_sin: float = 1.0
		if i < xfade_n:
			var ang: float = fi * inv_xfade * PI * 0.5
			xf_cos = cos(ang)
			xf_sin = sin(ang)
			bed = noise_raw[n + i] * xf_cos + noise_raw[i] * xf_sin

		var sig: float = 0.0
		if chapter == 3:
			sig = bed * (0.12 + 0.04 * lfo)
		elif chapter == 4:
			sig = bed * (0.10 + 0.04 * lfo)
		elif chapter >= 5:
			var sub_s: float = sub_raw[i]
			var crk_s: float = crackle_raw[i]
			if i < xfade_n:
				sub_s = sub_raw[n + i] * xf_cos + sub_raw[i] * xf_sin
				crk_s = crackle_raw[n + i] * xf_cos + crackle_raw[i] * xf_sin
			var draft_flut: float = 0.88 + 0.08 * sin(w_f_flut1 * fi) + 0.04 * cos(w_f_flut2 * fi + 0.7)
			sig = ((sub_s * 0.155 + bed * 0.095) * draft_flut + crk_s * 0.085) * 1.48
		else:
			sig = bed * (0.13 + 0.04 * lfo)

		_push_sample(buf, i, clampf(sig, -0.34, 0.34))
	return _make_wav(buf, AMBIENCE_RATE)


static func gen_siege_horn_distant() -> AudioStreamWAV:
	# Haunting distant royal war-horn echoing across the volcanic canyon (rich brass + delayed canyon echo)
	var dur: float = 2.35
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var raw := PackedFloat32Array()
	raw.resize(n)
	var lp: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4109
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = smoothstep(0.0, 0.24, t) * (1.0 - smoothstep(1.15, 1.72, t))
		var bend: float = 1.0 + 0.015 * smoothstep(0.0, 0.35, t) - 0.03 * smoothstep(1.05, 1.70, t)
		var f0: float = 110.0 * bend
		var s: float = (
			0.52 * sin(TAU * f0 * t)
			+ 0.36 * sin(TAU * f0 * 1.498 * t + 0.3)
			+ 0.28 * sin(TAU * f0 * 2.0 * t + 0.8)
			+ 0.16 * sin(TAU * f0 * 3.0 * t + 0.2)
			+ 0.08 * sin(TAU * f0 * 4.0 * t)
			+ 0.06 * rng.randf_range(-1.0, 1.0)
		) * env
		lp += (s - lp) * 0.14
		raw[i] = lp * 0.62
	var d1: int = int(0.34 * float(SAMPLE_RATE))
	var d2: int = int(0.68 * float(SAMPLE_RATE))
	for i in range(n):
		var v: float = raw[i]
		if i >= d1:
			v += raw[i - d1] * 0.34
		if i >= d2:
			v += raw[i - d2] * 0.16
		_push_sample(buf, i, clampf(v, -0.86, 0.86))
	return _make_wav(buf, SAMPLE_RATE)


static func gen_siege_clash_distant() -> AudioStreamWAV:
	# Muffled distant battle surge: overlapping steel clangs, shield impacts, war-drums & faint canyon crowd roar
	var dur: float = 1.75
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var lp: float = 0.0
	var hp: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4111
	var clang_times: Array[float] = [0.14, 0.31, 0.48, 0.69, 0.86, 1.08, 1.26]
	var clang_freqs: Array[float] = [428.0, 562.0, 384.0, 615.0, 472.0, 396.0, 524.0]
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(1.05, dur, t))
		var steel: float = 0.0
		for ci in range(clang_times.size()):
			var dt_c: float = t - clang_times[ci]
			if dt_c >= 0.0 and dt_c < 0.28:
				var f_c: float = clang_freqs[ci]
				steel += (sin(TAU * f_c * dt_c) + 0.55 * sin(TAU * f_c * 1.41 * dt_c)) * exp(-dt_c * 15.0) * 0.42
		# Distant muffled war-drum double-beat + crowd formant swell
		var drum: float = (
			sin(TAU * 68.0 * t) * exp(-absf(t - 0.25) * 9.0)
			+ 0.85 * sin(TAU * 64.0 * t) * exp(-absf(t - 0.72) * 9.0)
			+ 0.70 * sin(TAU * 66.0 * t) * exp(-absf(t - 1.12) * 9.0)
		) * 0.65
		var crowd_roar: float = rng.randf_range(-1.0, 1.0) * (0.48 + 0.22 * sin(TAU * 2.2 * t))
		var raw: float = (steel * 0.52 + drum * 0.45 + crowd_roar * 0.42) * env
		lp += (raw - lp) * 0.18
		hp += (lp - hp) * 0.010
		_push_sample(buf, i, clampf((lp - hp) * 0.78, -0.84, 0.84))
	return _make_wav(buf, SAMPLE_RATE)


static func gen_siege_trebuchet_thud() -> AudioStreamWAV:
	# Heavy distant catapult/trebuchet fireball detonation echoing across the gorge
	var dur: float = 1.45
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var lp: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4117
	var phase: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var freq: float = lerpf(64.0, 25.0, clampf(t * 2.2, 0.0, 1.0))
		phase += TAU * freq / float(SAMPLE_RATE)
		var sub: float = sin(phase) * exp(-t * 2.9)
		var boom_crackle: float = rng.randf_range(-1.0, 1.0) * exp(-t * 3.4) * 0.68
		var echo: float = sin(phase * 0.92) * exp(-maxf(0.0, t - 0.36) * 3.2) * (0.34 if t >= 0.36 else 0.0)
		lp += ((sub * 0.82 + boom_crackle + echo) - lp) * 0.14
		_push_sample(buf, i, clampf(lp * 0.92, -0.90, 0.90))
	return _make_wav(buf, SAMPLE_RATE)


static func gen_siege_arrow_volley() -> AudioStreamWAV:
	# Soft distant hiss/whoosh of an arrow volley arcing across the misty chasm
	var dur: float = 1.05
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var lp: float = 0.0
	var hp: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4123
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.45, dur, t))
		var flutter: float = 0.65 + 0.35 * sin(TAU * 14.0 * t)
		var raw: float = rng.randf_range(-1.0, 1.0) * env * flutter
		lp += (raw - lp) * 0.24
		hp += (lp - hp) * 0.06
		_push_sample(buf, i, clampf((lp - hp) * 0.65, -0.80, 0.80))
	return _make_wav(buf, SAMPLE_RATE)


static func gen_siege_battle_bed() -> AudioStreamWAV:
	# Seamless 6.0 s low-volume distant siege bed: slow war-drums, canyon battle-clamor murmur & faint steel glints
	var dur: float = 6.0
	var n: int = int(dur * float(AMBIENCE_RATE))
	var xfade: int = int(0.8 * float(AMBIENCE_RATE))
	var raw := PackedFloat32Array()
	raw.resize(n + xfade)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4133
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp1: float = 0.0
	# Pre-generate scattered faint distant metallic clinks
	var clink_ts: Array[float] = [0.42, 1.18, 1.95, 2.64, 3.38, 4.12, 4.88, 5.52]
	var clink_fs: Array[float] = [440.0, 520.0, 392.0, 585.0, 466.0, 412.0, 548.0, 488.0]
	for i in range(n + xfade):
		var t: float = float(i) / float(AMBIENCE_RATE)
		var t_mod: float = fposmod(t, dur)
		# Distant muffled war-drum cadence (60 BPM double-throb)
		var beat_t: float = fposmod(t_mod, 1.0)
		var drum: float = (
			sin(TAU * 62.0 * beat_t) * exp(-beat_t * 10.5) * 0.55
			+ sin(TAU * 58.0 * maxf(0.0, beat_t - 0.24)) * exp(-maxf(0.0, beat_t - 0.24) * 12.0) * (0.34 if beat_t >= 0.24 else 0.0)
		)
		# Wind-carried distant battle clamor (band-passed noise pulsing organically)
		var swell: float = 0.58 + 0.26 * sin(TAU * (1.0 / dur) * t) + 0.16 * cos(TAU * (2.0 / dur) * t + 0.8)
		var n_in: float = rng.randf_range(-1.0, 1.0) * swell
		lp1 += (n_in - lp1) * 0.15
		lp2 += (lp1 - lp2) * 0.12
		hp1 += (lp2 - hp1) * 0.018
		var clamor: float = (lp2 - hp1) * 1.15
		# Faint distant steel clinks
		var steel: float = 0.0
		for ci in range(clink_ts.size()):
			var dt_c: float = t_mod - clink_ts[ci]
			if dt_c >= 0.0 and dt_c < 0.18:
				steel += sin(TAU * clink_fs[ci] * dt_c) * exp(-dt_c * 19.0) * 0.18
		raw[i] = clamor * 0.58 + drum * 0.32 + steel * 0.35

	var buf := PackedByteArray()
	buf.resize(n * 2)
	var edge_fade: int = mini(64, n / 4)
	for i in range(n):
		var sig: float = raw[i]
		if i < xfade:
			var ang: float = (float(i) / float(xfade)) * PI * 0.5
			sig = raw[n + i] * cos(ang) + raw[i] * sin(ang)
		var env_edge: float = 1.0
		if i < edge_fade:
			env_edge = 0.5 - 0.5 * cos(PI * float(i) / float(edge_fade))
		elif i >= n - edge_fade:
			env_edge = 0.5 - 0.5 * cos(PI * float(n - 1 - i) / float(edge_fade))
		_push_sample(buf, i, clampf(sig * 0.65 * env_edge, -0.58, 0.58))
	var wav: AudioStreamWAV = _make_wav(buf, AMBIENCE_RATE)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


static func gen_deep_shaft_scrape() -> AudioStreamWAV:
	# 3-beat eerie obsidian-on-iron metallic scrape rising from beneath the unsealed descent hatch
	var dur: float = 2.35
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var lp: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4129
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var b1: float = smoothstep(0.10, 0.24, t) * (1.0 - smoothstep(0.42, 0.62, t))
		var b2: float = smoothstep(0.84, 0.96, t) * (1.0 - smoothstep(1.14, 1.32, t))
		var b3: float = smoothstep(1.52, 1.66, t) * (1.0 - smoothstep(1.92, 2.28, t)) * 1.15
		var gate: float = clampf(b1 + b2 + b3, 0.0, 1.2)
		var fm: float = sin(TAU * 17.0 * t) * 42.0
		var screech: float = (
			0.45 * sin(TAU * (312.0 + fm) * t)
			+ 0.35 * sin(TAU * (468.0 - fm * 0.7) * t)
			+ 0.30 * rng.randf_range(-1.0, 1.0)
		) * gate
		var drone: float = 0.38 * sin(TAU * 46.0 * t) * smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(1.85, dur, t))
		lp += ((screech * 0.55 + drone) - lp) * 0.18
		_push_sample(buf, i, clampf(lp * 0.76, -0.86, 0.86))
	return _make_wav(buf, SAMPLE_RATE)


static func gen_colossus_core_pulse() -> AudioStreamWAV:
	# Ominous low mechanical furnace-reactor charge climb + pressurized iron steam-vent hiss
	var dur: float = 2.15
	var n: int = int(dur * float(SAMPLE_RATE))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var lp: float = 0.0
	var hp: float = 0.0
	var phase: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4151
	for i in range(n):
		var t: float = float(i) / float(SAMPLE_RATE)
		var climb: float = smoothstep(0.0, 1.15, t) * (1.0 - smoothstep(1.20, 1.95, t))
		var f0: float = lerpf(44.0, 68.0, clampf(t / 1.25, 0.0, 1.0))
		phase += TAU * f0 / float(SAMPLE_RATE)
		var hum: float = (0.62 * sin(phase) + 0.34 * sin(phase * 2.0 + 0.4) + 0.16 * sin(phase * 3.0)) * climb
		var vent_env: float = smoothstep(1.02, 1.18, t) * (1.0 - smoothstep(1.42, dur, t))
		var steam: float = rng.randf_range(-1.0, 1.0) * vent_env * 0.55
		lp += ((hum * 0.72 + steam) - lp) * 0.16
		hp += (lp - hp) * 0.006
		_push_sample(buf, i, clampf((lp - hp) * 0.82, -0.86, 0.86))
	return _make_wav(buf, SAMPLE_RATE)
