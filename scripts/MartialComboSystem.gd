extends RefCounted
class_name MartialComboSystem

## Universal 4-Button (LMB, E, Space, RMB), 5-Pattern Martial Combo State Machine
## Currently enabled exclusively for Torvald ("crag_forge" / "EARTHBREAKER") while
## structured around the universal input grammar so additional heroes plug in cleanly.
##
## The 5 Non-Overlapping Patterns (unlocked per-run via Level-Up Drafts; auto-unlocked in Sandbox/Puzzle):
##   1) FORGE SHUNT (Inertia Punt)  : LMB -> LMB -> E  (boosts with Physical Inertia; legacy LMB -> RMB -> E in Dojo)
##   2) ANVIL DROP (Jump-In Vault)  : Space -> [Apex Glint] -> LMB
##   3) SIEGE-BREAKER (Anti-Armor)  : E -> [Pause Glint] -> LMB
##   4) FURNACE CYCLONE (360 Spray) : LMB -> LMB -> [Pause Glint] -> LMB
##   5) SKYHOOK CATACLYSM (Air 3-Way): LMB -> E -> Space -> [Apex Glint] -> LMB | E | RMB (Inertia Slam)

const INERTIA_BURST_MIN := 30.0

const STATE_IDLE := "IDLE"
const STATE_L1 := "L1"
const STATE_L2_COIL := "L2_COIL"
const STATE_L1_RMB := "L1_RMB"
const STATE_E1_COIL := "E1_COIL"
const STATE_VAULT_AIR := "VAULT_AIR"
const STATE_ANVIL_PLUNGE := "ANVIL_PLUNGE"
const STATE_L1_E_POP := "L1_E_POP"
const STATE_SKYHOOK_AIR := "SKYHOOK_AIR"

# Timing windows (seconds) — tuned for Torvald's 0.42s Earthbreaker Maul cadence (including Oil/Ice footing recovery)
const LINK_WINDOW_SEC := 0.74
const POP_CHASE_WINDOW_SEC := 0.50
const PAUSE_GLINT_START := 0.20
const PAUSE_GLINT_END := 0.48
const PAUSE_PERFECT_START := 0.24
const PAUSE_PERFECT_END := 0.36

const AIR_MIN_COMMIT_SEC := 0.12
const AIR_GLINT_START_SEC := 0.14
const AIR_GLINT_END_SEC := 0.42
const AIR_PERFECT_START_SEC := 0.17
const AIR_PERFECT_END_SEC := 0.28

var rt = null
var m: Node2D = null

var state: String = STATE_IDLE
var state_t: float = 0.0
var glint_emitted: bool = false
var glint_open: bool = false
var glint_perfect: bool = false

var primed_target: Dictionary = {}
var last_rmb_spell_id: String = ""
var pending_anvil_grade: String = ""
var _coil_loop_active: bool = false
var _plunge_loop_active: bool = false

# Telemetry & HUD / Dojo snapshot scalars
var last_combo_id: String = ""
var last_combo_title: String = ""
var last_grade: String = ""
var last_delta_ms: int = 0
var banner_hold_t: float = 0.0
var step_display: String = "READY: [LMB] / [E] / [SPACE]"

func _init(controller, host: Node2D) -> void:
	rt = controller
	m = host

func _stop_combo_loops(fade_sec: float = 0.08) -> void:
	if m != null and m.sfx != null:
		if _coil_loop_active:
			m.sfx.stop_loop("_combo_coil", fade_sec)
		if _plunge_loop_active:
			m.sfx.stop_loop("_anvil_plunge", fade_sec)
	_coil_loop_active = false
	_plunge_loop_active = false

func cleanup() -> void:
	_stop_combo_loops(0.08)
	rt = null
	m = null
	primed_target = {}

func is_active_for_hero() -> bool:
	if m == null or m.hero_profile.is_empty():
		return false
	return str(m.hero_profile.get("quirk_id", "")) == "EARTHBREAKER"

func is_combo_unlocked(combo_id: String) -> bool:
	if m == null or combo_id == "":
		return false
	var sb: Variant = m.get("is_sandbox_mode")
	if sb is bool and (sb as bool):
		return true
	var pz: Variant = m.get("is_puzzle_mode")
	if pz is bool and (pz as bool):
		return true
	var uc: Variant = m.get("unlocked_combos")
	if uc is Dictionary:
		return (uc as Dictionary).has(combo_id)
	return false

