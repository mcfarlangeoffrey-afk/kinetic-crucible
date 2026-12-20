extends RefCounted
class_name SandboxController

## Runtime Controller for The Crucible Proving Grounds (Physics Sandbox & Combo Lab)
## Manages:
##   - Live toggles (AI Mode, Health Mode, Unlimited Cooldowns, Auto-Respawn Dummies)
##   - 21-item Cursor Spawner Brush (7 Foes, 6 Props, 8 Surfaces/Clear)
##   - 10-Hero live hot-swap & 8-slot Spell Loadout editor (all 14 unique physics spells)
##   - Instant Bay Teleport (F1-F6), Bay Reset (Shift+R), Full Arena Reset (R)
##   - Live Physics Telemetry feed + 10 Optional High-Skill Mastery Combo Drills!

const Arena = preload("res://scripts/SandboxArena.gd")
const HeroDrills = preload("res://scripts/HeroDrillLibrary.gd")
const DemoPlayerScript = preload("res://scripts/DrillDemoPlayer.gd")

const BRUSHES: Array[Dictionary] = [
	# Foes
	{"id": "FOE_GOBLIN", "cat": "FOES", "label": "Goblin", "icon": "verb_cleave", "col": Color("#4ade80")},
	{"id": "FOE_WARDEN", "cat": "FOES", "label": "Shield Warden", "icon": "spell_magnet", "col": Color("#fbbf24")},
	{"id": "FOE_BRUTE", "cat": "FOES", "label": "Foundry Brute", "icon": "spell_stomp", "col": Color("#f97316")},
	{"id": "FOE_MARKSMAN", "cat": "FOES", "label": "Marksman", "icon": "verb_lure", "col": Color("#f87171")},
	{"id": "FOE_POWDER", "cat": "FOES", "label": "Powder-Bearer", "icon": "elem_fire", "col": Color("#fb923c")},
	{"id": "FOE_ZEALOT", "cat": "FOES", "label": "Arc Zealot", "icon": "elem_elec", "col": Color("#38bdf8")},
	{"id": "FOE_BOSS", "cat": "FOES", "label": "Warden Boss", "icon": "ui_crown", "col": Color("#ef4444")},
	# Props
	{"id": "PROP_CASK", "cat": "PROPS", "label": "Oil Cask", "icon": "belt_oil", "col": Color("#c084fc")},
	{"id": "PROP_BOULDER", "cat": "PROPS", "label": "Siege Boulder", "icon": "spell_boulder", "col": Color("#a8a29e")},
	{"id": "PROP_BRAZIER", "cat": "PROPS", "label": "Lit Brazier", "icon": "elem_fire", "col": Color("#fb923c")},
	{"id": "PROP_PRISM", "cat": "PROPS", "label": "90° Prism", "icon": "spell_prism", "col": Color("#38bdf8")},
	{"id": "PROP_PILLAR", "cat": "PROPS", "label": "Domino Pillar", "icon": "spell_stomp", "col": Color("#cbd5e1")},
	{"id": "PROP_ANVIL", "cat": "PROPS", "label": "Forge Anvil", "icon": "verb_kick", "col": Color("#f59e0b")},
	# Surfaces / Elements
	{"id": "SURF_WET", "cat": "ELEMENTS", "label": "Water (+3u)", "icon": "elem_water", "col": Color("#38bdf8")},
	{"id": "SURF_OIL", "cat": "ELEMENTS", "label": "Oil (+3u)", "icon": "spell_oil", "col": Color("#a855f7")},
	{"id": "SURF_ACID", "cat": "ELEMENTS", "label": "Acid (+2u)", "icon": "spell_acid", "col": Color("#84cc16")},
	{"id": "SURF_ICE", "cat": "ELEMENTS", "label": "Ice Patch", "icon": "spell_frost", "col": Color("#67e8f9")},
	{"id": "SURF_FIRE", "cat": "ELEMENTS", "label": "Ignite Tile", "icon": "elem_fire", "col": Color("#f97316")},
	{"id": "SURF_GAS", "cat": "ELEMENTS", "label": "Methane Gas", "icon": "spell_fume", "col": Color("#bef264")},
	{"id": "SURF_SMOKE", "cat": "ELEMENTS", "label": "Smoke Veil", "icon": "spell_smoke", "col": Color("#94a3b8")},
	{"id": "SURF_CLEAR", "cat": "ELEMENTS", "label": "Clear Tile", "icon": "spell_snuff", "col": Color("#e2e8f0")},
]

