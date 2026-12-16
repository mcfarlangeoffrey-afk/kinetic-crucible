extends RefCounted
class_name DrillDemoPlayer

## Live Real-Time AI Demonstration Controller for The Crucible Proving Grounds
## Drives the real player hero in live 3D Vulkan physics (movement, aiming, Crucible Focus slow-mo,
## melee/kick/dash/spells, and Tier IV Apex chains) for all 26 drills (16 Hero + 10 Physics)
## without awarding player completion credit.

var m: Node2D = null
var sb = null # SandboxController

var active: bool = false
var drill_id: String = ""
var drill_title: String = ""
var steps: Array[Dictionary] = []
var step_idx: int = 0
var step_timer: float = 0.0
var step_caption: String = ""

var demo_move_in: Vector2 = Vector2.ZERO
var demo_focus_held: bool = false
var _finish_pending: bool = false
var _finish_wait: float = 0.0
var _target_aim_w: Vector2 = Vector2.ZERO
var _has_aim_target: bool = false

func _init(host: Node2D, controller) -> void:
	m = host
	sb = controller

func cleanup() -> void:
	stop(false)
	m = null
	sb = null

func is_active() -> bool:
	return active

func get_banner_caption() -> String:
	if not active:
		return ""
	var total: int = maxi(1, steps.size())
	var cur: int = clampi(step_idx + 1, 1, total)
	return "AI DEMO (%d/%d): %s  [Esc to stop]" % [cur, total, step_caption]

func start(did: String) -> bool:
	if m == null or sb == null or m.realtime == null:
		return false
	var d: Dictionary = sb.get_drill_by_id(did)
	if d.is_empty():
		return false

	# Reset any prior demo state cleanly before setting up the drill bay
	stop(false)
	drill_id = did
	drill_title = str(d.get("title", did))
	steps = build_script_for_drill(did)
	if steps.is_empty():
		return false

	# Preserve current completion status — watching an AI demo never alters player's [DONE] record!
	active = true
	step_idx = 0
	step_timer = 0.0
	demo_move_in = Vector2.ZERO
	demo_focus_held = false
	_finish_pending = false
	_finish_wait = 0.0
	_has_aim_target = false

	# Initialize exact drill hero, spells, AI mode, and bay formation without clearing player's [DONE]
	sb.start_drill(did, false, true)
	if m.sandbox_ui != null:
		m.sandbox_ui.drawer_open = false
		m.sandbox_ui.refresh()

	# Keep hero safely invincible during demonstration so AI showcases clean execution
	if not m.player_ent.is_empty():
		m.player_ent["hp"] = int(m.player_ent.get("max_hp", 36))
	step_caption = str(steps[0].get("caption", "Demonstrating %s..." % drill_title))
	m._spawn_popup(m.player_ent["pos"], "AI DEMO: %s" % drill_title.to_upper(), Color("#38bdf8"))
	if m.sandbox_ui != null:
		m.sandbox_ui.refresh()
	return true

func stop(restore_bay: bool = true) -> void:
	var was_active: bool = active
	var last_did: String = drill_id
	active = false
	demo_move_in = Vector2.ZERO
	demo_focus_held = false
	_finish_pending = false
	_finish_wait = 0.0
	_has_aim_target = false
	steps.clear()
	step_idx = 0
	step_timer = 0.0
	step_caption = ""
	if was_active and m != null and m.realtime != null:
		m.realtime.focus_active = false
		m.realtime._mouse_aim_locked_until_move = false
		if restore_bay and sb != null and last_did != "":
			sb.start_drill(last_did, false, true)
			m._spawn_popup(m.player_ent["pos"], "YOUR TURN! TRY IT NOW!", Color("#fde047"))
		if m.sandbox_ui != null:
			m.sandbox_ui.refresh()

