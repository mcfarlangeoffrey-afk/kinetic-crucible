extends RefCounted
class_name EnemyAIController

## Kinetic Crucible — Physics-Puzzle Enemy Archetypes, Telegraphed Intents,
## Strict Turn Resolution (Execute Locked Intents -> Reposition & Plan Next Intents),
## & MTG LIFO Stack Enemy-Spell Integration.

const KineticPhys = preload("res://scripts/KineticPhysics.gd")

var m: Node2D
var _last_telegraph_turn: int = -1
var _turn_telegraph_played: Dictionary = {}

func _init(host: Node2D) -> void:
	m = host

func _get_hero_id() -> String:
	if m == null:
		return ""
	if not m.hero_data.is_empty() and str(m.hero_data.get("id", "")) != "":
		return str(m.hero_data["id"])
	if not m.hero_profile.is_empty() and str(m.hero_profile.get("id", "")) != "":
		return str(m.hero_profile["id"])
	return ""

func _elev_delta_from_player(tp: Vector2i) -> int:
	if m == null or m.player_ent.is_empty():
		return 0
	return m._get_elev(tp) - m._get_elev(m.player_ent.get("pos", Vector2i.ZERO))

func _claim_turn_telegraph(tag: String) -> bool:
	if m == null or m.sfx == null:
		return false
	if m.turn_num != _last_telegraph_turn:
		_last_telegraph_turn = m.turn_num
		_turn_telegraph_played.clear()
	if _turn_telegraph_played.has(tag):
		return false
	_turn_telegraph_played[tag] = true
	return true

func _damage_player_ai(raw_dmg: int, col: Color, label_fmt: String, is_fire: bool = false) -> void:
	if m == null:
		return
	var hp_before: int = int(m.player_ent.get("hp", 0)) if not m.player_ent.is_empty() else 0
	m._damage_player_hazard(raw_dmg, col, label_fmt, is_fire)
	if not m.player_ent.is_empty() and int(m.player_ent.get("hp", 0)) < hp_before and m.sfx != null:
		var pw_h: Vector2 = m.player_ent.get("wpos", m._grid_to_world(m.player_ent.get("pos", Vector2i.ZERO)))
		m.sfx.play_effort(_get_hero_id(), "hurt", pw_h)

func update_alert_badge(ent: Dictionary) -> void:
	if ent.get("alert_lbl") == null or not is_instance_valid(ent["alert_lbl"]):
		return
	var lbl: Label = ent["alert_lbl"]
	if int(ent.get("brittle_turns", 0)) > 0:
		lbl.text = "❄"
		return
	match str(ent.get("alert", "HOSTILE")):
		"UNWARY": lbl.text = "💤"
		"INVESTIGATING": lbl.text = "❓"
		"FLEEING": lbl.text = "😱"
		_: lbl.text = ""

func collect_next_turn_danger_lanes() -> Dictionary:
	var danger: Dictionary = {}
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0 or not e.has("kinetic"):
			continue
		var k: Dictionary = e["kinetic"]
		if int(k.get("momentum", 0)) <= 0:
			continue
		var pred: Dictionary = KineticPhys.predict_turn_segmented_path(
			e["pos"], k, m.walls, m.chasms, m.surfaces, m.entities, e, m.doors, m.elevation, m.ramps, m.liquid_volume
		)
		for dp in pred.get("danger_next_turn", []):
			danger[dp] = true
	return danger

# Backward-compatible entry point (executes Step 3 then Step 4 synchronously when no Stack pause occurs)
func run_ally_and_monster_turns() -> bool:
	# Returns true if an Enemy Caster spell paused on the MTG LIFO Stack waiting for player Priority!
	var paused_on_stack: bool = execute_telegraphed_intents()
	if paused_on_stack:
		return true
	run_reposition_and_plan_intents()
	return false

# ------------------------------------------------------------------------------
# STEP 3 OF STRICT TURN ORDER: Execute Surviving Enemies' Locked Telegraphs
# (Runs AFTER World Physics so rolling boulders, waterfalls & firefronts can interrupt foes first!)
# ------------------------------------------------------------------------------

func execute_telegraphed_intents() -> bool:
	var pushed_enemy_spell: bool = false
	for e in m.entities.duplicate():
		if int(e.get("hp", 0)) <= 0 or e["kind"] != "MONSTER":
			continue
		var intent: Dictionary = e.get("intent", {})
		if intent.is_empty():
			continue
		var ep: Vector2i = e["pos"]
		# Interrupted if rolling/sliding from World Physics or frozen BRITTLE!
		var is_moving: bool = (e.has("kinetic") and int(e["kinetic"].get("momentum", 0)) > 0)
		var is_brittle: bool = (int(e.get("brittle_turns", 0)) > 0)
		var alert_st: String = str(e.get("alert", "HOSTILE"))
		if is_moving or is_brittle or alert_st != "HOSTILE":
			e["intent"] = {}
			m._spawn_popup(ep, "⚡ INTERRUPTED!", Color("#38bdf8"))
			continue

		var ikind: String = str(intent.get("kind", ""))
		e["intent"] = {}
		e["acted_turn"] = m.turn_num

		match ikind:
			"MARKSMAN_SHOT":
				var shot_dir: Vector2i = intent.get("dir", Vector2i(-1, 0))
				_execute_marksman_shot(e, shot_dir)
			"BRUTE_CHARGE":
				var ch_dir: Vector2i = intent.get("dir", Vector2i(-1, 0))
				var ch_dist: int = int(intent.get("dist", 3))
				_execute_brute_charge(e, ch_dir, ch_dist)
			"SHIELD_BASH":
				var b_dir: Vector2i = intent.get("dir", Vector2i(-1, 0))
				_execute_shield_bash(e, b_dir)
			"POWDER_TOSS":
				var t_pos: Vector2i = intent.get("target_pos", ep)
				_execute_powder_toss(e, t_pos)
			"HEAVY_SLAM":
				var hs_dir: Vector2i = intent.get("dir", Vector2i(-1, 0))
				_execute_kael_heavy_slam_tb(e, hs_dir)
			"MOLTEN_SLAG_SWEEP":
				var ms_dir: Vector2i = intent.get("dir", Vector2i(-1, 0))
				_execute_kael_molten_slag_sweep_tb(e, ms_dir)
			"SEISMIC_ANVIL_SLAM":
				var sa_dir: Vector2i = intent.get("dir", Vector2i(-1, 0))
				_execute_kael_seismic_anvil_slam_tb(e, sa_dir)
			"ZEALOT_CAST":
				var z_dir: Vector2i = intent.get("dir", Vector2i(-1, 0))
				var z_tgt: Vector2i = intent.get("target_pos", ep + z_dir * 3)
				var z_elem: String = str(intent.get("elem", "LIGHTNING"))
				# Strict range + mutual sight + clear LOS gate: never push unseen or through-wall spells onto the Stack!
				var z_dist: int = m._entity_chebyshev_dist(e, m.player_ent["pos"])
				var z_can_see: bool = m.visible_tiles.has(ep) and z_dist <= 7 and _has_clear_los(ep, z_tgt)
				if z_can_see:
					_push_zealot_spell_to_stack(e, z_elem, z_dir, z_tgt)
					pushed_enemy_spell = true

	if pushed_enemy_spell:
		var has_resp: bool = m._has_ready_instant_ability()
		var can_pause: bool = bool(m.hold_priority) or (bool(m.smart_priority_enabled) and m.hud != null and m.is_inside_tree() and has_resp)
		if can_pause:
			m.pending_enemy_step4 = true
			m._spawn_popup(m.player_ent["pos"], "⚡ STACK PRIORITY! Respond or [Space]", Color("#fbbf24"))
			m._log("⚡ Enemy spell on the LIFO Stack! Cast a highlighted [⚡ INSTANT] to counter-react, or press Space to resolve.")
			m._refresh_hud()
			return true
		else:
			# Auto-Pass (no Instant ready or headless mode): resolve enemy spells cleanly in exact LIFO order!
			while not m.spell_stack.is_empty():
				var top: Dictionary = m.spell_stack.pop_top()
				if top.get("marker") != null and is_instance_valid(top["marker"]):
					top["marker"].queue_free()
				if str(top.get("kind", "")) == "ENEMY_SPELL":
					resolve_enemy_stack_spell(top)
	return false

