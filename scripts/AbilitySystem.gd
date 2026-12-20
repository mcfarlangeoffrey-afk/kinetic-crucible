extends RefCounted
class_name AbilitySystem

## Core Ability & Asymmetrical 4-Hero Roster System for Kinetic Crucible (v2.3)
## - 4 Radically Asymmetrical Crucible Order Heroes (Torvald, Nyx, Vesper, Seraphina)
##   each rewriting core LMB / RMB / Space / Shift rules + primary combat resource
## - 4 × 3 = 12 Zero-Overlap Pure Force Active Spells (4 Shared Elements + 8 Hero Signatures)
## - 7 First-Class Tactical Belt Tools ([F] Quick-Cast, [C] Cycle, Floor Recharge, [E] Prism Reclaim)

const ProgressionSys = preload("res://scripts/ProgressionSystem.gd")

const CORE_HERO_IDS: Array[String] = ["crag_forge", "night_veil", "cinder_pact", "rime_court"]

static func get_shared_abilities() -> Array:
	return [
		{
			"id": "elem_fire",
			"name": "Spark Snap",
			"element": "FIRE",
			"icon": "🔥",
			"color": Color("#f97316"),
			"cooldown": 1,
			"unlock_level": 1,
			"kinetic_kind": "IGNITE_TILE",
			"rules": "Fire: Ignite Oil, floating Oil-on-Water, Oil Film, Carpets, or Wood Bridges/Doors; detonate Gas/Casks mid-flight; melt Ice into Water; relight Braziers; or snap Chandeliers.",
		},
		{
			"id": "elem_water",
			"name": "Riptide Surge",
			"element": "WATER",
			"icon": "💧",
			"color": Color("#38bdf8"),
			"cooldown": 2,
			"unlock_level": 1,
			"kinetic_kind": "COAT_WET",
			"rules": "Water: Directional hydraulic wave — floods 3×3 downhill Water + Wet Film, sweeps Casks & light foes along aim, quenches Fire/Braziers into Steam & floats Oil.",
		},
		{
			"id": "elem_air",
			"name": "Gale Thrust",
			"element": "AIR",
			"icon": "💨",
			"color": Color("#a7f3d0"),
			"cooldown": 2,
			"unlock_level": 1,
			"kinetic_kind": "PUSH_TARGET",
			"rules": "Air: 360° Directional Wind Cone — blasts foes/props & deflects bolts mid-flight, fans Firestorms, snuffs Braziers, surges Water/Oil over cliffs, herds Gas/Smoke, swings Chandeliers, or blasts Walls/Self to Recoil Leap!",
		},
		{
			"id": "elem_elec",
			"name": "Arc Conduit",
			"element": "ELECTRICITY",
			"icon": "⚡",
			"color": Color("#fde047"),
			"cooldown": 2,
			"unlock_level": 1,
			"kinetic_kind": "BEAM_LIGHTNING",
			"rules": "Electricity: 360° Chain Lightning that bounces off Prisms & Ricochet Wards, arcs through Water/Wet Film/Iron Doors/Anvils/Armored foes, powers Pylons & snaps Chandeliers.",
		},
	]

