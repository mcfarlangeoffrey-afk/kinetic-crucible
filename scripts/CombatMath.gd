extends RefCounted
class_name CombatMath

## Bounded combat RNG & dice math for Kinetic Crucible (gameplay_v1).
## Zero scene-tree dependencies. Zero real-time melee misses.


static func roll_dice(rng: RandomNumberGenerator, count: int, sides: int) -> int:
	if count <= 0 or sides <= 0:
		return 0
	if rng == null:
		return int(floor(float(count) * (float(sides) + 1.0) * 0.5))
	var total: int = 0
	for _i in range(count):
		total += rng.randi_range(1, sides)
	return total


static func get_hero_weapon_spec(hero_data: Dictionary) -> Dictionary:
	var fallback := {
		"dice_count": 2,
		"dice_sides": 4,
		"attack_mod": 0,
		"crit_red": 0,
	}
	var equip_v: Variant = hero_data.get("equipment", [])
	if not (equip_v is Array):
		return fallback
	for item_v in (equip_v as Array):
		if not (item_v is Dictionary):
			continue
		var item: Dictionary = item_v as Dictionary
		if str(item.get("slot", "")) == "WEAPON":
			return {
				"dice_count": maxi(1, int(item.get("damageDice", 2))),
				"dice_sides": maxi(1, int(item.get("damageSides", 4))),
				"attack_mod": int(item.get("attackMod", 0)),
				"crit_red": int(item.get("critThresholdReduction", 0)),
			}
	return fallback


static func get_hero_armor_spec(hero_data: Dictionary) -> Dictionary:
	var pairs: Array = []
	var equip_v: Variant = hero_data.get("equipment", [])
	if equip_v is Array:
		for item_v in (equip_v as Array):
			if not (item_v is Dictionary):
				continue
			var item: Dictionary = item_v as Dictionary
			var slot: String = str(item.get("slot", ""))
			if slot in ["ARMOR", "BOOTS"] and item.has("protectionDice") and item.has("protectionSides"):
				var c: int = int(item.get("protectionDice", 0))
				var s: int = int(item.get("protectionSides", 0))
				if c > 0 and s > 0:
					pairs.append({"count": c, "sides": s})
	return {"dice_pairs": pairs}


static func roll_player_melee_damage(
	rng: RandomNumberGenerator,
	hero_data: Dictionary,
	player_ent: Dictionary,
	target_ent: Dictionary,
	ctx: Dictionary
) -> Dictionary:
	var _target_ref: int = target_ent.size()
	var wspec: Dictionary = get_hero_weapon_spec(hero_data)
	var dice_count: int = int(wspec.get("dice_count", 2))
	var dice_sides: int = int(wspec.get("dice_sides", 4))
	var crit_red: int = int(wspec.get("crit_red", 0))

	var melee_dmg_bonus: int = int(ctx.get("melee_dmg_bonus", 0))
	var inertia_frac: float = clampf(float(ctx.get("inertia_frac", 0.0)), 0.0, 1.0)
	var inertia_dmg_bonus: int = int(ctx.get("inertia_dmg_bonus", 0))
	var heavy_mult: float = float(ctx.get("heavy_mult", 1.0))
	var footsies_bonus_dmg: int = int(ctx.get("footsies_bonus_dmg", 0))
	var armor_soak: int = maxi(0, int(ctx.get("effective_armor", 0)))
	var dmg_scale: float = float(ctx.get("dmg_scale", 1.0))

	var is_unwary: bool = bool(ctx.get("is_unwary", false))
	var is_flanked: bool = bool(ctx.get("is_flanked", false))
	var is_air_prey: bool = bool(ctx.get("is_air_prey", false))
	var is_sweet_spot: bool = bool(ctx.get("is_sweet_spot", false))
	var is_punish_stagger: bool = bool(ctx.get("is_punish_stagger", false))
	var is_parry_riposte: bool = bool(ctx.get("is_parry_riposte", false))
	var is_smoke_crit: bool = bool(ctx.get("is_smoke_crit", false))
	var skill_crit_mult: float = float(ctx.get("skill_crit_mult", 2.0))
	var _hero_level: int = maxi(1, int(ctx.get("hero_level", 1)))

	var str_bonus: int = int(player_ent.get("str_bonus", 1))
	var raw_roll: int = roll_dice(rng, dice_count, dice_sides) + str_bonus + melee_dmg_bonus + inertia_dmg_bonus + footsies_bonus_dmg
	var after_heavy: int = int(round(float(raw_roll) * heavy_mult))
	var post_soak: int = maxi(1, after_heavy - armor_soak)
	var base: int = maxi(1, int(round(float(post_soak) * dmg_scale)))

	var is_skill_crit: bool = (
		is_unwary
		or is_flanked
		or is_air_prey
		or is_sweet_spot
		or is_punish_stagger
		or is_parry_riposte
		or is_smoke_crit
	)

	var stats_v: Variant = hero_data.get("stats", {})
	var stats: Dictionary = stats_v as Dictionary if stats_v is Dictionary else {}
	var dex: int = int(player_ent.get("dex", stats.get("dex", 1)))

	var damage: int = base
	var is_crit: bool = false
	var is_lucky_crit: bool = false
	if is_skill_crit:
		damage = maxi(int(round(float(base) * skill_crit_mult)), 10)
		is_crit = true
		is_lucky_crit = false
	else:
		var lucky_crit_chance: float = clampf(
			0.08 + 0.015 * float(dex) + 0.08 * inertia_frac + 0.02 * float(crit_red),
			0.08,
			0.28
		)
		if rng != null and rng.randf() < lucky_crit_chance:
			is_lucky_crit = true
			is_crit = true
			damage = maxi(base + 2, int(round(float(base) * 1.45)))

	var spark_proc: bool = false
	var armor_dent: bool = false
	var poise_bonus: int = 0
	var spark_proc_chance: float = clampf(0.12 + 0.10 * inertia_frac, 0.12, 0.22)
	if rng != null and rng.randf() < spark_proc_chance:
		spark_proc = true
		armor_dent = true
		poise_bonus = 3
		damage += 2

	var label: String = "-%d" % damage
	if is_sweet_spot:
		label = "SWEET-SPOT -%d!" % damage
	elif is_parry_riposte:
		label = "PARRY RIPOSTE -%d!" % damage
	elif is_punish_stagger:
		label = "PUNISH CRIT -%d!" % damage
	elif is_air_prey:
		label = "AIR EXECUTION -%d!" % damage
	elif is_unwary or is_smoke_crit:
		label = "BACKSTAB -%d!" % damage
	elif is_flanked:
		label = "FLANK CRIT -%d!" % damage
	elif is_lucky_crit:
		label = "LUCKY CRIT -%d!" % damage
	elif spark_proc:
		label = "SPARK -%d!" % damage

	return {
		"hit": true,
		"damage": damage,
		"raw_roll": raw_roll,
		"armor_soak": armor_soak,
		"is_crit": is_crit,
		"is_skill_crit": is_skill_crit,
		"is_lucky_crit": is_lucky_crit,
		"spark_proc": spark_proc,
		"armor_dent": armor_dent,
		"poise_bonus": poise_bonus,
		"label": label,
	}