func _execute_marksman_shot(shooter: Dictionary, shot_dir: Vector2i) -> void:
	var sp: Vector2i = shooter["pos"]
	m._lunge_entity(shooter, shot_dir)
	if m.sfx != null:
		m.sfx.play_cue("crossbow_shot", m._grid_to_world(sp), {"spatial": true, "elev_delta": _elev_delta_from_player(sp)})
	var closed_d: Dictionary = m._get_closed_doors_dict()
	var trace: Dictionary = SpellStack.trace_beam(sp, shot_dir, 8, m.walls, m.entities, closed_d, true, shooter)
	var bpath: Array = trace["path"]
	m._spawn_beam_vfx(bpath, Color("#f87171"))
	if bool(trace["bounced"]):
		m.combo.register_link("PRISM DEFLECTED SHOT")
		if m.sfx != null:
			m.sfx.play_at("prism_bounce", m._grid_to_world(sp), -6.0, 1.08)
		m._spawn_popup(sp, "◇ SHOT DEFLECTED!", Color("#38bdf8"))

	var hit_wall_p: Vector2i = trace.get("hit_wall", Vector2i(-1, -1))
	if hit_wall_p != Vector2i(-1, -1) and m.wall_hazards.has(hit_wall_p) and not bool(m.wall_hazards[hit_wall_p].get("ruptured", false)):
		m.combo.register_link("BAITED PIPE RUPTURE")
		m._rupture_wall_hazard(hit_wall_p)
		m._log("🎯 %s's piercing bolt ruptured a wall fixture!" % str(shooter.get("name", "Marksman")))

	var hits: Array = trace["hits"]
	if hits.size() > 0:
		var victim: Dictionary = hits[0]
		var vpk: String = str(victim.get("prop_kind", ""))
		if victim["kind"] == "PLAYER":
			_damage_player_ai(5 if m.depth == 1 else 7, Color("#ef4444"), "🎯 BOLT -%d!")
		elif victim["kind"] == "MONSTER":
			m.combo.register_link("FRIENDLY FIRE")
			m._damage_entity(victim, 8, Color("#fde047"), "🎯 FRIENDLY FIRE -8!", true)
			m._log("🎯 Baited %s into shooting %s!" % [str(shooter.get("name", "Marksman")), str(victim.get("name", "ally"))])
			if int(victim.get("hp", 0)) > 0:
				m._slide_entity(victim, shot_dir, 1, 0, 2)
		elif vpk == "OIL_CASK":
			m.combo.register_link("BAITED CASK BLAST")
			m._detonate_oil_cask(victim, 1, 14)
		elif vpk == "CRUMBLING_PILLAR":
			m.combo.register_link("BAITED PILLAR COLLAPSE")
			m._collapse_pillar(victim, shot_dir)
		elif vpk == "BRAZIER":
			m._trigger_fire_explosion(victim["pos"], 1, 9)

func _execute_brute_charge(brute: Dictionary, ch_dir: Vector2i, ch_dist: int) -> void:
	var bp: Vector2i = brute["pos"]
	m._spawn_popup(bp, "🐂 BULL CHARGE!", Color("#fb923c"))
	if m.sfx != null:
		var bp_w: Vector2 = m._grid_to_world(bp)
		m.sfx.play_cue("brute_horn", bp_w, {"spatial": true, "elev_delta": _elev_delta_from_player(bp)})
		m.sfx.play_enemy_bark("BRUTE", "charge", bp_w)
	m.shake_strength = maxf(m.shake_strength, 4.5)
	m._slide_entity(brute, ch_dir, ch_dist, 0, 4)

func _execute_shield_bash(warden: Dictionary, b_dir: Vector2i) -> void:
	var wp: Vector2i = warden["pos"]
	var tgt_p: Vector2i = wp + b_dir
	warden["shield_dir"] = b_dir
	m._lunge_entity(warden, b_dir)
	m.sfx.play_at("shield_block", m._grid_to_world(wp), -7.0)
	var hit_e: Dictionary = m._get_entity_at(tgt_p)
	if hit_e.is_empty():
		m._spawn_popup(tgt_p, "🛡 BASH WHIFF!", Color("#94a3b8"))
		return
	if hit_e["kind"] == "PLAYER":
		_damage_player_ai(5 if m.depth == 1 else 6, Color("#f43f5e"), "🛡 SHIELD BASH -%d!")
		if int(m.player_ent.get("hp", 0)) > 0:
			m._slide_entity(m.player_ent, b_dir, 2, 0, 3)
	elif hit_e["kind"] == "MONSTER":
		m.combo.register_link("FRIENDLY SHIELD BASH")
		m._damage_entity(hit_e, 6, Color("#fde047"), "🛡 FRIENDLY BASH -6!", true)
		if int(hit_e.get("hp", 0)) > 0:
			m._slide_entity(hit_e, b_dir, 2, 0, 3)
	elif hit_e["kind"] == "PROP" and not m._is_immovable(hit_e):
		m._slide_entity(hit_e, b_dir, 2, 0, 3)

func _execute_powder_toss(sapper: Dictionary, t_pos: Vector2i) -> void:
	if m.walls.has(t_pos) or m.chasms.has(t_pos):
		return
	m._lunge_entity(sapper, Vector2i(signi(t_pos.x - sapper["pos"].x), signi(t_pos.y - sapper["pos"].y)))
	m.sfx.play_at("cask_shatter", m._grid_to_world(t_pos), -8.0)
	m._spawn_popup(t_pos, "💣 OIL & GAS FLASK!", Color("#bef264"))
	if str(m.surfaces.get(t_pos, "")) in ["", "OIL", "SMOKE", "STEAM"]:
		m.surfaces[t_pos] = "OIL"
		m.liquid_volume[t_pos] = int(m.liquid_volume.get(t_pos, 0)) + 2
		m._set_surface(t_pos, "OIL")
		m._refresh_surface_neighbors(t_pos)
	m._set_air_gas(t_pos, "EXPLOSIVE_GAS", 4)

func _push_zealot_spell_to_stack(zealot: Dictionary, elem: String, z_dir: Vector2i, z_tgt: Vector2i) -> void:
	var zp: Vector2i = zealot["pos"]
	var spell_lbl: String = ("⚡ %s: Chain Bolt" if elem == "LIGHTNING" else "🔥 %s: Pyre Bolt") % str(zealot.get("name", "Arc Zealot"))
	var entry := {
		"kind": "ENEMY_SPELL",
		"caster": zealot,
		"caster_origin": zp,
		"elem": elem,
		"dir": z_dir,
		"target_pos": z_tgt,
		"label": spell_lbl,
		"ability": {"icon": "⚡" if elem == "LIGHTNING" else "🔥", "name": spell_lbl},
		"target_gp": z_tgt,
	}
	m.spell_stack.items.append(entry)