func step(real_dt: float) -> void:
	if not active or m == null or m.realtime == null or m.player_ent.is_empty():
		return

	# Smoothly glide live aim reticle onto target world point so player sees AI aim clearly
	var rt = m.realtime
	var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(m.player_ent["pos"]))
	if _has_aim_target:
		rt.aim_world = rt.aim_world.lerp(_target_aim_w, minf(1.0, real_dt * 18.0))
		var dv: Vector2 = rt.aim_world - pw
		if dv.length_squared() > 4.0:
			rt.aim_dir = dv.normalized()
			m.last_move_dir = Vector2i(signi(int(round(rt.aim_dir.x))), signi(int(round(rt.aim_dir.y))))
		if is_instance_valid(rt.aim_reticle):
			rt.aim_reticle.visible = true
			rt.aim_reticle.position = rt.aim_world + Vector2(0.0, float(m.player_ent.get("visual_elev_y", 0.0)))
			rt.aim_reticle.rotation += real_dt * (2.8 if rt.focus_active else 1.2)

	if _finish_pending:
		demo_move_in = Vector2.ZERO
		demo_focus_held = false
		_finish_wait -= real_dt
		if _finish_wait <= 0.0:
			stop(true)
		return

	if step_idx >= steps.size():
		_finish_pending = true
		_finish_wait = 1.15
		step_caption = "Demo complete! Resetting bay for your turn..."
		if m.sandbox_ui != null:
			m.sandbox_ui.refresh_banners_only()
		return

	var st: Dictionary = steps[step_idx]
	if step_timer == 0.0 and st.has("caption"):
		step_caption = str(st["caption"])
		if m.sandbox_ui != null:
			m.sandbox_ui.refresh_banners_only()
	step_timer += real_dt

	var kind: String = str(st.get("op", "WAIT"))
	var done_step: bool = false

	match kind:
		"WAIT":
			demo_move_in = Vector2.ZERO
			if step_timer >= float(st.get("dur", 0.35)):
				done_step = true

		"FOCUS":
			demo_focus_held = bool(st.get("on", true))
			if demo_focus_held:
				rt.focus_energy = maxf(rt.focus_energy, rt.focus_max * 0.75)
			done_step = true

		"WALK_TO":
			var tgt_w: Vector2 = _resolve_step_target(st)
			var delta_w: Vector2 = tgt_w - pw
			var tol: float = float(st.get("tol", 14.0))
			var max_t: float = float(st.get("timeout", 2.2))
			if delta_w.length() <= tol or step_timer >= max_t:
				demo_move_in = Vector2.ZERO
				if bool(st.get("snap_on_timeout", true)) and delta_w.length() > tol:
					var tp_snap: Vector2i = rt._world_to_tile(tgt_w)
					if not m.walls.has(tp_snap) and not m.chasms.has(tp_snap):
						m.player_ent["wpos"] = tgt_w
						m.player_ent["pos"] = tp_snap
						m.player_ent["vel"] = Vector2.ZERO
						rt._sync_entity_visual(m.player_ent, 1.0)
				done_step = true
			else:
				demo_move_in = delta_w.normalized()
				_set_aim_immediate(tgt_w)

		"PLACE_AT":
			var tp_p: Vector2i = st.get("tile", m.player_ent["pos"])
			var w_p: Vector2 = rt._tile_center(tp_p)
			if not m.walls.has(tp_p) and not m.chasms.has(tp_p):
				m.player_ent["pos"] = tp_p
				m.player_ent["wpos"] = w_p
				m.player_ent["vel"] = Vector2.ZERO
				rt._sync_entity_visual(m.player_ent, 1.0)
			demo_move_in = Vector2.ZERO
			done_step = true

		"AIM":
			var aw: Vector2 = _resolve_step_target(st)
			_set_aim_immediate(aw)
			if step_timer >= float(st.get("dur", 0.14)):
				done_step = true

		"AIM_DIR":
			var dv_a: Vector2 = (st.get("dir", Vector2.RIGHT) as Vector2).normalized()
			_set_aim_immediate(pw + dv_a * float(st.get("dist", 140.0)))
			if step_timer >= float(st.get("dur", 0.10)):
				done_step = true

		"SET_REAGENT":
			done_step = true

		"MELEE":
			if st.has("ent_id") or st.has("tile") or st.has("dir"):
				_set_aim_immediate(_resolve_step_target(st))
			rt.melee_cd = 0.0
			rt.trigger_melee()
			done_step = true

		"KICK":
			if st.has("ent_id") or st.has("tile") or st.has("dir"):
				_set_aim_immediate(_resolve_step_target(st))
			rt.kick_cd = 0.0
			rt.trigger_kick()
			done_step = true

		"JUMP", "DASH":
			var j_vec: Vector2 = Vector2.ZERO
			if st.has("dir"):
				j_vec = (st["dir"] as Vector2).normalized()
			elif st.has("ent_id") or st.has("tile"):
				var jw_t: Vector2 = _resolve_step_target(st)
				_set_aim_immediate(jw_t)
				j_vec = (jw_t - pw).normalized() if jw_t.distance_to(pw) > 4.0 else rt.aim_dir
			demo_move_in = j_vec
			rt.jump_cd = 0.0
			rt.trigger_jump()
			demo_move_in = Vector2.ZERO
			done_step = true

		"CAST_SPELL":
			if st.has("ent_id") or st.has("tile") or st.has("dir") or bool(st.get("aim_flask", false)):
				_set_aim_immediate(_resolve_step_target(st))
			var sid: String = str(st.get("spell_id", ""))
			var ab: Dictionary = _find_spell_on_bar(sid)
			if not ab.is_empty():
				rt.ability_cd_sec.erase(sid)
				rt.cast_ability_instant(ab, false)
			done_step = true

		"FIRE_RMB":
			if st.has("ent_id") or st.has("tile") or st.has("dir"):
				_set_aim_immediate(_resolve_step_target(st))
			if not rt.rmb_ability.is_empty():
				rt.ability_cd_sec.erase(str(rt.rmb_ability.get("id", "")))
			rt.fire_rmb_ability()
			done_step = true

		"CAST_BELT":
			if st.has("ent_id") or st.has("tile") or st.has("dir"):
				_set_aim_immediate(_resolve_step_target(st))
			var bid_d: String = str(st.get("belt_id", ""))
			if bid_d != "":
				m.select_belt_slot_by_id(bid_d)
			rt.quick_cast_active_belt()
			done_step = true

		"STRAFE":
			demo_move_in = (st.get("dir", Vector2.DOWN) as Vector2).normalized()
			if step_timer >= float(st.get("dur", 0.32)):
				demo_move_in = Vector2.ZERO
				done_step = true

		"WAIT_REBOUND":
			# Waits until Torvald's Rally boulder rebounds within Maul strike zone (or timeout)
			demo_move_in = Vector2.ZERO
			var b_ent: Dictionary = _find_entity_by_id(str(st.get("ent_id", "hd_torv_rally_b")))
			var max_w: float = float(st.get("timeout", 2.2))
			if b_ent.is_empty():
				done_step = true
			else:
				var bw: Vector2 = b_ent.get("wpos", rt._tile_center(b_ent["pos"]))
				_set_aim_immediate(bw)
				var r_ready: bool = float(b_ent.get("rally_ready_timer", 0.0)) > 0.0
				var close_enough: bool = bw.distance_to(pw) <= 2.35 * float(rt.TILE_SIZE)
				if (r_ready and close_enough) or step_timer >= max_w:
					# Snap into clean Maul zone on timeout fallback so demo NEVER whiffs!
					if not close_enough:
						b_ent["wpos"] = pw + Vector2(62.0, 0.0)
						b_ent["pos"] = rt._world_to_tile(b_ent["wpos"])
						b_ent["rally_ready_timer"] = 0.9
						b_ent["vel"] = Vector2(-240.0, 0.0)
						rt._sync_entity_visual(b_ent, 1.0)
					done_step = true

		"WAIT_FLASK_APEX":
			demo_move_in = Vector2.ZERO
			done_step = true

		"SPAWN_DEMO_BOLT":
			var from_tp: Vector2i = st.get("from_tile", m.player_ent["pos"] + Vector2i(5, 0))
			var fw: Vector2 = rt._tile_center(from_tp)
			var bdir: Vector2 = (pw - fw).normalized()
			rt.spawn_projectile(fw, bdir, 360.0, "BOLT", "MONSTER", 6, "demo_marks")
			_set_aim_immediate(fw)
			done_step = true

		"WAIT_BOLT":
			demo_move_in = Vector2.ZERO
			var max_b: float = float(st.get("timeout", 1.6))
			var close_b: bool = false
			for pr in rt.projectiles:
				if str(pr.get("owner_kind", "")) == "MONSTER" and str(pr.get("kind", "")) == "BOLT":
					var prw: Vector2 = pr.get("wpos", Vector2.ZERO)
					_set_aim_immediate(prw)
					if prw.distance_to(pw) <= float(st.get("dist", 118.0)):
						close_b = true
						break
			if close_b or step_timer >= max_b:
				done_step = true

		"PUMP_STASIS_DIR":
			# Re-aim a Stasis-locked entity cleanly via Spire Staff Strike
			var s_ent: Dictionary = _find_entity_by_id(str(st.get("ent_id", "")))
			if not s_ent.is_empty():
				var sw: Vector2 = s_ent.get("wpos", rt._tile_center(s_ent["pos"]))
				var launch_d: Vector2 = (st.get("launch_dir", Vector2.RIGHT) as Vector2).normalized()
				_set_aim_immediate(sw)
				rt.aim_dir = launch_d
				s_ent["stasis_stored_vel"] = launch_d * 640.0
				s_ent["stasis_hits"] = maxi(2, int(s_ent.get("stasis_hits", 0)) + 1)
				rt._sync_stasis_arrow(s_ent)
				if m.sfx != null:
					m.sfx.play_at("prism", sw, -6.5, 1.35, true)
				m._spawn_hit_sparks(s_ent["pos"], Color("#fbbf24"), 12)
				if m.diorama_3d != null and m.diorama_3d.active:
					m.diorama_3d.spawn_beam_3d([m.player_ent["pos"], s_ent["pos"]], Color("#7dd3fc"))
			done_step = true

		_:
			done_step = true

	if done_step:
		step_idx += 1
		step_timer = 0.0

