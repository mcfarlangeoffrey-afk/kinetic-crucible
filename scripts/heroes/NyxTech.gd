extends RefCounted
class_name NyxTech

## Nyx Apex Tech — Zero-Noise Stealth & Danger-Theft Phantom Eclipse
## Zero explosions: chains Shadow Blink resets, zero-noise precision crits, bolt parries,
## vault flanks, light snuffs, and Phase Swaps into an unseen 3-link Eclipse Veil.

var rt = null
var m: Node2D = null
var apex = null

var eclipse_window: float = 0.0
var eclipse_links: int = 0
var eclipse_veil_triggered: bool = false
var ghost_shroud_timer: float = 0.0
var _pulse_time: float = 0.0

func _init(controller, host: Node2D, apex_sys) -> void:
	rt = controller
	m = host
	apex = apex_sys

func reset_floor_state() -> void:
	eclipse_window = 0.0
	eclipse_links = 0
	eclipse_veil_triggered = false
	ghost_shroud_timer = 0.0
	_pulse_time = 0.0

func cleanup() -> void:
	rt = null
	m = null
	apex = null

func _is_nyx() -> bool:
	return m != null and not m.hero_profile.is_empty() and str(m.hero_profile.get("quirk_id", "")) == "VEIL_STEP"

func is_noise_muted() -> bool:
	return eclipse_window > 0.0 or ghost_shroud_timer > 0.0

func get_time_scale_override() -> float:
	return 0.30 if (eclipse_window > 0.0 and eclipse_links >= 1) else -1.0

func on_phantom_graze() -> void:
	if not _is_nyx():
		return
	_advance_eclipse_chain("GRAZE", true)

@warning_ignore("unused_parameter")
func on_crit_hit(ent: Dictionary, is_unwary_or_smoke: bool, is_air_prey: bool, killed: bool) -> void:
	if not _is_nyx() or rt == null:
		return

	if is_air_prey:
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("AIR_EXECUTION", 3.0, "3x Air Crit")
	if is_unwary_or_smoke and killed:
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("VEIL_AMBUSH", 3.0, "Silent Backstab")

	# Pure Stealth Entry: focused silent ambush kill opens Phantom Eclipse without needing a Graze.
	if eclipse_window <= 0.0 and is_unwary_or_smoke and killed and (bool(rt.focus_active) or float(rt.focus_blend) > 0.15):
		_advance_eclipse_chain("STEALTH_BREAK", true)
	elif eclipse_window > 0.0:
		_advance_eclipse_chain("AIR_CRIT" if is_air_prey else "FLANK_CRIT", false)

func on_vault_flank(is_heavy_vault: bool) -> void:
	if not _is_nyx():
		return
	if m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.record_physics_event("VAULT_FLANK", 1.0 if is_heavy_vault else 0.5, "Heavy Vault Flank" if is_heavy_vault else "Acrobatic Vault")
	if eclipse_window > 0.0:
		_advance_eclipse_chain("VAULT_FLANK", false)

func on_bolt_parry() -> void:
	if not _is_nyx():
		return
	if eclipse_window > 0.0:
		_advance_eclipse_chain("BOLT_PARRY", false)

func on_light_snuff() -> void:
	if not _is_nyx():
		return
	if eclipse_window > 0.0:
		_advance_eclipse_chain("SNUFF", false)

func on_phase_swap() -> void:
	if not _is_nyx():
		return
	if m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.record_physics_event("PHASE_SWAP_DROP", 1.0, "Phase Swap")
	if eclipse_window > 0.0:
		_advance_eclipse_chain("PHASE_SWAP", false)

func on_player_damaged() -> void:
	if eclipse_window > 0.0:
		eclipse_window = 0.0
		eclipse_links = 0
		eclipse_veil_triggered = false
		if apex != null:
			apex.report_timing("LATE", 0, "ECLIPSE BROKEN")

