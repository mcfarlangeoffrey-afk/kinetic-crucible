extends RefCounted
class_name HeroDrillLibrary

## 16-Drill Hero Mastery Lab (4 Tiers × 4 Asymmetrical Heroes) for The Crucible Proving Grounds
## Provides structured Tier I–IV hero drills, exact input formulas, event-tag completion rules,
## and tailored bay practice formations (zero wall/chasm/player overlap).

const HERO_DRILLS: Array[Dictionary] = [
	# --------------------------------------------------------------------------
	# TORVALD — The Siege Juggernaut ("crag_forge") — 5 Universal Martial Combos
	# --------------------------------------------------------------------------
	{
		"id": "combo_torv_1",
		"is_combo_drill": true,
		"hero_id": "crag_forge",
		"hero_name": "Torvald",
		"tier": 1,
		"title": "Combo I: Forge Shunt & Catalyst Punt",
		"bay_id": "bay_hub",
		"inputs": "LMB -> LMB -> [E]  (or LMB -> RMB -> [E])",
		"goal": "Strike with Earthbreaker Maul (LMB), weave a spell (RMB) or 2nd swing (LMB), and punt with [E]!",
		"spells": ["elem_fire", "elem_air", "h_torv_2"],
		"rmb_spell": "elem_fire",
		"ai_mode": "PASSIVE",
		"req_any": ["CATALYST_PUNT", "FORGE_SHUNT"],
		"setup_tag": "combo_torv_1",
	},
	{
		"id": "combo_torv_2",
		"is_combo_drill": true,
		"hero_id": "crag_forge",
		"hero_name": "Torvald",
		"tier": 2,
		"title": "Combo II: Anvil Drop (Apex Vault)",
		"bay_id": "bay_blast",
		"inputs": "SPACE -> [★ Gold Apex Flash] -> LMB",
		"goal": "Jump with [SPACE], watch Torvald's Portrait flash solar-gold at Jump Apex, and slam [LMB] to plunge & ignite Oil!",
		"spells": ["elem_fire", "h_torv_2", "elem_air"],
		"rmb_spell": "h_torv_2",
		"ai_mode": "PASSIVE",
		"req_any": ["ANVIL_DROP"],
		"setup_tag": "combo_torv_2",
	},
	{
		"id": "combo_torv_3",
		"is_combo_drill": true,
		"hero_id": "crag_forge",
		"hero_name": "Torvald",
		"tier": 2,
		"title": "Combo III: Siege-Breaker",
		"bay_id": "bay_bankshot",
		"inputs": "[E] Kick -> [★ Gold Pause Flash] -> LMB",
		"goal": "Kick ([E]), pause ~0.28s for the Portrait's solar-gold Glint, then cleave [LMB] to shatter frontal Shield Wardens & Cracked Walls!",
		"spells": ["h_torv_2", "elem_air", "h_torv_3"],
		"rmb_spell": "h_torv_2",
		"ai_mode": "PASSIVE",
		"req_any": ["SIEGE_BREAKER"],
		"setup_tag": "combo_torv_3",
	},
	{
		"id": "combo_torv_4",
		"is_combo_drill": true,
		"hero_id": "crag_forge",
		"hero_name": "Torvald",
		"tier": 3,
		"title": "Combo IV: Furnace Cyclone",
		"bay_id": "bay_aqueduct",
		"inputs": "LMB -> LMB -> [★ Gold Pause Flash] -> LMB",
		"goal": "Stand in the Oil pool, land two Maul swings (LMB -> LMB), wait for the Gold Flash, and spin [LMB] to spray & ignite a 3-tile arc!",
		"spells": ["elem_fire", "elem_elec", "h_torv_2"],
		"rmb_spell": "elem_fire",
		"ai_mode": "PASSIVE",
		"req_any": ["FURNACE_CYCLONE"],
		"setup_tag": "combo_torv_4",
	},
	{
		"id": "combo_torv_5",
		"is_combo_drill": true,
		"hero_id": "crag_forge",
		"hero_name": "Torvald",
		"tier": 4,
		"title": "Combo V: Skyhook Cataclysm (3-Way Air)",
		"bay_id": "bay_ravine",
		"inputs": "LMB -> [E] Kick -> SPACE -> [★ Apex] -> LMB | E | RMB",
		"goal": "Maul (LMB) -> Kick ([E]) -> Skyhook Chase (SPACE), then at Apex Flash choose: [LMB] Chasm Dunk, [E] Crucible Meteor, or [RMB] Overcast!",
		"spells": ["elem_elec", "elem_fire", "h_torv_2"],
		"rmb_spell": "elem_elec",
		"ai_mode": "PASSIVE",
		"req_any": ["SKYHOOK_DUNK", "CRUCIBLE_METEOR", "SKYHOOK_OVERCAST"],
		"setup_tag": "combo_torv_5",
	},

	# --------------------------------------------------------------------------
	# NYX — The Veil-Wraith ("night_veil")
	# --------------------------------------------------------------------------
	{
		"id": "hero_nyx_1",
		"hero_id": "night_veil",
		"hero_name": "Nyx",
		"tier": 1,
		"title": "Veil Ambush",
		"bay_id": "bay_hub",
		"inputs": "[F] Smoke Pellet -> LMB",
		"goal": "Cloak with Smoke Pellet ([F]) and execute an unwary target with Twin Dirks (LMB).",
		"spells": ["elem_water", "h_nyx_2", "h_nyx_tether"],
		"rmb_spell": "h_nyx_2",
		"ai_mode": "PASSIVE",
		"req_any": ["VEIL_AMBUSH", "BACKSTAB_KILL"],
		"setup_tag": "",
	},
	{
		"id": "hero_nyx_2",
		"hero_id": "night_veil",
		"hero_name": "Nyx",
		"tier": 2,
		"title": "Phase Flank & Air-Reap",
		"bay_id": "bay_ravine",
		"inputs": "RMB Phase Swap / [E] Kick -> LMB",
		"goal": "Phase Swap (RMB) behind a Shield Warden or knock a target airborne, then execute with Twin Dirks (LMB).",
		"spells": ["elem_water", "h_nyx_2", "h_nyx_tether"],
		"rmb_spell": "h_nyx_2",
		"ai_mode": "PASSIVE",
		"req_any": ["PHASE_SWAP_DROP", "AIR_EXECUTION", "BACKSTAB_KILL"],
		"setup_tag": "",
	},
	{
		"id": "hero_nyx_3",
		"hero_id": "night_veil",
		"hero_name": "Nyx",
		"tier": 3,
		"title": "Tether Guillotine",
		"bay_id": "bay_pendulum",
		"inputs": "RMB Kinetic Tether / Phase Swap + [E] Kick",
		"goal": "Link foes with Kinetic Tether (RMB) and kick ([E]) them, or Phase Swap them under a swinging Chandelier.",
		"spells": ["elem_water", "h_nyx_2", "h_nyx_tether"],
		"rmb_spell": "h_nyx_tether",
		"ai_mode": "PASSIVE",
		"req_any": ["KINETIC_TETHER", "PHASE_SWAP_DROP", "PENDULUM_CRASH"],
		"setup_tag": "",
	},
	{
		"id": "hero_nyx_4",
		"hero_id": "night_veil",
		"hero_name": "Nyx",
		"tier": 4,
		"title": "Phantom Eclipse Veil",
		"bay_id": "bay_blast",
		"inputs": "Parry or Stealth Crit + Shift -> 3-Link Chain",
		"goal": "Trigger Phantom Eclipse (Parry a Marksman bolt or Shift + Stealth Crit), then link 3 silent strikes for Eclipse Veil.",
		"spells": ["elem_water", "h_nyx_2", "h_nyx_tether"],
		"rmb_spell": "h_nyx_2",
		"ai_mode": "COMBAT",
		"req_any": ["PHANTOM_ECLIPSE", "ECLIPSE_VEIL"],
		"setup_tag": "nyx_eclipse",
	},

	# --------------------------------------------------------------------------
	# VESPER — The Crucible Alchemist ("cinder_pact")
	# --------------------------------------------------------------------------
	{
		"id": "hero_vesp_1",
		"hero_id": "cinder_pact",
		"hero_name": "Vesper",
		"tier": 1,
		"title": "Bellows Strike & Spark",
		"bay_id": "bay_blast",
		"inputs": "LMB (Bellows Hit) -> RMB [Spark]",
		"goal": "Crack an Oil Cask with Vesper's heavy Brass Bellows (LMB) and ignite the spill with Spark Snap (RMB), or kick casks ([E]).",
		"spells": ["elem_fire", "h_vesp_boil", "h_vesp_vac"],
		"rmb_spell": "elem_fire",
		"ai_mode": "PASSIVE",
		"req_any": ["CASK_SLASH", "BRACED", "COVERED", "DOMINO"],
		"setup_tag": "",
	},
	{
		"id": "hero_vesp_2",
		"hero_id": "cinder_pact",
		"hero_name": "Vesper",
		"tier": 2,
		"title": "Cask Kick Inferno",
		"bay_id": "bay_blast",
		"inputs": "[E] Kick Oil Cask -> Brazier / RMB Spark",
		"goal": "Kick an Oil Cask ([E]) straight into the Lit Brazier or a pack of foes for a Crucible Blast!",
		"spells": ["elem_fire", "h_vesp_boil", "h_vesp_vac"],
		"rmb_spell": "elem_fire",
		"ai_mode": "PASSIVE",
		"req_any": ["DOMINO", "BRACED", "COVERED", "CASK_SLASH"],
		"setup_tag": "",
	},
	{
		"id": "hero_vesp_3",
		"hero_id": "cinder_pact",
		"hero_name": "Vesper",
		"tier": 3,
		"title": "Alchemical Thermal Shock",
		"bay_id": "bay_aqueduct",
		"inputs": "RMB Spark -> [2] Tidal Surge",
		"goal": "Superheat the Oil-slicked stone pier with Spark Snap (RMB), then quench with Tidal Surge ([2]) for Thermal Shock Fracture!",
		"spells": ["elem_fire", "elem_water", "h_vesp_boil", "h_vesp_vac"],
		"rmb_spell": "elem_fire",
		"ai_mode": "PASSIVE",
		"req_any": ["THERMAL_SHOCK", "ACID_SOFTEN_BREACH"],
		"setup_tag": "vesp_thermal",
	},
	{
		"id": "hero_vesp_4",
		"hero_id": "cinder_pact",
		"hero_name": "Vesper",
		"tier": 4,
		"title": "Vacuum Crucible Collapse",
		"bay_id": "bay_blast",
		"inputs": "Shift -> RMB Vacuum -> Spark / [E] Kick",
		"goal": "Slow time (Shift), yank clustered foes & the Oil Cask together with Vacuum Implosion, then blast them with Spark or [E] Kick!",
		"spells": ["h_vesp_vac", "elem_fire", "h_vesp_boil"],
		"rmb_spell": "h_vesp_vac",
		"ai_mode": "PASSIVE",
		"req_any": ["DOMINO", "BRACED", "COVERED", "CASK_SLASH"],
		"setup_tag": "vesp_sky",
	},

	# --------------------------------------------------------------------------
	# SERAPHINA — The Chronos Architect ("rime_court")
	# --------------------------------------------------------------------------
	{
		"id": "hero_sera_1",
		"hero_id": "rime_court",
		"hero_name": "Seraphina",
		"tier": 1,
		"title": "Prism Conduit Ricochet",
		"bay_id": "bay_hub",
		"inputs": "[F] Pocket Prism -> RMB Arc Conduit",
		"goal": "Bounce Arc Conduit (RMB) off a 90° Arcane Prism ([F]) or Ricochet Ward to refill Deep Chronos Focus!",
		"spells": ["elem_elec", "h_sera_3", "h_sera_ward"],
		"rmb_spell": "elem_elec",
		"ai_mode": "PASSIVE",
		"req_any": ["PRISM_BOUNCE", "STASIS_LAUNCH"],
		"setup_tag": "",
	},
	{
		"id": "hero_sera_2",
		"hero_id": "rime_court",
		"hero_name": "Seraphina",
		"tier": 2,
		"title": "Ricochet Ward Pinball",
		"bay_id": "bay_hub",
		"inputs": "RMB Ricochet Ward -> [E] Kick Boulder",
		"goal": "Place a Ricochet Ward (RMB) on a wall and kick a Boulder ([E]) into it for an accelerated 1.8× Bank-Shot!",
		"spells": ["h_sera_ward", "elem_elec", "h_sera_3"],
		"rmb_spell": "h_sera_ward",
		"ai_mode": "PASSIVE",
		"req_any": ["BANK_SHOT", "DOMINO", "STASIS_LAUNCH"],
		"setup_tag": "",
	},
	{
		"id": "hero_sera_3",
		"hero_id": "rime_court",
		"hero_name": "Seraphina",
		"tier": 3,
		"title": "Chronos Bolt Parry",
		"bay_id": "bay_blast",
		"inputs": "Shift (0.24×) -> LMB Staff Parry",
		"goal": "Hold Shift (0.24× Deep Chronos) to slow a Marksman bolt, then parry it back with Spire Staff (LMB)!",
		"spells": ["elem_elec", "h_sera_3", "h_sera_ward"],
		"rmb_spell": "elem_elec",
		"ai_mode": "COMBAT",
		"req_any": ["BOLT_RAILGUN", "BOLT_STASIS", "PRISM_BOUNCE", "DOMINO"],
		"setup_tag": "",
	},
	{
		"id": "hero_sera_4",
		"hero_id": "rime_court",
		"hero_name": "Seraphina",
		"tier": 4,
		"title": "Deep Chronos Convergence",
		"bay_id": "bay_hub",
		"inputs": "Hold Shift -> [E] Kick & RMB Conduit/Ward",
		"goal": "Use 0.24× Deep Chronos (Shift) to align a 90° Prism Arc Conduit and kick a Boulder ([E]) onto the target simultaneously!",
		"spells": ["elem_elec", "h_sera_3", "h_sera_ward", "h_torv_3"],
		"rmb_spell": "h_sera_ward",
		"ai_mode": "PASSIVE",
		"req_any": ["TEMPORAL_PARADOX", "GRAND_ORRERY", "PRISM_BOUNCE", "DOMINO"],
		"setup_tag": "sera_orrery",
	},
]