func _set_aim_immediate(target_w: Vector2) -> void:
	_target_aim_w = target_w
	_has_aim_target = true
	if m != null and m.realtime != null and not m.player_ent.is_empty():
		var pw: Vector2 = m.player_ent.get("wpos", m.realtime._tile_center(m.player_ent["pos"]))
		m.realtime.aim_world = target_w
		var dv: Vector2 = target_w - pw
		if dv.length_squared() > 4.0:
			m.realtime.aim_dir = dv.normalized()
			m.last_move_dir = Vector2i(signi(int(round(m.realtime.aim_dir.x))), signi(int(round(m.realtime.aim_dir.y))))
			if is_instance_valid(m.player_ent.get("rig3d")):
				(m.player_ent["rig3d"] as CharacterRig3D).face_vector(m.realtime.aim_dir)

func _resolve_step_target(st: Dictionary) -> Vector2:
	var rt = m.realtime
	var pw: Vector2 = m.player_ent.get("wpos", rt._tile_center(m.player_ent["pos"]))
	if st.has("ent_id"):
		var ent: Dictionary = _find_entity_by_id(str(st["ent_id"]))
		if not ent.is_empty():
			var ew: Vector2 = ent.get("wpos", rt._tile_center(ent["pos"]))
			if st.has("offset"):
				ew += (st["offset"] as Vector2)
			return ew
	if st.has("tile"):
		return rt._tile_center(st["tile"])
	if st.has("dir"):
		return pw + (st["dir"] as Vector2).normalized() * float(st.get("dist", 140.0))
	return pw + rt.aim_dir * 120.0

