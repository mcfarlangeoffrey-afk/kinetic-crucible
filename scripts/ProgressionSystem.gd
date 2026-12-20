extends RefCounted
class_name ProgressionSystem

## XP curve, Torvald physical active catalog, branching morphs,
## martial combo unlocks, and level-up draft logic (gameplay_v1).

const XP_THRESHOLDS: Array[int] = [0, 45, 110, 195, 300, 430, 580, 755, 955]
const TORVALD_ACTIVE_CAP: int = 3


static func get_xp_for_level(lvl: int) -> int:
	if lvl <= 1:
		return 0
	if lvl <= XP_THRESHOLDS.size():
		return XP_THRESHOLDS[lvl - 1]
	var total: int = XP_THRESHOLDS[XP_THRESHOLDS.size() - 1]
	for lv in range(XP_THRESHOLDS.size() + 1, lvl + 1):
		total += 225 + 35 * (lv - 10)
	return total


static func get_level_for_xp(xp: int) -> int:
	var safe_xp: int = maxi(0, xp)
	var lvl: int = 1
	while get_xp_for_level(lvl + 1) <= safe_xp:
		lvl += 1
		if lvl >= 99:
			break
	return lvl


static func apply_level_up_stats(player_ent: Dictionary, hero_id: String, new_level: int) -> Dictionary:
	var hp_gain: int = 3
	var str_gain: int = 0
	var inertia_gain: int = 0
	if hero_id == "crag_forge":
		hp_gain = 5
		str_gain = 1 if (new_level >= 2 and new_level % 2 == 0) else 0
		inertia_gain = 5 if (new_level >= 3 and new_level % 2 == 1) else 0
		player_ent["max_hp"] = int(player_ent.get("max_hp", 48)) + hp_gain
		player_ent["hp"] = mini(int(player_ent["max_hp"]), int(player_ent.get("hp", player_ent["max_hp"])) + hp_gain)
		player_ent["str_bonus"] = int(player_ent.get("str_bonus", 0)) + str_gain
		player_ent["inertia_cap_bonus"] = int(player_ent.get("inertia_cap_bonus", 0)) + inertia_gain
		var parts := PackedStringArray(["+%d Max HP" % hp_gain])
		if str_gain > 0:
			parts.append("+%d STR" % str_gain)
		if inertia_gain > 0:
			parts.append("+%d Inertia Cap" % inertia_gain)
		return {
			"summary": ", ".join(parts),
			"hp_gain": hp_gain,
			"str_gain": str_gain,
			"inertia_gain": inertia_gain,
		}
	player_ent["max_hp"] = int(player_ent.get("max_hp", 28)) + hp_gain
	player_ent["hp"] = mini(int(player_ent["max_hp"]), int(player_ent.get("hp", player_ent["max_hp"])) + hp_gain)
	return {
		"summary": "+%d Max HP" % hp_gain,
		"hp_gain": hp_gain,
		"str_gain": 0,
		"inertia_gain": 0,
	}