static func get_all_hero_verb_catalog() -> Array:
	# Canonical 8 Pure-Force Hero Signature Spells (4 × 2 + 4 Shared Elements = 12 Zero-Overlap Active Spells!)
	return [
		_ab("h_torv_2", "Seismic Stomp", "💥", Color("#4ade80"), 2, 1, "RADIAL_PUSH", "360° Shockwave — pops foes/boulders airborne, breaches Cracked Walls, shatters Pillars into live Boulders, cracks Brittle Ice, staggers Wardens & sloshes puddles!"),
		_ab("h_torv_3", "Lodestone Surge", "🧲", Color("#60a5fa"), 2, 1, "MAGNET_PULSE", "Magnetic vortex yanking armored foes, iron-hooped Casks & flying Bolts into one kill-tile — also discharges Anvils & powers Arc Pylons!"),
		_ab("h_nyx_2", "Phase Swap", "⇄", Color("#e879f9"), 2, 1, "PHASE_SWAP", "Shadow-swap positions & momentum with any visible Foe, Burning Cask, or Prop — drop foes under falling Chandeliers!"),
		_ab("h_nyx_tether", "Kinetic Tether", "⛓", Color("#c084fc"), 2, 1, "KINETIC_TETHER", "1-click arcane tether linking the cursor target to the nearest foe/prop within 3 tiles — the next shove, punt, or chasm drop copies full impulse to both!"),
		_ab("h_vesp_boil", "Catalyst Boil", "♨", Color("#fb923c"), 2, 1, "CATALYST_BOIL", "Thermal-pressure surge — superheats armored foes (guard break) & cooks Casks on bare stone; flashes ground Oil→Gas, Water→Scalding Steam, Acid→Corrosive Mist & melts Ice!"),
		_ab("h_vesp_vac", "Vacuum Implosion", "🌀", Color("#bef264"), 2, 1, "VACUUM_IMPLOSION", "Tight inward pressure collapse pulling light/medium foes, Casks, Boulders & drifting Gas/Smoke clouds onto one kill-tile while interrupting windups!"),
		_ab("h_sera_3", "Glacial Runway", "❄", Color("#67e8f9"), 2, 1, "FREEZE_LINE", "360° 5-tile frost rail — flashes Wet/Film into Deep Brittle Ice (+shatter), lays transient Rime Skidways on dry stone & quenches Fire into Steam!"),
		_ab("h_sera_ward", "Ricochet Ward", "◈", Color("#38bdf8"), 2, 1, "RICOCHET_WARD", "1-click repulsor rune on any wall, pillar, or floor (6s) — auto-ricochets Arc Conduit & enemy bolts toward nearby foes, and rebounds slams at 1.8× velocity!"),
	]

static func get_hero_abilities(hero_id: String) -> Array:
	match hero_id:
		"crag_forge": # Torvald — The Siege Juggernaut (Pure Steel Physical Actives)
			return ProgressionSys.get_torvald_active_catalog()
		"night_veil": # Nyx — The Veil-Wraith (Stealth, Verticality & Momentum Theft)
			return [
				_ab("h_nyx_2", "Phase Swap", "⇄", Color("#e879f9"), 2, 1, "PHASE_SWAP", "Shadow-swap positions & momentum with any visible Foe, Burning Cask, or Prop — drop foes under falling Chandeliers!"),
				_ab("h_nyx_tether", "Kinetic Tether", "⛓", Color("#c084fc"), 2, 1, "KINETIC_TETHER", "1-click arcane tether linking target to the nearest foe/prop within 3 tiles — kicking, whipping, or dropping one yanks both with full impulse!"),
			]
		"cinder_pact": # Vesper — The Crucible Alchemist (Chaotic Fluid Chemistry & Demolition)
			return [
				_ab("h_vesp_boil", "Catalyst Boil", "♨", Color("#fb923c"), 2, 1, "CATALYST_BOIL", "Thermal-pressure surge — superheats armored foes & cooks Casks; flashes ground Oil→Explosive Gas, Water→Scalding Steam & Acid→Corrosive Mist!"),
				_ab("h_vesp_vac", "Vacuum Implosion", "🌀", Color("#bef264"), 2, 1, "VACUUM_IMPLOSION", "Tight inward collapse pulling light/medium foes, Casks, Boulders & Gas/Smoke clouds onto one primed kill-tile while interrupting windups!"),
			]
		"rime_court": # Seraphina — The Chronos Architect (Stasis, Optics & Bullet-Time)
			return [
				_ab("h_sera_3", "Glacial Runway", "❄", Color("#67e8f9"), 2, 1, "FREEZE_LINE", "360° 5-tile frost rail — flashes Wet into Deep Brittle Ice (+shatter), creates frictionless railgun skiways & quenches Fire into Steam!"),
				_ab("h_sera_ward", "Ricochet Ward", "◈", Color("#38bdf8"), 2, 1, "RICOCHET_WARD", "1-click repulsor rune on any wall, pillar, or floor (6s) — auto-ricochets Lances, Arc Conduit & enemy bolts into foes, and rebounds slams at 1.8× speed!"),
			]
		_:
			return get_hero_abilities("crag_forge")