static func get_combo_drills(hero_id: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in HERO_DRILLS:
		if bool(d.get("is_combo_drill", false)) and (hero_id == "" or str(d.get("hero_id", "")) == hero_id):
			out.append(d)
	return out

static func get_all_hero_drills() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in HERO_DRILLS:
		out.append(d)
	return out

static func get_drills_for_hero(hero_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in HERO_DRILLS:
		if str(d.get("hero_id", "")) == hero_id:
			out.append(d)
	return out

static func get_drill_by_id(did: String) -> Dictionary:
	for d in HERO_DRILLS:
		if str(d.get("id", "")) == did:
			return d
	return {}

static func tier_stars(tier: int) -> String:
	match tier:
		1:
			return "★"
		2:
			return "★★"
		3:
			return "★★★"
		4:
			return "★★★★ SLOW-MO"
		_:
			return "★"

static func apply_drill_setup(m: Node2D, setup_tag: String) -> void:
	if m == null or setup_tag == "":
		return
	match setup_tag:
		"nyx_eclipse":
			# Bay 4 (Blast/Cover Range, player at 32,7):
			# Extra unwary sentries for pure Stealth-Crit entry & 3-link chains, a reachable lit Brazier for Eclipse Veil snuff,
			# plus an active HOSTILE Marksman on a clean firing lane for Phantom Graze entry!
			_spawn_drill_entity(m, DungeonGen._make_monster("hd_nyx_sentry_1", "Veil Sentry I", "GOBLIN", Vector2i(31, 4), 14, 4, 0), "bay_blast", "UNWARY")
			_spawn_drill_entity(m, DungeonGen._make_brazier("hd_nyx_braz", "Eclipse Brazier", Vector2i(34, 4)), "bay_blast")
			_spawn_drill_entity(m, DungeonGen._make_monster("hd_nyx_sentry_2", "Veil Sentry II", "GOBLIN", Vector2i(37, 4), 14, 4, 0), "bay_blast", "UNWARY")
			_spawn_drill_entity(m, DungeonGen._make_monster("hd_nyx_sentry_3", "Veil Sentry III", "GOBLIN", Vector2i(31, 10), 14, 4, 0), "bay_blast", "UNWARY")
			_spawn_drill_entity(m, DungeonGen._make_monster("hd_nyx_marks", "Eclipse Marksman", "MARKSMAN", Vector2i(40, 6), 18, 5, 0), "bay_blast", "HOSTILE")

		"vesp_thermal":
			# Bay 5 (Aqueduct Basin, player at 30,18):
			# Armored Shield Warden positioned flush against the northern stone pier (33..36,12) over a fresh Oil puddle
			# for immediate Oil+Spark -> Water Thermal Shock or Acid Soften-Breach practice!
			var sw_th: Dictionary = DungeonGen._make_monster("hd_vesp_warden", "Thermal Warden", "SHIELD_WARDEN", Vector2i(34, 13), 34, 5, 3)
			sw_th["shield_dir"] = Vector2i(0, 1)
			_spawn_drill_entity(m, sw_th, "bay_aqueduct", "UNWARY")
			for op in [Vector2i(33, 13), Vector2i(34, 13), Vector2i(35, 13), Vector2i(34, 14)]:
				_paint_drill_surface(m, op, "OIL", 3)

		"vesp_sky":
			# Bay 4 (Blast/Cover Range, player at 32,7):
			# Clustered dummies + extra Oil Cask + frontal-shielded Warden 4 tiles East (prime parabolic flask apex distance!)
			var sw_sky: Dictionary = DungeonGen._make_monster("hd_vesp_sky_w", "Sky-Test Warden", "SHIELD_WARDEN", Vector2i(36, 7), 30, 5, 3)
			sw_sky["shield_dir"] = Vector2i(-1, 0)
			_spawn_drill_entity(m, sw_sky, "bay_blast", "UNWARY")
			_spawn_drill_entity(m, DungeonGen._make_monster("hd_vesp_cl_1", "Cluster Dummy I", "GOBLIN", Vector2i(35, 9), 18, 4, 0), "bay_blast", "UNWARY")
			_spawn_drill_entity(m, DungeonGen._make_oil_cask("hd_vesp_cl_cask", Vector2i(36, 9)), "bay_blast")
			_spawn_drill_entity(m, DungeonGen._make_monster("hd_vesp_cl_2", "Cluster Dummy II", "GOBLIN", Vector2i(37, 9), 18, 4, 0), "bay_blast", "UNWARY")
			_spawn_drill_entity(m, DungeonGen._make_monster("hd_vesp_cl_3", "Cluster Dummy III", "GOBLIN", Vector2i(35, 4), 18, 4, 0), "bay_blast", "UNWARY")

		"sera_orrery":
			# Bay 1 (Central Stasis Plinth, player at 20,14):
			# Textbook 90° intersecting convergence diamond:
			#   - 90° Prism ("SE" '\' mirror) at (22,14) reflects East Lance straight South into Oil Cask (22,16) -> Target (22,18)!
			#   - Orrery Boulder at (19,18) lines up straight East -> Target (22,18)!
			var pr_or: Dictionary = DungeonGen._make_prism("hd_sera_prism", Vector2i(22, 14))
			pr_or["orientation"] = "SE"
			_spawn_drill_entity(m, pr_or, "bay_hub")
			_spawn_drill_entity(m, DungeonGen._make_oil_cask("hd_sera_cask", Vector2i(22, 16)), "bay_hub")
			_spawn_drill_entity(m, DungeonGen._make_boulder("hd_sera_boulder", Vector2i(19, 18)), "bay_hub")
			_spawn_drill_entity(m, DungeonGen._make_monster("hd_sera_target", "Paradox Dummy", "GOBLIN", Vector2i(22, 18), 32, 4, 0), "bay_hub", "UNWARY")

		"combo_torv_1":
			# Bay 1 (Central Hub, player at 20,14): Sturdy Punt Dummy at (21,14) over Oil -> downstream target at (24,14)!
			_paint_drill_surface(m, Vector2i(21, 14), "OIL", 3)
			_paint_drill_surface(m, Vector2i(22, 14), "OIL", 3)
			_spawn_drill_entity(m, DungeonGen._make_monster("cd_torv1_punt", "Catalyst Dummy", "GOBLIN", Vector2i(21, 14), 96, 4, 0), "bay_hub", "UNWARY")
			_spawn_drill_entity(m, DungeonGen._make_monster("cd_torv1_down", "Downstream Dummy", "GOBLIN", Vector2i(24, 14), 24, 4, 0), "bay_hub", "UNWARY")

		"combo_torv_2":
			# Bay 4 (Blast Range, player at 32,7): Conserved Oil landing pool at (33,7) flanked by 2 Goblins!
			_paint_drill_surface(m, Vector2i(33, 7), "OIL", 5)
			_spawn_drill_entity(m, DungeonGen._make_monster("cd_torv2_g1", "Anvil Flanker N", "GOBLIN", Vector2i(33, 6), 24, 4, 0), "bay_blast", "UNWARY")
			_spawn_drill_entity(m, DungeonGen._make_monster("cd_torv2_g2", "Anvil Flanker S", "GOBLIN", Vector2i(33, 8), 24, 4, 0), "bay_blast", "UNWARY")

		"combo_torv_3":
			# Bay 2 (Bank-Shot Alley, player at 4,8): Frontal Shield Warden facing West at (6,8) + Cracked Wall at (14,5)!
			var sw_c3: Dictionary = DungeonGen._make_monster("cd_torv3_warden", "Iron-Shield Warden", "SHIELD_WARDEN", Vector2i(6, 8), 38, 5, 4)
			sw_c3["shield_dir"] = Vector2i(-1, 0)
			_spawn_drill_entity(m, sw_c3, "bay_bankshot", "UNWARY")

		"combo_torv_4":
			# Bay 5 (Aqueduct Basin, player at 30,18): Conserved Oil pool under boots + 3 surrounding dummies!
			_paint_drill_surface(m, Vector2i(30, 18), "OIL", 5)
			_spawn_drill_entity(m, DungeonGen._make_monster("cd_torv4_front", "Cyclone Anchor", "FOUNDRY_BRUTE", Vector2i(31, 18), 52, 5, 1), "bay_aqueduct", "UNWARY")
			_spawn_drill_entity(m, DungeonGen._make_monster("cd_torv4_n", "Swarm Goblin N", "GOBLIN", Vector2i(30, 17), 22, 4, 0), "bay_aqueduct", "UNWARY")
			_spawn_drill_entity(m, DungeonGen._make_monster("cd_torv4_s", "Swarm Goblin S", "GOBLIN", Vector2i(30, 19), 22, 4, 0), "bay_aqueduct", "UNWARY")

		"combo_torv_5":
			# Bay 3 (Ravine Deck, player at 5,17; chasm at 7,20): Heavy Rim Warden at (6,20) ready for Skyhook Dunk/Meteor/Overcast!
			var sw_c5: Dictionary = DungeonGen._make_monster("cd_torv5_warden", "Skyhook Rim Warden", "SHIELD_WARDEN", Vector2i(6, 20), 46, 5, 2)
			sw_c5["shield_dir"] = Vector2i(0, 1)
			_spawn_drill_entity(m, sw_c5, "bay_ravine", "UNWARY")
			_spawn_drill_entity(m, DungeonGen._make_monster("cd_torv5_far", "Far Ravine Pack", "GOBLIN", Vector2i(10, 20), 22, 4, 0), "bay_ravine", "UNWARY")

static func _spawn_drill_entity(m: Node2D, spec: Dictionary, bay_id: String, force_alert: String = "") -> Dictionary:
	var p: Vector2i = spec.get("pos", Vector2i(-1, -1))
	if p.x <= 1 or p.y <= 1 or p.x >= m.map_w - 2 or p.y >= m.map_h - 2:
		return {}
	if m.walls.has(p) or m.chasms.has(p):
		return {}
	if not m.player_ent.is_empty() and m.player_ent.get("pos") == p:
		return {}
	if not m._get_entity_at(p).is_empty():
		return {}
	spec["sandbox_bay"] = bay_id
	spec["sandbox_home_pos"] = p
	spec["sandbox_template"] = spec.duplicate(true)
	var spawned: Dictionary = m._spawn_entity(spec)
	if m.realtime != null:
		m.realtime.init_entity(spawned, true)
	if spawned.get("kind") == "MONSTER":
		if force_alert == "HOSTILE":
			spawned["alert"] = "HOSTILE"
			spawned["ai_state"] = "CHASE"
			m._update_alert_badge(spawned)
		elif force_alert == "UNWARY":
			spawned["alert"] = "UNWARY"
			spawned["ai_state"] = "PATROL"
			spawned["windup_timer"] = 0.0
			spawned["windup_kind"] = ""
			m._update_alert_badge(spawned)
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("_ensure_entity_mounted"):
		m.diorama_3d._ensure_entity_mounted(spawned)
	return spawned

static func _paint_drill_surface(m: Node2D, p: Vector2i, kind: String, vol: int = 3) -> void:
	if p.x <= 1 or p.y <= 1 or p.x >= m.map_w - 2 or p.y >= m.map_h - 2:
		return
	if m.walls.has(p) or m.chasms.has(p):
		return
	m.surfaces[p] = kind
	if kind == "WET" or kind == "OIL" or kind == "ACID":
		m.liquid_volume[p] = vol
	m._set_surface(p, kind)
	m._refresh_surface_neighbors(p)
	m.fluid_sim_tick += 1
