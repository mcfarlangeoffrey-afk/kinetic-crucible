extends RefCounted
class_name ThermalPhysics

## Thermodynamic State-Transition Engine for Kinetic Crucible (Godot 4.7)
## Enforces physically intuitive state changes based on delta_temp (+1/+2 Heat, -1/-2 Cold):
##   - Cold (-1) on BURNING or Lit Brazier -> Quenches into STEAM (does NOT instantly freeze to ICE!)
##   - Powerful Cold (-2) on BURNING -> Quenches AND freezes into ICE
##   - Heat (+1) on ICE -> Melts into flowing WET water
##   - Strong Heat (+2) on WET -> Evaporates Water into billowing STEAM cloud!
##   - Cold (-1) on WET or DRY -> Freezes into ICE
##   - Heat (+1/+2) on OIL -> Ignites into BURNING!

static func apply_thermal_delta(current_surface: String, delta_temp: int, has_lit_brazier: bool = false) -> Dictionary:
	# Returns: { "new_surface": String, "quench_brazier": bool, "ignite_oil": bool, "steam_scald": bool, "apply_brittle": bool, "event": String }
	var res := {
		"new_surface": current_surface,
		"quench_brazier": false,
		"ignite_oil": false,
		"steam_scald": false,
		"apply_brittle": false,
		"event": "",
	}

	if delta_temp < 0:
		# APPLYING COLD (-1 = standard cold, -2 = powerful cold!)
		var power: int = absi(delta_temp)
		if has_lit_brazier:
			res["quench_brazier"] = true
			res["new_surface"] = "ICE" if power >= 2 else "STEAM"
			res["event"] = "DEEP_FREEZE_QUENCH" if power >= 2 else "QUENCH_STEAM"
			return res
		match current_surface:
			"BURNING":
				if power >= 2:
					res["new_surface"] = "ICE"
					res["event"] = "FLASH_FREEZE"
				else:
					# Standard cold quenches fire into billowing Steam — does NOT magically turn fire into Ice!
					res["new_surface"] = "STEAM"
					res["event"] = "QUENCH_STEAM"
			"STEAM", "SCALDING_STEAM":
				res["new_surface"] = "ICE" if power >= 2 else ("STEAM" if current_surface == "SCALDING_STEAM" else "WET")
				res["apply_brittle"] = (power >= 2)
				res["event"] = "CONDENSE"
			"WET", "ICE":
				res["new_surface"] = "ICE"
				res["apply_brittle"] = true
				res["event"] = "FREEZE_BRITTLE"
			"":
				res["new_surface"] = "ICE"
				res["apply_brittle"] = (power >= 2)
				res["event"] = "FREEZE"
			"OIL", "ACID":
				# Only powerful cold (-2) freezes thick oil or corrosive acid!
				if power >= 2:
					res["new_surface"] = "ICE"
					res["apply_brittle"] = true
					res["event"] = "FREEZE_OIL" if current_surface == "OIL" else "FREEZE_ACID"
	elif delta_temp > 0:
		# APPLYING HEAT (+1 = Spark/Flame, +2 = Firestorm/Blast!)
		var power: int = delta_temp
		match current_surface:
			"ICE":
				if power >= 2:
					res["new_surface"] = "STEAM"
					res["steam_scald"] = true
					res["event"] = "FLASH_EVAPORATE"
				else:
					res["new_surface"] = "WET"
					res["event"] = "THAW"
			"WET":
				if power >= 2:
					# Strong fire evaporates standing Water into a billowing Steam cloud!
					res["new_surface"] = "STEAM"
					res["steam_scald"] = true
					res["event"] = "EVAPORATE_STEAM"
				else:
					# Single weak spark sizzles on Water without evaporating the whole pool
					res["event"] = "SIZZLE"
			"OIL":
				res["new_surface"] = "BURNING"
				res["ignite_oil"] = true
				res["event"] = "IGNITE_OIL"
			"ACID":
				if power >= 2:
					res["new_surface"] = "STEAM"
					res["steam_scald"] = true
					res["event"] = "BOIL_ACID"
				else:
					res["event"] = "SIZZLE"
			"STEAM":
				if power >= 2:
					res["new_surface"] = "SCALDING_STEAM"
					res["steam_scald"] = true
					res["event"] = "SCALDING_STEAM"
			"SCALDING_STEAM":
				if power >= 2:
					res["new_surface"] = "SCALDING_STEAM"
					res["steam_scald"] = true
					res["event"] = "SCALDING_STEAM"
			"":
				if power >= 2:
					res["new_surface"] = "BURNING"
					res["event"] = "SCORCH"
	return res
