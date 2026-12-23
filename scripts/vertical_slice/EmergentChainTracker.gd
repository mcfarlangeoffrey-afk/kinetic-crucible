extends RefCounted
class_name EmergentChainTracker

const CHAIN_WINDOW_SEC: float = 10.0
const MAX_EVENTS: int = 64

const ACCIDENT_ORDER: Array[String] = [
	"quenched_and_fried",
	"return_to_sender",
	"matadors_own_grave",
	"thermal_shock_sabotage",
	"the_crucibles_will",
]

const SIGNATURE_ACCIDENTS: Dictionary = {
	"quenched_and_fried": {
		"title": "Quenched & Fried",
		"epitaph": "Drowned in the aqueduct spill, then sewn shut by living arc-light.",
		"hint": "Pair a ruptured water grate or quench flood with anvil/coil shock within 10s.",
	},
	"return_to_sender": {
		"title": "Return to Sender",
		"epitaph": "The foundry's own rail and flame answered the master's decree.",
		"hint": "Express-deliver a primed oil cask on a moving carriage or deflect a lethal shot.",
	},
	"matadors_own_grave": {
		"title": "The Matador's Own Grave",
		"epitaph": "Blind momentum met iron, masonry, and an unyielding floor.",
		"hint": "Bait a charging brute into a falling pillar, chandelier, oil pipe, or chasm.",
	},
	"thermal_shock_sabotage": {
		"title": "Thermal Shock Sabotage",
		"epitaph": "Molten slag drank cold water, and the chamber became its own grenade.",
		"hint": "Over-stoke or shatter a slag-sealed gate under aqueduct water against foes.",
	},
	"the_crucibles_will": {
		"title": "The Crucible's Will",
		"epitaph": "The Overseer fell without taking a single direct blow from mortal steel.",
		"hint": "Fell the Overseer strictly through emergent foundry mechanisms and traps.",
	},
}

const ALLOWED_GOTHIC_CODEPOINTS: Array[int] = [0x2726, 0x25C7, 0x25C6, 0x00B7, 0x2014, 0x2039, 0x203A]
const VALID_CARRIER_KINDS: Array[String] = ["RAIL_SHUTTLE", "FORGE_HOIST", "SAW_TRACK", "SAW_CARRIAGE"]
const VALID_MATADOR_OBSTACLES: Array[String] = [
	"OIL_PIPE", "CRUMBLING_PILLAR", "CRUMBLING_SLAB", "FORGE_PISTON",
	"SLAG_SLUICE", "BELLOWS_DAMPER", "CHANDELIER", "WOODEN_BRIDGE",
	"WEAK_LEDGE", "ARC_PYLON",
]

var m: Node2D = null
var _sim_time: float = 0.0
var _events: Array[Dictionary] = []
var _floor_flags: Dictionary = {}
var _discovered_accidents: Dictionary = {}
var _max_chain_links: int = 0
var _total_chain_kills: int = 0
var last_epitaph_stamp: String = ""
var _last_adrenaline_time: float = -99.0


func setup(main_ref: Node2D) -> void:
	m = main_ref
	reset_run()


func reset_run() -> void:
	_discovered_accidents.clear()
	_max_chain_links = 0
	_total_chain_kills = 0
	last_epitaph_stamp = ""
	reset_floor()


func reset_floor() -> void:
	_sim_time = 0.0
	_events.clear()
	_floor_flags.clear()
	_last_adrenaline_time = -99.0


func step(sim_dt: float) -> void:
	if sim_dt <= 0.0:
		return
	_sim_time += sim_dt
	_prune_events()


