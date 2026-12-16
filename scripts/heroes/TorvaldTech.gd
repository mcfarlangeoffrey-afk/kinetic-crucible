extends RefCounted
class_name TorvaldTech

## Torvald Apex Tech — Pure Newtonian Mass, Pinball Iron Rally & Tunnel-Borer
## Zero magic AoE blasts: all payoffs come from elastic momentum stacking,
## Brass Clutch bullet-time catches, Forge Anvil / wall pitch-backs, and solid-stone tunneling.

var rt = null
var m: Node2D = null
var apex = null

var brass_clutch_timer: float = 0.0
var _clutch_cd: float = 0.0
var _pulse_time: float = 0.0

func _init(controller, host: Node2D, apex_sys) -> void:
	rt = controller
	m = host
	apex = apex_sys

func reset_floor_state() -> void:
	brass_clutch_timer = 0.0
	_clutch_cd = 0.0
	_pulse_time = 0.0

func cleanup() -> void:
	rt = null
	m = null
	apex = null

func _is_torvald() -> bool:
	return m != null and not m.hero_profile.is_empty() and str(m.hero_profile.get("quirk_id", "")) == "EARTHBREAKER"

func get_time_scale_override() -> float:
	return 0.28 if brass_clutch_timer > 0.0 else -1.0

func on_focus_pressed() -> bool:
	if not _is_torvald() or _clutch_cd > 0.0 or rt == null:
		return false
	if m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return false

	var pp: Vector2i = m.player_ent.get("pos", Vector2i.ZERO)
	var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(pp))
	var reach_px: float = 2.9 * float(rt.TILE_SIZE)

	for ent in m.entities:
		if ent == m.player_ent or int(ent.get("hp", 0)) <= 0:
			continue
		var kind: String = str(ent.get("kind", ""))
		var pk: String = str(ent.get("prop_kind", ""))
		var is_valid_ent: bool = (kind == "MONSTER") or (kind == "PROP" and pk in ["BOULDER", "OIL_CASK", "PRISM"])
		if not is_valid_ent:
			continue

		var ep: Vector2i = ent.get("pos", Vector2i.ZERO)
		var ew: Vector2 = ent.get("wpos", rt._tile_center(ep))
		if ew.distance_to(pw) > reach_px:
			continue

		var vel: Vector2 = ent.get("vel", Vector2.ZERO)
		var hz: float = float(ent.get("height_z", 0.0))
		var rrt: float = float(ent.get("rally_ready_timer", 0.0))
		if rrt > 0.0 or vel.length() > 75.0 or hz > 0.16:
			brass_clutch_timer = 0.28
			_clutch_cd = 0.35
			if m.sfx != null:
				m.sfx.play("brass_clutch", -5.5, 1.0, true)
			m._spawn_shockwave(pp, 140.0, Color(0.98, 0.80, 0.28, 0.58), 0.018)
			m._spawn_hit_sparks(pp, Color("#fde047"), 10)
			m._spawn_popup(pp, "BRASS CLUTCH!", Color("#fde047"))
			return true

	return false

func mark_open_room_pitch(ent: Dictionary, pop_up: bool = false) -> void:
	if ent.is_empty():
		return
	ent["torvald_rally_eligible"] = true
	ent["rally_ready_timer"] = 1.05
	if pop_up:
		ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), 5.4)
		ent["height_z"] = maxf(float(ent.get("height_z", 0.0)), 0.22)