static func get_hero_passive(hero_id: String) -> Dictionary:
	match hero_id:
		"crag_forge":
			return {
				"id": "TECTONIC_BILLIARDS",
				"icon": "🪨",
				"name": "Physical Inertia Juggernaut",
				"desc": "Pure Steel Juggernaut (0-100 Inertia · 1.35× Mass): Sprint run-ups, jump drops, ice slides & Timed Parries spike Inertia Bursts that supercharge Charged Heavy, Titan Kick & up to 3 physical actives!",
			}
		"night_veil":
			return {
				"id": "SHADOW_RIME",
				"icon": "🌫",
				"name": "Veil-Wraith Reflexes",
				"desc": "Zero Smoke/Steam vision penalty; 3× crits on Unwary, Smoke-blinded, Flanked, OR Airborne foes; Backstab kills refund Focus & shave cooldowns!",
			}
		"cinder_pact":
			return {
				"id": "PYRO_ALCHEMIST",
				"icon": "🔥",
				"name": "Crucible Alchemist",
				"desc": "Fires burn 2× longer; swings heavy Brass Bellows for melee cleaves & parries while fueling explosive Crucible alchemy spells!",
			}
		"rime_court":
			return {
				"id": "CHRONOS_SAVANT",
				"icon": "⏳",
				"name": "Chronos Prismwright",
				"desc": "180 Deep Focus (0.24× ultra slow-mo); every 2×+ physics chain or 90° Prism bounce refunds Focus & resets spell CDs; Prism bounce kills refill Pocket Prisms!",
			}
		_:
			return get_hero_passive("crag_forge")