func resolve_enemy_stack_spell(entry: Dictionary) -> void:
	var caster: Dictionary = entry.get("caster", {})
	var origin: Vector2i = entry.get("caster_origin", Vector2i(-1, -1))
	var elem: String = str(entry.get("elem", "LIGHTNING"))
	var z_dir: Vector2i = entry.get("dir", Vector2i(-1, 0))
	var z_tgt: Vector2i = entry.get("target_pos", origin + z_dir * 3)

	# Counter-play check! If the player killed, froze Brittle, or shoved the Zealot off its casting tile via the Stack -> FIZZLE!
	if caster.is_empty() or int(caster.get("hp", 0)) <= 0 or int(caster.get("brittle_turns", 0)) > 0 or caster["pos"] != origin:
		if origin != Vector2i(-1, -1) and m.visible_tiles.has(origin):
			m.combo.register_link("STACK SPELL COUNTERED")
			if m.sfx != null:
				m.sfx.play_cue("stack_spell_fizzle", m._grid_to_world(origin), {"spatial": true})
			m._spawn_popup(origin, "✨ SPELL COUNTERED!", Color("#38bdf8"))
			m._log("✨ Countered %s on the LIFO Stack!" % str(entry.get("label", "Enemy Spell")))
		return

	if elem == "LIGHTNING":
		var closed_d: Dictionary = m._get_closed_doors_dict()
		var trace: Dictionary = SpellStack.trace_beam(origin, z_dir, 9, m.walls, m.entities, closed_d, true, caster)
		var bpath: Array = trace["path"]
		m._spawn_beam_vfx(bpath, Color("#38bdf8"))
		if m.sfx != null:
			m.sfx.play_cue("elec_arc", m._grid_to_world(origin), {"spatial": true, "elev_delta": _elev_delta_from_player(origin)})
		if bool(trace["bounced"]):
			m.combo.register_link("STACK PRISM REFLECT")
			if m.sfx != null:
				m.sfx.play_at("prism_bounce", m._grid_to_world(origin), -6.0, 1.08)
			m._spawn_popup(origin, "◇ SPELL REFLECTED!", Color("#38bdf8"))
		var conducted: Dictionary = {}
		var anvils: Dictionary = {}
		for tp in bpath:
			if m.air_gases.has(tp):
				m._detonate_explosive_gas(tp, 12)
			if str(m.surfaces.get(tp, "")) == "WET" and not conducted.has(tp):
				m._trigger_wet_conduction(tp, 7, conducted, anvils)
		var hits: Array = trace["hits"]
		if hits.size() > 0:
			var he: Dictionary = hits[0]
			var hpk: String = str(he.get("prop_kind", ""))
			if he["kind"] == "PLAYER":
				m._play_electrocute_fx(m.player_ent, 1)
				_damage_player_ai(5 if m.depth == 1 else 7, Color("#38bdf8"), "⚡ ZEALOT ARC -%d!")
			elif he["kind"] == "MONSTER":
				m.combo.register_link("REFLECTED ARC HIT")
				m._play_electrocute_fx(he, 1)
				m._damage_entity(he, 9, Color("#38bdf8"), "⚡ ARC -9")
				if bool(he.get("metal_conductor", false)):
					m._trigger_wet_conduction(he["pos"], 7, conducted, anvils)
			elif hpk == "OIL_CASK":
				m._detonate_oil_cask(he, 1, 14)
			elif hpk == "FORGE_ANVIL":
				m._trigger_anvil_discharge(he, 8, conducted, anvils)
			elif hpk == "ARC_PYLON":
				m._activate_arc_pylon(he)
	else:
		# FIRE Pyre Bolt onto target_pos (can hit Oil/Gas/Ice/Player OR the Zealot itself if Phase-Swapped!)
		m._spawn_beam_vfx([origin, z_tgt], Color("#fb923c"))
		m.sfx.play_at("fire", m._grid_to_world(z_tgt), -8.5)
		m._apply_thermal_to_tile(z_tgt, 2, true)
		var v: Dictionary = m._get_entity_at(z_tgt)
		if not v.is_empty():
			if v["kind"] == "PLAYER":
				_damage_player_ai(5 if m.depth == 1 else 7, Color("#fb923c"), "🔥 PYRE BOLT -%d!", true)
			elif v["kind"] == "MONSTER":
				m.combo.register_link("FRIENDLY PYRE BLAST")
				m._damage_entity(v, 9, Color("#fb923c"), "🔥 PYRE -9")
			elif str(v.get("prop_kind", "")) == "OIL_CASK":
				m._detonate_oil_cask(v, 1, 14)

# ------------------------------------------------------------------------------
# STEP 4 OF STRICT TURN ORDER: Ally Turns, Enemy Reposition & Lock Next-Turn Intents
# ------------------------------------------------------------------------------

func run_reposition_and_plan_intents() -> void:
	var pp: Vector2i = m.player_ent["pos"]
	_run_ally_turns(pp)
	var danger_lanes: Dictionary = collect_next_turn_danger_lanes()
	_run_monster_turns(pp, danger_lanes)

func _can_melee_reach(from_p: Vector2i, to_p: Vector2i, ent: Dictionary) -> bool:
	# Prevent monsters/allies from reaching diagonally through sealed stone wall/closed-door corners or up 2-tier sheer cliffs!
	if absi(m._get_elev(from_p) - m._get_elev(to_p)) >= 2:
		return false
	var sz_t: int = int(ent.get("size_tiles", 1))
	if sz_t == 1:
		var d: Vector2i = to_p - from_p
		if absi(d.x) == 1 and absi(d.y) == 1:
			var c_x: Vector2i = from_p + Vector2i(d.x, 0)
			var c_y: Vector2i = from_p + Vector2i(0, d.y)
			var bx: bool = m.walls.has(c_x) or (m.doors.has(c_x) and not bool(m.doors[c_x].get("open", false)))
			var by: bool = m.walls.has(c_y) or (m.doors.has(c_y) and not bool(m.doors[c_y].get("open", false)))
			if bx and by:
				return false
	return true

func _run_ally_turns(pp: Vector2i) -> void:
	for e in m.entities.duplicate():
		if int(e.get("hp", 0)) <= 0 or e["kind"] != "ALLY":
			continue
		var ep: Vector2i = e["pos"]
		var target_m: Dictionary = {}
		for foe in m.entities:
			if foe["kind"] == "MONSTER" and int(foe.get("hp", 0)) > 0:
				if m._entity_chebyshev_dist(foe, ep) <= 1 and _can_melee_reach(ep, foe["pos"], e):
					target_m = foe
					break
		if not target_m.is_empty():
			var mdir: Vector2i = target_m["pos"] - ep
			m._lunge_entity(e, mdir)
			var ares: Dictionary = CombatSilQ.resolve_melee(e, target_m, "", "", false, m.rng)
			if bool(ares["hit"]):
				m._damage_entity(target_m, int(ares["damage"]), Color("#38bdf8"), str(ares["label"]))
		else:
			var to_p: Vector2i = pp - ep
			if maxi(absi(to_p.x), absi(to_p.y)) > 2:
				var np: Vector2i = ep + Vector2i(signi(to_p.x), signi(to_p.y))
				if m._can_entity_occupy(e, np):
					var a_old_e: int = m._get_elev(ep)
					e["pos"] = np
					m._tween_entity_pos(e, a_old_e, m._get_elev(np))