func record_event(event_kind: String, payload: Dictionary = {}) -> void:
	var norm_kind: String = event_kind.strip_edges().to_upper()
	if norm_kind.is_empty():
		return
	_prune_events()
	var ev: Dictionary = {
		"kind": norm_kind,
		"time": _sim_time,
		"pos": payload.get("pos", Vector2i(-1, -1)),
		"elev": float(payload.get("elev", 0.0)),
		"detail": payload.duplicate(true),
	}
	_events.append(ev)
	if _events.size() > MAX_EVENTS:
		_events.remove_at(0)

	if norm_kind == "AQUEDUCT_FLOW" or norm_kind == "CASTING_BED_QUENCH" or norm_kind == "STEAM_ERUPTION":
		_floor_flags["aqueduct_active"] = true
	elif norm_kind == "FLUID_SPREAD":
		var liq: String = _event_fluid_kind(ev)
		if liq in ["WET", "WATER", "STEAM"]:
			_floor_flags["aqueduct_active"] = true
	elif norm_kind == "OVERSTOKE" or norm_kind == "BELLOWS_OVERSTOKE":
		_floor_flags["overstoke_active"] = true
	elif norm_kind == "SLAG_GATE_SHATTER" or norm_kind == "SLAG_SEALED_GATE" or norm_kind == "THERMAL_SHOCK":
		_floor_flags["slag_shattered"] = true


func on_entity_killed(
	victim: Dictionary,
	damage_source: String = "",
	damage_label: String = "",
	is_direct_player_weapon: bool = false
) -> Dictionary:
	_prune_events()

	var kind_str: String = str(victim.get("kind", "MONSTER")).to_upper()
	if kind_str == "PLAYER" or kind_str == "PROP":
		return {
			"link_count": 0,
			"newly_discovered": [],
			"discovered_accidents": get_discovered_ids(),
			"epitaph": last_epitaph_stamp,
		}

	var src_up: String = damage_source.strip_edges().to_upper()
	var lbl_up: String = sanitize_gothic_text(damage_label).strip_edges().to_upper()
	var kill_gpos: Vector2i = victim.get("pos", Vector2i(-1, -1))

	var has_water_steam: bool = _has_water_steam_lineage(victim, kill_gpos, src_up, lbl_up)
	var has_electric: bool = _has_any_event(["WET_CONDUCTION", "ANVIL_DISCHARGE", "SHOCK_COIL", "ARC_PYLON", "BEAM_LIGHTNING"]) \
		or _contains_any(src_up, ["ARC", "SHOCK", "ZAP", "LIGHTNING", "CONDUCTION", "ELECTR", "QUENCH_FRY", "ANVIL"]) \
		or _contains_any(lbl_up, ["ARC", "SHOCK", "ZAP", "LIGHTNING", "CONDUCTION", "ELECTR", "FRIED", "ANVIL"])

	var has_valid_carrier: bool = _has_valid_carrier_event() \
		or bool(victim.get("carried_on_rail", false)) \
		or _contains_any(src_up, ["RAIL_SHUTTLE", "FORGE_HOIST", "SAW_TRACK", "SAW_CARRIAGE", "RETURN_TO_SENDER"]) \
		or _contains_any(lbl_up, ["RAIL_SHUTTLE", "FORGE_HOIST", "SAW_TRACK", "SAW CARRIAGE", "EXPRESS", "RETURN TO SENDER"])

	var has_cask_or_blast: bool = _has_any_event(["OIL_CASK_RUPTURE", "OIL_CASK", "IGNITE_OIL", "EXPLOSION", "FIRE", "FLAME_JET"]) \
		or _contains_any(src_up, ["CASK", "OIL", "BLAST", "FIRE", "EXPLOSION", "KEG", "POWDER", "DETONAT"]) \
		or _contains_any(lbl_up, ["CASK", "OIL", "BLAST", "SCORCH", "EXPLOSION", "KEG", "IGNIT"])

	var has_nonclash_deflect: bool = _has_valid_deflect_event() \
		or _contains_any(src_up, ["DEFLECT", "REFLECT", "RICOCHET", "RETURN_TO_SENDER"]) \
		or _contains_any(lbl_up, ["DEFLECT", "REFLECT", "RICOCHET", "RETURN TO SENDER"])

	var has_charge: bool = _has_any_event(["ENEMY_CHARGE_COMMIT", "BRUTE_CHARGE", "HEAVY_SLAM", "BULL_DROP"]) \
		or bool(victim.get("charge_active", false)) \
		or bool(victim.get("telegraph_charge", false)) \
		or _contains_any(src_up, ["BRUTE_CHARGE", "MATADOR", "BULL_DROP", "CHARGE"]) \
		or _contains_any(lbl_up, ["BULL-DROP", "BULL_DROP", "MATADOR", "CHARGE"])

	var has_matador_impact: bool = _has_matador_environmental_impact(src_up, lbl_up)

	var has_thermal_lineage: bool = _has_thermal_shock_lineage(victim, src_up, lbl_up)

	var newly_discovered: Array[String] = []

	if has_water_steam and has_electric:
		if _unlock_accident("quenched_and_fried", victim, 0):
			newly_discovered.append("quenched_and_fried")

	if (has_valid_carrier and has_cask_or_blast) or (has_nonclash_deflect and (not is_direct_player_weapon or has_cask_or_blast or _contains_any(src_up, ["DEFLECT", "REFLECT", "RICOCHET", "RETURN_TO_SENDER"]) or _contains_any(lbl_up, ["FRIENDLY", "DEFLECT", "RICOCHET", "PARRY", "RETURN TO SENDER"]))):
		if _unlock_accident("return_to_sender", victim, 0):
			newly_discovered.append("return_to_sender")

	if has_charge and has_matador_impact and not is_direct_player_weapon:
		if _unlock_accident("matadors_own_grave", victim, 0):
			newly_discovered.append("matadors_own_grave")

	if not is_direct_player_weapon and has_thermal_lineage and has_water_steam:
		if _unlock_accident("thermal_shock_sabotage", victim, 0):
			newly_discovered.append("thermal_shock_sabotage")

	var is_overseer: bool = bool(victim.get("is_overseer", false)) or str(victim.get("id", "")).to_lower() == "overseer_vip"
	if is_overseer and not bool(victim.get("damaged_by_player_weapon", false)) and not is_direct_player_weapon:
		if _unlock_accident("the_crucibles_will", victim, 0):
			newly_discovered.append("the_crucibles_will")

	var link_count: int = _compute_genuine_link_count(src_up, is_direct_player_weapon)

	for acc_id in newly_discovered:
		if _discovered_accidents.has(acc_id):
			var rec: Dictionary = _discovered_accidents[acc_id]
			rec["links"] = maxi(int(rec.get("links", 0)), link_count)
			_discovered_accidents[acc_id] = rec

	if link_count > _max_chain_links:
		_max_chain_links = link_count
	if link_count >= 2 or not is_direct_player_weapon:
		_total_chain_kills += 1

	var stamp: String = _build_epitaph_stamp(victim, link_count, newly_discovered, src_up, lbl_up)
	if link_count >= 3 or newly_discovered.size() > 0:
		last_epitaph_stamp = stamp
		_trigger_rule5_payoffs(kill_gpos, link_count, newly_discovered, stamp)

	return {
		"link_count": link_count,
		"newly_discovered": newly_discovered,
		"discovered_accidents": get_discovered_ids(),
		"epitaph": stamp,
	}