const DRILLS: Array[Dictionary] = [
	{
		"id": "drill_bankshot",
		"title": "The Corner Pocket",
		"bay_id": "bay_bankshot",
		"goal": "Kick a Boulder [E] at 45° off a wall for a BANK SHOT! into a foe.",
		"req_all": ["BANK_SHOT", "DOMINO"],
		"spells": ["elem_elec", "elem_air", "h_torv_2", "h_sera_ward"],
	},
	{
		"id": "drill_crush_pin",
		"title": "Anvil Sandwich",
		"bay_id": "bay_bankshot",
		"goal": "Slam a Goblin into the Forge Anvil or stone wall for a CRUSH PIN!.",
		"req_any": ["CRUSH_PIN", "ANVIL_CRUSH"],
		"spells": ["elem_elec", "elem_air", "h_torv_2", "h_torv_3"],
	},
	{
		"id": "drill_ravine_lob",
		"title": "Ravine Artillery",
		"bay_id": "bay_ravine",
		"goal": "Lob an Oil Cask over the chasm with a running Momentum Kick ([E]) for a RAVINE LOB!.",
		"req_any": ["RAVINE_LOB"],
		"spells": ["elem_fire", "elem_elec", "elem_air", "h_nyx_tether"],
	},
	{
		"id": "drill_teeter",
		"title": "No Cheap Pits",
		"bay_id": "bay_ravine",
		"goal": "Flat-kick ([E]) a Heavy Brute/Warden to TEETER on the chasm lip, then strike again to drop them!",
		"req_all": ["LEDGE_TEETER", "CHASM_DROP"],
		"spells": ["elem_air", "elem_elec", "h_nyx_tether", "h_sera_3"],
	},
	{
		"id": "drill_air_juggle",
		"title": "Bullet-Time Juggler",
		"bay_id": "bay_ravine",
		"goal": "Launch a Goblin airborne (Gale Thrust or Momentum Kick) and strike mid-flight for AIR INTERCEPT!.",
		"req_any": ["AIR_INTERCEPT"],
		"spells": ["elem_air", "elem_elec", "h_torv_2", "h_nyx_tether"],
	},
	{
		"id": "drill_blast_surf",
		"title": "Shockwave Brace",
		"bay_id": "bay_blast",
		"goal": "Detonate an Oil Cask and brace through the shockwave (parry/armor/ward) or take cover.",
		"req_any": ["BLAST_SURF", "BRACED", "COVERED"],
		"spells": ["elem_fire", "elem_elec", "elem_air", "h_vesp_vac"],
	},
	{
		"id": "drill_cover",
		"title": "Stone Bastion",
		"bay_id": "bay_blast",
		"goal": "Stand behind the Boulder or Pillar cover while detonating a blast to trigger COVERED!.",
		"req_any": ["COVERED"],
		"spells": ["elem_fire", "elem_elec", "h_torv_2", "elem_air"],
	},
	{
		"id": "drill_aqueduct",
		"title": "Aqueduct Sweeper",
		"bay_id": "bay_aqueduct",
		"goal": "Rupture the Wall Water Grate to launch a rushing flood current sweeping a dummy downstream!",
		"req_all": ["AQUEDUCT_BREACH", "FLOOD_PUSH"],
		"spells": ["elem_elec", "elem_water", "h_sera_3", "elem_air"],
	},
	{
		"id": "drill_pendulum",
		"title": "Wrecking Pendulum",
		"bay_id": "bay_pendulum",
		"goal": "Swing a Chandelier with Gale Thrust, then snap its winch for a sideways PENDULUM CRASH!.",
		"req_all": ["PENDULUM_SWING", "PENDULUM_CRASH"],
		"spells": ["elem_air", "elem_elec", "h_nyx_2", "elem_fire"],
	},
	{
		"id": "drill_whip",
		"title": "Kinetic Tether",
		"bay_id": "bay_pendulum",
		"goal": "Link two foes/props with Kinetic Tether ([RMB]) and kick ([E]) one for a chain throw!",
		"req_any": ["SLINGSHOT_WHIP", "KINETIC_TETHER"],
		"spells": ["h_nyx_tether", "elem_air", "elem_fire", "h_nyx_2"],
	},
]

var m: Node2D = null
var ai_mode: String = "PASSIVE"        # "PASSIVE" | "COMBAT" | "FROZEN"
var health_mode: String = "AUTO_HEAL"  # "AUTO_HEAL" | "INVINCIBLE" | "REAL"
var unlimited_cd: bool = true
var auto_respawn: bool = true
var active_brush_id: String = ""
var current_bay_id: String = "bay_hub"
var heal_idle_timer: float = 0.0

var active_drill_id: String = ""
var completed_drills: Dictionary = {} # drill_id -> true
var _recent_tag_times: Dictionary = {} # tag -> float timestamp (sec) for 2-step sequence drills!
var _time_sec: float = 0.0
var demo = null # DrillDemoPlayer live AI drill demonstrator

var respawn_queue: Array[Dictionary] = []
var _spawn_seq: int = 1

var telemetry: Dictionary = {
	"last_event": "READY",
	"last_speed": 0.0,
	"peak_height_z": 0.0,
	"last_damage": 0,
	"best_chain": 0,
	"recent_events": [],
	"timing_grade": "",
	"timing_delta_ms": 0,
	"timing_move": "",
}

func _init(host: Node2D) -> void:
	m = host
	demo = DemoPlayerScript.new(m, self)

func cleanup() -> void:
	if demo != null and demo.has_method("cleanup"):
		demo.cleanup()
	demo = null
	m = null

func is_demo_active() -> bool:
	return demo != null and bool(demo.is_active())

func is_demo_focus_held() -> bool:
	return demo != null and bool(demo.active) and bool(demo.demo_focus_held)

func get_demo_move_input() -> Vector2:
	if demo != null and bool(demo.active):
		return demo.demo_move_in
	return Vector2.ZERO

func get_demo_banner_caption() -> String:
	if demo != null and bool(demo.active):
		return str(demo.get_banner_caption())
	return ""

func start_demo(drill_id: String) -> bool:
	if demo == null:
		return false
	return bool(demo.start(drill_id))

func stop_demo(restore_bay: bool = true) -> void:
	if demo != null and bool(demo.active):
		demo.stop(restore_bay)

func toggle_demo(drill_id: String) -> void:
	if is_demo_active() and str(demo.drill_id) == drill_id:
		stop_demo(true)
	else:
		start_demo(drill_id)

func reset_session_state() -> void:
	if demo != null and bool(demo.active):
		demo.stop(false)
	active_brush_id = ""
	current_bay_id = "bay_hub"
	heal_idle_timer = 0.0
	respawn_queue.clear()
	_recent_tag_times.clear()
	telemetry["last_event"] = "PROVING GROUNDS READY"
	telemetry["last_speed"] = 0.0
	telemetry["peak_height_z"] = 0.0
	telemetry["last_damage"] = 0
	telemetry["recent_events"] = []
	telemetry["timing_grade"] = ""
	telemetry["timing_delta_ms"] = 0
	telemetry["timing_move"] = ""

func get_brush_by_id(bid: String) -> Dictionary:
	for b in BRUSHES:
		if str(b["id"]) == bid:
			return b
	return {}