func _run_monster_turns(pp: Vector2i, danger_lanes: Dictionary) -> void:
	var detect_dist: int = 5 if m.lantern_lit else 2
	for e in m.entities.duplicate():
		if int(e.get("hp", 0)) <= 0 or e["kind"] != "MONSTER":
			continue
		if e.has("kinetic") and int(e["kinetic"].get("momentum", 0)) > 0:
			continue
		var ep: Vector2i = e["pos"]
		var m_sz: int = int(e.get("size_tiles", 1))
		var standing_in_fire: bool = false
		for mdy in range(m_sz):
			for mdx in range(m_sz):
				if str(m.surfaces.get(Vector2i(ep.x + mdx, ep.y + mdy), "")) == "BURNING":
					standing_in_fire = true
					break
			if standing_in_fire:
				break
		if standing_in_fire:
			m._damage_entity(e, 3, Color("#fb923c"), "🔥 -3")
			if int(e.get("hp", 0)) <= 0:
				continue
			if bool(e.get("volatile_keg", false)):
				m._detonate_powder_bearer(e)
				continue

		if int(e.get("brittle_turns", 0)) > 0:
			e["intent"] = {}
			update_alert_badge(e)
			continue

		if _is_overseer_kael(e):
			_sync_kael_phase_state_tb(e)
			if float(e.get("stagger_timer", 0.0)) > 0.0:
				e["stagger_timer"] = maxf(0.0, float(e.get("stagger_timer", 0.0)) - 1.0)
				e["armor_crack_timer"] = maxf(0.0, float(e.get("armor_crack_timer", 0.0)) - 1.0)
				e["intent"] = {}
				update_alert_badge(e)
				continue

		var diff: Vector2i = pp - ep
		var dist: int = m._entity_chebyshev_dist(e, pp)
		var alert_state: String = str(e.get("alert", "UNWARY"))

		if alert_state == "UNWARY":
			var in_haze: bool = (str(m.surfaces.get(pp, "")) in ["SMOKE", "STEAM", "SCALDING_STEAM"] or str(m.surfaces.get(ep, "")) in ["SMOKE", "STEAM", "SCALDING_STEAM"])
			var eff_detect: int = 2 if in_haze else detect_dist
			if m.visible_tiles.has(ep) and dist <= eff_detect:
				e["alert"] = "HOSTILE"
				update_alert_badge(e)
				if _claim_turn_telegraph("alert_spotted"):
					var ew_al: Vector2 = m._grid_to_world(ep)
					m.sfx.play_cue("alert_spotted", ew_al, {"spatial": true, "elev_delta": _elev_delta_from_player(ep)})
					m.sfx.play_enemy_bark(str(e.get("archetype", "GOBLIN")), "alert", ew_al)
				m._spawn_popup(ep, "❗ SPOTTED!", Color("#f87171"))
			continue

		if alert_state == "FLEEING":
			e["intent"] = {}
			var flee_step := Vector2i(-signi(diff.x), -signi(diff.y))
			var np: Vector2i = ep + flee_step
			if m._can_entity_occupy(e, np):
				var f_old_e: int = m._get_elev(ep)
				e["pos"] = np
				m._tween_entity_pos(e, f_old_e, m._get_elev(np))
				m._check_trap_trigger(np, e)
			continue

		if m_sz == 1 and danger_lanes.has(ep):
			if _try_dodge_danger_lane(e, ep, pp, danger_lanes):
				e["intent"] = {}
				continue

		var already_acted: bool = (int(e.get("acted_turn", -1)) == m.turn_num)
		var arch: String = str(e.get("archetype", "GOBLIN"))

		if _is_overseer_kael(e):
			if _plan_overseer_kael_turn(e, ep, pp, diff, dist, already_acted):
				continue

		# Archetype-specific tactical planning & movement!
		match arch:
			"MARKSMAN":
				if _plan_marksman_turn(e, ep, pp, diff, dist, already_acted):
					continue
			"FOUNDRY_BRUTE":
				if _plan_brute_turn(e, ep, pp, diff, dist, already_acted):
					continue
			"SHIELD_WARDEN":
				if _plan_shield_warden_turn(e, ep, pp, diff, dist, already_acted):
					continue
			"POWDER_BEARER":
				if _plan_powder_bearer_turn(e, ep, pp, diff, dist, already_acted):
					continue
			"ARC_ZEALOT":
				if _plan_arc_zealot_turn(e, ep, pp, diff, dist, already_acted):
					continue

		if already_acted:
			continue
		if dist == 1 and _can_melee_reach(ep, pp, e):
			_resolve_monster_melee(e, ep, pp, diff)
		elif dist <= 9:
			_step_monster_toward(e, ep, Vector2i(signi(diff.x), signi(diff.y)))

func _has_clear_los(from_p: Vector2i, to_p: Vector2i) -> bool:
	var dx: int = absi(to_p.x - from_p.x)
	var dy: int = absi(to_p.y - from_p.y)
	var sx: int = 1 if from_p.x < to_p.x else -1
	var sy: int = 1 if from_p.y < to_p.y else -1
	var err: int = dx - dy
	var cx: int = from_p.x
	var cy: int = from_p.y
	var safety: int = 0
	while (cx != to_p.x or cy != to_p.y) and safety < 32:
		safety += 1
		var e2: int = err * 2
		if e2 > -dy:
			err -= dy
			cx += sx
		if e2 < dx:
			err += dx
			cy += sy
		if cx == to_p.x and cy == to_p.y:
			break
		var cur := Vector2i(cx, cy)
		if m.walls.has(cur) or (m.doors.has(cur) and not bool(m.doors[cur].get("open", false))):
			return false
	return true

func _has_clear_cardinal_line(from_p: Vector2i, to_p: Vector2i, max_range: int) -> Vector2i:
	var dx: int = to_p.x - from_p.x
	var dy: int = to_p.y - from_p.y
	if dx != 0 and dy != 0:
		return Vector2i.ZERO
	var dist: int = maxi(absi(dx), absi(dy))
	if dist < 1 or dist > max_range:
		return Vector2i.ZERO
	var step := Vector2i(signi(dx), signi(dy))
	var cur: Vector2i = from_p
	for _i in range(dist - 1):
		cur += step
		if m.walls.has(cur) or (m.doors.has(cur) and not bool(m.doors[cur].get("open", false))):
			return Vector2i.ZERO
	return step

func _plan_marksman_turn(e: Dictionary, ep: Vector2i, pp: Vector2i, diff: Vector2i, dist: int, already_acted: bool) -> bool:
	var in_sight: bool = m.visible_tiles.has(ep)
	var aim_dir: Vector2i = _has_clear_cardinal_line(ep, pp, 7) if in_sight else Vector2i.ZERO
	if aim_dir != Vector2i.ZERO and dist >= 2:
		e["intent"] = {"kind": "MARKSMAN_SHOT", "dir": aim_dir, "label": "🎯 AIMING SHOT"}
		if e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
			(e["rig3d"] as CharacterRig3D).face_direction(aim_dir)
		m._spawn_popup(ep, "🎯 LOCKED AIM!", Color("#f87171"))
		if _claim_turn_telegraph("crossbow_draw"):
			m.sfx.play_cue("crossbow_draw", m._grid_to_world(ep), {"spatial": true, "elev_delta": _elev_delta_from_player(ep)})
		return true
	if already_acted:
		return true
	# Step onto the player's row or column to line up a clear lane shot!
	var step := Vector2i.ZERO
	if absi(diff.x) <= absi(diff.y) and diff.x != 0:
		step = Vector2i(signi(diff.x), 0)
	elif diff.y != 0:
		step = Vector2i(0, signi(diff.y))
	else:
		step = Vector2i(signi(diff.x), signi(diff.y))
	if dist == 1 and _can_melee_reach(ep, pp, e):
		# Backstep away from adjacent player if open, else melee poke
		var back_p: Vector2i = ep - Vector2i(signi(diff.x), signi(diff.y))
		if m._can_entity_occupy(e, back_p):
			_move_monster_to(e, ep, back_p)
			return true
		_resolve_monster_melee(e, ep, pp, diff)
		return true
	if dist <= 9 and step != Vector2i.ZERO:
		_step_monster_toward(e, ep, step)
		if m.visible_tiles.has(e["pos"]):
			var post_aim: Vector2i = _has_clear_cardinal_line(e["pos"], pp, 7)
			if post_aim != Vector2i.ZERO and m._entity_chebyshev_dist(e, pp) >= 2:
				e["intent"] = {"kind": "MARKSMAN_SHOT", "dir": post_aim, "label": "🎯 AIMING SHOT"}
				if e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
					(e["rig3d"] as CharacterRig3D).face_direction(post_aim)
				m._spawn_popup(e["pos"], "🎯 LOCKED AIM!", Color("#f87171"))
				if _claim_turn_telegraph("crossbow_draw"):
					m.sfx.play_cue("crossbow_draw", m._grid_to_world(e["pos"]), {"spatial": true, "elev_delta": _elev_delta_from_player(e["pos"])})
	return true