func get_discovered_count() -> int:
	return _discovered_accidents.size()


func get_total_count() -> int:
	return ACCIDENT_ORDER.size()


func get_discovered_ids() -> Array[String]:
	var ids: Array[String] = []
	for acc_id in ACCIDENT_ORDER:
		if _discovered_accidents.has(acc_id):
			ids.append(acc_id)
	return ids


func is_discovered(id: String) -> bool:
	return _discovered_accidents.has(id)


func get_accident_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for acc_id in ACCIDENT_ORDER:
		var meta: Dictionary = SIGNATURE_ACCIDENTS.get(acc_id, {})
		var unlocked: bool = _discovered_accidents.has(acc_id)
		var rec: Dictionary = _discovered_accidents.get(acc_id, {})
		out.append({
			"id": acc_id,
			"title": str(meta.get("title", acc_id)),
			"epitaph": str(meta.get("epitaph", "")),
			"hint": str(meta.get("hint", "")),
			"discovered": unlocked,
			"links": int(rec.get("links", 0)),
			"depth": int(rec.get("depth", 0)),
		})
	return out


func get_max_chain_links() -> int:
	return _max_chain_links


func get_foundry_epitaph() -> String:
	var disc_count: int = get_discovered_count()
	var total_count: int = get_total_count()
	var lines: Array[String] = []
	lines.append("✦ Clockwork Chains: %d / %d  ·  Peak Cascade: %d Links ✦" % [disc_count, total_count, _max_chain_links])
	if not last_epitaph_stamp.is_empty():
		lines.append("Latest Epitaph — %s" % sanitize_gothic_text(last_epitaph_stamp))
	if disc_count > 0:
		var parts: Array[String] = []
		for acc_id in ACCIDENT_ORDER:
			if _discovered_accidents.has(acc_id):
				var meta: Dictionary = SIGNATURE_ACCIDENTS.get(acc_id, {})
				parts.append("◆ %s" % str(meta.get("title", acc_id)))
		lines.append("Recorded Accidents: %s" % ("  ·  ".join(parts)))
	else:
		lines.append("◇ No signature clockwork accidents inscribed in slag yet.")
	return sanitize_gothic_text("\n".join(lines))