func try_rally_bat(ent: Dictionary, aim_dir: Vector2) -> bool:
	if not _is_torvald() or rt == null or ent.is_empty() or int(ent.get("hp", 0)) <= 0:
		return false
	if m._is_immovable(ent):
		return false

	var kind: String = str(ent.get("kind", ""))
	var pk: String = str(ent.get("prop_kind", ""))
	var is_monster: bool = (kind == "MONSTER")
	var is_rally_prop: bool = (kind == "PROP" and pk in ["BOULDER", "OIL_CASK", "PRISM"])
	if not is_monster and not is_rally_prop:
		return false

	var vel: Vector2 = ent.get("vel", Vector2.ZERO)
	var cur_spd: float = vel.length()
	var hz: float = float(ent.get("height_z", 0.0))
	var rrt: float = float(ent.get("rally_ready_timer", 0.0))
	var prev_lvl: int = int(ent.get("rally_level", 0))
	var eligible_escalation: bool = (rrt > 0.0 or cur_spd > 65.0 or hz > 0.14 or prev_lvl > 0)

	# Stationary monsters take normal Maul cleave instead of Rally bat.
	if not eligible_escalation and is_monster:
		return false

	var r_lvl: int = mini(3, prev_lvl + 1)
	if rrt > 0.0 and prev_lvl == 0:
		# Open-room pitch (Kick / Stomp / Toss) serves as rally step 1, so batting the pitch escalates to Rally x2.
		r_lvl = 2
	elif rrt <= 0.0 and prev_lvl == 0:
		r_lvl = 1

	var ep: Vector2i = ent.get("pos", Vector2i.ZERO)
	var ew: Vector2 = ent.get("wpos", rt._tile_center(ep))
	var dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2.RIGHT

	# Sweet-spot timing check & clean Brass Clutch consumption on catch
	if r_lvl >= 2 and (brass_clutch_timer > 0.0 or bool(rt.focus_active) or rrt > 0.0):
		var grade: String = "PERFECT" if (brass_clutch_timer > 0.0 or bool(rt.focus_active)) else "GOOD"
		var delta_ms: int = int(round((0.14 - brass_clutch_timer) * 1000.0))
		if apex != null:
			apex.report_timing(grade, delta_ms, "IRON RALLY x%d" % r_lvl)
		brass_clutch_timer = 0.0
	elif brass_clutch_timer > 0.0:
		brass_clutch_timer = 0.0

	var spd: float = 540.0
	if r_lvl == 1:
		spd = maxf(cur_spd * 1.75, 580.0 if pk != "BOULDER" else 540.0)
		ent["overpenetrate"] = false
		ent["tunnel_borer"] = false
		rt.torvald_momentum = minf(100.0, float(rt.torvald_momentum) + 30.0)
		if m.combo != null:
			m.combo.register_link("BATTER UP!")
		m.trigger_hitstop(0.052)
		if m.sfx != null:
			m.sfx.play_at("domino", ew, -4.5, 1.12, true)
		m._spawn_popup(ep, "BATTER UP!", Color("#fde047"))
	elif r_lvl == 2:
		spd = clampf(maxf(cur_spd * 1.65, 760.0), 740.0, 900.0)
		ent["overpenetrate"] = true
		ent["tunnel_borer"] = false
		rt.refund_focus(22.0)
		rt.torvald_momentum = minf(100.0, float(rt.torvald_momentum) + 35.0)
		if m.combo != null:
			m.combo.register_link("IRON RALLY x2!")
		m.trigger_hitstop(0.058)
		if m.sfx != null:
			m.sfx.play_at("domino", ew, -4.5, 1.20, true)
			m.sfx.play("brass_clutch", -6.0, 1.12, true)
		m._spawn_shockwave(ep, 140.0, Color(0.98, 0.78, 0.24, 0.56), 0.018)
		m._spawn_popup(ep, "IRON RALLY x2! (OVERPENETRATE)", Color("#fbbf24"))
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("IRON_RALLY_2", spd, "Iron Rally x2 Overpenetrate")
	else:
		spd = clampf(maxf(cur_spd * 1.65, 960.0), 920.0, 1080.0)
		ent["overpenetrate"] = true
		ent["tunnel_borer"] = true
		rt.torvald_momentum = 100.0
		rt.refund_focus(45.0)
		if m.combo != null:
			m.combo.register_link("EARTHSHAKER OVERDRIVE!")
		m.trigger_hitstop(0.068)
		if m.sfx != null:
			m.sfx.play("tunnel_breach", -4.5, 1.0, true)
		m._spawn_shockwave(ep, 180.0, Color(0.98, 0.54, 0.16, 0.72), 0.024)
		m._spawn_popup(ep, "RALLY x3: TUNNEL BORER!", Color("#f97316"))
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("IRON_RALLY_3", spd, "Rally x3 Tunnel Borer")

	ent["rally_level"] = r_lvl
	ent["torvald_rally_eligible"] = true
	ent["rally_ready_timer"] = 0.0
	ent["rally_player_grace"] = 0.30
	ent["launch_source"] = "BATTER_UP"
	ent["drop_kicked"] = true
	ent["bounce_count"] = 0
	if is_monster:
		ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), 4.6)
		ent["height_z"] = maxf(float(ent.get("height_z", 0.0)), 0.22)
	else:
		ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), 3.2 if pk == "BOULDER" else 5.8)
		ent["height_z"] = maxf(float(ent.get("height_z", 0.0)), 0.16 if pk == "BOULDER" else 0.24)

	# Clear incoming velocity when not stasis-locked so head-on catches launch at full pure rally speed.
	if float(ent.get("stasis_timer", 0.0)) <= 0.0:
		ent["vel"] = Vector2.ZERO
	rt.apply_impulse(ent, dir * spd, 6 + r_lvl)

	if m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.record_physics_event("BATTER_UP", spd, "Rally x%d" % r_lvl)
	m.shake_strength = maxf(m.shake_strength, 4.0 + float(r_lvl) * 1.5)
	m._spawn_hit_sparks(ep, Color("#f97316") if r_lvl >= 3 else Color("#fde047"), 14 + r_lvl * 4)
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
		m.diorama_3d.add_camera_punch_3d(dir, 0.38 + float(r_lvl) * 0.10)
	return true