func _plan_brute_turn(e: Dictionary, ep: Vector2i, pp: Vector2i, diff: Vector2i, dist: int, already_acted: bool) -> bool:
	var charge_dir: Vector2i = _has_clear_cardinal_line(ep, pp, 4) if m.visible_tiles.has(ep) else Vector2i.ZERO
	if charge_dir != Vector2i.ZERO and dist >= 2 and not already_acted:
		e["intent"] = {"kind": "BRUTE_CHARGE", "dir": charge_dir, "dist": 3, "label": "🐂 BULL CHARGE"}
		if e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
			(e["rig3d"] as CharacterRig3D).face_direction(charge_dir)
		m._spawn_popup(ep, "🐂 REVIVING CHARGE!", Color("#fb923c"))
		if _claim_turn_telegraph("brute_horn"):
			var bw_t: Vector2 = m._grid_to_world(ep)
			m.sfx.play_cue("brute_horn", bw_t, {"spatial": true, "elev_delta": _elev_delta_from_player(ep)})
			m.sfx.play_enemy_bark("BRUTE", "charge", bw_t)
		return true
	if already_acted:
		return true
	if dist == 1 and _can_melee_reach(ep, pp, e):
		_resolve_monster_melee(e, ep, pp, diff)
		return true
	if dist <= 9:
		_step_monster_toward(e, ep, Vector2i(signi(diff.x), signi(diff.y)))
	return true

func _plan_shield_warden_turn(e: Dictionary, ep: Vector2i, pp: Vector2i, diff: Vector2i, dist: int, already_acted: bool) -> bool:
	# Face shield toward player along dominant cardinal axis!
	var face_d := Vector2i(signi(diff.x), 0) if absi(diff.x) >= absi(diff.y) else Vector2i(0, signi(diff.y))
	if face_d != Vector2i.ZERO:
		e["shield_dir"] = face_d
		if e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
			(e["rig3d"] as CharacterRig3D).face_direction(face_d)
	if dist == 1 and not already_acted and _can_melee_reach(ep, pp, e):
		e["intent"] = {"kind": "SHIELD_BASH", "dir": Vector2i(signi(diff.x), signi(diff.y)), "label": "🛡 SHIELD BASH"}
		m._spawn_popup(ep, "🛡 RAISING SHIELD!", Color("#fbbf24"))
		if _claim_turn_telegraph("shield_raise"):
			m.sfx.play_cue("shield_raise", m._grid_to_world(ep), {"spatial": true, "elev_delta": _elev_delta_from_player(ep)})
		return true
	if already_acted:
		return true
	if dist <= 9:
		_step_monster_toward(e, ep, Vector2i(signi(diff.x), signi(diff.y)))
	return true

func _plan_powder_bearer_turn(e: Dictionary, ep: Vector2i, pp: Vector2i, diff: Vector2i, dist: int, already_acted: bool) -> bool:
	if m.visible_tiles.has(ep) and dist >= 2 and dist <= 4 and not already_acted and int(e.get("oil_dribbles", 0)) > 0 and _has_clear_los(ep, pp):
		var t_pos: Vector2i = pp - Vector2i(signi(diff.x), signi(diff.y))
		if m.walls.has(t_pos) or m.chasms.has(t_pos):
			# Pick an open flanking tile beside the player before ever tossing directly onto them
			var alt_found: bool = false
			for d4 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var cand: Vector2i = pp + d4
				if not m.walls.has(cand) and not m.chasms.has(cand) and cand != ep:
					t_pos = cand
					alt_found = true
					break
			if not alt_found:
				t_pos = pp
		e["intent"] = {"kind": "POWDER_TOSS", "target_pos": t_pos, "label": "💣 OIL+GAS FLASK"}
		e["oil_dribbles"] = int(e.get("oil_dribbles", 1)) - 1
		if m.sfx != null:
			m.sfx.play_cue("powder_flask_prime", m._grid_to_world(ep), {"spatial": true, "elev_delta": _elev_delta_from_player(ep)})
		m._spawn_popup(ep, "💣 PRIMING FLASK!", Color("#bef264"))
		return true
	if already_acted:
		return true
	if dist == 1 and _can_melee_reach(ep, pp, e):
		_resolve_monster_melee(e, ep, pp, diff)
		return true
	if dist <= 9:
		var old_p: Vector2i = ep
		if _step_monster_toward(e, ep, Vector2i(signi(diff.x), signi(diff.y))):
			# Leaks finite 1u OIL trail behind it!
			if int(e.get("oil_dribbles", 0)) > 0 and str(m.surfaces.get(old_p, "")) == "":
				e["oil_dribbles"] = int(e["oil_dribbles"]) - 1
				m.surfaces[old_p] = "OIL"
				m.liquid_volume[old_p] = 1
				m._set_surface(old_p, "OIL")
				m._refresh_surface_neighbors(old_p)
	return true

func _plan_arc_zealot_turn(e: Dictionary, ep: Vector2i, pp: Vector2i, diff: Vector2i, dist: int, already_acted: bool) -> bool:
	var elem: String = str(e.get("caster_elem", "LIGHTNING"))
	# Strict mutual visibility + range (<=6) + clear LOS: unseen Zealots behind walls/doors NEVER cast blindly!
	if m.visible_tiles.has(ep) and not already_acted:
		if elem == "LIGHTNING":
			var line_d: Vector2i = _has_clear_cardinal_line(ep, pp, 6)
			if line_d != Vector2i.ZERO and dist >= 2:
				e["intent"] = {"kind": "ZEALOT_CAST", "elem": "LIGHTNING", "dir": line_d, "target_pos": pp, "label": "⚡ ARC BOLT (STACK)"}
				if e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
					(e["rig3d"] as CharacterRig3D).face_direction(line_d)
				m._spawn_popup(ep, "⚡ CHARGING ARC!", Color("#38bdf8"))
				if _claim_turn_telegraph("mage_charge"):
					m.sfx.play_cue("mage_charge", m._grid_to_world(ep), {"spatial": true, "elev_delta": _elev_delta_from_player(ep)})
				return true
		else:
			if dist >= 2 and dist <= 6 and _has_clear_los(ep, pp):
				e["intent"] = {"kind": "ZEALOT_CAST", "elem": "FIRE", "dir": Vector2i(signi(diff.x), signi(diff.y)), "target_pos": pp, "label": "🔥 PYRE BOLT (STACK)"}
				if e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
					(e["rig3d"] as CharacterRig3D).face_direction(Vector2i(signi(diff.x), signi(diff.y)))
				m._spawn_popup(ep, "🔥 CHARGING PYRE!", Color("#fb923c"))
				if _claim_turn_telegraph("mage_charge"):
					m.sfx.play_cue("mage_charge", m._grid_to_world(ep), {"spatial": true, "elev_delta": _elev_delta_from_player(ep)})
				return true
	if already_acted:
		return true
	if dist == 1 and _can_melee_reach(ep, pp, e):
		_resolve_monster_melee(e, ep, pp, diff)
		return true
	if dist <= 9:
		var step := Vector2i(signi(diff.x), 0) if (elem == "LIGHTNING" and absi(diff.x) <= absi(diff.y) and diff.x != 0) else Vector2i(signi(diff.x), signi(diff.y))
		_step_monster_toward(e, ep, step)
	return true