func set_active_brush(bid: String) -> void:
	if active_brush_id == bid:
		active_brush_id = ""
	else:
		active_brush_id = bid
		if m != null and m.realtime != null:
			m.realtime.cancel_armed_ability()
	if m != null and m.sandbox_ui != null:
		m.sandbox_ui.refresh()

func disarm_brush() -> void:
	if active_brush_id != "":
		active_brush_id = ""
		if m != null and m.sandbox_ui != null:
			m.sandbox_ui.refresh()

func cycle_ai_mode() -> String:
	match ai_mode:
		"PASSIVE": ai_mode = "COMBAT"
		"COMBAT": ai_mode = "FROZEN"
		_: ai_mode = "PASSIVE"
	if m != null:
		for e in m.entities:
			if e.get("kind") == "MONSTER" and int(e.get("hp", 0)) > 0:
				if ai_mode == "COMBAT":
					e["alert"] = "HOSTILE"
					e["ai_state"] = "CHASE"
				else:
					e["alert"] = "UNWARY"
					e["ai_state"] = "PATROL"
					e["windup_timer"] = 0.0
					e["windup_kind"] = ""
				m._update_alert_badge(e)
		if m.sandbox_ui != null:
			m.sandbox_ui.refresh()
	return ai_mode

func cycle_health_mode() -> String:
	match health_mode:
		"AUTO_HEAL": health_mode = "INVINCIBLE"
		"INVINCIBLE": health_mode = "REAL"
		_: health_mode = "AUTO_HEAL"
	if m != null and not m.player_ent.is_empty():
		m.player_ent["hp"] = int(m.player_ent.get("max_hp", 36))
		m._refresh_hud()
		if m.sandbox_ui != null:
			m.sandbox_ui.refresh()
	return health_mode

func toggle_unlimited_cd() -> bool:
	unlimited_cd = not unlimited_cd
	if unlimited_cd and m != null and m.realtime != null:
		m.realtime.ability_cd_sec.clear()
		m.realtime.focus_energy = m.realtime.focus_max
		m.realtime.jump_cd = 0.0
	if m != null and m.sandbox_ui != null:
		m.sandbox_ui.refresh()
	return unlimited_cd

func toggle_auto_respawn() -> bool:
	auto_respawn = not auto_respawn
	if m != null and m.sandbox_ui != null:
		m.sandbox_ui.refresh()
	return auto_respawn

func step(delta: float) -> void:
	if m == null or not m.is_sandbox_mode:
		return
	_time_sec += delta
	if demo != null and bool(demo.active):
		demo.step(delta)
	elif active_drill_id.begins_with("combo_") and m.sandbox_ui != null:
		m.sandbox_ui.refresh_banners_only()

	# Track current bay cleanly as hero walks between wings
	if not m.player_ent.is_empty():
		var cur_b: Dictionary = Arena.get_bay_by_pos(m.player_ent["pos"])
		var bid: String = str(cur_b.get("id", "bay_hub"))
		if bid != current_bay_id:
			current_bay_id = bid
			if m.sandbox_ui != null:
				m.sandbox_ui.refresh_bay_highlight()

	# Unlimited Focus & Cooldowns assist
	if unlimited_cd and m.realtime != null:
		m.realtime.focus_energy = minf(m.realtime.focus_max, m.realtime.focus_energy + delta * 55.0)

	# Auto-Heal out-of-danger refill so players can inspect real shockwave damage without dying!
	if health_mode == "AUTO_HEAL" and not m.player_ent.is_empty():
		var hp_c: int = int(m.player_ent.get("hp", 1))
		var mhp_c: int = int(m.player_ent.get("max_hp", 36))
		if hp_c < mhp_c:
			heal_idle_timer -= delta
			if heal_idle_timer <= 0.0:
				m.player_ent["hp"] = mhp_c
				m._spawn_popup(m.player_ent["pos"], "AUTO-HEALED", Color("#4ade80"))
				m._refresh_hud()

	# Sample peak live kinetic velocity & 3D airborne altitude for telemetry strip!
	var live_max_spd: float = 0.0
	var live_max_hz: float = 0.0
	for e in m.entities:
		if e == m.player_ent or int(e.get("hp", 0)) <= 0:
			continue
		var ev: Vector2 = e.get("vel", Vector2.ZERO)
		if ev.length() > live_max_spd:
			live_max_spd = ev.length()
		var ehz: float = float(e.get("height_z", 0.0))
		if ehz > live_max_hz:
			live_max_hz = ehz
		if bool(e.get("in_flood_current", false)) and ev.length() > 35.0:
			record_physics_event("FLOOD_PUSH", ev.length(), "Flood swept %s" % str(e.get("name", "target")))
	if live_max_spd > 90.0:
		telemetry["last_speed"] = maxf(float(telemetry.get("last_speed", 0.0)) * 0.94, live_max_spd)
	if live_max_hz > 0.14:
		telemetry["peak_height_z"] = maxf(float(telemetry.get("peak_height_z", 0.0)), live_max_hz)
	if m.combo != null and int(m.combo.chain_count) > int(telemetry.get("best_chain", 0)):
		telemetry["best_chain"] = int(m.combo.chain_count)

	# Auto-Respawn slain bay dummies & shattered props after 2.0s!
	if auto_respawn and not respawn_queue.is_empty():
		for i in range(respawn_queue.size() - 1, -1, -1):
			var rq: Dictionary = respawn_queue[i]
			rq["timer"] = float(rq["timer"]) - delta
			if float(rq["timer"]) <= 0.0:
				var tmpl: Dictionary = (rq["template"] as Dictionary).duplicate(true)
				var rp: Vector2i = tmpl.get("pos", Vector2i(20, 14))
				if not m.walls.has(rp) and not m.chasms.has(rp) and m._get_entity_at(rp).is_empty():
					_spawn_seq += 1
					tmpl["id"] = "%s_r%d" % [str(tmpl.get("id", "sb")).split("_r")[0], _spawn_seq]
					tmpl["hp"] = int(tmpl.get("max_hp", tmpl.get("hp", 20)))
					tmpl["sandbox_template"] = tmpl.duplicate(true)
					var spawned: Dictionary = m._spawn_entity(tmpl)
					if m.realtime != null:
						m.realtime.init_entity(spawned, true)
					if ai_mode == "COMBAT" and spawned.get("kind") == "MONSTER":
						spawned["alert"] = "HOSTILE"
						spawned["ai_state"] = "CHASE"
						m._update_alert_badge(spawned)
					m._spawn_hit_sparks(rp, Color("#38bdf8"), 8)
				respawn_queue.remove_at(i)