func get_last_epitaph_stamp() -> String:
	return last_epitaph_stamp


static func sanitize_gothic_text(raw: String) -> String:
	if raw.is_empty():
		return ""
	var out: String = ""
	for i in range(raw.length()):
		var ch_s: String = raw.substr(i, 1)
		var cp: int = raw.unicode_at(i)
		if cp < 0x2600 or cp in ALLOWED_GOTHIC_CODEPOINTS:
			out += ch_s
	while out.find("  ") != -1:
		out = out.replace("  ", " ")
	return out.strip_edges()


func _compute_genuine_link_count(src_up: String, is_direct_player_weapon: bool) -> int:
	var mech_set: Dictionary = {}
	for ev_v in _events:
		var ev: Dictionary = ev_v as Dictionary
		var mech: String = _canonical_mechanism(str(ev.get("kind", "")), ev)
		if not mech.is_empty():
			mech_set[mech] = true
	if not src_up.is_empty():
		var src_mech: String = _canonical_mechanism(src_up, {})
		if not src_mech.is_empty():
			mech_set[src_mech] = true
	var mech_count: int = mech_set.size()
	if mech_count >= 3:
		return mech_count
	if mech_count >= 2 and not is_direct_player_weapon:
		return 3
	return maxi(1, mech_count)


func _canonical_mechanism(raw_kind: String, ev: Dictionary) -> String:
	var k: String = raw_kind.strip_edges().to_upper()
	if k.is_empty():
		return ""
	if k in ["OIL_CASK_RUPTURE", "OIL_CASK", "IGNITE_OIL", "EXPLOSION", "FIRE", "FLAME_JET", "KEG_DETONATION"]:
		return "BLAST_OR_OIL"
	if k in ["AQUEDUCT_FLOW", "WATER_GRATE", "CASTING_BED_QUENCH"]:
		return "WATER_QUENCH"
	if k == "FLUID_SPREAD":
		var liq: String = _event_fluid_kind(ev)
		return "OIL_FLOW" if liq == "OIL" else "WATER_QUENCH"
	if k in ["WET_CONDUCTION", "ANVIL_DISCHARGE", "SHOCK_COIL", "BEAM_LIGHTNING", "ARC_PYLON"]:
		return "ELECTRIC_ARC"
	if k in ["CARRIER_TRANSPORT", "SHUTTLE_CARGO", "SAW_CARRIAGE"]:
		return "CARRIER_TRANSPORT"
	if k in ["PARRY_OR_DEFLECT", "PARRY", "DEFLECT", "PRISM_REFLECT", "WARD_RICOCHET"]:
		return "PARRY_OR_DEFLECT"
	if k in ["ENEMY_CHARGE_COMMIT", "BRUTE_CHARGE", "SHIELD_BASH", "HEAVY_SLAM", "BULL_DROP"]:
		return "ENEMY_CHARGE"
	if k in ["CHANDELIER_OR_PILLAR_COLLAPSE", "PILLAR_COLLAPSE", "CHANDELIER", "ROPE_SNAPPED"]:
		return "STRUCTURAL_DROP"
	if k in ["WALL_OR_OBSTACLE_HIT", "FORGE_PISTON", "PISTON_CRUSH", "SLAG_SLUICE", "CHASM_DROP", "GROUND_TOUCHDOWN"]:
		return "HAZARD_IMPACT"
	if k in ["THERMAL_SHOCK", "STEAM_ERUPTION", "SLAG_GATE_SHATTER", "SLAG_SEALED_GATE", "OVERSTOKE", "BELLOWS_OVERSTOKE"]:
		return "THERMAL_SHOCK"
	if k == "OBSTACLE_ACTUATED":
		var detail: Dictionary = ev.get("detail", {}) as Dictionary
		var okind: String = str(detail.get("kind", "")).to_upper()
		if okind == "DOOR":
			return "DOOR_ACTUATED"
		return "OBSTACLE:" + (okind if not okind.is_empty() else "GENERIC")
	return k