func _move_monster_to(e: Dictionary, old_p: Vector2i, np: Vector2i) -> void:
	var m_prev_e: int = m._get_elev(old_p)
	var m_next_e: int = m._get_elev(np)
	var mdir: Vector2i = np - old_p
	if mdir != Vector2i.ZERO and e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
		(e["rig3d"] as CharacterRig3D).face_direction(mdir)
	e["pos"] = np
	m._tween_entity_pos(e, m_prev_e, m_next_e)
	m._check_trap_trigger(np, e)

func _step_monster_toward(e: Dictionary, ep: Vector2i, step: Vector2i) -> bool:
	var np: Vector2i = ep + step
	var direct_sf: String = str(m.surfaces.get(np, ""))
	if m._can_entity_occupy(e, np) and _can_melee_reach(ep, np, e) and direct_sf != "BURNING" and direct_sf != "ACID":
		_move_monster_to(e, ep, np)
		return true
	# Fallback cardinal sidestep if diagonal is blocked
	if step.x != 0 and step.y != 0:
		for alt in [Vector2i(step.x, 0), Vector2i(0, step.y)]:
			var anp: Vector2i = ep + alt
			var alt_sf: String = str(m.surfaces.get(anp, ""))
			if m._can_entity_occupy(e, anp) and _can_melee_reach(ep, anp, e) and alt_sf != "BURNING" and alt_sf != "ACID":
				_move_monster_to(e, ep, anp)
				return true
	# Bounded BFS detour around walls, chasms, props, and live fire!
	var bfs_next: Vector2i = _find_turn_bfs_first_step(e, ep, m.player_ent["pos"])
	if bfs_next != Vector2i(-1, -1) and m._can_entity_occupy(e, bfs_next):
		_move_monster_to(e, ep, bfs_next)
		return true
	# Last resort: step even into hazard if it's the only legal advance
	if m._can_entity_occupy(e, np) and _can_melee_reach(ep, np, e):
		_move_monster_to(e, ep, np)
		return true
	return false

func _find_turn_bfs_first_step(e: Dictionary, start: Vector2i, goal: Vector2i, max_nodes: int = 160) -> Vector2i:
	var sz_t: int = int(e.get("size_tiles", 1))
	var queue: Array[Vector2i] = [start]
	var came_from: Dictionary = {start: start}
	var head: int = 0
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	]
	var found_goal: Vector2i = Vector2i(-1, -1)
	while head < queue.size() and head < max_nodes:
		var cur: Vector2i = queue[head]
		head += 1
		if cur != start and maxi(absi(cur.x - goal.x), absi(cur.y - goal.y)) <= 1 and _can_melee_reach(cur, goal, e):
			found_goal = cur
			break
		for d in dirs:
			var np: Vector2i = cur + d
			if came_from.has(np):
				continue
			if np.x < 0 or np.y < 0 or np.x + sz_t > m.map_w or np.y + sz_t > m.map_h:
				continue
			if d.x != 0 and d.y != 0:
				var ox := cur + Vector2i(d.x, 0)
				var oy := cur + Vector2i(0, d.y)
				if m.walls.has(ox) or m.chasms.has(ox) or m.walls.has(oy) or m.chasms.has(oy):
					continue
			var sf_n: String = str(m.surfaces.get(np, ""))
			if sf_n == "BURNING" or sf_n == "ACID":
				continue
			if (m._get_elev(np) - m._get_elev(cur)) >= 2 and not m.ramps.has(cur) and not m.ramps.has(np):
				continue
			# Check footprint clearance against walls, chasms, closed doors, and props
			var ok: bool = true
			for dy in range(sz_t):
				for dx in range(sz_t):
					var tp := Vector2i(np.x + dx, np.y + dy)
					if m.walls.has(tp) or m.chasms.has(tp):
						ok = false
						break
					if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
						ok = false
						break
					var occ: Dictionary = m._get_entity_at(tp)
					if not occ.is_empty() and occ != e and occ.get("kind") != "PLAYER":
						ok = false
						break
				if not ok:
					break
			if not ok:
				continue
			came_from[np] = cur
			queue.append(np)
	if found_goal == Vector2i(-1, -1):
		return Vector2i(-1, -1)
	var step_p: Vector2i = found_goal
	while came_from.has(step_p) and came_from[step_p] != start:
		step_p = came_from[step_p]
	return step_p

func _try_dodge_danger_lane(e: Dictionary, ep: Vector2i, pp: Vector2i, danger_lanes: Dictionary) -> bool:
	var best_dodge := Vector2i(-1, -1)
	var best_dodge_score: int = -9999
	for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		var cand: Vector2i = ep + dd
		if danger_lanes.has(cand) or not m._can_entity_occupy(e, cand):
			continue
		var cs: String = str(m.surfaces.get(cand, ""))
		if cs == "BURNING" or cs == "ACID":
			continue
		var sc: int = -maxi(absi(cand.x - pp.x), absi(cand.y - pp.y))
		if cs == "OIL" or cs == "ICE":
			sc -= 2
		if sc > best_dodge_score:
			best_dodge_score = sc
			best_dodge = cand
	if best_dodge != Vector2i(-1, -1):
		var d_old_e: int = m._get_elev(ep)
		e["pos"] = best_dodge
		m._tween_entity_pos(e, d_old_e, m._get_elev(best_dodge))
		m._spawn_popup(best_dodge, "💨 DODGED!", Color("#fde047"))
		m._check_trap_trigger(best_dodge, e)
		return true
	return false

func _resolve_monster_melee(e: Dictionary, ep: Vector2i, pp: Vector2i, diff: Vector2i) -> void:
	m._lunge_entity(e, Vector2i(signi(diff.x), signi(diff.y)))
	if _claim_turn_telegraph("melee_windup"):
		m.sfx.play_cue("melee_windup", m._grid_to_world(ep), {"spatial": true, "elev_delta": _elev_delta_from_player(ep)})
	var m_atk_elev: int = m._get_elev(ep) - m._get_elev(pp)
	var p_ice_tract: bool = m._has_passive("TECTONIC_BILLIARDS")
	var res: Dictionary = CombatSilQ.resolve_melee(
		e,
		m.player_ent,
		str(m.surfaces.get(ep, "")),
		str(m.surfaces.get(pp, "")),
		m.braced,
		m.rng,
		m_atk_elev,
		p_ice_tract,
		false
	)
	if bool(res["hit"]):
		var dmg: int = int(res["damage"])
		# Cap surprise Depth-1 non-boss melee crit spikes so Room 1/2 goblins don't chunk half the hero's HP in 1 swing!
		if m.depth == 1 and str(e.get("archetype", "")) != "BOSS":
			dmg = mini(dmg, 6)
		var ward: int = int(m.player_ent.get("ward", 0))
		if ward > 0:
			var blocked: int = mini(ward, dmg)
			m.player_ent["ward"] = ward - blocked
			dmg -= blocked
		if dmg > 0:
			if m.sfx != null:
				m.sfx.play("hurt", -7.0)
				m.sfx.play_effort(_get_hero_id(), "hurt", m.player_ent.get("wpos", m._grid_to_world(pp)))
			m._damage_entity(m.player_ent, dmg, Color("#f43f5e"), "-%d" % dmg)
		else:
			m._spawn_popup(pp, "🛡 WARDED!", Color("#38bdf8"))
	else:
		m._spawn_popup(pp, str(res["label"]), Color("#7dd3fc"))