func on_entity_destroyed(ent: Dictionary) -> void:
	if m == null or not m.is_sandbox_mode or not auto_respawn:
		return
	if ent.has("sandbox_template"):
		var tmpl: Dictionary = (ent["sandbox_template"] as Dictionary).duplicate(true)
		respawn_queue.append({"template": tmpl, "timer": 2.0})

func on_player_damaged(dmg: int) -> void:
	heal_idle_timer = 2.5
	telemetry["last_damage"] = dmg
	if m != null and m.sandbox_ui != null:
		m.sandbox_ui.refresh_telemetry()

# ------------------------------------------------------------------------------
# Bay Teleports, Resets & Clear Helpers
# ------------------------------------------------------------------------------

func teleport_to_bay(bay_id: String, silent_popup: bool = false) -> void:
	if m == null or m.player_ent.is_empty():
		return
	var bay: Dictionary = Arena.get_bay_by_id(bay_id)
	var tp: Vector2i = bay["teleport_pos"]
	current_bay_id = str(bay["id"])
	m.player_ent["pos"] = tp
	m.player_ent["vel"] = Vector2.ZERO
	if m.realtime != null:
		var tw: Vector2 = m.realtime._tile_center(tp)
		m.player_ent["wpos"] = tw
		m.realtime.jump_active = false
		m.realtime.player_arc_height_z = 0.0
		m.realtime.player_arc_vel_z = 0.0
		m.player_ent["height_z"] = 0.0
		m.realtime._sync_entity_visual(m.player_ent, 1.0)
		m.cam.position = tw + Vector2(0.0, m._elev_y_offset(m._get_elev(tp)))
	if m.diorama_3d != null and m.diorama_3d.active:
		var pw: Vector2 = m.player_ent.get("wpos", m._grid_to_world(tp))
		m.diorama_3d._cam_focus_3d = Vector3(pw.x * m.diorama_3d.SCALE_2D_TO_3D, m.diorama_3d.sample_height_3d(pw) + 0.85, pw.y * m.diorama_3d.SCALE_2D_TO_3D)
	m._spawn_shockwave(tp, 115.0, Color(0.28, 0.86, 1.0, 0.55), 0.015)
	if not silent_popup:
		m._spawn_popup(tp, str(bay["name"]).to_upper(), Color("#fde047"))
	m.sfx.play("prism", -9.0, 1.18)
	m._recompute_fov_and_minimap()
	if m.sandbox_ui != null:
		m.sandbox_ui.refresh_bay_highlight()

func teleport_to_bay_index(idx_1_based: int) -> void:
	for b in Arena.BAYS:
		if int(b["idx"]) == idx_1_based:
			teleport_to_bay(str(b["id"]))
			return

func reset_full_arena(stay_in_current_bay: bool = false, silent_popup: bool = false) -> void:
	if m == null:
		return
	var keep_bay: String = current_bay_id if stay_in_current_bay else "bay_hub"
	var keep_bar: Array = []
	for ab in m.active_spell_bar:
		keep_bar.append((ab as Dictionary).duplicate(true))
	respawn_queue.clear()
	_recent_tag_times.clear()
	telemetry["last_event"] = "READY"
	telemetry["peak_height_z"] = 0.0
	telemetry["last_speed"] = 0.0
	telemetry["recent_events"] = []
	telemetry["timing_grade"] = ""
	telemetry["timing_delta_ms"] = 0
	telemetry["timing_move"] = ""
	m._generate_and_build_floor()
	if not keep_bar.is_empty():
		m.active_spell_bar = keep_bar
	m.player_ent["hp"] = int(m.player_ent.get("max_hp", 36))
	_reveal_entire_arena()
	for e in m.entities:
		if e.get("kind") == "MONSTER" and int(e.get("hp", 0)) > 0:
			if ai_mode == "COMBAT":
				e["alert"] = "HOSTILE"
				e["ai_state"] = "CHASE"
			else:
				e["alert"] = "UNWARY"
				e["ai_state"] = "PATROL"
				e["windup_timer"] = 0.0
				e["windup_kind"] = ""
			m._update_alert_badge(e)
	if stay_in_current_bay:
		teleport_to_bay(keep_bay, silent_popup)
	else:
		current_bay_id = "bay_hub"
		if m.diorama_3d != null and m.diorama_3d.active:
			var pw0: Vector2 = m.player_ent.get("wpos", m._grid_to_world(m.player_ent["pos"]))
			m.diorama_3d._cam_focus_3d = Vector3(pw0.x * m.diorama_3d.SCALE_2D_TO_3D, m.diorama_3d.sample_height_3d(pw0) + 0.85, pw0.y * m.diorama_3d.SCALE_2D_TO_3D)
	if not silent_popup:
		m._spawn_popup(m.player_ent["pos"], "ARENA RESET!", Color("#38bdf8"))
	m._refresh_hud()
	if m.sandbox_ui != null:
		m.sandbox_ui.refresh()

func reset_current_bay() -> void:
	if active_drill_id != "":
		var d_act: Dictionary = get_drill_by_id(active_drill_id)
		if not d_act.is_empty():
			current_bay_id = str(d_act.get("bay_id", current_bay_id))
	reset_full_arena(true)
	if active_drill_id != "":
		var d_setup: Dictionary = get_drill_by_id(active_drill_id)
		var stag: String = str(d_setup.get("setup_tag", ""))
		if stag != "":
			HeroDrills.apply_drill_setup(m, stag)