func _event_fluid_kind(ev: Dictionary) -> String:
	var detail: Dictionary = ev.get("detail", {}) as Dictionary
	return str(detail.get("fluid_kind", detail.get("kind", detail.get("fluid", "")))).strip_edges().to_upper()


func _has_water_steam_lineage(victim: Dictionary, kill_gpos: Vector2i, src_up: String, lbl_up: String) -> bool:
	for ev_v in _events:
		var ev: Dictionary = ev_v as Dictionary
		var ek: String = str(ev.get("kind", ""))
		if ek in ["AQUEDUCT_FLOW", "WATER_GRATE", "CASTING_BED_QUENCH", "STEAM_ERUPTION"]:
			return true
		if ek == "FLUID_SPREAD":
			var liq: String = _event_fluid_kind(ev)
			if liq in ["WET", "WATER", "STEAM"]:
				return true
	if bool(victim.get("wet", false)) or str(victim.get("status", "")).to_upper() == "WET":
		return true
	if _is_tile_wet(kill_gpos):
		return true
	if _contains_any(src_up, ["WATER", "WET", "QUENCH", "STEAM", "AQUEDUCT"]):
		return true
	if _contains_any(lbl_up, ["WATER", "WET", "QUENCH", "STEAM", "AQUEDUCT"]):
		return true
	return false


func _has_valid_carrier_event() -> bool:
	for ev_v in _events:
		var ev: Dictionary = ev_v as Dictionary
		var ek: String = str(ev.get("kind", ""))
		if ek in ["SHUTTLE_CARGO", "SAW_CARRIAGE"]:
			return true
		if ek == "CARRIER_TRANSPORT":
			var detail: Dictionary = ev.get("detail", {}) as Dictionary
			var ck: String = str(detail.get("kind", detail.get("carrier", ""))).strip_edges().to_upper()
			if ck.is_empty() or ck in VALID_CARRIER_KINDS:
				return true
	return false


func _has_valid_deflect_event() -> bool:
	for ev_v in _events:
		var ev: Dictionary = ev_v as Dictionary
		var ek: String = str(ev.get("kind", ""))
		if ek in ["DEFLECT", "PRISM_REFLECT", "WARD_RICOCHET"]:
			return true
		if ek == "PARRY_OR_DEFLECT" or ek == "PARRY":
			var detail: Dictionary = ev.get("detail", {}) as Dictionary
			var dk: String = str(detail.get("deflect_kind", detail.get("kind", ""))).strip_edges().to_upper()
			if dk in ["MELEE_CLASH", "MELEE_CLASH_PARRY"]:
				continue
			if dk == "TIMED_PARRY" and not bool(detail.get("is_proj", false)):
				continue
			if bool(detail.get("is_projectile_deflect", false)) or bool(detail.get("is_proj", false)) or bool(ev.get("is_projectile_deflect", false)):
				return true
			if dk in [
				"PROJECTILE_PARRY", "DEFLECTED_BOLT", "PRISM_BOUNCE", "RICOCHET_WARD", "SAW_PARRY",
				"PROJ_PERFECT_PARRY", "PROJ_PARRY", "WARD_BOLT_RICOCHET", "PRISM_REFLECT", "SAW_REVERSE",
			]:
				return true
	return false