func _has_physical_inertia() -> bool:
	if rt == null:
		return false
	var f_var: Variant = rt.get("footsies")
	if f_var != null and f_var.has_method("get_physical_inertia"):
		return float(f_var.get_physical_inertia()) >= INERTIA_BURST_MIN
	var tm: Variant = rt.get("torvald_momentum")
	if tm is float or tm is int:
		return float(tm) >= INERTIA_BURST_MIN
	return false

func _is_sandbox_with_legacy_rmb() -> bool:
	if m == null or rt == null:
		return false
	var sb: Variant = m.get("is_sandbox_mode")
	if not (sb is bool and (sb as bool)):
		return false
	var ab: Variant = rt.get("rmb_ability")
	return (ab is Dictionary and not (ab as Dictionary).is_empty())

func reset_state(silent: bool = true) -> void:
	var had_pause_coil: bool = (state in [STATE_E1_COIL, STATE_L2_COIL, STATE_SKYHOOK_AIR] and glint_emitted)
	_stop_combo_loops(0.08)
	state = STATE_IDLE
	state_t = 0.0
	glint_emitted = false
	glint_open = false
	glint_perfect = false
	primed_target = {}
	pending_anvil_grade = ""
	step_display = "READY: [LMB] / [E] / [SPACE]"
	if not silent and had_pause_coil:
		_notify_portrait("DROP", "", "", Color("#991b1b"))
	elif m != null and m.ui != null and m.ui.has_method("clear_combo_glint_border"):
		m.ui.clear_combo_glint_border()