# ------------------------------------------------------------------------------
# Overseer Kael Multi-Stage Boss Logic (Phase 1 / Phase 2 OVERSTOKED CRUCIBLE)
# ------------------------------------------------------------------------------

func _is_overseer_kael(ent: Dictionary) -> bool:
	if ent.is_empty():
		return false
	if bool(ent.get("is_overseer", false)) or str(ent.get("id", "")) == "overseer_vip":
		return true
	if bool(ent.get("is_boss", false)):
		var arch_u: String = str(ent.get("archetype", "")).to_upper()
		if arch_u in ["KAEL", "OVERSEER"] or str(ent.get("name", "")).to_lower().contains("kael"):
			return true
	return false

func is_kael_phase2(kael: Dictionary) -> bool:
	if not _is_overseer_kael(kael):
		return false
	if int(kael.get("phase", 1)) >= 2 or bool(kael.get("overstoked", false)):
		return true
	var hp_k: int = int(kael.get("hp", 0))
	var max_hp_k: int = maxi(1, int(kael.get("max_hp", hp_k)))
	return hp_k > 0 and hp_k * 2 < max_hp_k

func is_kael_clean_accident_kill(kael: Dictionary) -> bool:
	if kael.is_empty() or not _is_overseer_kael(kael):
		return false
	return int(kael.get("hp", 0)) <= 0 and not bool(kael.get("damaged_by_player_weapon", false))

func shatter_kael_crust(kael: Dictionary, source_tag: String = "THERMAL_SHOCK") -> bool:
	if m != null and m.realtime != null and m.realtime.has_method("shatter_kael_crust"):
		return bool(m.realtime.call("shatter_kael_crust", kael, source_tag))
	if kael.is_empty() or not _is_overseer_kael(kael) or int(kael.get("hp", 0)) <= 0:
		return false
	if not bool(kael.get("hyper_armor", false)) and bool(kael.get("_crust_shattered", false)):
		return false
	kael["hyper_armor"] = false
	kael["_crust_shattered"] = true
	kael["stagger_timer"] = 3.2
	kael["armor_crack_timer"] = 3.2
	kael["temp_armor_shred"] = maxi(2, int(kael.get("temp_armor_shred", 2)))
	kael["poise"] = 0.0
	kael["windup_timer"] = 0.0
	kael["windup_kind"] = ""
	kael["charge_active"] = false
	kael["intent"] = {}
	kael["combat_phase"] = "RECOVERY"
	kael["recovery_timer"] = 3.2
	if is_instance_valid(kael.get("rig3d")):
		var r3_sh: Variant = kael.get("rig3d")
		if r3_sh.has_method("stop_windup"):
			r3_sh.call("stop_windup")
	var kp_sh: Vector2i = kael.get("pos", Vector2i.ZERO)
	if m != null:
		var kw_sh: Vector2 = kael.get("wpos", m._grid_to_world(kp_sh))
		m._spawn_popup(kp_sh, "CRUST SHATTERED!", Color("#67e8f9"))
		m._spawn_hit_sparks(kp_sh, Color("#67e8f9"), 20)
		m._spawn_shockwave(kp_sh, 150.0, Color("#67e8f9"), 0.022)
		if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.get("combat_vfx") != null:
			var cvfx: Variant = m.diorama_3d.get("combat_vfx")
			var scale_3d: float = 2.0 / 48.0
			var y3: float = float(m.diorama_3d.sample_height_3d(kw_sh)) if m.diorama_3d.has_method("sample_height_3d") else 0.0
			var p3 := Vector3(kw_sh.x * scale_3d, y3 + 1.0, kw_sh.y * scale_3d)
			if cvfx.has_method("spawn_impact_flash_55ms"):
				cvfx.call("spawn_impact_flash_55ms", p3, 4.2)
			if cvfx.has_method("spawn_directional_spark_fan"):
				cvfx.call("spawn_directional_spark_fan", p3, Vector2.RIGHT, 20, true)
		var played_anim: bool = false
		if m.has_method("play_entity_foundry_action"):
			played_anim = bool(m.call("play_entity_foundry_action", kael, "Kael_Armor_Shatter_P2", 0.08))
			if not played_anim:
				played_anim = bool(m.call("play_entity_foundry_action", kael, "Enemy_Poise_Break_Fall", 0.08))
		if not played_anim and is_instance_valid(kael.get("rig3d")):
			var r3_a: Variant = kael.get("rig3d")
			if r3_a.has_method("play_foundry_action"):
				played_anim = bool(r3_a.call("play_foundry_action", "Kael_Armor_Shatter_P2", 0.08))
				if not played_anim:
					r3_a.call("play_foundry_action", "Enemy_Poise_Break_Fall", 0.08)
		if m.sfx != null:
			m.sfx.play_at("shield_shatter", kw_sh, -3.5, 0.90, true)
			if m.sfx.has_method("play_voice_line"):
				m.sfx.play_voice_line("kael_crust_shatter_01", kw_sh, {"speaker": "kael", "force": true, "source_tag": source_tag})
	return true

func _sync_kael_phase_state_tb(kael: Dictionary) -> void:
	if not _is_overseer_kael(kael) or int(kael.get("hp", 0)) <= 0:
		return
	if float(kael.get("poise_max", 0.0)) < 40.0:
		kael["poise_max"] = 40.0
		if not kael.has("poise") or float(kael.get("poise", 0.0)) <= 0.0:
			kael["poise"] = 40.0
	if not kael.has("damaged_by_player_weapon"):
		kael["damaged_by_player_weapon"] = false
	if is_kael_phase2(kael) and not bool(kael.get("_kael_p2_engaged", false)):
		kael["_kael_p2_engaged"] = true
		kael["phase"] = 2
		kael["overstoked"] = true
		kael["hyper_armor"] = true
		kael["_crust_shattered"] = false
		if is_instance_valid(kael.get("rig3d")) and kael["rig3d"].has_method("set_boss_phase2_glow"):
			kael["rig3d"].call("set_boss_phase2_glow", true)
		m._spawn_popup(kael.get("pos", Vector2i.ZERO), "🔥 OVERSTOKED CRUCIBLE!", Color("#fb923c"))
	if bool(kael.get("hyper_armor", false)):
		var kp: Vector2i = kael.get("pos", Vector2i.ZERO)
		var sf: String = str(m.surfaces.get(kp, ""))
		if sf in ["WET", "STEAM", "SCALDING_STEAM"] or m.wet_film.has(kp) or bool(kael.get("slag_rooted", false)):
			shatter_kael_crust(kael, "THERMAL_SHOCK")