func _has_matador_environmental_impact(src_up: String, lbl_up: String) -> bool:
	for ev_v in _events:
		var ev: Dictionary = ev_v as Dictionary
		var ek: String = str(ev.get("kind", ""))
		if ek in [
			"WALL_OR_OBSTACLE_HIT", "CHANDELIER_OR_PILLAR_COLLAPSE", "PILLAR_COLLAPSE",
			"OIL_CASK_RUPTURE", "GROUND_TOUCHDOWN", "FORGE_PISTON", "PISTON_CRUSH",
			"SLAG_SLUICE", "CHASM_DROP", "OIL_PIPE", "ROPE_SNAPPED",
		]:
			return true
		var detail: Dictionary = ev.get("detail", {}) as Dictionary
		if ek == "OBSTACLE_ACTUATED":
			var okind: String = str(detail.get("kind", "")).strip_edges().to_upper()
			if okind in VALID_MATADOR_OBSTACLES:
				return true
		if ek == "FLUID_SPREAD":
			var fsrc: String = str(detail.get("source", "")).strip_edges().to_upper()
			if fsrc == "OIL_PIPE":
				return true
	if _contains_any(src_up, ["PILLAR", "CHANDELIER", "CHASM", "ABYSS", "PISTON", "CRUSH", "OIL_PIPE", "CASK", "WALL", "BRIDGE", "LEDGE", "BULL_DROP", "SLAG_SLUICE", "IMPACT"]):
		return true
	if _contains_any(lbl_up, ["PILLAR", "CHANDELIER", "CHASM", "ABYSS", "PISTON", "CRUSH", "PLUNGE", "OIL PIPE", "CASK", "DOMINO", "BULL-DROP"]):
		return true
	return false


func _has_thermal_shock_lineage(victim: Dictionary, src_up: String, lbl_up: String) -> bool:
	if float(victim.get("armor_crack_timer", 0.0)) > 0.0:
		return true
	for ev_v in _events:
		var ev: Dictionary = ev_v as Dictionary
		var ek: String = str(ev.get("kind", ""))
		if ek in [
			"THERMAL_SHOCK", "STEAM_ERUPTION", "CASTING_BED_QUENCH",
			"SLAG_GATE_SHATTER", "SLAG_SEALED_GATE", "OVERSTOKE", "BELLOWS_OVERSTOKE",
		]:
			return true
		if ek == "OBSTACLE_ACTUATED":
			var detail: Dictionary = ev.get("detail", {}) as Dictionary
			var okind: String = str(detail.get("kind", "")).strip_edges().to_upper()
			if okind in ["BELLOWS_DAMPER", "SLAG_SEALED_GATE", "SLAG_SLUICE"]:
				return true
	if _contains_any(src_up, ["THERMAL", "SLAG", "OVERSTOKE", "SCALD", "STEAM"]):
		return true
	if _contains_any(lbl_up, ["THERMAL", "SLAG", "SCALD", "QUENCH STEAM"]):
		return true
	return false


func _unlock_accident(acc_id: String, victim: Dictionary, links: int) -> bool:
	if _discovered_accidents.has(acc_id):
		return false
	if not SIGNATURE_ACCIDENTS.has(acc_id):
		return false
	var meta: Dictionary = SIGNATURE_ACCIDENTS[acc_id]
	var cur_depth: int = int(m.get("depth")) if m != null and m.get("depth") != null else 1
	_discovered_accidents[acc_id] = {
		"id": acc_id,
		"title": str(meta.get("title", acc_id)),
		"epitaph": str(meta.get("epitaph", "")),
		"victim": sanitize_gothic_text(str(victim.get("name", "Foe"))),
		"sim_time": _sim_time,
		"depth": cur_depth,
		"links": links,
	}
	return true