func step(real_dt: float, sim_dt: float) -> void:
	if banner_hold_t > 0.0:
		banner_hold_t = maxf(0.0, banner_hold_t - real_dt)
	if m != null and m.ui != null and m.ui.has_method("tick_combo_portrait_chrome"):
		m.ui.tick_combo_portrait_chrome(real_dt)
	if not is_active_for_hero() or rt == null or m == null or m.player_ent.is_empty():
		if state != STATE_IDLE:
			reset_state(true)
		return

	# Tick Slag-Brand duration on any branded enemies
	if sim_dt > 0.0:
		for ent in m.entities:
			var sbt: float = float(ent.get("slag_brand_timer", 0.0))
			if sbt > 0.0:
				ent["slag_brand_timer"] = maxf(0.0, sbt - sim_dt)

	if state == STATE_IDLE:
		return

	var eff_dt: float = real_dt * (0.55 if bool(rt.focus_active) else 1.0)
	state_t += eff_dt
	glint_open = false
	glint_perfect = false

	match state:
		STATE_L1:
			var next_parts: Array[String] = []
			if is_combo_unlocked("COMBO_FORGE_SHUNT") or is_combo_unlocked("COMBO_FURNACE_CYCLONE"):
				next_parts.append("[LMB]")
			if is_combo_unlocked("COMBO_SKYHOOK_CATACLYSM"):
				next_parts.append("[E Pop]")
			if next_parts.is_empty():
				reset_state(true)
				return
			step_display = "[LMB ✓] ▸ %s" % " / ".join(next_parts)
			if state_t > LINK_WINDOW_SEC:
				reset_state(true)
		STATE_L1_RMB:
			if not is_combo_unlocked("COMBO_FORGE_SHUNT"):
				reset_state(true)
				return
			step_display = "[LMB ✓] ▸ [RMB ✓] ▸ [E Punt!]"
			if state_t > 0.56:
				reset_state(true)
		STATE_L1_E_POP:
			if not is_combo_unlocked("COMBO_SKYHOOK_CATACLYSM"):
				reset_state(true)
				return
			step_display = "[LMB ✓] ▸ [E Pop ✓] ▸ [SPACE Chase!]"
			if state_t > POP_CHASE_WINDOW_SEC:
				reset_state(true)
		STATE_E1_COIL:
			if not is_combo_unlocked("COMBO_SIEGE_BREAKER"):
				reset_state(true)
				return
			if state_t >= PAUSE_GLINT_START and state_t <= PAUSE_GLINT_END:
				glint_open = true
				glint_perfect = (state_t >= PAUSE_PERFECT_START and state_t <= PAUSE_PERFECT_END)
				step_display = "[E ✓] ▸ [★ FLASH NOW! -> LMB Siege-Breaker]"
				if not glint_emitted:
					_emit_glint_cue("SIEGE-BREAKER", false)
			elif state_t < PAUSE_GLINT_START:
				step_display = "[E ✓] ▸ [Wait for Gold Flash...]"
				if not glint_emitted and m.sfx != null:
					var pw_e1: Vector2 = m.player_ent.get("wpos", rt._tile_center(m.player_ent["pos"]))
					m.sfx.upsert_loop("_combo_coil", "loop_combo_coil", pw_e1, -18.0, lerpf(0.88, 1.24, clampf(state_t / PAUSE_GLINT_START, 0.0, 1.0)), false, "Hero_Combat")
					_coil_loop_active = true
			else:
				_report_timing("LATE", int(round((state_t - PAUSE_PERFECT_END) * 1000.0)), "SIEGE_BREAKER")
				reset_state(false)
		STATE_L2_COIL:
			var has_shunt: bool = is_combo_unlocked("COMBO_FORGE_SHUNT")
			var has_cyclone: bool = is_combo_unlocked("COMBO_FURNACE_CYCLONE")
			if not has_shunt and not has_cyclone:
				reset_state(true)
				return
			if has_cyclone:
				if state_t >= PAUSE_GLINT_START and state_t <= PAUSE_GLINT_END:
					glint_open = true
					glint_perfect = (state_t >= PAUSE_PERFECT_START and state_t <= PAUSE_PERFECT_END)
					step_display = "[LMB ✓] ▸ [LMB ✓] ▸ [★ FLASH! -> LMB Cyclone | E Shunt]" if has_shunt else "[LMB ✓] ▸ [LMB ✓] ▸ [★ FLASH! -> LMB Cyclone]"
					if not glint_emitted:
						_emit_glint_cue("FURNACE CYCLONE", false)
				elif state_t < PAUSE_GLINT_START:
					step_display = "[LMB ✓] ▸ [LMB ✓] ▸ [E Shunt | Wait Flash -> LMB]" if has_shunt else "[LMB ✓] ▸ [LMB ✓] ▸ [Wait for Gold Flash...]"
					if not glint_emitted and m.sfx != null:
						var pw_l2: Vector2 = m.player_ent.get("wpos", rt._tile_center(m.player_ent["pos"]))
						m.sfx.upsert_loop("_combo_coil", "loop_combo_coil", pw_l2, -18.0, lerpf(0.88, 1.24, clampf(state_t / PAUSE_GLINT_START, 0.0, 1.0)), false, "Hero_Combat")
						_coil_loop_active = true
				else:
					_report_timing("LATE", int(round((state_t - PAUSE_PERFECT_END) * 1000.0)), "FURNACE_CYCLONE")
					reset_state(false)
			else:
				var inert_tag: String = " [★ INERTIA!]" if _has_physical_inertia() else ""
				step_display = "[LMB ✓] ▸ [LMB ✓] ▸ [E Forge Shunt%s]" % inert_tag
				if state_t > 0.52:
					reset_state(true)
		STATE_VAULT_AIR:
			if not is_combo_unlocked("COMBO_ANVIL_DROP") or not bool(rt.jump_active):
				# Pure Space jump landed without pressing LMB -> 100% normal jump, zero penalty!
				reset_state(true)
				return
			var vz_v: float = float(rt.player_arc_vel_z)
			var hz_v: float = float(rt.player_arc_height_z)
			var in_apex_v: bool = (state_t >= AIR_GLINT_START_SEC and state_t <= AIR_GLINT_END_SEC and hz_v >= 0.24)
			if in_apex_v:
				glint_open = true
				glint_perfect = (absf(vz_v) <= 1.75 or (state_t >= AIR_PERFECT_START_SEC and state_t <= AIR_PERFECT_END_SEC))
				step_display = "[SPACE ✓] ▸ [★ APEX FLASH! -> LMB Anvil Drop]"
				if not glint_emitted:
					_emit_glint_cue("ANVIL DROP", true)
			else:
				step_display = "[SPACE ✓] ▸ [Climb to Apex...]"
		STATE_ANVIL_PLUNGE:
			step_display = "[SPACE ✓] ▸ [LMB ✓] ▸ PLUNGING!"
			if not bool(rt.jump_active):
				# Safety fallback if touchdown already resolved
				var g_p: String = pending_anvil_grade if pending_anvil_grade != "" else "GOOD"
				pending_anvil_grade = ""
				reset_state(true)
				rt.execute_combo_anvil_drop_touchdown(g_p)
			elif m.sfx != null:
				var pw_ap: Vector2 = m.player_ent.get("wpos", rt._tile_center(m.player_ent["pos"]))
				m.sfx.upsert_loop("_anvil_plunge", "loop_anvil_plunge", pw_ap, -11.0, clampf(1.0 + state_t * 0.45, 0.95, 1.35), false, "Hero_Combat")
				_plunge_loop_active = true
		STATE_SKYHOOK_AIR:
			if not is_combo_unlocked("COMBO_SKYHOOK_CATACLYSM"):
				reset_state(true)
				return
			if not bool(rt.jump_active):
				reset_state(false)
				return
			var vz_s: float = float(rt.player_arc_vel_z)
			var hz_s: float = float(rt.player_arc_height_z)
			var in_apex_s: bool = (state_t >= 0.11 and state_t <= 0.44 and hz_s >= 0.22)
			if in_apex_s:
				glint_open = true
				glint_perfect = (absf(vz_s) <= 1.85 or (state_t >= 0.16 and state_t <= 0.29))
				step_display = "[SKYHOOK ★ APEX!] -> [LMB Dunk | E Meteor | RMB Inertia Slam]"
				if not glint_emitted:
					_emit_glint_cue("SKYHOOK CATACLYSM", true)
			else:
				step_display = "[LMB ✓] ▸ [E ✓] ▸ [SPACE ✓] ▸ [Rising...]"