static func get_torvald_active_catalog() -> Array:
	return [
		{
			"id": "h_torv_stomp",
			"name": "Seismic Stomp",
			"icon": "💥",
			"color": Color("#4ade80"),
			"cooldown_sec": 3.0,
			"cooldown": 2,
			"unlock_level": 1,
			"kinetic_kind": "RADIAL_PUSH",
			"rules": "360° physical shockwave — pops foes airborne, breaches Cracked Walls, topples Pillars & cracks Brittle plates with heavy Poise damage.",
			"morphs": [
				{
					"id": "stomp_shatter",
					"name": "Shatter-Quake",
					"icon": "💥",
					"color": Color("#4ade80"),
					"desc": "+40% radius, shatters Brittle/Armored shields & cracks 3×3 floor plates.",
				},
				{
					"id": "stomp_aftershock",
					"name": "Aftershock Ring",
					"icon": "◎",
					"color": Color("#86efac"),
					"desc": "Delayed 0.65s second tremor pulls staggered foes inward & double Poise hit.",
				},
			],
		},
		{
			"id": "h_torv_chain",
			"name": "Iron Chain-Yank",
			"icon": "⛓",
			"color": Color("#60a5fa"),
			"cooldown_sec": 3.2,
			"cooldown": 2,
			"unlock_level": 1,
			"kinetic_kind": "CHAIN_YANK",
			"rules": "Heavy iron hook-chain along aim — reels foe, cask, or boulder into Maul range & breaks Guard.",
			"morphs": [
				{
					"id": "chain_shackle",
					"name": "Twin-Shackle",
					"icon": "⛓",
					"color": Color("#60a5fa"),
					"desc": "Links & yanks 2 nearby targets toward each other for chain slam + XP.",
				},
				{
					"id": "chain_anchor",
					"name": "Anchor-Reel",
					"icon": "⚓",
					"color": Color("#93c5fd"),
					"desc": "Heavy pull staggers armored foes on arrival; hitting wall/pillar vaults Torvald forward.",
				},
			],
		},
		{
			"id": "h_torv_ram",
			"name": "Bull-Charge Ram",
			"icon": "🐂",
			"color": Color("#fb923c"),
			"cooldown_sec": 3.6,
			"cooldown": 2,
			"unlock_level": 1,
			"kinetic_kind": "BULL_CHARGE_RAM",
			"rules": "Controlled armored shoulder rush with Unflinching Poise — pins & wall-slams foes along path, snaps doors & barricades.",
			"morphs": [
				{
					"id": "ram_battering",
					"name": "Battering Ram",
					"icon": "🐂",
					"color": Color("#fb923c"),
					"desc": "Massive knockback + breaches Cracked Walls & topples Pillars on contact.",
				},
				{
					"id": "ram_cleave",
					"name": "Juggernaut Cleave",
					"icon": "⚔",
					"color": Color("#fdba74"),
					"desc": "Wide side-sweep drags multiple foes into a pile & primes next Maul swing.",
				},
			],
		},
		{
			"id": "h_torv_warcry",
			"name": "Siege Warcry",
			"icon": "📯",
			"color": Color("#fbbf24"),
			"cooldown_sec": 4.5,
			"cooldown": 3,
			"unlock_level": 1,
			"kinetic_kind": "SIEGE_WARCRY",
			"rules": "Primal forge-bellow shock cone — interrupts windups, taunts foes, grants short Ward & Inertia spark.",
			"morphs": [
				{
					"id": "warcry_brace",
					"name": "Taunt & Brace",
					"icon": "🛡",
					"color": Color("#fbbf24"),
					"desc": "+8 Ward, +40ms Parry window for 4.0s & draws aggro.",
				},
				{
					"id": "warcry_bellow",
					"name": "Concussive Bellow",
					"icon": "📯",
					"color": Color("#fde047"),
					"desc": "Longer shock cone pushes foes back, deals heavy Poise dmg & rattles Chandeliers.",
				},
			],
		},
	]


static func get_torvald_combo_catalog() -> Array:
	return [
		{
			"id": "COMBO_FORGE_SHUNT",
			"name": "Forge Shunt",
			"inputs": "LMB → LMB → E",
			"icon": "🔨",
			"color": Color("#fbbf24"),
			"desc": "Two Maul cleaves into a high-inertia Titan Kick punt that launches foes & props across the floor.",
		},
		{
			"id": "COMBO_ANVIL_DROP",
			"name": "Anvil Drop",
			"inputs": "Space → [Apex] → LMB",
			"icon": "⬇",
			"color": Color("#f59e0b"),
			"desc": "Strike at the jump apex glint for a plunging crater slam that spikes Poise damage & scatters nearby foes.",
		},
		{
			"id": "COMBO_SIEGE_BREAKER",
			"name": "Siege Breaker",
			"inputs": "E → [Pause] → LMB",
			"icon": "💥",
			"color": Color("#fb923c"),
			"desc": "Titan Kick into the pause glint, then an overhead Maul finisher that cracks shields & sends foes flying.",
		},
		{
			"id": "COMBO_FURNACE_CYCLONE",
			"name": "Furnace Cyclone",
			"inputs": "LMB → LMB → [Pause] → LMB",
			"icon": "🌀",
			"color": Color("#f97316"),
			"desc": "Double cleave into the pause glint unleashing a full 360° iron whirlwind with wide knockback.",
		},
		{
			"id": "COMBO_SKYHOOK_CATACLYSM",
			"name": "Skyhook Cataclysm",
			"inputs": "LMB → E → Space → [Apex] → LMB | E | RMB",
			"icon": "⚡",
			"color": Color("#fef08a"),
			"desc": "Launch, pursue airborne, then cash in at the apex glint with an inertia-fueled meteor finisher.",
		},
	]