static func get_hero_combat_profile(hero_id: String) -> Dictionary:
	# 4 Distinct 60 FPS Combat Profiles — standardized 200 px/s speed, instant LMB weapon melee, Space Jump & [E] Smart Interact + Strength/Run-Up Kick!
	match hero_id:
		"crag_forge": # Torvald — The Siege Juggernaut
			return {
				"id": "crag_forge",
				"move_speed": 200.0, "max_hp": 48, "armor": 4, "base_str": 6,
				"melee_cd": 0.42, "melee_reach": 96.0, "melee_dmg_bonus": 4, "melee_knockback": 270.0,
				"backstab_mult": 1.6, "parry_reach_mult": 1.05,
				"kick_cd": 0.38, "kick_force_mult": 1.24, "kick_power_tier": "TITAN",
				"jump_cd": 0.35,
				"focus_max": 85.0, "focus_drain_rate": 30.0, "focus_time_scale": 0.38, "spell_cd_mult": 1.05,
				"inertia_cap": 100.0, "inertia_mass_mult": 1.35, "active_cap": 3,
				"cleave_color": Color("#fb923c"), "dash_color": Color("#f59e0b"),
				"quirk_id": "EARTHBREAKER", "quirk_name": "Earthbreaker Maul & Pure Steel",
				"quirk_desc": "Pure Steel start: LMB Cleave / Hold Sweet-Spot Heavy · RMB Guard / Timed Parry-Clash · E Titan Kick (STR 6) · Space Jump · 1-3 Direct-Cast physical actives unlocked via Level-Up [U]!",
				"resource_name": "INERTIA", "resource_color": Color("#f59e0b"),
				"lmb_label": "Earthbreaker", "rmb_label": "Guard / Parry", "space_label": "Jump", "q_label": "Lure",
				"lmb_desc": "Tap Earthbreaker Maul for swift cleave, or hold & release (0.42-0.62s sweet-spot glint) for a lunge-step Charged Heavy Poise break",
				"rmb_desc": "Hold RMB to Guard & Brace (50% frontal Amber chip, blocks Inertia gain) or tap for Timed Parry-Clash (0 dmg, +55 Inertia, staggers melee)",
				"space_desc": "Jump straight up (standing) or leap with momentum (moving); clears floor hazards & 1-tile gaps",
				"shift_desc": "Tactical Focus (0.38× time) — narrow window, built for raw inertia",
				"starter_elem_id": "", "starter_belt_id": "",
			}
		"night_veil": # Nyx — The Veil-Wraith
			return {
				"id": "night_veil",
				"move_speed": 200.0, "max_hp": 24, "armor": 0, "base_str": 1,
				"melee_cd": 0.19, "melee_reach": 68.0, "melee_dmg_bonus": 1, "melee_knockback": 120.0,
				"backstab_mult": 3.0, "parry_reach_mult": 1.12,
				"kick_cd": 0.38, "kick_force_mult": 0.90, "kick_power_tier": "AGILE",
				"jump_cd": 0.35,
				"focus_max": 120.0, "focus_drain_rate": 22.0, "focus_time_scale": 0.32, "spell_cd_mult": 0.92,
				"inertia_cap": 70.0, "inertia_mass_mult": 0.90, "active_cap": 8,
				"cleave_color": Color("#c084fc"), "dash_color": Color("#a855f7"),
				"quirk_id": "VEIL_STEP", "quirk_name": "Twin Dirks & Veil Ambush",
				"quirk_desc": "LMB 3× crits on Unwary/Smoke/Flanked/Airborne · [E] Agile Kick (STR 1 — run up at max speed to launch Boulders/Barrels harder!) · Space Momentum Jump!",
				"resource_name": "ECLIPSE", "resource_color": Color("#a855f7"),
				"lmb_label": "Twin Dirks", "rmb_label": "Kick / Act", "space_label": "Jump", "q_label": "Lure",
				"lmb_desc": "Rapid flurry — 3× crits vs Unwary, Smoke-blinded, Flanked, or Airborne foes",
				"rmb_desc": "Smart Interact & Agile Kick (STR 1 · 0.90×) — take a running start into Boulders, Barrels, Braziers & foes for greater launch force, or use Doors/Shrines/Valves",
				"space_desc": "Jump straight up (standing) or leap with momentum (moving); clears floor hazards & 1-tile gaps",
				"shift_desc": "Predator Focus (0.32× time) — Stealth & Air crits chain Phantom Eclipse",
				"starter_elem_id": "elem_water", "starter_belt_id": "belt_smoke_pellet",
			}
		"cinder_pact": # Vesper — The Crucible Alchemist
			return {
				"id": "cinder_pact",
				"move_speed": 200.0, "max_hp": 32, "armor": 2, "base_str": 2,
				"melee_cd": 0.30, "melee_reach": 76.0, "melee_dmg_bonus": 1, "melee_knockback": 155.0,
				"backstab_mult": 1.8, "parry_reach_mult": 1.25,
				"kick_cd": 0.38, "kick_force_mult": 1.00, "kick_power_tier": "STURDY",
				"jump_cd": 0.35,
				"focus_max": 115.0, "focus_drain_rate": 24.0, "focus_time_scale": 0.35, "spell_cd_mult": 0.86,
				"inertia_cap": 80.0, "inertia_mass_mult": 1.05, "active_cap": 8,
				"cleave_color": Color("#f97316"), "dash_color": Color("#fb923c"),
				"quirk_id": "ALCHEMIST_SAPPER", "quirk_name": "Brass Bellows & Pyrotechnics",
				"quirk_desc": "LMB swings heavy Brass Bellows & parries bolts · [E] Sturdy Kick (STR 2 — run up at max speed to punt Boulders/Barrels/Braziers further!) · Space Momentum Jump!",
				"resource_name": "CATALYST", "resource_color": Color("#fb923c"),
				"lmb_label": "Bellows Hit", "rmb_label": "Kick / Act", "space_label": "Jump", "q_label": "Lure",
				"lmb_desc": "Standard melee strike with heavy Brass Bellows — cleaves foes & parries enemy bolts",
				"rmb_desc": "Smart Interact & Sturdy Kick (STR 2 · 1.00×) — run up to Boulders, Barrels, Braziers & foes for greater launch force, or use Doors/Shrines/Valves",
				"space_desc": "Jump straight up (standing) or leap with momentum (moving); clears floor hazards & 1-tile gaps",
				"shift_desc": "Catalyst Focus (0.35× time) — line up volatile gas & oil chain reactions",
				"starter_elem_id": "elem_fire", "starter_belt_id": "belt_fume_canister",
			}
		"rime_court": # Seraphina — The Chronos Architect
			return {
				"id": "rime_court",
				"move_speed": 200.0, "max_hp": 28, "armor": 0, "base_str": 1,
				"melee_cd": 0.28, "melee_reach": 82.0, "melee_dmg_bonus": 0, "melee_knockback": 175.0,
				"backstab_mult": 1.8, "parry_reach_mult": 1.30,
				"kick_cd": 0.38, "kick_force_mult": 0.82, "kick_power_tier": "ARCANE",
				"jump_cd": 0.35,
				"focus_max": 180.0, "focus_drain_rate": 14.0, "focus_time_scale": 0.24, "spell_cd_mult": 0.78,
				"inertia_cap": 65.0, "inertia_mass_mult": 0.85, "active_cap": 8,
				"cleave_color": Color("#7dd3fc"), "dash_color": Color("#38bdf8"),
				"quirk_id": "CHRONOS_ARCHITECT", "quirk_name": "Spire Staff & Deep Chronos",
				"quirk_desc": "LMB strikes & parries with Spire Staff · [E] Kick (STR 1 — run up at max speed or charge Chronos Stasis for heavy launches!) · Space Momentum Jump!",
				"resource_name": "CHRONOS", "resource_color": Color("#38bdf8"),
				"lmb_label": "Staff Strike", "rmb_label": "Kick / Act", "space_label": "Jump", "q_label": "Lure",
				"lmb_desc": "Standard melee strike with Chronos Spire Staff — cleaves foes & parries enemy bolts",
				"rmb_desc": "Smart Interact & Light Kick (STR 1 · 0.82×) — run up at full speed to punt Boulders/Barrels/Braziers harder, or pair with Chronos Stasis & Prisms",
				"space_desc": "Jump straight up (standing) or leap with momentum (moving); clears floor hazards & 1-tile gaps",
				"shift_desc": "Deep Chronos (180 Focus · 0.24× slow-mo) — 2×+ combos & Prism bounces refill Focus",
				"starter_elem_id": "elem_elec", "starter_belt_id": "belt_pocket_prism",
			}
		_:
			return get_hero_combat_profile("crag_forge")