func append_indicators(out: Array) -> void:
	if not is_active_for_hero() or state == STATE_IDLE or m == null or m.player_ent.is_empty():
		return
	if glint_open:
		var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(m.player_ent["pos"]))
		var hz: float = float(m.player_ent.get("height_z", 0.0))
		out.append({
			"kind": "RING",
			"wpos": pw,
			"height_z": hz + 0.15,
			"radius_px": 40.0 if glint_perfect else 33.0,
			"color": Color("#fef08a") if glint_perfect else Color("#f59e0b"),
			"alpha": 0.92 if glint_perfect else 0.72,
			"pulse": 1.6,
		})

func _emit_glint_cue(combo_label: String, is_air: bool) -> void:
	glint_emitted = true
	if m == null or m.player_ent.is_empty():
		return
	var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(m.player_ent["pos"]))
	var hz: float = float(m.player_ent.get("height_z", 0.0))
	var maul_w: Vector2 = pw + rt.aim_dir * 20.0
	if m.sfx != null:
		if _coil_loop_active:
			m.sfx.stop_loop("_combo_coil", 0.08)
			_coil_loop_active = false
		var hid_g: String = rt._get_active_hero_id() if rt != null else str(m.hero_data.get("id", "crag_forge"))
		m.sfx.play_combo_glint(is_air, hid_g)
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_combo_weapon_glint_3d"):
		m.diorama_3d.spawn_combo_weapon_glint_3d(maul_w, hz + 0.55, Color("#fef08a"), false)
	_notify_portrait("GLINT_OPEN", combo_label, "", Color("#fef08a"))

func _notify_portrait(phase: String, combo_name: String, grade: String, col: Color) -> void:
	if m != null and m.ui != null and m.ui.has_method("notify_combo_beat"):
		m.ui.notify_combo_beat(phase, combo_name, grade, col, rt.aim_dir if rt != null else Vector2.RIGHT)

func _report_timing(grade: String, delta_ms: int, move_tag: String) -> void:
	last_grade = grade
	last_delta_ms = delta_ms
	if grade == "EARLY" and m != null and m.sfx != null:
		m.sfx.play_combo_early_miss()
	if rt != null and rt.apex != null:
		rt.apex.report_timing(grade, delta_ms, move_tag)

func _eval_pause_grade() -> Dictionary:
	var center_t: float = 0.5 * (PAUSE_PERFECT_START + PAUSE_PERFECT_END)
	var d_ms: int = int(round((state_t - center_t) * 1000.0))
	var gr: String = "PERFECT" if (state_t >= PAUSE_PERFECT_START and state_t <= PAUSE_PERFECT_END) else "GOOD"
	return {"grade": gr, "delta_ms": d_ms}