func handle_rally_wall_impact(ent: Dictionary, hit_p: Vector2i, wall_n: Vector2, vel: Vector2) -> bool:
	if m == null or rt == null or ent.is_empty():
		return false

	var r_lvl: int = int(ent.get("rally_level", 0))
	var is_boulder: bool = (str(ent.get("prop_kind", "")) == "BOULDER")
	var spd: float = vel.length()
	var ep: Vector2i = ent.get("pos", Vector2i.ZERO)
	var ew: Vector2 = ent.get("wpos", rt._tile_center(ep))
	var wn: Vector2 = wall_n.normalized() if wall_n.length_squared() > 0.0001 else (-vel.normalized() if spd > 0.01 else Vector2.UP)
	var dir_i := Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y))))

	# 1) Rally x3 TUNNEL-BORER: bore straight through solid interior masonry or doors via DestructionSystem!
	var hit_wall: bool = m.walls.has(hit_p)
	var hit_closed_door: bool = m.doors.has(hit_p) and not bool(m.doors[hit_p].get("open", false))
	if bool(ent.get("tunnel_borer", false)) and (hit_wall or hit_closed_door):
		if m.destruct != null:
			if hit_wall:
				m.destruct.damage_wall_at(hit_p, 110, "HEAVY_KINETIC", dir_i)
			elif hit_closed_door:
				m.destruct.damage_door_at(hit_p, 110, "HEAVY_KINETIC", dir_i)

		if not m.walls.has(hit_p) and not (m.doors.has(hit_p) and not bool(m.doors[hit_p].get("open", false))):
			var carry_v: Vector2 = vel * 0.78
			ent["vel"] = carry_v
			ent["tunnel_borer"] = false
			ent["overpenetrate"] = true
			if m.sfx != null:
				m.sfx.play_at("tunnel_breach", ew, -4.0, 1.0, true)
			m.shake_strength = maxf(m.shake_strength, 8.5)
			m.trigger_hitstop(0.06)
			m._spawn_shockwave(hit_p, 185.0, Color(0.98, 0.56, 0.16, 0.72), 0.026)
			m._spawn_hit_sparks(hit_p, Color("#f97316"), 22)
			m._spawn_popup(hit_p, "TUNNEL BORER BREACH!", Color("#f97316"))
			if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
				var punch_d: Vector2 = vel.normalized() if spd > 0.01 else Vector2.RIGHT
				m.diorama_3d.add_camera_punch_3d(punch_d, 0.56)
			if m.combo != null:
				m.combo.register_link("TUNNEL BORER!")
			if m.is_sandbox_mode and m.sandbox != null:
				m.sandbox.record_physics_event("TUNNEL_BORER", carry_v.length(), "Bored through solid masonry")
			return true

	# 2) Head-On / Sharp Elastic Pitch-Back Rebound back into Torvald's Maul zone!
	if bool(ent.get("torvald_rally_eligible", false)) and is_boulder and spd >= 160.0 and r_lvl < 3 and int(ent.get("bounce_count", 0)) < 3 and m.walls.has(hit_p):
		var refl: Vector2 = vel.bounce(wn)
		var refl_dir: Vector2 = refl.normalized() if refl.length_squared() > 0.0001 else wn
		if not m.player_ent.is_empty() and int(m.player_ent.get("hp", 0)) > 0:
			var pp: Vector2i = m.player_ent.get("pos", Vector2i.ZERO)
			var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(pp))
			var to_p: Vector2 = pw - ew
			var dist_p: float = to_p.length()
			if dist_p > 4.0 and dist_p <= 7.5 * float(rt.TILE_SIZE):
				var to_p_dir: Vector2 = to_p / dist_p
				if refl_dir.dot(to_p_dir) > 0.15:
					var angle_diff: float = refl_dir.angle_to(to_p_dir)
					var max_steer: float = deg_to_rad(20.0)
					refl_dir = refl_dir.rotated(clampf(angle_diff, -max_steer, max_steer)).normalized()

		var new_spd: float = clampf(spd * 0.78, 220.0, 760.0)
		var next_bc: int = int(ent.get("bounce_count", 0)) + 1
		ent["vel"] = refl_dir * new_spd
		ent["wpos"] = ew + wn * 3.0
		ent["bounce_count"] = next_bc
		ent["rally_ready_timer"] = 1.05
		ent["rally_player_grace"] = 0.08

		if m.combo != null:
			m.combo.register_link("BANK SHOT!")
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("BANK_SHOT", new_spd, "Pitch-Back x%d" % next_bc)
		if m.sfx != null:
			m.sfx.play_at("domino", ew, -6.0, 1.14 + float(next_bc - 1) * 0.08, true)
		m.shake_strength = maxf(m.shake_strength, 3.6)
		m._spawn_hit_sparks(ep, Color("#fbbf24"), 12)
		if m.diorama_3d != null and m.diorama_3d.active:
			m.diorama_3d.spawn_debris_3d(ep, "STONE", 5, wn)
			if m.diorama_3d.has_method("add_camera_punch_3d"):
				m.diorama_3d.add_camera_punch_3d(wn, 0.26)
		m._spawn_popup(ep, "PITCH-BACK! (SHIFT+LMB)", Color("#fde047"))
		return true

	return false

