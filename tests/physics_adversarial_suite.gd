extends SceneTree

## Kinetic Crucible — Phase 4 Mandatory 5-Category Adversarial Physics Suite (< 60 s)
## Run via:
##   <godot-console> --headless --path <repo> --quit-after 70 --script res://tests/physics_adversarial_suite.gd

const TILE_SIZE: float = 48.0

var _pass_count: int = 0
var _fail_count: int = 0
var _t0_usec: int = 0


func _initialize() -> void:
	_t0_usec = Time.get_ticks_usec()
	call_deferred("_run_suite")


func _check(cond: bool, label: String, dbg: String = "") -> bool:
	if cond:
		_pass_count += 1
		print("PASS: %s" % label)
		return true
	_fail_count += 1
	if dbg.is_empty():
		print("FAIL: %s" % label)
	else:
		print("FAIL: %s [%s]" % [label, dbg])
	return false


func _reset_clean_arena(ma: Node2D, w: int = 16, h: int = 12, default_elev: int = 1) -> void:
	ma.realtime_mode = true
	ma.is_map_maker_mode = false
	ma.is_puzzle_mode = false
	ma.is_sandbox_mode = false
	ma.hitstop_timer = 0.0
	if ma.diorama_3d != null:
		ma.diorama_3d.active = false
	var rt: RealTimeController = ma.realtime
	if rt != null:
		rt.reset_floor_state()
		rt.ricochet_wards.clear()
		rt.pair_hit_cd.clear()
		rt.entity_flume_rides.clear()
		rt.projectiles.clear()
		rt.focus_active = false
		rt.focus_energy = rt.focus_max
		rt.time_scale = 1.0
		rt.graze_slow_timer = 0.0
		if rt.get("sim_time") != null:
			rt.set("sim_time", 0.0)
	Engine.time_scale = 1.0

	for layer_n in [ma.floor_layer, ma.surface_layer, ma.wall_layer, ma.entity_layer, ma.fx_layer]:
		if layer_n != null:
			for ch in layer_n.get_children():
				ch.queue_free()

	ma.walls.clear()
	ma.chasms.clear()
	ma.doors.clear()
	ma.elevation.clear()
	ma.ramps.clear()
	ma.weak_ledges.clear()
	ma.wall_hazards.clear()
	ma.surfaces.clear()
	ma.liquid_volume.clear()
	ma.frozen_volume.clear()
	ma.dormant_preplaced_fluids.clear()
	ma.oil_slick.clear()
	ma.oil_film.clear()
	ma.wet_film.clear()
	ma.burning_oil_water.clear()
	ma.air_gases.clear()
	ma.surface_nodes.clear()
	ma.waterfall_nodes.clear()
	ma.active_waterfall_edges.clear()
	ma.waterfall_flumes.clear()
	ma.hot_casting_beds.clear()
	ma.quenched_casting_beds.clear()
	ma.traps.clear()
	ma.obstacles.clear()
	ma.chandeliers.clear()
	ma.aqueduct_flowing = false
	ma.furnace_overstoked = false
	ma.thermal_shock_triggered = false
	if ma.obstacles_sys != null:
		ma.obstacles_sys.clear()
	if ma.destruct != null:
		ma.destruct.clear_floor_state()
	if ma.combo != null:
		ma.combo.reset_chain()
	if ma.get("emergent_chains") != null:
		ma.emergent_chains.reset_floor()

	for e_old in ma.entities.duplicate():
		if e_old != ma.player_ent:
			if e_old.get("node") != null and is_instance_valid(e_old["node"]):
				(e_old["node"] as Node).queue_free()
			ma.entities.erase(e_old)
	ma.entities.clear()

	ma.map_w = w
	ma.map_h = h
	for y in range(h):
		for x in range(w):
			var p := Vector2i(x, y)
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				ma.walls[p] = "SOLID_STONE"
			else:
				ma.elevation[p] = default_elev

	if ma.player_ent.is_empty():
		ma.player_ent = ma._spawn_entity({
			"id": "adv_player", "kind": "PLAYER", "name": "Torvald",
			"pos": Vector2i(1, 1), "hp": 60, "max_hp": 60, "arc": 3, "atk": 6, "eva": 5, "armor": 4,
		})
	else:
		ma.player_ent["pos"] = Vector2i(1, 1)
		ma.player_ent["hp"] = 60
		ma.player_ent["max_hp"] = 60
		ma.player_ent["ward"] = 0
		ma.player_ent["height_z"] = 0.0
		ma.player_ent["vel_z"] = 0.0
		ma.player_ent["vel"] = Vector2.ZERO
		ma.player_ent["platform_id"] = ""
		if not ma.entities.has(ma.player_ent):
			ma.entities.append(ma.player_ent)
	if rt != null:
		rt.init_entity(ma.player_ent, true)
		ma.player_ent["wpos"] = rt._tile_center(Vector2i(1, 1))
	ma.explored_tiles.clear()
	ma.visible_tiles.clear()
	for y in range(h):
		for x in range(w):
			ma.explored_tiles[Vector2i(x, y)] = true
			ma.visible_tiles[Vector2i(x, y)] = true