static func roll_player_damage_mitigation(
	rng: RandomNumberGenerator,
	hero_data: Dictionary,
	player_ent: Dictionary,
	raw_dmg: int,
	is_guarding: bool,
	is_unblockable: bool,
	is_frontal: bool
) -> Dictionary:
	var _pe_ref: int = player_ent.size()
	var aspec: Dictionary = get_hero_armor_spec(hero_data)
	var pairs_v: Variant = aspec.get("dice_pairs", [])
	var armor_sum: int = 0
	if pairs_v is Array:
		for pair_v in (pairs_v as Array):
			if pair_v is Dictionary:
				var pair: Dictionary = pair_v as Dictionary
				armor_sum += roll_dice(rng, int(pair.get("count", 0)), int(pair.get("sides", 0)))

	var max_soak: int = maxi(0, raw_dmg - 1)
	var armor_soak: int = clampi(int(floor(float(armor_sum) * 0.35)), 0, max_soak)
	var post_soak: int = maxi(1, raw_dmg - armor_soak) if raw_dmg > 0 else 0

	if is_guarding and is_unblockable:
		return {
			"final_dmg": post_soak,
			"armor_soak": armor_soak,
			"guarded": false,
			"guard_broken": true,
		}
	if is_guarding and is_frontal and not is_unblockable:
		var chip: int = 0 if post_soak <= 2 else maxi(1, int(floor(float(post_soak) * 0.5)))
		return {
			"final_dmg": chip,
			"armor_soak": armor_soak,
			"guarded": true,
			"guard_broken": false,
		}
	return {
		"final_dmg": post_soak,
		"armor_soak": armor_soak,
		"guarded": false,
		"guard_broken": false,
	}


static func apply_collateral_plate_mitigation(
	hero_data: Dictionary,
	player_ent: Dictionary,
	raw_dmg: int,
	is_collateral: bool = true
) -> int:
	if not is_collateral or raw_dmg <= 0:
		return raw_dmg
	var hid: String = str(hero_data.get("id", player_ent.get("hero_id", ""))).strip_edges().to_lower()
	var armor_val: int = int(player_ent.get("armor", 0))
	if hid == "crag_forge" or armor_val >= 4:
		return maxi(1, int(round(float(raw_dmg) * 0.5)))
	return raw_dmg