static func get_starting_spell_bar(hero_id: String) -> Array:
	if hero_id == "crag_forge":
		return []
	# Floor-1 Lean Identity Loadout: 1 Primary Signature Element + 2 Trademark Hero Verbs (3 spells total!)
	var prof: Dictionary = get_hero_combat_profile(hero_id)
	var elem_id: String = str(prof.get("starter_elem_id", "elem_air"))
	var out: Array = []
	for sh in get_shared_abilities():
		if str(sh.get("id", "")) == elem_id:
			out.append(sh.duplicate(true))
			break
	var habs: Array = get_hero_abilities(hero_id)
	for i in range(mini(2, habs.size())):
		out.append((habs[i] as Dictionary).duplicate(true))
	return out

static func get_hero_starter_belt(hero_id: String) -> Array:
	if hero_id == "crag_forge":
		return []
	var prof: Dictionary = get_hero_combat_profile(hero_id)
	var bid: String = str(prof.get("starter_belt_id", "belt_oil_flask"))
	for bi in get_starter_belt():
		if str(bi.get("id", "")) == bid:
			return [(bi as Dictionary).duplicate(true)]
	return [(get_starter_belt()[0] as Dictionary).duplicate(true)]

static func find_spell_by_id(spell_id: String, hero_id: String) -> Dictionary:
	for sh in get_shared_abilities():
		if str(sh.get("id", "")) == spell_id:
			return (sh as Dictionary).duplicate(true)
	for ha in get_hero_abilities(hero_id):
		if str(ha.get("id", "")) == spell_id:
			return (ha as Dictionary).duplicate(true)
	for ta in ProgressionSys.get_torvald_active_catalog():
		if str((ta as Dictionary).get("id", "")) == spell_id:
			return (ta as Dictionary).duplicate(true)
	# Legacy & retired spell-ID aliases checked before old catalog so Torvald IDs resolve cleanly!
	var legacy_map := {
		"h_kael_1": "h_sera_ward",
		"h_kael_2": "h_nyx_tether",
		"h_kael_3": "h_vesp_boil",
		"h_kael_4": "h_nyx_2",
		"h_casp_1": "h_sera_3",
		"h_lyra_2": "h_torv_chain",
		"h_orri_1": "h_vesp_boil",
		"h_bram_1": "h_torv_chain",
		"h_mire_1": "h_nyx_tether",
		"h_torv_1": "h_torv_stomp",
		"h_torv_2": "h_torv_stomp",
		"h_torv_3": "h_torv_chain",
		"h_torv_4": "h_torv_chain",
		"h_nyx_1": "h_nyx_tether",
		"h_nyx_3": "h_sera_3",
		"h_nyx_4": "h_nyx_2",
		"h_vesp_1": "h_vesp_boil",
		"h_vesp_2": "h_vesp_vac",
		"h_vesp_3": "h_vesp_boil",
		"h_vesp_4": "h_nyx_2",
		"h_sera_1": "h_sera_ward",
		"h_sera_2": "h_sera_ward",
		"h_sera_4": "h_torv_chain",
	}
	if legacy_map.has(spell_id):
		return find_spell_by_id(str(legacy_map[spell_id]), hero_id)
	for vc in get_all_hero_verb_catalog():
		if str(vc.get("id", "")) == spell_id:
			return (vc as Dictionary).duplicate(true)
	for hid_all in CORE_HERO_IDS:
		for ha2 in get_hero_abilities(hid_all):
			if str(ha2.get("id", "")) == spell_id:
				return (ha2 as Dictionary).duplicate(true)
	return {}