func clear_user_spawned() -> void:
	if m == null:
		return
	var removed: int = 0
	for e in m.entities.duplicate():
		if bool(e.get("sandbox_user_spawned", false)):
			e["hp"] = 0
			var rn: Variant = e.get("node")
			if is_instance_valid(rn):
				(rn as Node).queue_free()
			m.entities.erase(e)
			removed += 1
	if removed > 0:
		m._spawn_popup(m.player_ent["pos"], "CLEARED %d SPAWNED" % removed, Color("#94a3b8"))

func _reveal_entire_arena() -> void:
	if m == null:
		return
	for y in range(m.map_h):
		for x in range(m.map_w):
			var p := Vector2i(x, y)
			m.visible_tiles[p] = true
			m.explored_tiles[p] = true
	if m.diorama_3d != null:
		m.diorama_3d.sync_fov_texture()

# ------------------------------------------------------------------------------
# 21-Item Cursor Spawner Brush
# ------------------------------------------------------------------------------

func apply_brush_at_world(world_2d: Vector2) -> bool:
	if m == null or active_brush_id == "" or m.realtime == null:
		return false
	var tp: Vector2i = m.realtime._world_to_tile(world_2d)
	return apply_brush_at_tile(tp, active_brush_id)

func apply_brush_at_tile(tp: Vector2i, brush_id: String) -> bool:
	if m == null or brush_id == "":
		return false
	if tp.x <= 1 or tp.y <= 1 or tp.x >= m.map_w - 2 or tp.y >= m.map_h - 2:
		return false
	if m.walls.has(tp):
		m._spawn_popup(tp, "BLOCKED BY WALL", Color("#94a3b8"))
		return false

	# Surface / Element brushes
	if brush_id.begins_with("SURF_"):
		if m.chasms.has(tp) and brush_id != "SURF_CLEAR":
			return false
		match brush_id:
			"SURF_CLEAR":
				m._clear_surface_at(tp)
				m.liquid_volume.erase(tp)
				m.oil_slick.erase(tp)
				m.wet_film.erase(tp)
				m.oil_film.erase(tp)
				m.burn_timers.erase(tp)
				m.burn_fuel_timers.erase(tp)
				m.steam_timers.erase(tp)
				m.elemental.clear_air_gas(tp)
				m._refresh_surface_neighbors(tp)
				var te: Dictionary = m._get_entity_at(tp)
				if not te.is_empty() and te != m.player_ent:
					te["hp"] = 0
					if is_instance_valid(te.get("node")):
						(te["node"] as Node).queue_free()
					if m.diorama_3d != null and m.diorama_3d.has_method("unmount_entity"):
						m.diorama_3d.unmount_entity(te)
					m.entities.erase(te)
			"SURF_WET":
				m.surfaces[tp] = "WET"
				m.liquid_volume[tp] = int(m.liquid_volume.get(tp, 0)) + 3
				m._set_surface(tp, "WET")
				m._refresh_surface_neighbors(tp)
			"SURF_OIL":
				m.surfaces[tp] = "OIL"
				m.liquid_volume[tp] = int(m.liquid_volume.get(tp, 0)) + 3
				m._set_surface(tp, "OIL")
				m._refresh_surface_neighbors(tp)
			"SURF_ACID":
				m.surfaces[tp] = "ACID"
				m.liquid_volume[tp] = int(m.liquid_volume.get(tp, 0)) + 2
				m._set_surface(tp, "ACID")
				m._refresh_surface_neighbors(tp)
			"SURF_ICE":
				m.surfaces[tp] = "ICE"
				m.frozen_volume[tp] = 2
				m._set_surface(tp, "ICE")
				m._refresh_surface_neighbors(tp)
			"SURF_FIRE":
				m.surfaces[tp] = "BURNING"
				m.burn_timers[tp] = 5
				m._set_surface(tp, "BURNING")
				m._refresh_surface_neighbors(tp)
			"SURF_GAS":
				m.air_gases[tp] = {"kind": "EXPLOSIVE_GAS", "turns": 10}
				if m.elemental.has_method("sync_air_gas_visual"):
					m.elemental.sync_air_gas_visual(tp)
			"SURF_SMOKE":
				m.surfaces[tp] = "SMOKE"
				m.steam_timers[tp] = 6
				m._set_surface(tp, "SMOKE")
		m.fluid_sim_tick += 1
		m.sfx.play("cast", -10.5, 1.25)
		m._spawn_hit_sparks(tp, Color("#38bdf8"), 6)
		return true

	# Entity / Prop brushes
	if m.chasms.has(tp) or not m._get_entity_at(tp).is_empty():
		m._spawn_popup(tp, "TILE OCCUPIED", Color("#94a3b8"))
		return false

	_spawn_seq += 1
	var uid: String = "sb_u_%d" % _spawn_seq
	var spec: Dictionary = {}
	match brush_id:
		"FOE_GOBLIN": spec = DungeonGen._make_monster(uid, "Training Goblin", "GOBLIN", tp, 24, 4, 0)
		"FOE_WARDEN":
			spec = DungeonGen._make_monster(uid, "Shield Warden", "SHIELD_WARDEN", tp, 32, 5, 2)
			spec["shield_dir"] = Vector2i(-1, 0)
		"FOE_BRUTE": spec = DungeonGen._make_monster(uid, "Foundry Brute", "FOUNDRY_BRUTE", tp, 42, 6, 1)
		"FOE_MARKSMAN": spec = DungeonGen._make_monster(uid, "Marksman", "MARKSMAN", tp, 22, 6, 0)
		"FOE_POWDER": spec = DungeonGen._make_monster(uid, "Powder-Bearer", "POWDER_BEARER", tp, 20, 5, 0)
		"FOE_ZEALOT": spec = DungeonGen._make_monster(uid, "Arc Zealot", "ARC_ZEALOT", tp, 24, 5, 0)
		"FOE_BOSS":
			spec = DungeonGen._make_monster(uid, "The Crucible Warden", "BOSS", tp, 90, 9, 2)
			spec["size_tiles"] = 2
			spec["heavy_mass"] = true
			spec["poise_armor"] = true
			spec["metal_conductor"] = true
		"PROP_CASK": spec = DungeonGen._make_oil_cask(uid, tp)
		"PROP_BOULDER": spec = DungeonGen._make_boulder(uid, tp)
		"PROP_BRAZIER": spec = DungeonGen._make_brazier(uid, "Lit Brazier", tp)
		"PROP_PRISM": spec = DungeonGen._make_prism(uid, tp)
		"PROP_PILLAR": spec = DungeonGen._make_pillar(uid, tp)
		"PROP_ANVIL": spec = DungeonGen._make_anvil(uid, tp)

	if spec.is_empty():
		return false
	spec["sandbox_user_spawned"] = true
	spec["sandbox_bay"] = str(Arena.get_bay_by_pos(tp)["id"])
	var spawned: Dictionary = m._spawn_entity(spec)
	if m.realtime != null:
		m.realtime.init_entity(spawned, true)
	if spawned.get("kind") == "MONSTER" and ai_mode == "COMBAT":
		spawned["alert"] = "HOSTILE"
		spawned["ai_state"] = "CHASE"
		m._update_alert_badge(spawned)
	m.sfx.play("prism", -9.5, 1.28)
	m._spawn_hit_sparks(tp, Color("#fde047"), 8)
	m._spawn_popup(tp, "+ %s" % str(spawned.get("name", "SPAWNED")).to_upper(), Color("#fde047"))
	return true