func handle_rally_entity_collision(ent: Dictionary, other: Dictionary, n_col: Vector2) -> bool:
	if m == null or rt == null or ent.is_empty() or other.is_empty():
		return false

	var r_lvl: int = int(ent.get("rally_level", 0))
	var vel: Vector2 = ent.get("vel", Vector2.ZERO)
	var spd: float = vel.length()
	var ep: Vector2i = ent.get("pos", Vector2i.ZERO)
	var ew: Vector2 = ent.get("wpos", rt._tile_center(ep))
	var op: Vector2i = other.get("pos", Vector2i.ZERO)
	var ow: Vector2 = other.get("wpos", rt._tile_center(op))
	var opk: String = str(other.get("prop_kind", ""))
	var v_dir: Vector2 = vel.normalized() if spd > 0.01 else (n_col.normalized() if n_col.length_squared() > 0.0001 else Vector2.RIGHT)

	# Forge Anvil elastic pitch-back rebound for Rally x1/x2 boulders (or any Rally x2 overpenetrating mass).
	var is_overpen: bool = bool(ent.get("overpenetrate", false)) and r_lvl >= 2
	if opk == "FORGE_ANVIL" and r_lvl < 3 and (is_overpen or (bool(ent.get("torvald_rally_eligible", false)) and str(ent.get("prop_kind", "")) == "BOULDER" and r_lvl >= 1 and spd >= 160.0)):
		var anvil_n: Vector2 = -n_col.normalized() if n_col.length_squared() > 0.0001 else -v_dir
		var refl_a: Vector2 = vel.bounce(anvil_n)
		var refl_a_dir: Vector2 = refl_a.normalized() if refl_a.length_squared() > 0.0001 else anvil_n
		if not m.player_ent.is_empty() and int(m.player_ent.get("hp", 0)) > 0:
			var pp: Vector2i = m.player_ent.get("pos", Vector2i.ZERO)
			var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(pp))
			var to_p: Vector2 = pw - ew
			var dist_p: float = to_p.length()
			if dist_p > 4.0 and dist_p <= 7.5 * float(rt.TILE_SIZE):
				var to_p_dir: Vector2 = to_p / dist_p
				if refl_a_dir.dot(to_p_dir) > 0.0:
					var angle_diff: float = refl_a_dir.angle_to(to_p_dir)
					refl_a_dir = refl_a_dir.rotated(clampf(angle_diff, -deg_to_rad(28.0), deg_to_rad(28.0))).normalized()
		var new_spd_a: float = clampf(spd * 0.80, 240.0, 760.0)
		ent["vel"] = refl_a_dir * new_spd_a
		ent["wpos"] = ew + anvil_n * 4.0
		ent["rally_ready_timer"] = 1.05
		ent["rally_player_grace"] = 0.08
		ent["bounce_count"] = int(ent.get("bounce_count", 0)) + 1
		if m.combo != null:
			m.combo.register_link("ANVIL PITCH-BACK!")
		if m.sfx != null:
			m.sfx.play_at("forge", ow, -5.0, 1.18, true)
		m.shake_strength = maxf(m.shake_strength, 4.2)
		m._spawn_hit_sparks(op, Color("#fde047"), 16)
		m._spawn_popup(op, "ANVIL PITCH-BACK!", Color("#fde047"))
		return true

	if not is_overpen:
		return false

	if str(other.get("kind", "")) == "MONSTER":
		if other.has("shield_dir"):
			other.erase("shield_dir")
			m._spawn_popup(op, "GUARD CRUSHED!", Color("#fbbf24"))
		var dmg: int = 12 + r_lvl * 4
		if m.combo != null:
			m.combo.register_link("OVERPENETRATE!")
		if m.sfx != null:
			m.sfx.play_at("domino", ow, -4.5, 1.06 + float(r_lvl) * 0.06, true)
		m.shake_strength = maxf(m.shake_strength, 5.6)
		m._spawn_hit_sparks(op, Color("#f97316"), 16)
		if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
			m.diorama_3d.add_camera_punch_3d(v_dir, 0.38)
		m._damage_entity(other, dmg, Color("#f97316"), "OVERPENETRATE -%d!" % dmg, true)
		if int(other.get("hp", 0)) > 0:
			other["knockdown_timer"] = maxf(float(other.get("knockdown_timer", 0.0)), 0.50)
			other["launch_source"] = "BATTER_UP"
			other["drop_kicked"] = true
			rt.apply_impulse(other, v_dir * 420.0, 6)
		ent["vel"] = vel * 0.90
		return true

	if opk == "CRUMBLING_PILLAR":
		var pdir := Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y))))
		if pdir == Vector2i.ZERO:
			pdir = Vector2i(0, 1)
		m._collapse_pillar(other, pdir)
		rt.refund_focus(18.0)
		ent["vel"] = vel * 0.88
		return true

	return false