static func roll_spell_draft_choices(hero_id: String, unlocked_ids: Dictionary, rng: RandomNumberGenerator, count: int = 3) -> Array:
	if hero_id == "crag_forge":
		var torv_cat: Array = ProgressionSys.get_torvald_active_catalog()
		var torv_ids: Dictionary = {}
		for ta in torv_cat:
			torv_ids[str((ta as Dictionary).get("id", ""))] = true
		var owned_torv: Dictionary = {}
		for uid_v in unlocked_ids.keys():
			var uid: String = str(uid_v)
			if torv_ids.has(uid):
				owned_torv[uid] = true
			else:
				var resolved: Dictionary = find_spell_by_id(uid, "crag_forge")
				var rid: String = str(resolved.get("id", ""))
				if torv_ids.has(rid):
					owned_torv[rid] = true
		if owned_torv.size() >= ProgressionSys.TORVALD_ACTIVE_CAP:
			return []
		var phys_pool: Array = []
		for ta2 in torv_cat:
			var tdict: Dictionary = ta2 as Dictionary
			var tid: String = str(tdict.get("id", ""))
			if not owned_torv.has(tid):
				var c_t: Dictionary = tdict.duplicate(true)
				c_t["draft_tag"] = "★ PHYSICAL ACTIVE"
				phys_pool.append(c_t)
		if phys_pool.is_empty():
			return []
		_shuffle_arr(phys_pool, rng)
		var take: int = mini(maxi(0, count), phys_pool.size())
		var tout: Array = []
		for ti in range(take):
			tout.append(phys_pool[ti])
		return tout

	# Guarantees Hero Signature unlocks + missing Elemental Fundamentals first, then cross-class 13-verb tomes!
	var owned_kinds: Dictionary = {}
	for uid_v in unlocked_ids.keys():
		var sp_own: Dictionary = find_spell_by_id(str(uid_v), hero_id)
		if not sp_own.is_empty():
			owned_kinds[str(sp_own.get("kinetic_kind", ""))] = true

	var hero_pool: Array = []
	for ha in get_hero_abilities(hero_id):
		var ha_id: String = str(ha.get("id", ""))
		var ha_k: String = str(ha.get("kinetic_kind", ""))
		if not unlocked_ids.has(ha_id) and not owned_kinds.has(ha_k):
			var c_h: Dictionary = (ha as Dictionary).duplicate(true)
			c_h["draft_tag"] = "★ HERO SIGNATURE"
			hero_pool.append(c_h)

	var elem_pool: Array = []
	for sh in get_shared_abilities():
		var sh_id: String = str(sh.get("id", ""))
		var sh_k: String = str(sh.get("kinetic_kind", ""))
		if not unlocked_ids.has(sh_id) and not owned_kinds.has(sh_k):
			var c_e: Dictionary = (sh as Dictionary).duplicate(true)
			c_e["draft_tag"] = "✦ ELEMENTAL FUNDAMENTAL"
			elem_pool.append(c_e)

	var wild_pool: Array = []
	var seen_wk: Dictionary = owned_kinds.duplicate()
	for hp_i in hero_pool:
		seen_wk[str(hp_i.get("kinetic_kind", ""))] = true
	for ep_i in elem_pool:
		seen_wk[str(ep_i.get("kinetic_kind", ""))] = true
	for wa in get_all_hero_verb_catalog():
		var wk: String = str(wa.get("kinetic_kind", ""))
		if not seen_wk.has(wk):
			seen_wk[wk] = true
			var c_w: Dictionary = (wa as Dictionary).duplicate(true)
			c_w["draft_tag"] = "📜 ARCANE TOME"
			wild_pool.append(c_w)

	_shuffle_arr(hero_pool, rng)
	_shuffle_arr(elem_pool, rng)
	_shuffle_arr(wild_pool, rng)

	var out: Array = []
	if not hero_pool.is_empty() and out.size() < count:
		out.append(hero_pool.pop_front())
	if not elem_pool.is_empty() and out.size() < count:
		out.append(elem_pool.pop_front())
	if not wild_pool.is_empty() and out.size() < count:
		out.append(wild_pool.pop_front())
	var remainder: Array = []
	remainder.append_array(hero_pool)
	remainder.append_array(elem_pool)
	remainder.append_array(wild_pool)
	_shuffle_arr(remainder, rng)
	while out.size() < count and not remainder.is_empty():
		out.append(remainder.pop_front())
	return out