# ------------------------------------------------------------------------------
# 10-Hero Live Hot-Swap & Full 14-Spell Loadout Editor
# ------------------------------------------------------------------------------

func get_all_sandbox_spells() -> Array[Dictionary]:
	# Canonical 17-spell catalog: all 4 shared fundamentals + all 13 unique hero physics verbs!
	var out: Array[Dictionary] = []
	for sh in AbilitySystem.get_shared_abilities():
		out.append((sh as Dictionary).duplicate(true))
	for vc in AbilitySystem.get_all_hero_verb_catalog():
		out.append((vc as Dictionary).duplicate(true))
	return out

func load_spell_preset(preset_id: String) -> void:
	if m == null:
		return
	var ids: Array[String] = []
	if preset_id == "ALCHEMY":
		ids = ["elem_water", "h_vesp_boil", "h_vesp_vac", "elem_fire", "h_sera_3", "h_nyx_2", "h_nyx_tether", "elem_elec"]
	else:
		# Default: Kinetic Physics 2.3 Showcase (8 pure-force spells ready on 1-8 + 7 Belt tools on [F]/[C]!)
		ids = ["elem_elec", "elem_air", "h_torv_2", "h_torv_3", "elem_fire", "h_sera_3", "h_sera_ward", "elem_water"]
	var catalog: Array[Dictionary] = get_all_sandbox_spells()
	var by_id: Dictionary = {}
	for sp in catalog:
		by_id[str(sp["id"])] = sp
	m.active_spell_bar = []
	m.unlocked_spell_ids.clear()
	for sid in ids:
		if by_id.has(sid):
			m.active_spell_bar.append((by_id[sid] as Dictionary).duplicate(true))
			m.unlocked_spell_ids[sid] = true
	m._refresh_hud()
	if m.sandbox_ui != null:
		m.sandbox_ui.refresh()

func _find_sandbox_spell(spell_id: String, hero_id: String = "") -> Dictionary:
	for sp in get_all_sandbox_spells():
		if str(sp["id"]) == spell_id:
			return sp.duplicate(true)
	var hid_use: String = hero_id if hero_id != "" else (str(m.hero_data.get("id", "crag_forge")) if m != null else "crag_forge")
	return AbilitySystem.find_spell_by_id(spell_id, hid_use)

func toggle_spell_on_bar(spell_id: String) -> void:
	if m == null:
		return
	for i in range(m.active_spell_bar.size()):
		if str((m.active_spell_bar[i] as Dictionary).get("id", "")) == spell_id:
			if m.active_spell_bar.size() > 1:
				m.active_spell_bar.remove_at(i)
				m.unlocked_spell_ids.erase(spell_id)
				m._refresh_hud()
				if m.sandbox_ui != null:
					m.sandbox_ui.refresh()
			return
	var found: Dictionary = _find_sandbox_spell(spell_id)
	if found.is_empty():
		return
	if m.active_spell_bar.size() >= 8:
		m.active_spell_bar[7] = found
	else:
		m.active_spell_bar.append(found)
	m.unlocked_spell_ids[spell_id] = true
	m._refresh_hud()
	if m.sandbox_ui != null:
		m.sandbox_ui.refresh()

func get_hero_index_by_id(hero_id: String) -> int:
	for i in range(DataDB.all_heroes.size()):
		var h: Variant = DataDB.all_heroes[i]
		if h is Dictionary and str((h as Dictionary).get("id", "")) == hero_id:
			return i
	return -1