func _find_entity_by_id(eid: String) -> Dictionary:
	if m == null or eid == "":
		return {}
	for e in m.entities:
		if str(e.get("id", "")) == eid and int(e.get("hp", 0)) > 0:
			return e
	return {}

func _find_spell_on_bar(sid: String) -> Dictionary:
	if m == null:
		return {}
	for ab in m.active_spell_bar:
		if str((ab as Dictionary).get("id", "")) == sid:
			return ab
	return {}

# ==============================================================================
# Choreographed Live AI Demo Scripts for All 26 Proving Grounds Drills
# ==============================================================================

static func build_script_for_drill(did: String) -> Array[Dictionary]:
	match did:
		# ---------------- TORVALD (4 TIERS + 5 COMBO DOJO) ----------------
		"combo_torv_1":
			return [
				{"op": "AIM", "tile": Vector2i(21, 14), "dur": 0.16, "caption": "Square up to the Catalyst Dummy in front of an Oil lane."},
				{"op": "MELEE", "tile": Vector2i(21, 14), "caption": "Step 1 [LMB]: Earthbreaker Maul hit opens the combo link..."},
				{"op": "WAIT", "dur": 0.12},
				{"op": "FIRE_RMB", "tile": Vector2i(21, 14), "caption": "Step 2 [RMB]: Mid-combo Spark Snap weave (-35% CD refund)!"},
				{"op": "WAIT", "dur": 0.12},
				{"op": "KICK", "dir": Vector2(1.0, 0.0), "caption": "Step 3 [E]: CATALYST PUNT! Blazing 1.45× launch bowls downstream!"},
				{"op": "WAIT", "dur": 0.90},
			]
		"combo_torv_2":
			return [
				{"op": "AIM", "tile": Vector2i(33, 7), "dur": 0.16, "caption": "Aim at the Oil pool flanked by two guards."},
				{"op": "JUMP", "tile": Vector2i(33, 7), "caption": "Step 1 [SPACE]: Vault forward — watch Torvald's Portrait flash Gold at Apex!"},
				{"op": "WAIT", "dur": 0.21},
				{"op": "MELEE", "dir": Vector2(1.0, 0.0), "caption": "Step 2 [★ Apex LMB]: ANVIL DROP! Plunge Maul-first to splash & ignite Oil!"},
				{"op": "WAIT", "dur": 0.85},
			]
		"combo_torv_3":
			return [
				{"op": "WALK_TO", "tile": Vector2i(5, 8), "caption": "Step into range of the frontal-blocking Iron-Shield Warden."},
				{"op": "AIM", "tile": Vector2i(6, 8), "dur": 0.14, "caption": "Aim straight into his raised shield."},
				{"op": "KICK", "tile": Vector2i(6, 8), "caption": "Step 1 [E]: Kick his shield — wait ~0.28s for the Portrait's Gold Glint!"},
				{"op": "WAIT", "dur": 0.28},
				{"op": "MELEE", "tile": Vector2i(6, 8), "caption": "Step 2 [★ Pause LMB]: SIEGE-BREAKER! Guard shattered + -3 Armor Crack!"},
				{"op": "WAIT", "dur": 0.85},
			]
		"combo_torv_4":
			return [
				{"op": "AIM", "tile": Vector2i(31, 18), "dur": 0.14, "caption": "Stand in the Oil pool surrounded on 3 sides."},
				{"op": "MELEE", "tile": Vector2i(31, 18), "caption": "Step 1 [LMB]: First Maul cleave..."},
				{"op": "WAIT", "dur": 0.44},
				{"op": "MELEE", "tile": Vector2i(31, 18), "caption": "Step 2 [LMB]: Second Maul cleave — hold for the Gold Pause Glint!"},
				{"op": "WAIT", "dur": 0.28},
				{"op": "MELEE", "tile": Vector2i(31, 18), "caption": "Step 3 [★ Pause LMB]: FURNACE CYCLONE! 360° sweep + ignited 3-tile Oil spray!"},
				{"op": "WAIT", "dur": 0.90},
			]
		"combo_torv_5":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(5, 20), "caption": "Square up against the heavy Shield Warden on the chasm rim."},
				{"op": "AIM", "tile": Vector2i(6, 20), "dur": 0.14},
				{"op": "MELEE", "tile": Vector2i(6, 20), "caption": "Step 1 [LMB]: Maul strike primes the Skyhook link..."},
				{"op": "WAIT", "dur": 0.12},
				{"op": "KICK", "tile": Vector2i(6, 20), "caption": "Step 2 [E]: SKYHOOK POP! Boots the heavy Warden straight into the air!"},
				{"op": "WAIT", "dur": 0.08},
				{"op": "JUMP", "caption": "Step 3 [SPACE]: Chase him up — watch the Portrait flash Gold at Apex!"},
				{"op": "WAIT", "dur": 0.21},
				{"op": "MELEE", "dir": Vector2(1.0, 0.0), "caption": "Step 4 [★ Apex LMB]: SKYHOOK DUNK! Spikes him into the chasm bypassing Ledge Teeter!"},
				{"op": "WAIT", "dur": 0.95},
			]

		# ---------------- NYX (4 TIERS) ----------------
		"hero_nyx_1":
			return [
				{"op": "WALK_TO", "tile": Vector2i(24, 15), "caption": "Approach the Unwary Plinth Dummy."},
				{"op": "CAST_BELT", "belt_id": "belt_smoke_pellet", "tile": Vector2i(25, 15), "caption": "[F] Drop silent Smoke Pellet Belt tool on the target!"},
				{"op": "WAIT", "dur": 0.18},
				{"op": "MELEE", "ent_id": "sb_hub_gob", "caption": "[Tap LMB] 3x Veil Ambush Backstab from Smoke!"},
				{"op": "WAIT", "dur": 0.8},
			]
		"hero_nyx_2":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(5, 23), "caption": "Square up in front of the Rim Shield Warden."},
				{"op": "AIM", "ent_id": "sb_rav_warden_rim", "dur": 0.25, "caption": "Aim at the Shield Warden for Phase Swap."},
				{"op": "CAST_SPELL", "spell_id": "h_nyx_2", "ent_id": "sb_rav_warden_rim", "caption": "[RMB] Phase Swap trades places past his frontal shield!"},
				{"op": "WAIT", "dur": 0.26},
				{"op": "MELEE", "ent_id": "sb_rav_warden_rim", "caption": "[LMB] Follow up with a 3x Flank Backstab!"},
				{"op": "WAIT", "dur": 0.8},
			]
		"hero_nyx_3":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(21, 8), "caption": "Line up south of the Pendulum Target in Bay 6."},
				{"op": "AIM", "ent_id": "sb_pend_gob1", "dur": 0.24, "caption": "Aim Kinetic Tether at the Pendulum Target."},
				{"op": "CAST_SPELL", "spell_id": "h_nyx_tether", "ent_id": "sb_pend_gob1", "caption": "[RMB] Kinetic Tether links two foes together!"},
				{"op": "KICK", "ent_id": "sb_pend_gob1", "caption": "[E] Kick one to yank both in a chain slam!"},
				{"op": "WAIT", "dur": 0.8},
			]
		"hero_nyx_4":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(32, 6), "caption": "Enter Bay 4 — watch the Marksman bolt & 3 unwary sentries."},
				{"op": "SPAWN_DEMO_BOLT", "from_tile": Vector2i(39, 6), "caption": "Marksman fires a lethal bolt downrange..."},
				{"op": "WAIT_BOLT", "dist": 95.0, "timeout": 1.3, "caption": "Wait until the bolt is within blade parry reach..."},
				{"op": "FOCUS", "on": true, "caption": "Hold [Shift] + [Tap LMB] Parry the bolt -> starts PHANTOM ECLIPSE!"},
				{"op": "MELEE", "dir": Vector2(1.0, 0.0)},
				{"op": "WAIT", "dur": 0.18},
				{"op": "PLACE_AT", "tile": Vector2i(32, 4), "caption": "Link 2 (0 Noise): Close in on Veil Sentry I!"},
				{"op": "MELEE", "ent_id": "hd_nyx_sentry_1", "caption": "[Tap LMB] Silent 3x Execution -> ECLIPSE x2!"},
				{"op": "WAIT", "dur": 0.18},
				{"op": "PLACE_AT", "tile": Vector2i(36, 4), "caption": "Link 3 (0 Noise): Strike Veil Sentry II!"},
				{"op": "MELEE", "ent_id": "hd_nyx_sentry_2", "caption": "[Tap LMB] ECLIPSE x3 -> ECLIPSE VEIL snuffs the Brazier silently!"},
				{"op": "FOCUS", "on": false},
				{"op": "WAIT", "dur": 1.0},
			]

		# ---------------- VESPER (4 TIERS) ----------------
		"hero_vesp_1":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(35, 6), "caption": "Step beside the Oil Cask with Vesper's heavy Brass Bellows."},
				{"op": "AIM", "tile": Vector2i(36, 6), "dur": 0.22, "caption": "Aim straight at the Oil Cask."},
				{"op": "MELEE", "tile": Vector2i(36, 6), "caption": "[Tap LMB] Brass Bellows strike ruptures the Oil Cask!"},
				{"op": "WAIT", "dur": 0.25},
				{"op": "CAST_SPELL", "spell_id": "elem_fire", "tile": Vector2i(36, 6), "caption": "[RMB] Spark Snap ignites the Oil spill into a 2× Burn inferno!"},
				{"op": "WAIT", "dur": 0.85},
			]
		"hero_vesp_2":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(35, 6), "caption": "Step beside the Bay 4 Oil Cask facing the Brazier."},
				{"op": "AIM", "dir": Vector2(1.0, 0.0), "dur": 0.24, "caption": "Aim the Oil Cask straight toward the flame."},
				{"op": "KICK", "dir": Vector2(1.0, 0.0), "caption": "[E] Kick Oil Cask into flame for a Crucible Blast!"},
				{"op": "WAIT", "dur": 0.9},
			]
		"hero_vesp_3":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(34, 15), "caption": "Stand south of the Oil-slicked stone pier & Thermal Warden."},
				{"op": "CAST_SPELL", "spell_id": "elem_fire", "tile": Vector2i(34, 12), "caption": "[RMB] Spark Snap superheats the stone pier & Oil!"},
				{"op": "WAIT", "dur": 0.28},
				{"op": "CAST_SPELL", "spell_id": "elem_water", "tile": Vector2i(34, 12), "caption": "[2] Tidal Surge quenches superheated stone -> THERMAL SHOCK FRACTURE!"},
				{"op": "WAIT", "dur": 1.0},
			]
		"hero_vesp_4":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(34, 9), "caption": "Face the clustered dummies & Oil Cask in Bay 4."},
				{"op": "FOCUS", "on": true, "caption": "Hold [Shift] Catalyst Focus (0.35× slow-mo) to line up the combo."},
				{"op": "CAST_SPELL", "spell_id": "h_vesp_vac", "tile": Vector2i(36, 9), "caption": "[RMB] Vacuum Implosion collapses all foes onto the Oil Cask!"},
				{"op": "WAIT", "dur": 0.25},
				{"op": "CAST_SPELL", "spell_id": "elem_fire", "tile": Vector2i(36, 9), "caption": "[Spark] Ignites the implosion cluster!"},
				{"op": "WAIT", "dur": 0.22},
				{"op": "KICK", "dir": Vector2(1.0, 0.0), "caption": "[E] Kick boots the burning survivors across the range!"},
				{"op": "FOCUS", "on": false},
				{"op": "WAIT", "dur": 0.9},
			]

		# ---------------- SERAPHINA (4 TIERS) ----------------
		"hero_sera_1":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(17, 15), "caption": "Line up south of the SE 90° Arcane Prism."},
				{"op": "AIM", "tile": Vector2i(17, 13), "dur": 0.25, "caption": "Aim Arc Conduit straight North into the Prism."},
				{"op": "CAST_SPELL", "spell_id": "elem_elec", "dir": Vector2(0.0, -1.0), "caption": "[RMB] Arc Conduit bounces 90° East off the Prism (+25 Focus)!"},
				{"op": "WAIT", "dur": 0.85},
			]
		"hero_sera_2":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(19, 15), "caption": "Face the Plinth Boulder in the Central Hub."},
				{"op": "CAST_SPELL", "spell_id": "h_sera_ward", "tile": Vector2i(22, 15), "caption": "[RMB] Plant a Ricochet Ward ahead of the Boulder!"},
				{"op": "WAIT", "dur": 0.18},
				{"op": "KICK", "ent_id": "sb_hub_boulder", "caption": "[E] Kick the Boulder into the Ward for a 1.8× supercharged rebound!"},
				{"op": "WAIT", "dur": 0.85},
			]
		"hero_sera_3":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(33, 8), "caption": "Stand downrange of the Bay 4 Marksman."},
				{"op": "SPAWN_DEMO_BOLT", "from_tile": Vector2i(40, 8), "caption": "Incoming Marksman bolt!"},
				{"op": "WAIT_BOLT", "dist": 84.0, "timeout": 1.6},
				{"op": "FOCUS", "on": true, "caption": "Hold [Shift] Deep Chronos (0.24x) to slow the bolt to a crawl!"},
				{"op": "MELEE", "dir": Vector2(1.0, 0.0), "caption": "[LMB] Spire Staff parries the bolt cleanly back at the shooter!"},
				{"op": "FOCUS", "on": false},
				{"op": "WAIT", "dur": 0.9},
			]
		"hero_sera_4":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(20, 14), "caption": "Enter Deep Chronos [Shift] (0.24x) to choreograph the room!"},
				{"op": "FOCUS", "on": true},
				{"op": "WAIT", "dur": 0.18},
				{"op": "CAST_SPELL", "spell_id": "elem_elec", "ent_id": "hd_sera_prism", "caption": "[RMB] Bounce Arc Conduit 90° South off the SE Prism into the Oil Cask!"},
				{"op": "WAIT", "dur": 0.24},
				{"op": "PLACE_AT", "tile": Vector2i(18, 18), "caption": "Line up behind the Orrery Boulder..."},
				{"op": "KICK", "ent_id": "hd_sera_boulder", "caption": "[E] Kick the Boulder straight East into the Paradox Dummy!"},
				{"op": "FOCUS", "on": false},
				{"op": "WAIT", "dur": 1.1},
			]

		# ---------------- 10 UNIVERSAL PHYSICS DRILLS ----------------
		"drill_bankshot":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(4, 7), "caption": "Angle 45° NE behind the Bank-Shot Boulder."},
				{"op": "KICK", "dir": Vector2(0.75, -0.66), "caption": "[E] Kick Boulder 45° off the North wall into the Corner Dummy!"},
				{"op": "WAIT", "dur": 1.1},
			]
		"drill_crush_pin":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(6, 9), "caption": "Align west of Boulder -> Anvil Dummy -> Forge Anvil."},
				{"op": "KICK", "dir": Vector2(1.0, 0.0), "caption": "[E] Kick Boulder into Dummy against Forge Anvil for ANVIL CRUSH!"},
				{"op": "WAIT", "dur": 1.0},
			]
		"drill_ravine_lob":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(4, 15), "caption": "Line up west of the chasm Oil Cask."},
				{"op": "CAST_SPELL", "spell_id": "elem_air", "dir": Vector2(1.0, 0.0), "caption": "[RMB] Gale Thrust vaults the Oil Cask across the Ravine!"},
				{"op": "WAIT", "dur": 1.0},
			]
		"drill_teeter":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(5, 22), "caption": "Face the heavy Rim Brute beside the 2-tile chasm."},
				{"op": "KICK", "dir": Vector2(1.0, 0.0), "caption": "[E] First flat kick makes the heavy Brute TEETER on the rim!"},
				{"op": "WAIT", "dur": 0.48},
				{"op": "MELEE", "dir": Vector2(1.0, 0.0), "caption": "[LMB] Second strike tips him cleanly into the Abyss!"},
				{"op": "WAIT", "dur": 0.9},
			]
		"drill_air_juggle":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(10, 19), "caption": "Close in on the Juggle Goblin."},
				{"op": "CAST_SPELL", "spell_id": "elem_air", "dir": Vector2(1.0, 0.0), "caption": "[Gale Thrust] Launches the Goblin airborne!"},
				{"op": "FOCUS", "on": true, "caption": "Flash [Shift] and strike mid-flight for AIR INTERCEPT!"},
				{"op": "WAIT", "dur": 0.16},
				{"op": "CAST_SPELL", "spell_id": "elem_elec", "dir": Vector2(1.0, 0.0)},
				{"op": "FOCUS", "on": false},
				{"op": "WAIT", "dur": 0.85},
			]
		"drill_blast_surf":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(35, 6), "caption": "Stand beside the Bay 4 Oil Cask."},
				{"op": "CAST_SPELL", "spell_id": "elem_fire", "tile": Vector2i(36, 6), "caption": "[RMB] Spark Snap ignites the Oil Cask — armor braces the shockwave!"},
				{"op": "WAIT", "dur": 0.9},
			]
		"drill_cover":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(33, 6), "caption": "Tuck behind the Stone Boulder cover west of the Cask."},
				{"op": "CAST_SPELL", "spell_id": "elem_fire", "tile": Vector2i(36, 6), "caption": "[RMB] Detonate the Cask — the Boulder shields you (COVERED)!"},
				{"op": "WAIT", "dur": 0.9},
			]
		"drill_aqueduct":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(38, 15), "caption": "Face the pressurized Wall Water Grate (42,15) on the High Spillway."},
				{"op": "CAST_SPELL", "spell_id": "elem_elec", "tile": Vector2i(42, 15), "caption": "[RMB] Rupture the Water Grate -> Flood Current sweeps the Spillway Dummy!"},
				{"op": "WAIT", "dur": 1.1},
			]
		"drill_pendulum":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(19, 5), "caption": "Face the hanging Iron Chandelier (21,5) in Bay 6."},
				{"op": "CAST_SPELL", "spell_id": "elem_air", "tile": Vector2i(21, 5), "caption": "[RMB Gale Thrust] Swing the Chandelier sideways toward the target!"},
				{"op": "WAIT", "dur": 0.25},
				{"op": "CAST_SPELL", "spell_id": "elem_elec", "tile": Vector2i(18, 4), "caption": "[RMB] Snap its Brass Winch (18,4) at peak swing -> PENDULUM CRASH!"},
				{"op": "WAIT", "dur": 1.0},
			]
		"drill_whip":
			return [
				{"op": "PLACE_AT", "tile": Vector2i(21, 8), "caption": "Face the Pendulum Target north of you."},
				{"op": "CAST_SPELL", "spell_id": "h_nyx_tether", "ent_id": "sb_pend_gob1", "caption": "[RMB Kinetic Tether] Link target to nearby neighbor for chain impulse..."},
				{"op": "STRAFE", "dir": Vector2(1.0, 0.0), "dur": 0.42, "caption": "Sidestep [WASD] off the pull line for SLINGSHOT WHIP!"},
				{"op": "WAIT", "dur": 0.85},
			]
		_:
			return []