func _eval_air_grade() -> Dictionary:
	var vz: float = float(rt.player_arc_vel_z) if rt != null else 0.0
	var center_t: float = 0.5 * (AIR_PERFECT_START_SEC + AIR_PERFECT_END_SEC)
	var d_ms: int = int(round((state_t - center_t) * 1000.0))
	var is_perf: bool = glint_perfect or absf(vz) <= 1.75 or (state_t >= AIR_PERFECT_START_SEC and state_t <= AIR_PERFECT_END_SEC)
	return {"grade": "PERFECT" if is_perf else "GOOD", "delta_ms": d_ms}

func _complete_finisher(cid: String, title: String, grade: String, delta_ms: int, col: Color, spell_id: String = "") -> void:
	_stop_combo_loops(0.08)
	last_combo_id = cid
	last_combo_title = title
	last_grade = grade
	last_delta_ms = delta_ms
	banner_hold_t = 1.65
	step_display = "★ %s (%s!)" % [title, grade]
	_report_timing(grade, delta_ms, cid)
	_notify_portrait("FINISHER", title, grade, col)
	if m != null and not m.player_ent.is_empty():
		var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(m.player_ent["pos"]))
		var hz: float = float(m.player_ent.get("height_z", 0.0))
		if m.sfx != null and not (cid in ["COMBO_ANVIL_DROP", "COMBO_FORGE_SHUNT", "COMBO_CATALYST_PUNT", "COMBO_SHUNT_PUNT"]):
			var audio_cid: String = "COMBO_SKYHOOK_METEOR" if cid == "COMBO_CRUCIBLE_METEOR" else cid
			m.sfx.play_combo_finisher(audio_cid, grade, pw, spell_id)
		if m.sfx != null and grade == "PERFECT":
			var hid_c: String = rt._get_active_hero_id() if rt != null else str(m.hero_data.get("id", "crag_forge"))
			m.sfx.play_voice_emblem(hid_c, pw)
		if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_combo_weapon_glint_3d"):
			m.diorama_3d.spawn_combo_weapon_glint_3d(pw + rt.aim_dir * 22.0, hz + 0.45, col, true)
	state = STATE_IDLE
	state_t = 0.0
	glint_emitted = false
	glint_open = false
	glint_perfect = false
	primed_target = {}

# ------------------------------------------------------------------------------
# Input Interception & Post-Action Hooks Called by RealTimeController
# ------------------------------------------------------------------------------

func can_bypass_melee_cd_for_finisher() -> bool:
	if not is_active_for_hero() or rt == null:
		return false
	if state == STATE_E1_COIL:
		return is_combo_unlocked("COMBO_SIEGE_BREAKER")
	if state == STATE_L2_COIL:
		return is_combo_unlocked("COMBO_FURNACE_CYCLONE")
	if state == STATE_VAULT_AIR and bool(rt.jump_active):
		return is_combo_unlocked("COMBO_ANVIL_DROP")
	if state == STATE_SKYHOOK_AIR and bool(rt.jump_active):
		return is_combo_unlocked("COMBO_SKYHOOK_CATACLYSM")
	return false

func can_bypass_kick_cd_for_finisher() -> bool:
	if not is_active_for_hero() or rt == null:
		return false
	if state in [STATE_L2_COIL, STATE_L1_RMB] and state_t >= 0.015:
		return is_combo_unlocked("COMBO_FORGE_SHUNT")
	if state == STATE_SKYHOOK_AIR and bool(rt.jump_active):
		return is_combo_unlocked("COMBO_SKYHOOK_CATACLYSM")
	return false