func swap_hero(hero_idx: int) -> void:
	if m == null or DataDB.all_heroes.is_empty():
		return
	var n_h: int = DataDB.all_heroes.size()
	var idx: int = ((hero_idx % n_h) + n_h) % n_h
	m.selected_hero_idx = idx
	m.hero_data = DataDB.all_heroes[idx]
	var hid: String = str(m.hero_data.get("id", "crag_forge"))
	m.hero_profile = AbilitySystem.get_hero_combat_profile(hid)
	m.hero_abilities = AbilitySystem.get_hero_abilities(hid)
	m.hero_passive = AbilitySystem.get_hero_passive(hid)
	if m.realtime != null:
		m.realtime.focus_max = float(m.hero_profile.get("focus_max", 100.0))
		m.realtime.focus_energy = m.realtime.focus_max
		m.realtime.torvald_momentum = 0.0
		m.realtime.jump_cd = 0.0

	var keep_pos: Vector2i = m.player_ent.get("pos", Vector2i(20, 14))
	var keep_wpos: Vector2 = m.player_ent.get("wpos", m._grid_to_world(keep_pos))

	# Unmount old 3D hero actor cleanly (zero orphan meshes / leaks!)
	if m.diorama_3d != null and m.diorama_3d._mounted_actors.has("player"):
		var old_md: Dictionary = m.diorama_3d._mounted_actors["player"]
		var old_mount: Variant = old_md.get("mount")
		if is_instance_valid(old_mount):
			(old_mount as Node).queue_free()
		m.diorama_3d._mounted_actors.erase("player")
	if is_instance_valid(m.player_ent.get("node")):
		(m.player_ent["node"] as Node).queue_free()
	m.entities.erase(m.player_ent)

	var stats: Dictionary = m.hero_data.get("stats", {})
	var st_str: int = int(stats.get("str", 3))
	var st_dex: int = int(stats.get("dex", 3))
	var st_con: int = int(stats.get("con", 3))
	var st_arc: int = int(stats.get("arc", stats.get("int", 3)))
	var base_hp: int = int(m.hero_profile.get("max_hp", 24 + st_con * 4))
	var base_arm: int = int(m.hero_profile.get("armor", 2))
	var new_p: Dictionary = {
		"id": "player",
		"kind": "PLAYER",
		"name": str(m.hero_data.get("heroName", "Hero")),
		"pos": keep_pos,
		"hp": base_hp,
		"max_hp": base_hp,
		"ward": 0,
		"atk": 4 + st_dex,
		"eva": 3 + st_dex,
		"armor": base_arm,
		"str_bonus": st_str,
		"dex": st_dex,
		"con": st_con,
		"arc": st_arc,
		"light_color": Color("#ffbe6b"),
		"light_energy": 1.95,
		"light_scale": 4.0,
	}
	m.player_ent = m._spawn_entity(new_p)
	m.player_ent["wpos"] = keep_wpos
	if m.realtime != null:
		m.realtime.focus_max = float(m.hero_profile.get("focus_max", 100.0))
		m.realtime.focus_energy = m.realtime.focus_max
		m.realtime.init_entity(m.player_ent, false)
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d._ensure_entity_mounted(m.player_ent)
	m.sfx.play("ui_arm", -6.0, 1.15)
	m._spawn_shockwave(keep_pos, 110.0, Color(1.0, 0.82, 0.34, 0.55), 0.015)
	m._spawn_popup(keep_pos, "HERO: %s" % str(m.player_ent["name"]).to_upper(), Color("#fde047"))
	m._refresh_hud()
	if m.sandbox_ui != null:
		m.sandbox_ui.refresh()

# ------------------------------------------------------------------------------
# Live Physics Telemetry, Timing Feedback & 26 Mastery Drills (16 Hero + 10 Physics)
# ------------------------------------------------------------------------------

func get_total_drill_count() -> int:
	return HeroDrills.HERO_DRILLS.size() + DRILLS.size()

func get_drill_by_id(did: String) -> Dictionary:
	var hd: Dictionary = HeroDrills.get_drill_by_id(did)
	if not hd.is_empty():
		return hd
	for d in DRILLS:
		if str(d["id"]) == did:
			return d
	return {}

func record_timing_feedback(grade: String, delta_ms: int, move_tag: String) -> void:
	if m == null or not m.is_sandbox_mode:
		return
	telemetry["timing_grade"] = grade.to_upper()
	telemetry["timing_delta_ms"] = delta_ms
	telemetry["timing_move"] = move_tag
	if m.sandbox_ui != null:
		m.sandbox_ui.refresh_telemetry()

func retry_drill(drill_id: String) -> void:
	start_drill(drill_id, true, false)