func _is_all_finite_ent(ent: Dictionary) -> bool:
	var wp: Vector2 = ent.get("wpos", Vector2.ZERO) as Vector2
	var vl: Vector2 = ent.get("vel", Vector2.ZERO) as Vector2
	var hz: float = float(ent.get("height_z", 0.0))
	var vz: float = float(ent.get("vel_z", 0.0))
	return wp.is_finite() and vl.is_finite() and is_finite(hz) and is_finite(vz)


func _run_suite() -> void:
	await process_frame
	print("=== KINETIC CRUCIBLE — PHASE 4 ADVERSARIAL PHYSICS SUITE ===")

	var main_scene := load("res://scenes/Main.tscn") as PackedScene
	if not _check(main_scene != null, "0. Load res://scenes/Main.tscn"):
		quit(1)
		return
	var ma: Node2D = main_scene.instantiate() as Node2D
	root.add_child(ma)
	await process_frame

	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)
	var rt: RealTimeController = ma.realtime

	# ==========================================================================
	# CATEGORY 1: Tunneling & Frame-Hitch Fuzzer (dt = 0.008..0.100, 940-1400 px/s)
	# ==========================================================================
	var cat1_wall_bad: Array[String] = []
	var fuzz_dts: Array[float] = [0.008, 0.016, 0.033, 0.050, 0.075, 0.100]
	var fuzz_speeds: Array[float] = [940.0, 1200.0, 1400.0]
	for dt_f in fuzz_dts:
		for spd_f in fuzz_speeds:
			_reset_clean_arena(ma, 16, 10, 1)
			# 48px wall column at x=7 separating launch lane from chasm at x=8
			for wy in range(1, 9):
				ma.walls[Vector2i(7, wy)] = "SOLID_STONE"
				ma.chasms[Vector2i(8, wy)] = true
			var b_fuzz: Dictionary = ma._spawn_entity(DungeonGen._make_boulder("fuzz_b", Vector2i(4, 5)))
			rt.init_entity(b_fuzz, true)
			b_fuzz["pos"] = Vector2i(4, 5)
			b_fuzz["wpos"] = rt._tile_center(Vector2i(4, 5))
			b_fuzz["vel"] = Vector2(spd_f, 0.0)
			b_fuzz["kicked_active"] = true
			for _st in range(12):
				rt._step_kinetic_bodies(dt_f)
				var bx_w: float = (b_fuzz.get("wpos", Vector2.ZERO) as Vector2).x
				var bp_t: Vector2i = b_fuzz.get("pos", Vector2i.ZERO) as Vector2i
				if bx_w >= float(7) * TILE_SIZE or bp_t.x >= 7 or ma.walls.has(bp_t) or ma.chasms.has(bp_t):
					cat1_wall_bad.append("tunnel_dt=%.3f_spd=%.0f_x=%.1f_tile=%s_wall75=%s_vx=%.1f" % [dt_f, spd_f, bx_w, str(bp_t), str(ma.walls.get(Vector2i(7, 5), "NONE")), (b_fuzz.get("vel", Vector2.ZERO) as Vector2).x])
					break
				if not _is_all_finite_ent(b_fuzz):
					cat1_wall_bad.append("nan_dt=%.3f_spd=%.0f" % [dt_f, spd_f])
					break

	_check(
		cat1_wall_bad.is_empty(),
		"1a. Cat 1 Tunneling & Frame-Hitch Fuzzer: 940-1400 px/s boulders never tunnel through 48px wall across dt=0.008..0.100",
		str(cat1_wall_bad)
	)

	# 1b. Wall-before-chasm corner check & _try_push_clear safe separation
	_reset_clean_arena(ma, 12, 10, 1)
	ma.walls[Vector2i(5, 4)] = "SOLID_STONE"
	ma.chasms[Vector2i(6, 4)] = true
	ma.chasms[Vector2i(5, 5)] = true
	var b_corner: Dictionary = ma._spawn_entity(DungeonGen._make_boulder("corner_b", Vector2i(3, 4)))
	rt.init_entity(b_corner, true)
	b_corner["wpos"] = rt._tile_center(Vector2i(3, 4))
	b_corner["vel"] = Vector2(1300.0, 220.0).normalized() * 1350.0
	for _cs in range(8):
		rt._step_kinetic_bodies(0.080)
	var bc_tile: Vector2i = b_corner.get("pos", Vector2i.ZERO) as Vector2i
	var bc_safe: bool = (int(b_corner.get("hp", 0)) > 0) and (not ma.walls.has(bc_tile)) and (not ma.chasms.has(bc_tile))

	# _try_push_clear validation: actor pinched between boulder and wall/chasm must NEVER be shoved into wall or chasm
	_reset_clean_arena(ma, 12, 10, 1)
	ma.walls[Vector2i(6, 5)] = "SOLID_STONE"
	ma.chasms[Vector2i(5, 6)] = true
	var actor_pin: Dictionary = ma._spawn_entity(DungeonGen._make_monster("pin_m", "Pinned Guard", "GOBLIN", Vector2i(5, 5), 30, 4, 1))
	rt.init_entity(actor_pin, true)
	var pin_w0: Vector2 = rt._tile_center(Vector2i(5, 5)) + Vector2(8.0, 8.0)
	actor_pin["wpos"] = pin_w0
	var push_into_wall: Vector2 = rt._try_push_clear(actor_pin, pin_w0, Vector2(36.0, 0.0), 14.0, false)
	var push_into_chasm: Vector2 = rt._try_push_clear(actor_pin, pin_w0, Vector2(0.0, 36.0), 14.0, false)
	var pw_tile: Vector2i = rt._world_to_tile(push_into_wall)
	var pc_tile: Vector2i = rt._world_to_tile(push_into_chasm)
	var push_safe: bool = (not ma.walls.has(pw_tile)) and (not ma.chasms.has(pc_tile))
	_check(
		bc_safe and push_safe,
		"1b. Cat 1 Wall-before-chasm corner resolution & _try_push_clear never shoves entities into walls or chasms",
		"bc_tile=%s bc_hp=%d pw_tile=%s pc_tile=%s" % [str(bc_tile), int(b_corner.get("hp", -1)), str(pw_tile), str(pc_tile)]
	)

	# ==========================================================================
	# CATEGORY 2: 3D Elevation & Arc Isolation (abs(y3_a - y3_b) > 1.15 vs <= 1.15)
	# ==========================================================================
	_reset_clean_arena(ma, 14, 10, 2)
	for x_hi in range(2, 12):
		ma.elevation[Vector2i(x_hi, 5)] = 4  # Upper bridge/parapet tier (y3 = 4.60 m)
	ma.elevation[Vector2i(6, 4)] = 2       # Lower floor tier (y3 = 2.30 m)
	var b_high: Dictionary = ma._spawn_entity(DungeonGen._make_boulder("b_high", Vector2i(3, 5)))
	var m_low: Dictionary = ma._spawn_entity(DungeonGen._make_monster("m_low", "Lower Guard", "GOBLIN", Vector2i(6, 4), 40, 4, 0))
	rt.init_entity(b_high, true)
	rt.init_entity(m_low, true)
	# Position m_low visually near the overlap boundary in 2D while keeping z=2 vs z=4 (|4.60 - 2.30| = 2.30 > 1.15)
	var overlap_w: Vector2 = rt._tile_center(Vector2i(6, 5))
	b_high["pos"] = Vector2i(5, 5)
	b_high["wpos"] = rt._tile_center(Vector2i(5, 5))
	b_high["vel"] = Vector2(360.0, 0.0)
	m_low["pos"] = Vector2i(6, 4)
	m_low["wpos"] = overlap_w - Vector2(0.0, 6.0)
	m_low["vel"] = Vector2.ZERO
	var m_low_hp0: int = int(m_low["hp"])
	for _e2 in range(10):
		rt._step_kinetic_bodies(0.016)
	var cross_floor_isolated: bool = (int(m_low["hp"]) == m_low_hp0) and (m_low.get("vel", Vector2.ZERO) as Vector2).length() < 1.0

	# Also test airborne arc isolation: same floor z=2, but entity A airborne with height_z = 2.2 (y3 diff > 1.15)
	var b_air: Dictionary = ma._spawn_entity(DungeonGen._make_boulder("b_air", Vector2i(4, 3)))
	var m_grd: Dictionary = ma._spawn_entity(DungeonGen._make_monster("m_grd", "Ground Guard", "GOBLIN", Vector2i(5, 3), 40, 4, 0))
	rt.init_entity(b_air, true)
	rt.init_entity(m_grd, true)
	b_air["wpos"] = rt._tile_center(Vector2i(4, 3))
	b_air["height_z"] = 2.2
	b_air["vel_z"] = 4.0
	b_air["vel"] = Vector2(320.0, 0.0)
	m_grd["wpos"] = rt._tile_center(Vector2i(5, 3))
	m_grd["height_z"] = 0.0
	var m_grd_hp0: int = int(m_grd["hp"])
	for _ea in range(6):
		rt._step_kinetic_bodies(0.016)
	var arc_isolated: bool = (int(m_grd["hp"]) == m_grd_hp0) and (m_grd.get("vel", Vector2.ZERO) as Vector2).length() < 1.0

	# Same-tier / low jump-kick collision (abs(y3_a - y3_b) <= 1.15) MUST connect reliably
	var b_same: Dictionary = ma._spawn_entity(DungeonGen._make_boulder("b_same", Vector2i(4, 7)))
	var m_same: Dictionary = ma._spawn_entity(DungeonGen._make_monster("m_same", "Same Tier Guard", "GOBLIN", Vector2i(6, 7), 40, 4, 0))
	rt.init_entity(b_same, true)
	rt.init_entity(m_same, true)
	b_same["wpos"] = rt._tile_center(Vector2i(4, 7))
	b_same["height_z"] = 0.5
	b_same["vel"] = Vector2(420.0, 0.0)
	m_same["wpos"] = rt._tile_center(Vector2i(6, 7))
	m_same["height_z"] = 0.0
	var m_same_hp0: int = int(m_same["hp"])
	for _es in range(14):
		rt._step_kinetic_bodies(0.016)
	var same_tier_hit: bool = (int(m_same["hp"]) < m_same_hp0)

	_check(
		cross_floor_isolated and arc_isolated and same_tier_hit,
		"2a. Cat 2 3D Elevation & Arc Isolation: z=4 vs z=2 & airborne (>1.15m) zero ghost hits; <=1.15m connects reliably",
		"cross=%s(hp=%d->%d) air=%s(hp=%d->%d) same=%s(hp=%d->%d)" % [
			str(cross_floor_isolated), m_low_hp0, int(m_low["hp"]),
			str(arc_isolated), m_grd_hp0, int(m_grd["hp"]),
			str(same_tier_hit), m_same_hp0, int(m_same["hp"]),
		]
	)

	# ==========================================================================
	# CATEGORY 3: Perpetual-Motion & 16-Cask Detonation Stress Bombs
	# ==========================================================================
	# 3a. Boulder enclosed between opposing Ricochet Wards + Prisms
	_reset_clean_arena(ma, 12, 9, 1)
	var b_loop: Dictionary = ma._spawn_entity(DungeonGen._make_boulder("b_loop", Vector2i(5, 4)))
	rt.init_entity(b_loop, true)
	b_loop["wpos"] = rt._tile_center(Vector2i(5, 4))
	b_loop["bounce_count"] = 0
	# Place walls at x=2 and x=8 with Ricochet Wards on both!
	for wy in range(1, 8):
		ma.walls[Vector2i(2, wy)] = "SOLID_STONE"
		ma.walls[Vector2i(8, wy)] = "SOLID_STONE"
	rt.ricochet_wards.append({"pos": Vector2i(2, 4), "timer": 20.0, "node": null, "vfx3d": null})
	rt.ricochet_wards.append({"pos": Vector2i(8, 4), "timer": 20.0, "node": null, "vfx3d": null})
	rt.ricochet_wards.append({"pos": Vector2i(3, 4), "timer": 20.0, "node": null, "vfx3d": null})
	rt.ricochet_wards.append({"pos": Vector2i(7, 4), "timer": 20.0, "node": null, "vfx3d": null})
	b_loop["vel"] = Vector2(940.0, 0.0)
	var max_bounces_seen: int = 0
	for _rl in range(360):
		rt._step_kinetic_bodies(0.016)
		max_bounces_seen = maxi(max_bounces_seen, int(b_loop.get("bounce_count", 0)))
		if not _is_all_finite_ent(b_loop):
			break
	var final_spd: float = (b_loop.get("vel", Vector2.ZERO) as Vector2).length()
	var loop_ok: bool = (max_bounces_seen <= 6) and (final_spd < 12.0) and _is_all_finite_ent(b_loop)

	# Also verify Prism 90-deg bounce cap <= 6
	_reset_clean_arena(ma, 12, 12, 1)
	var prism_ne: Dictionary = {"id": "p_ne", "kind": "PROP", "prop_kind": "PRISM", "orientation": "NE", "pos": Vector2i(7, 4), "hp": 30, "max_hp": 30}
	var prism_se: Dictionary = {"id": "p_se", "kind": "PROP", "prop_kind": "PRISM", "orientation": "SE", "pos": Vector2i(7, 8), "hp": 30, "max_hp": 30}
	var prism_sw: Dictionary = {"id": "p_sw", "kind": "PROP", "prop_kind": "PRISM", "orientation": "SW", "pos": Vector2i(3, 8), "hp": 30, "max_hp": 30}
	var prism_nw: Dictionary = {"id": "p_nw", "kind": "PROP", "prop_kind": "PRISM", "orientation": "NW", "pos": Vector2i(3, 4), "hp": 30, "max_hp": 30}
	for pr_d in [prism_ne, prism_se, prism_sw, prism_nw]:
		var pe_s: Dictionary = ma._spawn_entity(pr_d)
		rt.init_entity(pe_s, true)
	var b_prism: Dictionary = ma._spawn_entity(DungeonGen._make_boulder("b_prism", Vector2i(5, 4)))
	rt.init_entity(b_prism, true)
	b_prism["wpos"] = rt._tile_center(Vector2i(5, 4))
	b_prism["vel"] = Vector2(460.0, 0.0)
	b_prism["bounce_count"] = 0
	var max_prism_b: int = 0
	for _rp in range(360):
		rt._step_kinetic_bodies(0.016)
		max_prism_b = maxi(max_prism_b, int(b_prism.get("bounce_count", 0)))
		if (b_prism.get("vel", Vector2.ZERO) as Vector2).length() < 1.0:
			break
	var prism_ok: bool = (max_prism_b <= 6) and ((b_prism.get("vel", Vector2.ZERO) as Vector2).length() < 12.0)

	_check(
		loop_ok and prism_ok,
		"3a. Cat 3 Perpetual-Motion Cap: Ricochet Wards & Prisms obey bounce_count <= 6 and settle < 12 px/s",
		"ward_bounces=%d ward_spd=%.2f | prism_bounces=%d prism_spd=%.2f" % [max_bounces_seen, final_spd, max_prism_b, (b_prism.get("vel", Vector2.ZERO) as Vector2).length()]
	)

	# 3b. 16-Cask Simultaneous Detonation Stress Bomb
	_reset_clean_arena(ma, 16, 16, 1)
	ma.player_ent["pos"] = Vector2i(1, 1)
	ma.player_ent["wpos"] = rt._tile_center(Vector2i(1, 1))
	var casks_16: Array[Dictionary] = []
	for ci in range(16):
		var cx: int = 5 + (ci % 4) * 2
		var cy: int = 5 + int(ci / 4) * 2
		var c_ent: Dictionary = ma._spawn_entity(DungeonGen._make_oil_cask("stress_cask_%d" % ci, Vector2i(cx, cy)))
		rt.init_entity(c_ent, true)
		casks_16.append(c_ent)
	var m_stress: Dictionary = ma._spawn_entity(DungeonGen._make_monster("stress_gob", "Stress Test Dummy", "GOBLIN", Vector2i(6, 6), 50, 4, 0))
	rt.init_entity(m_stress, true)
	var t_bomb0: int = Time.get_ticks_usec()
	ma._detonate_oil_cask(casks_16[0], 2, 14)
	for _sb in range(20):
		rt.step(0.016)
	var bomb_ms: float = float(Time.get_ticks_usec() - t_bomb0) / 1000.0
	var all_finite_after_bomb: bool = true
	for e_chk in ma.entities:
		if not _is_all_finite_ent(e_chk):
			all_finite_after_bomb = false
			break
	var casks_alive: int = 0
	for ce in casks_16:
		if int(ce.get("hp", 0)) > 0 and ma.entities.has(ce):
			casks_alive += 1
	_check(
		all_finite_after_bomb and is_finite(Engine.time_scale) and bomb_ms < 5000.0 and casks_alive < 16,
		"3b. Cat 3 16-Cask Simultaneous Detonation Stress Bomb: bounded termination (%.1f ms), zero NaNs, zero crashes" % bomb_ms,
		"finite=%s casks_alive=%d ts=%.2f" % [str(all_finite_after_bomb), casks_alive, Engine.time_scale]
	)

	# ==========================================================================
	# CATEGORY 4: Multi-Floor Causality (> 4 s, <= 10 s) & Soft-Lock Torture
	# ==========================================================================
	# 4a. Deferred cliff-fall & aerial Oil Cask shatter (L4260->L4052) + Fluid micro-wake + Anti-Jam
	_reset_clean_arena(ma, 14, 10, 1)
	for x_u in range(2, 6):
		ma.elevation[Vector2i(x_u, 4)] = 3
	for x_d in range(6, 12):
		ma.elevation[Vector2i(x_d, 4)] = 1
	# Start grounded at the cliff lip (5, 4) so it rolls off (5,4)->(6,4) into deferred cliff-fall
	var cask_air: Dictionary = ma._spawn_entity(DungeonGen._make_oil_cask("air_cask", Vector2i(5, 4)))
	rt.init_entity(cask_air, true)
	cask_air["wpos"] = rt._tile_center(Vector2i(5, 4))
	cask_air["vel"] = Vector2(280.0, 0.0)
	cask_air["height_z"] = 0.0
	cask_air["vel_z"] = 0.0
	var lip_crossed: bool = false
	var air_survived_lip: bool = false
	var landed_shattered: bool = false
	for _af in range(60):
		rt._step_kinetic_bodies(0.016)
		var ac_x: int = (cask_air.get("pos", Vector2i.ZERO) as Vector2i).x
		if ac_x >= 6 and float(cask_air.get("height_z", 0.0)) > 0.1:
			lip_crossed = true
			if int(cask_air.get("hp", 0)) > 0 and not bool(cask_air.get("ruptured", false)):
				air_survived_lip = true
		if bool(cask_air.get("ruptured", false)) or int(cask_air.get("hp", 0)) <= 0:
			if float(cask_air.get("height_z", 0.0)) <= 0.01 and ac_x >= 6:
				landed_shattered = true
			break
	_check(
		lip_crossed and air_survived_lip and landed_shattered,
		"4a. Cat 4 Deferred cliff-fall / aerial cask shatter: zero mid-air shatter at cliff lip; shatters at ground touchdown",
		"lip=%s air_ok=%s landed=%s tile=%s hz=%.2f" % [str(lip_crossed), str(air_survived_lip), str(landed_shattered), str(cask_air.get("pos")), float(cask_air.get("height_z", -1.0))]
	)

	# 4b. Fluid Micro-Wake + Anti-Jam Separation Nudge
	_reset_clean_arena(ma, 12, 10, 1)
	ma.elevation[Vector2i(4, 4)] = 2
	ma.elevation[Vector2i(3, 4)] = 2
	ma.elevation[Vector2i(4, 3)] = 2
	ma.elevation[Vector2i(4, 5)] = 2
	ma.elevation[Vector2i(5, 4)] = 1
	ma.fluid_sim_tick = 1
	var cask_wake: Dictionary = ma._spawn_entity(DungeonGen._make_oil_cask("wake_cask", Vector2i(4, 4)))
	rt.init_entity(cask_wake, true)
	rt.fluid_accum = 0.0
	ma._rupture_oil_cask_at(cask_wake, Vector2i(4, 4), false)
	rt.step(0.016)
	var lv4_wake: int = int(ma.liquid_volume.get(Vector2i(4, 4), 0))
	var lv5_wake: int = int(ma.liquid_volume.get(Vector2i(5, 4), 0))
	var wake_drained: bool = (lv4_wake < 3) and (lv5_wake >= 3) and (str(ma.surfaces.get(Vector2i(5, 4), "")) == "OIL" or int(ma.oil_slick.get(Vector2i(5, 4), 0)) > 0)

	# Anti-jam: rested prop overlapping actor separates via validated _try_push_clear nudge
	_reset_clean_arena(ma, 12, 10, 1)
	var jam_boulder: Dictionary = ma._spawn_entity(DungeonGen._make_boulder("jam_b", Vector2i(5, 5)))
	var jam_actor: Dictionary = ma._spawn_entity(DungeonGen._make_monster("jam_m", "Jammed Guard", "GOBLIN", Vector2i(5, 5), 30, 4, 0))
	rt.init_entity(jam_boulder, true)
	rt.init_entity(jam_actor, true)
	var jw: Vector2 = rt._tile_center(Vector2i(5, 5))
	jam_boulder["wpos"] = jw
	jam_actor["wpos"] = jw + Vector2(2.0, 0.0)
	jam_boulder["vel"] = Vector2.ZERO
	jam_actor["vel"] = Vector2.ZERO
	for _aj in range(4):
		rt._step_kinetic_bodies(0.016)
		rt._resolve_all_actor_overlaps()
	var sep_dist: float = (jam_boulder["wpos"] as Vector2).distance_to(jam_actor["wpos"] as Vector2)
	var anti_jam_ok: bool = sep_dist >= 8.0 and not ma.walls.has(jam_actor["pos"]) and not ma.chasms.has(jam_actor["pos"])
	_check(
		wake_drained and anti_jam_ok,
		"4b. Cat 4 Event-driven fluid micro-wake on cask rupture & anti-jam rested overlap separation",
		"wake=%s lv4=%d lv5=%d sep_dist=%.2f" % [str(wake_drained), lv4_wake, lv5_wake, sep_dist]
	)

	# 4c. Live Foundry Floor: Multi-Floor Causality (>4s, <=10s), 5 Universal Rules & 5 Signature Accidents
	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)
	rt = ma.realtime
	var ect = ma.get("emergent_chains")
	var ect_ok: bool = ect != null

	# Universal Rule 1: ObstacleSystem.actuate_by_kinetic_impact
	var rule1_ok: bool = false
	if ma.obstacles_sys != null and ma.obstacles_sys.has_method("actuate_by_kinetic_impact"):
		for ob_d in ma.obstacles:
			if str(ob_d.get("kind", "")) == "BELLOWS_DAMPER":
				rule1_ok = ma.obstacles_sys.actuate_by_kinetic_impact(ob_d, Vector2.RIGHT, 240.0, ma.player_ent)
				break

	# Universal Rule 2: WET conduction & metal_conductor amplification
	_reset_clean_arena(ma, 12, 10, 1)
	ma.surfaces[Vector2i(3, 5)] = "WET"
	ma.surfaces[Vector2i(4, 5)] = "WET"
	ma.surfaces[Vector2i(5, 5)] = "WET"
	var m_cond_norm: Dictionary = ma._spawn_entity(DungeonGen._make_monster("cond_n", "Dry Guard", "GOBLIN", Vector2i(5, 5), 40, 4, 0))
	var m_cond_met: Dictionary = ma._spawn_entity(DungeonGen._make_monster("cond_m", "Iron Zealot", "GOBLIN", Vector2i(4, 5), 40, 4, 0))
	m_cond_met["metal_conductor"] = true
	rt.init_entity(m_cond_norm, true)
	rt.init_entity(m_cond_met, true)
	ma._trigger_wet_conduction(Vector2i(3, 5), 6)
	var norm_lost: int = 40 - int(m_cond_norm.get("hp", 40))
	var met_lost: int = 40 - int(m_cond_met.get("hp", 40))
	var rule2_ok: bool = (norm_lost > 0) and (met_lost > norm_lost)

	# Universal Rule 3: Carrier surface states + flaming boulder trail igniting OIL + oil riding waterfall
	_reset_clean_arena(ma, 12, 10, 1)
	ma.surfaces[Vector2i(4, 5)] = "OIL"
	ma.liquid_volume[Vector2i(4, 5)] = 2
	ma.surfaces[Vector2i(5, 5)] = "OIL"
	ma.liquid_volume[Vector2i(5, 5)] = 2
	var flame_b: Dictionary = ma._spawn_entity(DungeonGen._make_boulder("flame_roller", Vector2i(3, 5)))
	rt.init_entity(flame_b, true)
	flame_b["wpos"] = rt._tile_center(Vector2i(3, 5))
	flame_b["vel"] = Vector2(260.0, 0.0)
	flame_b["burning"] = true
	flame_b["kick_elem"] = "FIRE"
	for _fr in range(18):
		rt._step_kinetic_bodies(0.016)
	var trail_lit: bool = (str(ma.surfaces.get(Vector2i(4, 5), "")) == "BURNING") or (str(ma.surfaces.get(Vector2i(5, 5), "")) == "BURNING")
	# Oil riding Water waterfall across cliff drop (4,4)[elev=2] -> (5,4)[elev=1]
	_reset_clean_arena(ma, 12, 10, 1)
	ma.elevation[Vector2i(4, 4)] = 2
	ma.elevation[Vector2i(5, 4)] = 1
	ma.surfaces[Vector2i(4, 4)] = "WET"
	ma.liquid_volume[Vector2i(4, 4)] = 4
	ma.oil_slick[Vector2i(4, 4)] = 2
	ma.fluid_sim_tick = 1
	ma._simulate_gravity_liquids()
	var oil_ride_ok: bool = (int(ma.oil_slick.get(Vector2i(5, 4), 0)) > 0) or (str(ma.surfaces.get(Vector2i(5, 4), "")) == "OIL") or (not ma.active_waterfall_edges.is_empty() and int(ma.oil_slick.get(Vector2i(4, 4), 2)) < 2)
	var rule3_trail: bool = trail_lit and oil_ride_ok

	# Universal Rule 4: Weight / Jam / Snap tags
	var hoist_snap_ok: bool = false
	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)
	rt = ma.realtime
	ect = ma.get("emergent_chains")
	if ma.obstacles_sys != null and ma.obstacles_sys.has_method("actuate_by_kinetic_impact"):
		for ob_h in ma.obstacles:
			if str(ob_h.get("kind", "")) == "FORGE_HOIST":
				ma.obstacles_sys.actuate_by_kinetic_impact(ob_h, Vector2.RIGHT, 320.0, ma.player_ent)
				hoist_snap_ok = bool(ob_h.get("rope_snapped", false)) or str(ob_h.get("state", "")) != ""
				break
	# Chandelier winch snap & jam tag check
	var chan_snap_ok: bool = false
	if not ma.chandeliers.is_empty():
		var ch0: Dictionary = ma.chandeliers[0]
		if ma.arch != null and ma.arch.has_method("drop_chandelier"):
			ma.arch.drop_chandelier(ch0, "KINETIC")
			chan_snap_ok = bool(ch0.get("dropped", false))

	# Universal Rule 5 & Multi-Floor Causality (>4.0 s, <=10.0 s) + all 5 Signature Accidents
	var causality_ok: bool = false
	var all5_ok: bool = false
	if ect != null:
		ect.reset_run()
		ect.reset_floor()
		# Test > 4.0s (6.5s) causal credit past the 2.4s combo flush
		ect.record_event("FLUID_SPREAD", {"pos": Vector2i(15, 2), "elev": 4, "fluid_kind": "WET"})
		ect.step(3.2)
		ect.record_event("WET_CONDUCTION", {"pos": Vector2i(15, 23), "elev": 0})
		ect.step(3.3)
		ect.record_event("SHOCK_COIL", {"pos": Vector2i(13, 23), "elev": 0})
		var v_qf: Dictionary = {"id": "v_qf", "name": "Test Zealot", "kind": "MONSTER", "pos": Vector2i(14, 23), "hp": 0}
		var res_qf: Dictionary = ect.on_entity_killed(v_qf, "SHOCK_COIL", "SHOCK -12!", false)
		causality_ok = int(res_qf.get("link_count", 0)) >= 3 and ect.is_discovered("quenched_and_fried")

		# Trigger remaining 4 Signature Accidents
		ect.reset_floor()
		ect.record_event("CARRIER_TRANSPORT", {"pos": Vector2i(18, 11)})
		ect.record_event("OIL_CASK_RUPTURE", {"pos": Vector2i(24, 11)})
		ect.record_event("IGNITE_OIL", {"pos": Vector2i(24, 11)})
		var v_rts: Dictionary = {"id": "v_rts", "name": "Shuttle Victim", "kind": "MONSTER", "pos": Vector2i(24, 11), "hp": 0}
		ect.on_entity_killed(v_rts, "OIL_CASK", "CRUCIBLE BLAST!", false)

		ect.reset_floor()
		ect.record_event("ENEMY_CHARGE_COMMIT", {"pos": Vector2i(9, 13)})
		ect.record_event("PILLAR_COLLAPSE", {"pos": Vector2i(28, 17)})
		ect.record_event("WALL_OR_OBSTACLE_HIT", {"pos": Vector2i(28, 17)})
		var v_mog: Dictionary = {"id": "v_mog", "name": "Brute Squad", "kind": "MONSTER", "pos": Vector2i(28, 17), "hp": 0}
		ect.on_entity_killed(v_mog, "PILLAR_COLLAPSE", "ROCKFALL -18!", false)

		ect.reset_floor()
		ect.record_event("FLUID_SPREAD", {"pos": Vector2i(15, 2), "fluid_kind": "WET"})
		ect.record_event("OBSTACLE_ACTUATED", {"kind": "BELLOWS_DAMPER", "pos": Vector2i(29, 5)})
		ect.record_event("THERMAL_SHOCK", {"pos": Vector2i(36, 11)})
		var v_tss: Dictionary = {"id": "v_tss", "name": "Vault Guard", "kind": "MONSTER", "pos": Vector2i(36, 11), "hp": 0}
		ect.on_entity_killed(v_tss, "THERMAL_SHOCK", "THERMAL SHOCK!", false)

		# Negative check for the_crucibles_will: weapon-damaged Overseer must NOT unlock it!
		ect.reset_floor()
		ect.record_event("CHANDELIER_DROP", {"pos": Vector2i(29, 14)})
		ect.record_event("IGNITE_OIL", {"pos": Vector2i(29, 14)})
		ect.record_event("WALL_SLAM", {"pos": Vector2i(29, 14)})
		var v_kael_dirty: Dictionary = {"id": "overseer_vip", "name": "Overseer Kael", "kind": "MONSTER", "is_overseer": true, "damaged_by_player_weapon": true, "pos": Vector2i(29, 14), "hp": 0}
		ect.on_entity_killed(v_kael_dirty, "CHANDELIER", "CRUSH!", false)
		var rejected_dirty: bool = not ect.is_discovered("the_crucibles_will")

		# Clean Overseer industrial kill -> unlocks the_crucibles_will
		var v_kael_clean: Dictionary = {"id": "overseer_vip", "name": "Overseer Kael", "kind": "MONSTER", "is_overseer": true, "damaged_by_player_weapon": false, "pos": Vector2i(29, 14), "hp": 0}
		ect.on_entity_killed(v_kael_clean, "CHANDELIER", "CHANDELIER CRUSH!", false)
		all5_ok = rejected_dirty and (ect.get_discovered_count() == 5) and (ect.get_discovered_ids().size() == 5)

		# Expiry check (> 10.0 s) on fresh run state: stale FLUID_SPREAD must NOT combine with later SHOCK kill
		ect.reset_run()
		ect.reset_floor()
		ect.record_event("FLUID_SPREAD", {"pos": Vector2i(1, 1)})
		ect.step(10.5)
		var exp_res: Dictionary = ect.on_entity_killed({"id": "exp_v", "kind": "MONSTER", "pos": Vector2i(8, 8), "hp": 0}, "SHOCK", "ZAP", false)
		var exp_new: Array = exp_res.get("newly_discovered", []) as Array
		var expired_ok: bool = exp_new.is_empty() and (not ect.is_discovered("quenched_and_fried"))
		causality_ok = causality_ok and expired_ok

	_check(
		ect_ok and rule1_ok and rule2_ok and rule3_trail and (hoist_snap_ok or chan_snap_ok) and causality_ok and all5_ok,
		"4c. Cat 4 Multi-floor causality (>4s, <=10s, >10s expiry), 5 Universal Rules & 5/5 Signature Accidents",
		"ect=%s r1=%s r2=%s(%d,%d) r3=%s(t=%s,o=%s) r4=(hoist:%s,chan:%s) caus=%s all5=%s" % [str(ect_ok), str(rule1_ok), str(rule2_ok), norm_lost, met_lost, str(rule3_trail), str(trail_lit), str(oil_ride_ok), str(hoist_snap_ok), str(chan_snap_ok), str(causality_ok), str(all5_ok)]
	)

	# ==========================================================================
	# CATEGORY 5: Slow-Mo & Replay Determinism
	# ==========================================================================
	var replay_res: Array[Dictionary] = []
	for run_idx in range(2):
		_reset_clean_arena(ma, 14, 10, 1)
		rt = ma.realtime
		ma.reduced_motion_enabled = false
		var b_det: Dictionary = ma._spawn_entity(DungeonGen._make_boulder("det_b", Vector2i(3, 5)))
		rt.init_entity(b_det, true)
		b_det["wpos"] = rt._tile_center(Vector2i(3, 5))
		b_det["vel"] = Vector2(560.0, 140.0)
		b_det["bounce_count"] = 0
		rt.ricochet_wards.append({"pos": Vector2i(10, 5), "timer": 20.0, "node": null, "vfx3d": null})
		rt.focus_active = true
		if rt.has_method("trigger_adrenaline_beat"):
			rt.trigger_adrenaline_beat(0.30, 0.42)
		for _dr in range(45):
			if _dr == 15:
				rt.focus_active = false
			rt.step(0.016)
		replay_res.append({
			"wpos": b_det.get("wpos", Vector2.ZERO),
			"bounce": int(b_det.get("bounce_count", -1)),
			"sim_time": float(rt.get("sim_time")) if rt.get("sim_time") != null else -1.0,
		})

	var w0: Vector2 = replay_res[0]["wpos"] as Vector2
	var w1: Vector2 = replay_res[1]["wpos"] as Vector2
	var det_err: float = w0.distance_to(w1)
	var det_b_eq: bool = int(replay_res[0]["bounce"]) == int(replay_res[1]["bounce"])
	var det_st_eq: bool = is_equal_approx(float(replay_res[0]["sim_time"]), float(replay_res[1]["sim_time"])) and float(replay_res[0]["sim_time"]) > 0.0

	# Clean Engine.time_scale restoration after reset_floor_state()
	if rt.has_method("reset_floor_state"):
		rt.reset_floor_state()
	var ts_restored: bool = is_equal_approx(Engine.time_scale, 1.0) and is_equal_approx(rt.time_scale, 1.0)

	_check(
		det_err <= 0.001 and det_b_eq and det_st_eq and ts_restored,
		"5a. Cat 5 Slow-Mo & Replay Determinism: identical sim_time/bounces/coords (err=%.5f px) & Engine.time_scale==1.0" % det_err,
		"err=%.5f b=%d/%d st=%.4f/%.4f ts=%.2f" % [det_err, int(replay_res[0]["bounce"]), int(replay_res[1]["bounce"]), float(replay_res[0]["sim_time"]), float(replay_res[1]["sim_time"]), Engine.time_scale]
	)

	var elapsed_s: float = float(Time.get_ticks_usec() - _t0_usec) / 1000000.0
	_check(elapsed_s < 60.0, "6. Timing budget (< 60.0 s): %.3f s" % elapsed_s)

	Engine.time_scale = 1.0
	ma.realtime_mode = false
	rt.cleanup()
	ma.queue_free()
	await process_frame
	print("=== PHASE 4 ADVERSARIAL PHYSICS SUITE COMPLETE: %d PASS, %d FAIL (%.3f s) ===" % [_pass_count, _fail_count, elapsed_s])
	quit(0 if _fail_count == 0 else 1)