static func get_morph_info(ability_id: String, morph_id: String) -> Dictionary:
	for ab_v in get_torvald_active_catalog():
		var ab: Dictionary = ab_v as Dictionary
		if str(ab.get("id", "")) != ability_id:
			continue
		var morphs_v: Variant = ab.get("morphs", [])
		if morphs_v is Array:
			for mo_v in (morphs_v as Array):
				if mo_v is Dictionary:
					var mo: Dictionary = mo_v as Dictionary
					if str(mo.get("id", "")) == morph_id:
						var out: Dictionary = mo.duplicate(true)
						out["parent_id"] = ability_id
						return out
	return {}


static func roll_level_up_draft(hero_id: String, state: Dictionary, rng: RandomNumberGenerator, count: int = 3) -> Array:
	if count <= 0:
		return []
	var bar_v: Variant = state.get("active_spell_bar", [])
	var active_spell_bar: Array = bar_v as Array if bar_v is Array else []
	var unlocked_ids_v: Variant = state.get("unlocked_spell_ids", {})
	var unlocked_spell_ids: Dictionary = unlocked_ids_v as Dictionary if unlocked_ids_v is Dictionary else {}
	var unlocked_combos_v: Variant = state.get("unlocked_combos", {})
	var unlocked_combos: Dictionary = unlocked_combos_v as Dictionary if unlocked_combos_v is Dictionary else {}
	var morphs_v: Variant = state.get("ability_morphs", {})
	var ability_morphs: Dictionary = morphs_v as Dictionary if morphs_v is Dictionary else {}
	var belt_v: Variant = state.get("belt_items", [])
	var belt_items: Array = belt_v as Array if belt_v is Array else []

	var owned_belt_ids: Dictionary = {}
	for bi_v in belt_items:
		if bi_v is Dictionary:
			owned_belt_ids[str((bi_v as Dictionary).get("id", ""))] = true
		elif bi_v is String:
			owned_belt_ids[str(bi_v)] = true

	var belt_pool: Array = []
	if not owned_belt_ids.has("belt_siege_stone"):
		belt_pool.append({
			"kind": "BELT",
			"id": "belt_siege_stone",
			"parent_id": "",
			"name": "Siege Stone",
			"icon": "🪨",
			"color": Color("#94a3b8"),
			"tag": "FIELD GEAR",
			"desc": "Adds Siege Stone (2 charges): drop a heavy rolling 3D Boulder to topple Pillars & batter foes.",
			"payload": {"belt_id": "belt_siege_stone", "charges": 2},
		})
	if not owned_belt_ids.has("belt_oil_flask"):
		belt_pool.append({
			"kind": "BELT",
			"id": "belt_oil_flask",
			"parent_id": "",
			"name": "Oil Flask",
			"icon": "🛢",
			"color": Color("#94a3b8"),
			"tag": "FIELD GEAR",
			"desc": "Adds Oil Flask (2 charges): splash downhill oil to slick footing or ignite environmental hazards.",
			"payload": {"belt_id": "belt_oil_flask", "charges": 2},
		})

	var mastery_pool: Array = [
		{
			"kind": "MASTERY",
			"id": "mastery_iron_conditioning",
			"parent_id": "",
			"name": "Iron Conditioning",
			"icon": "🛡",
			"color": Color("#94a3b8"),
			"tag": "MASTERY",
			"desc": "Permanently gain +6 Max HP (heals +6) and +1 Armor.",
			"payload": {"hp_gain": 6, "armor_gain": 1},
		},
		{
			"kind": "MASTERY",
			"id": "mastery_titan_grip",
			"parent_id": "",
			"name": "Titan Grip",
			"icon": "💪",
			"color": Color("#cbd5e1"),
			"tag": "MASTERY",
			"desc": "Permanently gain +1 STR Bonus and +10 Inertia Cap.",
			"payload": {"str_gain": 1, "inertia_gain": 10},
		},
	]

	var active_pool: Array = []
	var combo_pool: Array = []
	var morph_primary: Array = []
	var morph_overflow: Array = []

	if hero_id == "crag_forge":
		var owned_bar_ids: Dictionary = {}
		for entry_v in active_spell_bar:
			if entry_v is Dictionary:
				var eid: String = str((entry_v as Dictionary).get("id", ""))
				if not eid.is_empty():
					owned_bar_ids[eid] = true
			elif entry_v is String and not str(entry_v).is_empty():
				owned_bar_ids[str(entry_v)] = true

		var catalog: Array = get_torvald_active_catalog()
		if active_spell_bar.size() < TORVALD_ACTIVE_CAP:
			for ab_v in catalog:
				var ab: Dictionary = ab_v as Dictionary
				var aid: String = str(ab.get("id", ""))
				if not unlocked_spell_ids.has(aid) and not owned_bar_ids.has(aid):
					active_pool.append({
						"kind": "ACTIVE",
						"id": aid,
						"parent_id": "",
						"name": str(ab.get("name", "")),
						"icon": str(ab.get("icon", "⚔")),
						"color": ab.get("color", Color("#fbbf24")),
						"tag": "ACTIVE",
						"desc": str(ab.get("rules", "")),
						"payload": ab.duplicate(true),
					})

		for cb_v in get_torvald_combo_catalog():
			var cb: Dictionary = cb_v as Dictionary
			var cid: String = str(cb.get("id", ""))
			if not unlocked_combos.has(cid):
				combo_pool.append({
					"kind": "COMBO",
					"id": cid,
					"parent_id": "",
					"name": str(cb.get("name", "")),
					"icon": str(cb.get("icon", "🔨")),
					"color": cb.get("color", Color("#f59e0b")),
					"tag": "COMBO · %s" % str(cb.get("inputs", "")),
					"desc": str(cb.get("desc", "")),
					"payload": cb.duplicate(true),
				})

		for ab2_v in catalog:
			var ab2: Dictionary = ab2_v as Dictionary
			var pid: String = str(ab2.get("id", ""))
			if not owned_bar_ids.has(pid) or ability_morphs.has(pid):
				continue
			var morphs_arr_v: Variant = ab2.get("morphs", [])
			if not (morphs_arr_v is Array):
				continue
			var mo_cards: Array = []
			for mo_v in (morphs_arr_v as Array):
				if not (mo_v is Dictionary):
					continue
				var mo: Dictionary = mo_v as Dictionary
				var mid: String = str(mo.get("id", ""))
				mo_cards.append({
					"kind": "MORPH",
					"id": mid,
					"parent_id": pid,
					"name": str(mo.get("name", "")),
					"icon": str(mo.get("icon", "◆")),
					"color": mo.get("color", Color("#fb923c")),
					"tag": "MORPH · %s" % str(ab2.get("name", "")),
					"desc": str(mo.get("desc", "")),
					"payload": {
						"parent_id": pid,
						"morph_id": mid,
						"morph": mo.duplicate(true),
					},
				})
			_shuffle_arr(mo_cards, rng)
			if not mo_cards.is_empty():
				morph_primary.append(mo_cards[0])
			for oi in range(1, mo_cards.size()):
				morph_overflow.append(mo_cards[oi])

	_shuffle_arr(active_pool, rng)
	_shuffle_arr(combo_pool, rng)
	_shuffle_arr(morph_primary, rng)
	_shuffle_arr(morph_overflow, rng)
	_shuffle_arr(belt_pool, rng)
	_shuffle_arr(mastery_pool, rng)

	var out: Array = []
	var seen_ids: Dictionary = {}

	if not active_pool.is_empty() and out.size() < count:
		var c_a: Dictionary = active_pool.pop_front()
		seen_ids[str(c_a["id"])] = true
		out.append(c_a)
	if not combo_pool.is_empty() and out.size() < count:
		var c_c: Dictionary = combo_pool.pop_front()
		seen_ids[str(c_c["id"])] = true
		out.append(c_c)
	if not morph_primary.is_empty() and out.size() < count:
		var c_m: Dictionary = morph_primary.pop_front()
		seen_ids[str(c_m["id"])] = true
		out.append(c_m)

	var main_rem: Array = []
	main_rem.append_array(active_pool)
	main_rem.append_array(combo_pool)
	main_rem.append_array(morph_primary)
	_shuffle_arr(main_rem, rng)
	_append_unique_cards(out, seen_ids, main_rem, count)
	_append_unique_cards(out, seen_ids, belt_pool, count)
	_append_unique_cards(out, seen_ids, mastery_pool, count)
	_append_unique_cards(out, seen_ids, morph_overflow, count)
	return out


