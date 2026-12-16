extends RefCounted
class_name CombatSilQ

## Sil-Q Tactical Combat, Stealth, Terrain Modifiers & Morale Engine for Kinetic Crucible
## Uses Sil-Q's bell-curve accuracy vs evasion, Unwary backstabs, Guard/Brace stance,
## surface penalties (Ice -2 EVA, Wet -1 EVA, Smoke -2 ACC), Armor absorption, and Morale breaks.

static func roll_d10(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(1, 10)

static func resolve_melee(
	attacker: Dictionary,
	defender: Dictionary,
	atk_surface: String,
	def_surface: String,
	def_braced: bool,
	rng: RandomNumberGenerator,
	elev_diff: int = 0,
	def_ice_traction: bool = false,
	atk_haze_immune: bool = false
) -> Dictionary:
	var atk_bonus: int = int(attacker.get("atk", 4))
	var eva_bonus: int = int(defender.get("eva", 2))
	var armor: int = int(defender.get("armor", 1))
	var is_unwary: bool = (str(defender.get("alert", "HOSTILE")) == "UNWARY")

	# Sil-Q Terrain, Elevation & Stance Modifiers
	if def_braced:
		eva_bonus += 2
	if def_surface == "ICE" and not def_ice_traction:
		eva_bonus -= 2
	elif def_surface == "WET":
		eva_bonus -= 1
	if (atk_surface == "SMOKE" or atk_surface == "STEAM") and not atk_haze_immune:
		atk_bonus -= 2
	if elev_diff > 0:
		atk_bonus += 2 # High-Ground melee advantage!
	elif elev_diff < 0:
		atk_bonus -= 1 # Attacking uphill penalty!
	if is_unwary:
		atk_bonus += 4

	var atk_roll: int = roll_d10(rng) + atk_bonus
	var eva_roll: int = roll_d10(rng) + eva_bonus
	var margin: int = atk_roll - eva_roll

	if margin < 0:
		return {
			"hit": false,
			"crit": false,
			"backstab": false,
			"damage": 0,
			"margin": margin,
			"label": "🛡 DODGED!" if def_braced else "MISS",
		}

	# Base weapon damage + margin scaling (Sil-Q style: +1 die / crit at margin >= 5 or Unwary!)
	var base_dmg: int = rng.randi_range(4, 7) + int(attacker.get("str_bonus", 1))
	var is_crit: bool = (margin >= 5) or is_unwary
	var crit_mult: int = 2 if is_crit else 1
	var raw_dmg: int = base_dmg * crit_mult
	var has_poise_armor: bool = bool(defender.get("poise_armor", false)) and armor >= 3
	var absorbed: int = 0
	if has_poise_armor and not is_unwary and not is_crit:
		# Heavy armored puzzle-enemies shrug off basic melee pokes — encouraging Acid, Brittle, Lightning, Flanks & Falls!
		absorbed = maxi(0, raw_dmg - mini(2, maxi(1, raw_dmg - armor * 2)))
	elif armor > 0:
		absorbed = mini(raw_dmg - 1, rng.randi_range(0, armor))
	var final_dmg: int = maxi(1, raw_dmg - absorbed)

	var tag: String = "-%d" % final_dmg
	if is_unwary:
		tag = "🗡 BACKSTAB! -%d" % final_dmg
	elif is_crit:
		tag = "💥 CRIT! -%d" % final_dmg
	elif has_poise_armor:
		tag = "🛡 CLANG -%d" % final_dmg

	return {
		"hit": true,
		"crit": is_crit,
		"backstab": is_unwary,
		"damage": final_dmg,
		"margin": margin,
		"label": tag,
	}

static func alert_monsters_by_noise(origin: Vector2i, noise_radius: int, entities: Array) -> int:
	var woken: int = 0
	for e in entities:
		if e.get("kind") != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		if str(e.get("alert", "HOSTILE")) == "UNWARY":
			var ep: Vector2i = e["pos"]
			var d: int = absi(ep.x - origin.x) + absi(ep.y - origin.y)
			if d <= noise_radius:
				e["alert"] = "HOSTILE"
				woken += 1
	return woken

static func check_morale_shock(origin: Vector2i, radius: int, shock_power: int, entities: Array, rng: RandomNumberGenerator) -> Array:
	var routed: Array = []
	for e in entities:
		if e.get("kind") != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		if str(e.get("alert", "")) == "FLEEING":
			continue
		var ep: Vector2i = e["pos"]
		var d: int = absi(ep.x - origin.x) + absi(ep.y - origin.y)
		if d <= radius:
			var morale: int = int(e.get("morale", 5))
			if rng.randi_range(1, 10) + shock_power > morale + 4:
				e["alert"] = "FLEEING"
				routed.append(e)
	return routed