func try_consume_melee_press() -> bool:
	## Called at top of trigger_melee() after cooldown/hitstop checks when ready to swing.
	## Returns true if this LMB press executed a dedicated Combo Finisher instead of a basic swing!
	if not is_active_for_hero() or rt == null:
		return false

	if state == STATE_E1_COIL:
		if not is_combo_unlocked("COMBO_SIEGE_BREAKER"):
			reset_state(true)
			return false
		if state_t < PAUSE_GLINT_START:
			# Anti-mash: pressed LMB before the 0.20s Pause Glint -> normal swing!
			_report_timing("EARLY", int(round((state_t - PAUSE_PERFECT_START) * 1000.0)), "SIEGE_BREAKER")
			reset_state(true)
			return false
		if state_t <= PAUSE_GLINT_END:
			var ev: Dictionary = _eval_pause_grade()
			var gr: String = str(ev["grade"])
			_complete_finisher("COMBO_SIEGE_BREAKER", "SIEGE-BREAKER", gr, int(ev["delta_ms"]), Color("#f97316"))
			rt.execute_combo_siege_breaker(gr)
			return true
		reset_state(false)
		return false

	if state == STATE_L2_COIL:
		if not is_combo_unlocked("COMBO_FURNACE_CYCLONE"):
			reset_state(true)
			return false
		if state_t < PAUSE_GLINT_START:
			_report_timing("EARLY", int(round((state_t - PAUSE_PERFECT_START) * 1000.0)), "FURNACE_CYCLONE")
			reset_state(true)
			return false
		if state_t <= PAUSE_GLINT_END:
			var ev4: Dictionary = _eval_pause_grade()
			var gr4: String = str(ev4["grade"])
			_complete_finisher("COMBO_FURNACE_CYCLONE", "FURNACE CYCLONE", gr4, int(ev4["delta_ms"]), Color("#fb923c"))
			rt.execute_combo_furnace_cyclone(gr4)
			return true
		reset_state(false)
		return false

	if state == STATE_VAULT_AIR and bool(rt.jump_active):
		if not is_combo_unlocked("COMBO_ANVIL_DROP"):
			reset_state(true)
			return false
		if state_t < AIR_MIN_COMMIT_SEC or float(rt.player_arc_height_z) < 0.20:
			_report_timing("EARLY", int(round((state_t - AIR_PERFECT_START_SEC) * 1000.0)), "ANVIL_DROP")
			reset_state(true)
			rt._active_swing_lock_t = maxf(rt._active_swing_lock_t, 0.26)
			return false
		var ev2: Dictionary = _eval_air_grade()
		var gr2: String = str(ev2["grade"])
		pending_anvil_grade = gr2
		state = STATE_ANVIL_PLUNGE
		state_t = 0.0
		glint_open = false
		_report_timing(gr2, int(ev2["delta_ms"]), "COMBO_ANVIL_DROP")
		rt.arm_combo_anvil_drop_plunge(gr2)
		return true

	if state == STATE_SKYHOOK_AIR and bool(rt.jump_active):
		if not is_combo_unlocked("COMBO_SKYHOOK_CATACLYSM"):
			reset_state(true)
			return false
		if state_t < 0.08:
			return false
		var ev5: Dictionary = _eval_air_grade()
		var gr5: String = str(ev5["grade"])
		var tgt5: Dictionary = primed_target
		_complete_finisher("COMBO_SKYHOOK_DUNK", "SKYHOOK DUNK", gr5, int(ev5["delta_ms"]), Color("#fde047"))
		rt.execute_combo_skyhook_dunk(tgt5, gr5)
		return true

	return false

func on_basic_melee_resolved(hit_confirmed: bool, used_rally_bat: bool, first_hit_ent: Dictionary) -> void:
	## Called at end of a normal trigger_melee() swing.
	if not is_active_for_hero() or used_rally_bat:
		return
	if hit_confirmed:
		rt.shave_active_rmb_cooldown(0.50)
	var has_shunt: bool = is_combo_unlocked("COMBO_FORGE_SHUNT")
	var has_cyclone: bool = is_combo_unlocked("COMBO_FURNACE_CYCLONE")
	var has_skyhook: bool = is_combo_unlocked("COMBO_SKYHOOK_CATACLYSM")
	if state == STATE_IDLE:
		if hit_confirmed and (has_shunt or has_cyclone or has_skyhook):
			state = STATE_L1
			state_t = 0.0
			glint_emitted = false
			primed_target = first_hit_ent
			var l1_parts: Array[String] = []
			if has_shunt or has_cyclone:
				l1_parts.append("[LMB]")
			if has_skyhook:
				l1_parts.append("[E Pop]")
			step_display = "[LMB ✓] ▸ %s" % " / ".join(l1_parts)
			_notify_portrait("STEP", "COMBO", "", Color("#e59838"))
	elif state == STATE_L1:
		if not has_shunt and not has_cyclone:
			reset_state(true)
			return
		state = STATE_L2_COIL
		state_t = 0.0
		glint_emitted = false
		if not first_hit_ent.is_empty():
			primed_target = first_hit_ent
		if has_shunt and has_cyclone:
			step_display = "[LMB ✓] ▸ [LMB ✓] ▸ [E Shunt | Wait Flash -> LMB]"
		elif has_cyclone:
			step_display = "[LMB ✓] ▸ [LMB ✓] ▸ [Wait for Gold Flash...]"
		else:
			step_display = "[LMB ✓] ▸ [LMB ✓] ▸ [E Forge Shunt]"
		_notify_portrait("STEP", "COIL", "", Color("#f59e0b"))