@warning_ignore("unused_parameter")
func step(real_dt: float, sim_dt: float, focus_active: bool, was_focus_active: bool) -> void:
	if m == null or rt == null:
		return

	_pulse_time += real_dt
	if brass_clutch_timer > 0.0:
		brass_clutch_timer = maxf(0.0, brass_clutch_timer - real_dt)
	if _clutch_cd > 0.0:
		_clutch_cd = maxf(0.0, _clutch_cd - real_dt)

	var torvald_active: bool = _is_torvald()
	if not torvald_active:
		brass_clutch_timer = 0.0

	var can_check_miss: bool = (
		torvald_active
		and not m.player_ent.is_empty()
		and int(m.player_ent.get("hp", 0)) > 0
		and not rt.is_player_invulnerable()
	)
	var pp: Vector2i = m.player_ent.get("pos", Vector2i.ZERO) if can_check_miss else Vector2i.ZERO
	var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(pp)) if can_check_miss else Vector2.ZERO

	for ent in m.entities:
		if ent == m.player_ent or int(ent.get("hp", 0)) <= 0:
			continue

		var rrt: float = float(ent.get("rally_ready_timer", 0.0))
		if rrt > 0.0:
			rrt = maxf(0.0, rrt - sim_dt)
			ent["rally_ready_timer"] = rrt

		var rpg: float = float(ent.get("rally_player_grace", 0.0))
		if rpg > 0.0:
			rpg = maxf(0.0, rpg - sim_dt)
			ent["rally_player_grace"] = rpg

		var vel: Vector2 = ent.get("vel", Vector2.ZERO)
		var spd: float = vel.length()
		var hz: float = float(ent.get("height_z", 0.0))

		if spd < 45.0 and hz <= 0.05:
			if int(ent.get("rally_level", 0)) > 0 or bool(ent.get("overpenetrate", false)) or bool(ent.get("tunnel_borer", false)):
				ent["rally_level"] = 0
				ent["overpenetrate"] = false
				ent["tunnel_borer"] = false

		# Missed Rally Catch Risk (0 DMG knockback + stance stagger when failing to bat an incoming pitch-back Boulder!)
		if can_check_miss and str(ent.get("prop_kind", "")) == "BOULDER":
			if rrt > 0.0 and int(ent.get("rally_level", 0)) >= 1 and rpg <= 0.0 and spd >= 180.0:
				var ep: Vector2i = ent.get("pos", Vector2i.ZERO)
				var ew: Vector2 = ent.get("wpos", rt._tile_center(ep))
				if ew.distance_to(pw) <= 28.0:
					var v_hat: Vector2 = vel / spd
					m.player_ent["vel"] = v_hat * 260.0
					ent["rally_level"] = 0
					ent["overpenetrate"] = false
					ent["tunnel_borer"] = false
					ent["rally_ready_timer"] = 0.0
					ent["vel"] = vel * -0.25
					brass_clutch_timer = 0.0
					m.shake_strength = maxf(m.shake_strength, 4.0)
					if m.sfx != null:
						m.sfx.play_at("domino", pw, -6.0, 0.78, true)
					m._spawn_hit_sparks(pp, Color("#fbbf24"), 10)
					m._spawn_popup(pp, "STANCE BROKEN!", Color("#fb923c"))
					if apex != null:
						apex.report_timing("LATE", 95, "IRON RALLY MISS")