static func _shuffle_arr(arr: Array, rng: RandomNumberGenerator) -> void:
	if rng == null:
		return
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

static func get_starter_belt() -> Array:
	return [
		{
			"id": "belt_siege_stone",
			"name": "Siege Stone",
			"icon": "🪨",
			"color": Color("#a8a29e"),
			"kinetic_kind": "CONJURE_BOULDER",
			"charges": 2,
			"max_charges": 2,
			"rules": "Belt Tool [F]: Drop a heavy rolling 3D Boulder — topples Pillars, snaps Bridges, blocks Lasers, or baseball-bat with Torvald! Recharges each floor.",
		},
		{
			"id": "belt_smoke_pellet",
			"name": "Smoke Pellet",
			"icon": "🌫",
			"color": Color("#94a3b8"),
			"kinetic_kind": "SMOKE_VEIL",
			"charges": 2,
			"max_charges": 2,
			"rules": "Belt Tool [F]: Silent 3×3 Stealth Smoke veil (0 noise!) that breaks Enemy Vision Cones & enables 3× Backstabs! Recharges each floor.",
		},
		{
			"id": "belt_fume_canister",
			"name": "Fume Canister",
			"icon": "☣",
			"color": Color("#bef264"),
			"kinetic_kind": "EXPLOSIVE_GAS_VENT",
			"charges": 2,
			"max_charges": 2,
			"rules": "Belt Tool [F]: Vent a drifting 3×3 Explosive Gas cloud — herd with Bellows/Gale or Vacuum Implosion, then spark a Vacuum Blast! Recharges each floor.",
		},
		{
			"id": "belt_pocket_prism",
			"name": "Pocket Prism",
			"icon": "◇",
			"color": Color("#38bdf8"),
			"kinetic_kind": "CONJURE_PRISM",
			"charges": 2,
			"max_charges": 2,
			"recoverable": true,
			"rules": "Belt Deployable [F]: Place an angled 90° Arcane Prism to bounce Arc Conduit & Bolts! Press [E] or walk over while intact to reclaim.",
		},
		{
			"id": "belt_oil_flask",
			"name": "Oil Flask",
			"icon": "🛢",
			"color": Color("#a855f7"),
			"kinetic_kind": "COAT_OIL",
			"charges": 2,
			"max_charges": 2,
			"rules": "Belt Tool [F]: Splash downhill Volatile Oil that floats & ignites right on top of Water! Recharges each floor.",
		},
		{
			"id": "belt_acid_vial",
			"name": "Vitriol Vial",
			"icon": "🧪",
			"color": Color("#84cc16"),
			"kinetic_kind": "COAT_ACID",
			"charges": 2,
			"max_charges": 2,
			"rules": "Belt Tool [F]: Splash downhill Acid to melt heavy Armor & silently dissolve Wood Bridges/Doors! Recharges each floor.",
		},
		{
			"id": "belt_blackout_dust",
			"name": "Blackout Pellet",
			"icon": "🌑",
			"color": Color("#a855f7"),
			"kinetic_kind": "SNUFF_ECLIPSE",
			"charges": 2,
			"max_charges": 2,
			"rules": "Belt Tool [F]: Silently snuff Braziers & Fires within 3 tiles into Steam/Smoke — panics patrols when lights go out! Recharges each floor.",
		},
	]

static func _ab(id: String, nm: String, icon: String, col: Color, cd: int, ulvl: int, kind: String, rules: String) -> Dictionary:
	return {
		"id": id,
		"name": nm,
		"icon": icon,
		"color": col,
		"cooldown": cd,
		"unlock_level": ulvl,
		"kinetic_kind": kind,
		"rules": rules,
	}