func try_consume_kick_press() -> bool:
	## Called inside trigger_kick() after cooldown check when ready to kick.
	if not is_active_for_hero() or rt == null:
		return false

	if state == STATE_L2_COIL:
		if not is_combo_unlocked("COMBO_FORGE_SHUNT"):
			reset_state(true)
			return false
		if state_t < 0.015:
			# Zero-dt back-to-back synthetic calls without an intervening realtime.step() frame fall through cleanly
			reset_state(true)
			return false
		if state_t <= 0.52:
			var has_inertia: bool = _has_physical_inertia()
			var shunt_title: String = "INERTIA SHUNT" if has_inertia else "FORGE SHUNT"
			var shunt_grade: String = "PERFECT" if has_inertia else "GOOD"
			var shunt_col: Color = Color("#fde047") if has_inertia else Color("#fbbf24")
			_complete_finisher("COMBO_FORGE_SHUNT", shunt_title, shunt_grade, 0, shunt_col)
			rt.execute_combo_shunt_punt(has_inertia, "inertia_burst" if has_inertia else "")
			return true

	if state == STATE_L1_RMB and state_t >= 0.015 and state_t <= 0.58:
		if not is_combo_unlocked("COMBO_FORGE_SHUNT"):
			reset_state(true)
			return false
		var sp_id: String = last_rmb_spell_id
		_complete_finisher("COMBO_CATALYST_PUNT", "CATALYST PUNT", "PERFECT", 0, Color("#38bdf8"))
		rt.execute_combo_shunt_punt(true, sp_id)
		return true

	if state == STATE_SKYHOOK_AIR and bool(rt.jump_active) and state_t >= 0.08:
		if not is_combo_unlocked("COMBO_SKYHOOK_CATACLYSM"):
			reset_state(true)
			return false
		var ev_m: Dictionary = _eval_air_grade()
		var gr_m: String = str(ev_m["grade"])
		var tgt_m: Dictionary = primed_target
		_complete_finisher("COMBO_CRUCIBLE_METEOR", "CRUCIBLE METEOR", gr_m, int(ev_m["delta_ms"]), Color("#f97316"))
		rt.execute_combo_skyhook_meteor(tgt_m, gr_m)
		return true

	return false

func on_basic_kick_resolved(kicked_any: bool, kicked_monster: Dictionary = {}) -> void:
	if not is_active_for_hero():
		return
	if kicked_any:
		rt.shave_active_rmb_cooldown(0.35)
	if state == STATE_L1 and state_t >= 0.015 and state_t <= LINK_WINDOW_SEC:
		if not is_combo_unlocked("COMBO_SKYHOOK_CATACLYSM"):
			reset_state(true)
			return
		var brand_tgt: Dictionary = kicked_monster if not kicked_monster.is_empty() else primed_target
		if not brand_tgt.is_empty() and brand_tgt.get("kind", "") == "MONSTER" and int(brand_tgt.get("hp", 0)) > 0:
			brand_tgt["slag_brand_timer"] = 3.0
			primed_target = brand_tgt
			state = STATE_L1_E_POP
			state_t = 0.0
			glint_emitted = false
			step_display = "[LMB ✓] ▸ [E Kick ✓] ▸ [SPACE Skyhook Chase!]"
			_notify_portrait("STEP", "SKYHOOK", "", Color("#f59e0b"))
			return
		reset_state(true)
		return
	if state == STATE_IDLE:
		if not is_combo_unlocked("COMBO_SIEGE_BREAKER"):
			return
		state = STATE_E1_COIL
		state_t = 0.0
		glint_emitted = false
		step_display = "[E ✓] ▸ [Wait for Gold Flash...]"
		_notify_portrait("STEP", "SIEGE COIL", "", Color("#e59838"))