func _plan_overseer_kael_turn(e: Dictionary, ep: Vector2i, pp: Vector2i, diff: Vector2i, dist: int, already_acted: bool) -> bool:
	var step_dir := Vector2i(signi(diff.x), signi(diff.y))
	if step_dir == Vector2i.ZERO:
		step_dir = Vector2i(0, 1)
	if not is_kael_phase2(e) and not bool(e.get("kael_rallied", false)):
		e["kael_rallied"] = true
		for other in m.entities:
			if other == e or str(other.get("kind", "")) != "MONSTER" or int(other.get("hp", 0)) <= 0:
				continue
			if str(other.get("alert", "UNWARY")) in ["UNWARY", "INVESTIGATING"] and Vector2((other["pos"] as Vector2i) - ep).length() <= 10.0:
				other["alert"] = "HOSTILE"
				m._update_alert_badge(other)
		m._spawn_popup(ep, "📣 GARRISON RALLY!", Color("#fb923c"))
	if already_acted:
		return true
	if is_kael_phase2(e):
		var k_idx: int = int(e.get("kael_p2_combo_idx", 0))
		if dist <= 3 and _can_melee_reach(ep, pp, e):
			e["kael_p2_combo_idx"] = k_idx + 1
			if k_idx % 2 == 0:
				e["intent"] = {"kind": "MOLTEN_SLAG_SWEEP", "dir": step_dir, "label": "🔥 MOLTEN SLAG SWEEP"}
				m._spawn_popup(ep, "🔥 CHARGING SLAG SWEEP!", Color("#fb923c"))
			else:
				e["intent"] = {"kind": "SEISMIC_ANVIL_SLAM", "dir": step_dir, "label": "⚒ SEISMIC ANVIL SLAM"}
				m._spawn_popup(ep, "⚒ CHARGING ANVIL SLAM!", Color("#ef4444"))
			return true
	else:
		if dist <= 2 and _can_melee_reach(ep, pp, e):
			e["intent"] = {"kind": "HEAVY_SLAM", "dir": step_dir, "windup": 0.92, "unblockable": true, "label": "💥 HEAVY SLAM"}
			m._spawn_popup(ep, "💥 HEAVY SLAM WINDUP!", Color("#ef4444"))
			return true
	if dist <= 11:
		_step_monster_toward(e, ep, step_dir)
	return true

func _execute_kael_heavy_slam_tb(e: Dictionary, dir: Vector2i) -> void:
	var ep: Vector2i = e["pos"]
	var pp: Vector2i = m.player_ent["pos"]
	e["_has_swung"] = true
	m._lunge_entity(e, dir)
	m._spawn_shockwave(ep, 116.0, Color("#ef4444"), 0.022)
	if m.sfx != null:
		m.sfx.play_at("boom", m._grid_to_world(ep), -5.5, 0.82)
	if m._entity_chebyshev_dist(e, pp) <= 2 and absi(m._get_elev(ep) - m._get_elev(pp)) <= 1:
		_damage_player_ai(9 if m.depth == 1 else 12, Color("#ef4444"), "💥 HEAVY SLAM -%d!")

func _execute_kael_molten_slag_sweep_tb(e: Dictionary, dir: Vector2i) -> void:
	var ep: Vector2i = e["pos"]
	var ew: Vector2 = m._grid_to_world(ep)
	var pp: Vector2i = m.player_ent["pos"]
	var aim_n: Vector2 = Vector2(dir).normalized() if dir != Vector2i.ZERO else Vector2.RIGHT
	e["_has_swung"] = true
	m._lunge_entity(e, dir)
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.get("combat_vfx") != null:
		var cvfx: Variant = m.diorama_3d.get("combat_vfx")
		if cvfx.has_method("spawn_molten_slag_sweep_3d"):
			cvfx.call("spawn_molten_slag_sweep_3d", ew, aim_n, 140.0)
	elif m.diorama_3d != null and m.diorama_3d.has_method("stamp_history_scorch"):
		m.diorama_3d.call("stamp_history_scorch", ew + aim_n * 72.0, 1.2, 0.82, 0.95)
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var tp := ep + Vector2i(dx, dy)
			if tp.x <= 0 or tp.y <= 0 or tp.x >= m.map_w - 1 or tp.y >= m.map_h - 1:
				continue
			if m.walls.has(tp) or m.chasms.has(tp):
				continue
			var tw: Vector2 = m._grid_to_world(tp)
			var to_t: Vector2 = tw - ew
			if to_t.length() > 144.0:
				continue
			if to_t.length() > 28.0 and to_t.normalized().dot(aim_n) < 0.34:
				continue
			if not _has_clear_los(ep, tp):
				continue
			if m.diorama_3d != null and m.diorama_3d.has_method("stamp_history_scorch"):
				m.diorama_3d.call("stamp_history_scorch", tw, 0.78, 0.75, 0.90)
			if str(m.surfaces.get(tp, "")) == "OIL" or m.oil_slick.has(tp) or m.oil_film.has(tp):
				if m.elemental != null and m.elemental.has_method("ignite_connected_oil"):
					m.elemental.ignite_connected_oil(tp, 12)
				else:
					m._ignite_connected_oil(tp, 12)
	var to_p: Vector2 = m._grid_to_world(pp) - ew
	if to_p.length() <= 140.0 and (to_p.length() <= 36.0 or to_p.normalized().dot(aim_n) >= 0.34) and absi(m._get_elev(ep) - m._get_elev(pp)) <= 1:
		_damage_player_ai(8 if m.depth == 1 else 10, Color("#fb923c"), "🔥 MOLTEN SLAG SWEEP -%d!", true)

func _execute_kael_seismic_anvil_slam_tb(e: Dictionary, dir: Vector2i) -> void:
	var ep: Vector2i = e["pos"]
	var ew: Vector2 = m._grid_to_world(ep)
	var pp: Vector2i = m.player_ent["pos"]
	e["_has_swung"] = true
	m._lunge_entity(e, dir)
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.get("combat_vfx") != null:
		var cvfx: Variant = m.diorama_3d.get("combat_vfx")
		if cvfx.has_method("spawn_seismic_anvil_slam_3d"):
			cvfx.call("spawn_seismic_anvil_slam_3d", ew, 156.0)
	m._spawn_shockwave(ep, 156.0, Color("#ef4444"), 0.025)
	m._spawn_hit_sparks(ep, Color("#fb923c"), 18)
	m._spawn_popup(ep, "⚒ SEISMIC ANVIL SLAM!", Color("#ef4444"))
	for ent_p in m.entities.duplicate():
		if ent_p == e or ent_p == m.player_ent or int(ent_p.get("hp", 0)) <= 0 or ent_p.get("kind") != "PROP":
			continue
		if m._grid_to_world(ent_p["pos"]).distance_to(ew) > 156.0:
			continue
		var pk_p: String = str(ent_p.get("prop_kind", ""))
		if pk_p == "CRUMBLING_PILLAR" and not bool(ent_p.get("collapsed", false)):
			if m.arch != null and m.arch.has_method("collapse_pillar"):
				m.arch.collapse_pillar(ent_p, dir if dir != Vector2i.ZERO else Vector2i(0, 1))
			else:
				m._collapse_pillar(ent_p, dir if dir != Vector2i.ZERO else Vector2i(0, 1))
		elif m.destruct != null and not (pk_p in ["FORGE_ANVIL", "SHRINE", "ARC_PYLON"]):
			m.destruct.damage_prop(ent_p, 16, "SEISMIC", dir)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if dx * dx + dy * dy > 6:
				continue
			var tp := ep + Vector2i(dx, dy)
			if tp.x <= 0 or tp.y <= 0 or tp.x >= m.map_w - 1 or tp.y >= m.map_h - 1:
				continue
			if m.arch != null:
				if m.weak_ledges.has(tp):
					m.arch.collapse_weak_ledge(tp)
				if m.wooden_bridges.has(tp):
					m.arch.damage_or_collapse_bridge(tp, "SEISMIC", false, 2)
				if m.walls.has(tp) and str(m.walls.get(tp, "")) == "CRACKED_WALL":
					m.arch.breach_cracked_wall(tp)
			if m.diorama_3d != null and m.diorama_3d.has_method("remove_solid_decor_at_tile"):
				if m.wow == null or not m.wow.is_active_foundry():
					m.diorama_3d.call("remove_solid_decor_at_tile", tp)
	if m.wow != null:
		m.wow.on_explosion_or_blast(ep, 2, false, true)
	if m._entity_chebyshev_dist(e, pp) <= 3 and absi(m._get_elev(ep) - m._get_elev(pp)) <= 1:
		_damage_player_ai(10 if m.depth == 1 else 13, Color("#ef4444"), "⚒ SEISMIC SLAM -%d!")