func start_drill(drill_id: String, reset_completion: bool = false, from_demo: bool = false) -> void:
	var d: Dictionary = get_drill_by_id(drill_id)
	if d.is_empty() or m == null:
		return
	if not from_demo and is_demo_active():
		demo.stop(false)
	if reset_completion:
		completed_drills.erase(drill_id)
		telemetry["timing_grade"] = ""
		telemetry["timing_delta_ms"] = 0
		telemetry["timing_move"] = ""
	active_drill_id = drill_id
	_recent_tag_times.clear()
	disarm_brush()

	# Auto-swap hero cleanly if this Hero Mastery Drill belongs to a different hero
	var want_hero: String = str(d.get("hero_id", ""))
	if want_hero != "" and str(m.hero_data.get("id", "")) != want_hero:
		var h_idx: int = get_hero_index_by_id(want_hero)
		if h_idx >= 0:
			swap_hero(h_idx)

	# Apply drill's target AI mode (PASSIVE / COMBAT) before rebuilding bay
	var want_ai: String = str(d.get("ai_mode", ""))
	if want_ai != "":
		ai_mode = want_ai

	# Place all recommended drill spells at the front of the 8-slot bar (preserving other equipped slots)
	var rec_spells: Array = d.get("spells", [])
	if not rec_spells.is_empty():
		var cur_hid: String = str(m.hero_data.get("id", "crag_forge"))
		var new_bar: Array = []
		var seen_ids: Dictionary = {}
		for sid_v in rec_spells:
			var sid: String = str(sid_v)
			var sp_found: Dictionary = AbilitySystem.find_spell_by_id(sid, cur_hid)
			if sp_found.is_empty():
				sp_found = _find_sandbox_spell(sid, cur_hid)
			var resolved_id: String = str(sp_found.get("id", sid))
			if not sp_found.is_empty() and not seen_ids.has(resolved_id):
				new_bar.append(sp_found.duplicate(true))
				seen_ids[resolved_id] = true
		for existing_ab in m.active_spell_bar:
			if new_bar.size() >= 8:
				break
			var eid: String = str((existing_ab as Dictionary).get("id", ""))
			var res_e_sp: Dictionary = AbilitySystem.find_spell_by_id(eid, cur_hid)
			var res_eid: String = str(res_e_sp.get("id", eid))
			if eid != "" and not seen_ids.has(eid) and not seen_ids.has(res_eid):
				new_bar.append((existing_ab as Dictionary).duplicate(true))
				seen_ids[eid] = true
				seen_ids[res_eid] = true
		if not new_bar.is_empty():
			m.active_spell_bar = new_bar
			m.unlocked_spell_ids.clear()
			for ab_u in m.active_spell_bar:
				m.unlocked_spell_ids[str((ab_u as Dictionary).get("id", ""))] = true

	current_bay_id = str(d["bay_id"])
	reset_full_arena(true, true)

	# Apply specialized hero-drill practice formation if specified
	var stag: String = str(d.get("setup_tag", ""))
	if stag != "":
		HeroDrills.apply_drill_setup(m, stag)

	# Ensure a drill-relevant spell is cleanly bound to RMB & resources are topped off
	if m.realtime != null:
		m.realtime.focus_energy = m.realtime.focus_max
		if m.realtime.get("martial_combos") != null:
			m.realtime.martial_combos.reset_state(true)
		var pref_rmb: String = str(d.get("rmb_spell", ""))
		if pref_rmb == "" and not rec_spells.is_empty():
			pref_rmb = str(rec_spells[0])
		if pref_rmb != "":
			var cur_hid_rmb: String = str(m.hero_data.get("id", "crag_forge"))
			var res_rmb_sp: Dictionary = AbilitySystem.find_spell_by_id(pref_rmb, cur_hid_rmb)
			var pref_rmb_id: String = str(res_rmb_sp.get("id", pref_rmb))
			for ab_r in m.active_spell_bar:
				var ab_rid: String = str((ab_r as Dictionary).get("id", ""))
				if ab_rid == pref_rmb or ab_rid == pref_rmb_id:
					m.realtime.rmb_ability = ab_r
					m.realtime.rmb_is_belt = false
					break
		m.realtime.ensure_valid_rmb_binding(true)

	m._spawn_popup(m.player_ent["pos"], "DRILL: %s" % str(d["title"]).to_upper(), Color("#fde047"))
	m._refresh_hud()
	if m.sandbox_ui != null:
		m.sandbox_ui.refresh()

func record_physics_event(tag: String, value: float = 0.0, detail: String = "") -> void:
	if m == null or not m.is_sandbox_mode:
		return
	var norm_tag: String = tag.to_upper().replace("!", "").replace(" ", "_")
	_recent_tag_times[norm_tag] = _time_sec
	telemetry["last_event"] = tag
	if value >= 40.0 and norm_tag in [
		"KICK", "DROP_KICK", "BANK_SHOT", "SLINGSHOT_WHIP", "STASIS_LAUNCH",
		"BATTER_UP", "IRON_RALLY_2", "IRON_RALLY_3", "TUNNEL_BORER",
		"BOLT_RAILGUN", "STASIS_RAILGUN", "BELLOWS_AIRBLAST", "VAULT_KICK", "VAULT_FLANK",
		"FORGE_SHUNT", "CATALYST_PUNT", "SKYHOOK_DUNK", "CRUCIBLE_METEOR"
	]:
		telemetry["last_speed"] = value
	var rec: Array = telemetry.get("recent_events", [])
	var entry: String = "%s%s" % [tag, (" · " + detail) if detail != "" else ""]
	if rec.is_empty() or str(rec[0]) != entry:
		rec.push_front(entry)
		while rec.size() > 4:
			rec.pop_back()
		telemetry["recent_events"] = rec

	# Watching an AI Demo must NOT falsely mark the player's drill [DONE]!
	if is_demo_active():
		if m.sandbox_ui != null:
			m.sandbox_ui.refresh_telemetry()
		return

	# Check completion across BOTH 16 Hero Mastery Drills (matching active hero OR active drill) AND 10 Physics Drills!
	var cur_hero_id: String = str(m.hero_data.get("id", ""))
	var eval_drills: Array[Dictionary] = []
	for hd in HeroDrills.HERO_DRILLS:
		var hid_req: String = str(hd.get("hero_id", ""))
		if hid_req == cur_hero_id or active_drill_id == str(hd["id"]):
			eval_drills.append(hd)
	for pd in DRILLS:
		eval_drills.append(pd)

	for d in eval_drills:
		var did: String = str(d["id"])
		if completed_drills.has(did):
			continue
		var passed: bool = false
		if d.has("req_any"):
			for rt_tag in (d["req_any"] as Array):
				if str(rt_tag).to_upper() == norm_tag:
					passed = true
					break
		elif d.has("req_all"):
			passed = true
			for req_t in (d["req_all"] as Array):
				var ts: float = float(_recent_tag_times.get(str(req_t).to_upper(), -999.0))
				if (_time_sec - ts) > 6.0:
					passed = false
					break
		if passed:
			completed_drills[did] = true
			if m.sfx != null:
				m.sfx.play("challenge_complete", -5.5, 1.08, true)
			m._spawn_shockwave(m.player_ent["pos"], 145.0, Color(1.0, 0.84, 0.28, 0.62), 0.018)
			var prefix: String = "HERO MASTERY" if d.has("hero_id") else "MASTERY DRILL"
			m._spawn_popup(m.player_ent["pos"], "%s: %s!" % [prefix, str(d["title"]).to_upper()], Color("#fde047"))
			if active_drill_id == did:
				active_drill_id = ""
			if m.sandbox_ui != null:
				m.sandbox_ui.refresh()

	if m.sandbox_ui != null:
		m.sandbox_ui.refresh_telemetry()