func _advance_eclipse_chain(link_kind: String, is_entry: bool) -> void:
	if m == null or rt == null:
		return

	var entering: bool = is_entry and eclipse_window <= 0.0
	if entering:
		eclipse_links = 1
		eclipse_window = 1.25
		eclipse_veil_triggered = false
	else:
		eclipse_links += 1
		eclipse_window = minf(1.45, eclipse_window + 0.42)

	rt.shave_cooldowns(0.8)
	rt.refund_focus(18.0)

	var pitch_mult: float = 1.0 + float(mini(eclipse_links, 4)) * 0.08
	if m.sfx != null:
		m.sfx.play("eclipse_chain", -5.5, pitch_mult, true)

	var has_player: bool = not m.player_ent.is_empty() and int(m.player_ent.get("hp", 0)) > 0
	var pp: Vector2i = m.player_ent.get("pos", Vector2i.ZERO) if has_player else Vector2i.ZERO
	var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(pp)) if has_player else Vector2.ZERO

	m._spawn_popup(pp, "ECLIPSE x%d (0 NOISE)" % eclipse_links, Color("#c084fc"))
	if apex != null:
		apex.report_timing("PERFECT", 0, "ECLIPSE x%d" % eclipse_links)

	# 3+ Link Payoff: ECLIPSE VEIL (zero-noise shroud, silent light snuff or smoke pocket, calm distant guards)
	if eclipse_links >= 3 and not eclipse_veil_triggered:
		eclipse_veil_triggered = true
		ghost_shroud_timer = 1.35
		rt.shave_cooldowns(1.5)
		rt.refund_focus(35.0)

		# Find nearest lit BRAZIER within 7 tiles and silently snuff it; otherwise weave a silent 3x3 SMOKE pocket!
		var best_braz: Dictionary = {}
		var best_braz_d: float = 7.0 * float(rt.TILE_SIZE) + 0.01
		for ent in m.entities:
			if int(ent.get("hp", 0)) <= 0:
				continue
			if str(ent.get("kind", "")) == "PROP" and str(ent.get("prop_kind", "")) == "BRAZIER":
				var bp: Vector2i = ent.get("pos", Vector2i.ZERO)
				var bw: Vector2 = ent.get("wpos", rt._tile_center(bp))
				var bd: float = bw.distance_to(pw)
				if bd < best_braz_d:
					best_braz_d = bd
					best_braz = ent

		if not best_braz.is_empty():
			m._snuff_brazier_silent(best_braz)
			var snuffed_p: Vector2i = best_braz.get("pos", pp)
			m._spawn_shockwave(snuffed_p, 120.0, Color(0.58, 0.30, 0.92, 0.50), 0.014)
			m._spawn_popup(snuffed_p, "SNUFFED!", Color("#c084fc"))
		else:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var sp := Vector2i(pp.x + dx, pp.y + dy)
					if sp.x <= 0 or sp.y <= 0 or sp.x >= m.map_w - 1 or sp.y >= m.map_h - 1:
						continue
					if m.walls.has(sp) or m.chasms.has(sp):
						continue
					var cur_s: String = str(m.surfaces.get(sp, ""))
					if cur_s in ["", "SMOKE", "STEAM"]:
						m.surfaces[sp] = "SMOKE"
						m.steam_timers[sp] = maxi(3, int(m.steam_timers.get(sp, 0)))
						m._set_surface(sp, "SMOKE")

		# Keep non-adjacent (> 3.5 tiles) investigating guards calm back to UNWARY / PATROL!
		var calm_min_px: float = 3.5 * float(rt.TILE_SIZE)
		for g in m.entities:
			if g == m.player_ent or str(g.get("kind", "")) != "MONSTER" or int(g.get("hp", 0)) <= 0:
				continue
			if str(g.get("alert", "UNWARY")) != "INVESTIGATING":
				continue
			var gp: Vector2i = g.get("pos", Vector2i.ZERO)
			var gw: Vector2 = g.get("wpos", rt._tile_center(gp))
			if gw.distance_to(pw) > calm_min_px:
				g["alert"] = "UNWARY"
				g["ai_state"] = "PATROL"
				g["investigate_timeout"] = -999.0
				g["nav_path"] = []
				g["nav_repath_timer"] = 0.0
				m._update_alert_badge(g)

		if m.sfx != null:
			m.sfx.play("eclipse_veil", -4.5, 1.0, true)
		if m.combo != null:
			m.combo.register_link("ECLIPSE VEIL!")
		m._spawn_shockwave(pp, 145.0, Color(0.72, 0.44, 1.0, 0.58), 0.016)
		m._spawn_hit_sparks(pp, Color("#c084fc"), 16)
		m._spawn_popup(pp, "ECLIPSE VEIL! (UNSEEN)", Color("#c084fc"))
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("PHANTOM_ECLIPSE", float(eclipse_links), "Eclipse x%d (%s)" % [eclipse_links, link_kind])
			m.sandbox.record_physics_event("ECLIPSE_VEIL", float(eclipse_links), "Unseen Veil (%s)" % link_kind)

@warning_ignore("unused_parameter")
func step(real_dt: float, sim_dt: float, focus_active: bool, was_focus_active: bool) -> void:
	if m == null or rt == null:
		return

	_pulse_time += real_dt
	if not _is_nyx():
		if eclipse_window > 0.0 or ghost_shroud_timer > 0.0:
			reset_floor_state()
		return

	if eclipse_window > 0.0:
		eclipse_window = maxf(0.0, eclipse_window - real_dt)
		if eclipse_window <= 0.0:
			eclipse_links = 0
			eclipse_veil_triggered = false

	if ghost_shroud_timer > 0.0:
		ghost_shroud_timer = maxf(0.0, ghost_shroud_timer - real_dt)

func append_indicators(out: Array) -> void:
	if m == null or rt == null or not _is_nyx():
		return
	if eclipse_window <= 0.0 and ghost_shroud_timer <= 0.0:
		return
	if m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return

	var pp: Vector2i = m.player_ent.get("pos", Vector2i.ZERO)
	var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(pp))
	var hz: float = float(m.player_ent.get("height_z", 0.0))
	var links_f: float = float(maxi(1, eclipse_links))
	var pulse_speed: float = 7.0 + links_f * 2.5
	var pulse_val: float = 0.5 + 0.5 * sin(_pulse_time * pulse_speed)
	var is_shroud: bool = ghost_shroud_timer > 0.0
	var base_rad: float = 28.0 + minf(links_f, 4.0) * 6.0
	var win_frac: float = clampf(eclipse_window / 1.45, 0.25, 1.0) if eclipse_window > 0.0 else clampf(ghost_shroud_timer / 1.35, 0.25, 1.0)
	var radius_px: float = lerpf(22.0, base_rad, win_frac) + pulse_val * 5.0

	var col: Color = Color("#67e8f9") if is_shroud else Color("#c084fc")
	if eclipse_window > 0.0 and is_shroud:
		col = Color("#c084fc").lerp(Color("#67e8f9"), pulse_val)
	var alpha: float = 0.88 if is_shroud else clampf(0.55 + win_frac * 0.35, 0.55, 0.90)

	out.append({
		"kind": "RING",
		"wpos": pw,
		"height_z": hz,
		"radius_px": radius_px,
		"color": col,
		"alpha": alpha,
		"pulse": pulse_val,
	})