func on_space_jump_launched() -> void:
	if not is_active_for_hero():
		return
	if state == STATE_L1_E_POP and state_t <= POP_CHASE_WINDOW_SEC:
		if not is_combo_unlocked("COMBO_SKYHOOK_CATACLYSM"):
			reset_state(true)
			return
		var popped: Dictionary = rt.execute_combo_skyhook_pop_kick(primed_target)
		if not popped.is_empty():
			primed_target = popped
		state = STATE_SKYHOOK_AIR
		state_t = 0.0
		glint_emitted = false
		step_display = "[LMB ✓] ▸ [E ✓] ▸ [SPACE ✓] ▸ [Rising...]"
		_notify_portrait("STEP", "SKYHOOK AIR", "", Color("#fbbf24"))
	elif is_combo_unlocked("COMBO_ANVIL_DROP"):
		state = STATE_VAULT_AIR
		state_t = 0.0
		glint_emitted = false
		pending_anvil_grade = ""
		step_display = "[SPACE ✓] ▸ [Climb to Apex...]"
	else:
		reset_state(true)

func on_jump_touchdown() -> void:
	if not is_active_for_hero():
		return
	if state == STATE_ANVIL_PLUNGE:
		var gr: String = pending_anvil_grade if pending_anvil_grade != "" else "GOOD"
		pending_anvil_grade = ""
		_complete_finisher("COMBO_ANVIL_DROP", "ANVIL DROP", gr, last_delta_ms, Color("#f59e0b"))
		rt.execute_combo_anvil_drop_touchdown(gr)
	elif state in [STATE_VAULT_AIR, STATE_SKYHOOK_AIR]:
		reset_state(state == STATE_VAULT_AIR)

func try_consume_rmb_press() -> bool:
	## Always returns false outside STATE_SKYHOOK_AIR with COMBO_SKYHOOK_CATACLYSM unlocked
	## so normal RMB always routes straight to Guard / Timed Parry-Clash.
	if not is_active_for_hero() or rt == null:
		return false

	if state == STATE_SKYHOOK_AIR and bool(rt.jump_active) and state_t >= 0.08:
		if not is_combo_unlocked("COMBO_SKYHOOK_CATACLYSM"):
			return false
		var ev_o: Dictionary = _eval_air_grade()
		var gr_o: String = str(ev_o["grade"])
		var tgt_o: Dictionary = primed_target
		var has_inertia: bool = _has_physical_inertia()
		# Preserve legacy Dojo Overcast drill in Sandbox when an RMB ability is bound
		if _is_sandbox_with_legacy_rmb():
			var fired_sb: bool = rt.execute_combo_skyhook_overcast(tgt_o, gr_o)
			if fired_sb:
				_complete_finisher("COMBO_SKYHOOK_OVERCAST", "SKYHOOK OVERCAST", gr_o, int(ev_o["delta_ms"]), Color("#38bdf8"))
				return true
		if has_inertia:
			var f_rmb: Variant = rt.get("footsies")
			if f_rmb != null and f_rmb.has_method("consume_physical_inertia"):
				f_rmb.consume_physical_inertia(INERTIA_BURST_MIN)
				rt.set("torvald_momentum", f_rmb.get_physical_inertia())
			else:
				rt.set("torvald_momentum", 0.0)
			_complete_finisher("COMBO_SKYHOOK_CATACLYSM", "SKYHOOK CATACLYSM", gr_o, int(ev_o["delta_ms"]), Color("#fde047"))
			rt.execute_combo_skyhook_dunk(tgt_o, gr_o)
			return true
		return false

	return false

func on_rmb_cast_resolved(spell_id: String) -> void:
	if not is_active_for_hero():
		return
	if not is_combo_unlocked("COMBO_FORGE_SHUNT"):
		return
	if state == STATE_L1 and state_t <= LINK_WINDOW_SEC:
		last_rmb_spell_id = spell_id
		# Refund 35% cooldown immediately for weaving RMB mid-combo!
		rt.discount_spell_cooldown_fraction(spell_id, 0.35)
		state = STATE_L1_RMB
		state_t = 0.0
		glint_emitted = false
		step_display = "[LMB ✓] ▸ [RMB ✓] ▸ [E Punt!]"
		_notify_portrait("STEP", "SPELL INFUSED", "", Color("#38bdf8"))

func get_hud_snapshot() -> Dictionary:
	return {
		"active": is_active_for_hero() and (state != STATE_IDLE or banner_hold_t > 0.0),
		"state": state,
		"glint_open": glint_open,
		"glint_perfect": glint_perfect,
		"step_display": step_display,
		"last_combo_id": last_combo_id,
		"last_combo_title": last_combo_title,
		"last_grade": last_grade,
		"last_delta_ms": last_delta_ms,
	}