func _build_epitaph_stamp(
	victim: Dictionary,
	link_count: int,
	newly_discovered: Array[String],
	src_up: String,
	lbl_up: String
) -> String:
	var v_name: String = sanitize_gothic_text(str(victim.get("name", "Foe")))
	if v_name.is_empty():
		v_name = "Foe"
	if newly_discovered.size() > 0:
		var first_id: String = newly_discovered[0]
		var meta: Dictionary = SIGNATURE_ACCIDENTS.get(first_id, {})
		var title: String = str(meta.get("title", first_id))
		var epi: String = str(meta.get("epitaph", ""))
		return sanitize_gothic_text("✦ %s (%s, %d links) — %s" % [title, v_name, link_count, epi])
	var cause_tag: String = sanitize_gothic_text(src_up if not src_up.is_empty() else (lbl_up if not lbl_up.is_empty() else "CLOCKWORK"))
	if cause_tag.is_empty():
		cause_tag = "CLOCKWORK"
	return sanitize_gothic_text("◆ %s Claimed %s (%d-Link Chain)" % [cause_tag, v_name, link_count])


func _trigger_rule5_payoffs(
	kill_gpos: Vector2i,
	link_count: int,
	newly_discovered: Array[String],
	stamp: String
) -> void:
	if m == null:
		return

	var kill_wpos: Vector2 = Vector2.ZERO
	if m.has_method("_grid_to_world") and kill_gpos.x >= 0 and kill_gpos.y >= 0:
		kill_wpos = m._grid_to_world(kill_gpos)

	if m.get("realtime") != null:
		var rt: Variant = m.get("realtime")
		if rt != null and rt.has_method("trigger_adrenaline_beat") and (_sim_time - _last_adrenaline_time) >= 0.25:
			_last_adrenaline_time = _sim_time
			rt.call("trigger_adrenaline_beat", 0.35, 0.42)

	if m.get("sfx") != null:
		var sfx_sys: Variant = m.get("sfx")
		if sfx_sys != null:
			if sfx_sys.has_method("play_chain_escalation"):
				sfx_sys.play_chain_escalation(link_count, kill_wpos, 0.92)
			if newly_discovered.size() > 0 and sfx_sys.has_method("play_stinger"):
				sfx_sys.play_stinger("secret_discovered")

	var hud_ctrl: Variant = _resolve_foundry_hud()
	if hud_ctrl != null and hud_ctrl.has_method("trigger_portrait_roar"):
		hud_ctrl.call("trigger_portrait_roar", 0.95)

	if m.has_method("_log") and not stamp.is_empty():
		var log_stamp: String = stamp.strip_edges()
		while log_stamp.begins_with("✦") or log_stamp.begins_with("◆"):
			log_stamp = log_stamp.substr(1).strip_edges()
		if not log_stamp.is_empty():
			m._log(log_stamp)


func _resolve_foundry_hud() -> Variant:
	if m == null:
		return null
	var direct: Variant = m.get("foundry_hud")
	if direct != null:
		return direct
	var ui_node: Variant = m.get("ui")
	if ui_node != null:
		var ui_fh: Variant = ui_node.get("foundry_hud")
		if ui_fh != null:
			return ui_fh
	var fallback_ctrl: Variant = m.get("hud_ctrl")
	if fallback_ctrl != null:
		return fallback_ctrl
	return null


func _prune_events() -> void:
	while _events.size() > 0:
		var ev: Dictionary = _events[0]
		if (_sim_time - float(ev.get("time", 0.0))) > CHAIN_WINDOW_SEC:
			_events.remove_at(0)
		else:
			break


func _has_any_event(kinds: Array[String]) -> bool:
	for ev_v in _events:
		var ev: Dictionary = ev_v as Dictionary
		var ek: String = str(ev.get("kind", ""))
		if ek in kinds:
			return true
	return false


func _contains_any(haystack: String, needles: Array[String]) -> bool:
	if haystack.is_empty():
		return false
	for n in needles:
		if haystack.find(n) != -1:
			return true
	return false


func _is_tile_wet(gpos: Vector2i) -> bool:
	if m == null or gpos.x < 0 or gpos.y < 0:
		return false
	var surfs: Variant = m.get("surfaces")
	if surfs is Dictionary:
		var s: String = str((surfs as Dictionary).get(gpos, "")).to_upper()
		if s == "WET" or s == "WATER" or s == "STEAM":
			return true
	return false