static func apply_draft_choice(m: Node, choice: Dictionary) -> bool:
	if m == null or choice.is_empty():
		return false
	var kind: String = str(choice.get("kind", ""))
	var cid: String = str(choice.get("id", ""))
	match kind:
		"ACTIVE":
			var hd_v: Variant = m.get("hero_data")
			var hid: String = ""
			if hd_v is Dictionary:
				hid = str((hd_v as Dictionary).get("id", ""))
			if hid.is_empty():
				var shid_v: Variant = m.get("selected_hero_id")
				if shid_v != null:
					hid = str(shid_v)
			var bar_v: Variant = m.get("active_spell_bar")
			if hid == "crag_forge" and bar_v is Array and (bar_v as Array).size() >= TORVALD_ACTIVE_CAP:
				return false
			if not m.has_method("unlock_spell"):
				return false
			var payload_v: Variant = choice.get("payload", {})
			if not (payload_v is Dictionary) or (payload_v as Dictionary).is_empty():
				return false
			return bool(m.call("unlock_spell", (payload_v as Dictionary).duplicate(true)))
		"COMBO":
			if cid.is_empty():
				return false
			var uc_v: Variant = m.get("unlocked_combos")
			var uc: Dictionary = uc_v as Dictionary if uc_v is Dictionary else {}
			uc[cid] = true
			m.set("unlocked_combos", uc)
			return true
		"MORPH":
			var pid: String = str(choice.get("parent_id", ""))
			if pid.is_empty() or cid.is_empty():
				return false
			var am_v: Variant = m.get("ability_morphs")
			var am: Dictionary = am_v as Dictionary if am_v is Dictionary else {}
			am[pid] = cid
			m.set("ability_morphs", am)
			return true
		"BELT":
			if cid.is_empty() or not m.has_method("grant_or_refill_belt_item"):
				return false
			return bool(m.call("grant_or_refill_belt_item", cid, 2, false))
		"MASTERY":
			var pe_v: Variant = m.get("player_ent")
			if not (pe_v is Dictionary):
				return false
			var pe: Dictionary = pe_v as Dictionary
			if cid == "mastery_iron_conditioning":
				pe["max_hp"] = int(pe.get("max_hp", 48)) + 6
				pe["hp"] = mini(int(pe["max_hp"]), int(pe.get("hp", pe["max_hp"])) + 6)
				pe["armor"] = int(pe.get("armor", 0)) + 1
				return true
			if cid == "mastery_titan_grip":
				pe["str_bonus"] = int(pe.get("str_bonus", 0)) + 1
				pe["inertia_cap_bonus"] = int(pe.get("inertia_cap_bonus", 0)) + 10
				return true
			var mpl_v: Variant = choice.get("payload", {})
			if mpl_v is Dictionary:
				var mpl: Dictionary = mpl_v as Dictionary
				var hp_g: int = int(mpl.get("hp_gain", 0))
				if hp_g != 0:
					pe["max_hp"] = int(pe.get("max_hp", 48)) + hp_g
					pe["hp"] = mini(int(pe["max_hp"]), int(pe.get("hp", pe["max_hp"])) + hp_g)
				var ar_g: int = int(mpl.get("armor_gain", 0))
				if ar_g != 0:
					pe["armor"] = int(pe.get("armor", 0)) + ar_g
				var st_g: int = int(mpl.get("str_gain", 0))
				if st_g != 0:
					pe["str_bonus"] = int(pe.get("str_bonus", 0)) + st_g
				var in_g: int = int(mpl.get("inertia_gain", 0))
				if in_g != 0:
					pe["inertia_cap_bonus"] = int(pe.get("inertia_cap_bonus", 0)) + in_g
				return true
			return false
		_:
			return false


static func _append_unique_cards(out: Array, seen_ids: Dictionary, pool: Array, count: int) -> void:
	for card_v in pool:
		if out.size() >= count:
			return
		var card: Dictionary = card_v as Dictionary
		var cid: String = str(card.get("id", ""))
		if cid.is_empty() or seen_ids.has(cid):
			continue
		seen_ids[cid] = true
		out.append(card)


static func _shuffle_arr(arr: Array, rng: RandomNumberGenerator) -> void:
	if rng == null:
		return
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