func append_indicators(out: Array) -> void:
	if m == null or rt == null or not _is_torvald():
		return

	var has_player: bool = not m.player_ent.is_empty() and int(m.player_ent.get("hp", 0)) > 0
	var pp: Vector2i = m.player_ent.get("pos", Vector2i.ZERO) if has_player else Vector2i.ZERO
	var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(pp)) if has_player else Vector2.ZERO
	var maul_reach: float = float(m.hero_profile.get("melee_reach", 84.0)) + 20.0

	for ent in m.entities:
		if ent == m.player_ent or int(ent.get("hp", 0)) <= 0:
			continue
		var rrt: float = float(ent.get("rally_ready_timer", 0.0))
		var r_lvl: int = int(ent.get("rally_level", 0))
		if rrt <= 0.0 and r_lvl < 2:
			continue

		var ep: Vector2i = ent.get("pos", Vector2i.ZERO)
		var ew: Vector2 = ent.get("wpos", rt._tile_center(ep))
		var hz: float = float(ent.get("height_z", 0.0))
		var ent_rad: float = float(ent.get("radius", 14.0))
		var in_reach: bool = has_player and ew.distance_to(pw) <= (maul_reach + ent_rad)
		var sweet_glow: bool = (brass_clutch_timer > 0.0) or in_reach

		var radius_px: float = 36.0
		if rrt > 0.0:
			var frac: float = clampf(rrt / 1.05, 0.0, 1.0)
			radius_px = lerpf(22.0, 56.0, frac)
		else:
			radius_px = 34.0 + float(r_lvl - 2) * 8.0 + sin(_pulse_time * 9.0) * 4.0

		var col: Color = Color("#fef08a") if sweet_glow else (Color("#f97316") if r_lvl >= 3 else Color("#fbbf24"))
		var alpha: float = 0.95 if sweet_glow else (0.84 if r_lvl >= 2 else 0.74)
		var pulse_val: float = 1.0 if sweet_glow else (0.55 + 0.45 * sin(_pulse_time * 10.0))

		out.append({
			"kind": "RING",
			"wpos": ew,
			"height_z": hz,
			"radius_px": radius_px,
			"color": col,
			"alpha": alpha,
			"pulse": pulse_val,
		})
