extends RefCounted
class_name DestructionSystem

## Kinetic Crucible — Universal Environmental & Structural Destructibility System
## Philosophy ("Never Absolutely Impossible"):
##   Every wall (solid stone, moss masonry, cracked walls, iron portcullises, pressurized pipe/grate
##   walls, even outermost bedrock rim walls), every door (wood & iron), every interactive prop
##   (boulders, forge anvils, braziers, arcane prisms, arc pylons, shrines, oil casks, pillars, crown),
##   and every 3D cathedral furnishing/clutter piece (bookshelves, altars, crates, chests, candelabras,
##   pots, urns, buckets, and monumental warrior-saint statues) has real material physics, structural HP,
##   damage-type multipliers, thermal-shock fracture, acid softening/melting, fire ignition/spread,
##   earthquake crumbling, visible wear, and dramatic emergent destruction payoffs.

const TILE_SIZE := 48

var m: Node2D

# Per-floor structural state (cleared cleanly on floor change)
var wall_state: Dictionary = {}      # Vector2i -> Dictionary { hp, max_hp, material, heat, cold, acid_softened, cracked, last_dmg_turn }
var door_state: Dictionary = {}      # Vector2i -> Dictionary { hp, max_hp, material, heat, cold, acid_softened, burning }
var clutter_by_tile: Dictionary = {} # Vector2i -> Array[Dictionary]
var all_clutter: Array[Dictionary] = []
var _clutter_uid: int = 0

# Material multipliers per semantic damage type (minimum 1 chip dmg guarantees NOTHING is ever truly immune!)
const MATERIAL_MULT := {
	"WOOD": {
		"MELEE": 1.0, "KINETIC": 1.1, "HEAVY_KINETIC": 1.6, "SEISMIC": 1.6,
		"EXPLOSION": 2.2, "FIRE": 1.5, "ACID": 2.0, "LIGHTNING": 1.0, "COLD": 0.5,
	},
	"CERAMIC": {
		"MELEE": 1.4, "KINETIC": 1.5, "HEAVY_KINETIC": 2.0, "SEISMIC": 2.2,
		"EXPLOSION": 2.5, "FIRE": 0.6, "ACID": 1.6, "LIGHTNING": 1.2, "COLD": 0.8,
	},
	"CRYSTAL": {
		"MELEE": 0.85, "KINETIC": 1.0, "HEAVY_KINETIC": 1.8, "SEISMIC": 2.2,
		"EXPLOSION": 2.0, "FIRE": 0.5, "ACID": 1.8, "LIGHTNING": 0.25, "COLD": 0.9,
	},
	"STONE": {
		"MELEE": 0.35, "KINETIC": 0.70, "HEAVY_KINETIC": 1.65, "SEISMIC": 2.5,
		"EXPLOSION": 2.0, "FIRE": 0.35, "ACID": 1.8, "LIGHTNING": 0.30, "COLD": 0.35,
	},
	"REINFORCED_STONE": {
		"MELEE": 0.22, "KINETIC": 0.50, "HEAVY_KINETIC": 1.45, "SEISMIC": 2.3,
		"EXPLOSION": 1.9, "FIRE": 0.25, "ACID": 1.65, "LIGHTNING": 0.22, "COLD": 0.25,
	},
	"IRON": {
		"MELEE": 0.30, "KINETIC": 0.60, "HEAVY_KINETIC": 1.55, "SEISMIC": 1.85,
		"EXPLOSION": 1.85, "FIRE": 0.25, "ACID": 2.5, "LIGHTNING": 1.45, "COLD": 0.30,
	},
}

func _init(host: Node2D) -> void:
	m = host

func clear_floor_state() -> void:
	wall_state.clear()
	door_state.clear()
	clutter_by_tile.clear()
	all_clutter.clear()
	_clutter_uid = 0

# ==============================================================================
# Material Queries & Structural State Lazy Initialization
# ==============================================================================

func is_outer_rim(p: Vector2i) -> bool:
	return p.x <= 0 or p.y <= 0 or p.x >= m.map_w - 1 or p.y >= m.map_h - 1

func get_wall_material_and_hp(p: Vector2i) -> Dictionary:
	var wkind: String = str(m.walls.get(p, "SOLID_STONE"))
	if is_outer_rim(p):
		return {"material": "REINFORCED_STONE", "max_hp": 120, "title": "Reinforced Bedrock Wall"}
	if wkind == "CRACKED_WALL":
		return {"material": "STONE", "max_hp": 18, "title": "Cracked Stone Wall"}
	if wkind in ["PORTCULLIS", "PORTCULLIS_GATE"]:
		return {"material": "IRON", "max_hp": 55, "title": "Wrought-Iron Portcullis"}
	if wkind == "MOSS_WALL":
		return {"material": "STONE", "max_hp": 52, "title": "Mossy Stone Wall"}
	if wkind == "WATER_GRATE":
		return {"material": "IRON", "max_hp": 48, "title": "Aqueduct Sluice Wall"}
	if wkind == "OIL_PIPE":
		return {"material": "IRON", "max_hp": 46, "title": "Pressurized Oil Pipe Wall"}
	var bd: int = int(m.get("depth")) if (m != null and m.get("depth") != null) else 0
	var default_title: String = "Cathedral Stone Wall"
	if bd >= 13:
		default_title = "Obsidian Foundry Wall"
	elif bd >= 10:
		default_title = "Mirror Catacomb Wall"
	elif bd >= 7:
		default_title = "Basalt Cistern Wall"
	elif bd >= 4:
		default_title = "Ember Crypt Wall"
	return {"material": "STONE", "max_hp": 60, "title": default_title}

func get_wall_info(p: Vector2i) -> Dictionary:
	if not m.walls.has(p):
		return {}
	if not wall_state.has(p):
		var spec: Dictionary = get_wall_material_and_hp(p)
		wall_state[p] = {
			"hp": int(spec["max_hp"]),
			"max_hp": int(spec["max_hp"]),
			"material": str(spec["material"]),
			"title": str(spec["title"]),
			"heat": 0,
			"cold": 0,
			"acid_softened": false,
			"cracked": (str(m.walls.get(p, "")) == "CRACKED_WALL"),
		}
	return wall_state[p]

func get_door_info(p: Vector2i) -> Dictionary:
	if not m.doors.has(p):
		return {}
	if not door_state.has(p):
		var d_mat: String = str(m.doors[p].get("material", "WOOD"))
		var max_h: int = 45 if d_mat == "IRON" else 16
		door_state[p] = {
			"hp": max_h,
			"max_hp": max_h,
			"material": "IRON" if d_mat == "IRON" else "WOOD",
			"heat": 0,
			"cold": 0,
			"acid_softened": false,
			"burning": false,
		}
	return door_state[p]

func get_prop_material(ent: Dictionary) -> String:
	var pk: String = str(ent.get("prop_kind", ""))
	match pk:
		"OIL_CASK": return "WOOD"
		"BOULDER", "CRUMBLING_PILLAR", "SHRINE", "STATUE": return "STONE"
		"FORGE_ANVIL", "BRAZIER", "SNUFFED_BRAZIER", "CROWN": return "IRON"
		"PRISM", "ARC_PYLON": return "CRYSTAL"
		_: return "STONE"

func compute_material_damage(base_dmg: int, material: String, dmg_type: String, acid_softened: bool = false) -> int:
	if base_dmg <= 0:
		return 0
	var table: Dictionary = MATERIAL_MULT.get(material, MATERIAL_MULT["STONE"])
	var mult: float = float(table.get(dmg_type, 1.0))
	if acid_softened and dmg_type in ["MELEE", "KINETIC", "HEAVY_KINETIC", "SEISMIC", "EXPLOSION"]:
		mult *= 1.85
	var out_d: int = int(round(float(base_dmg) * mult))
	return maxi(1, out_d)

func _material_weakness_hint(material: String) -> String:
	match material:
		"WOOD": return "Weak to Fire (Ignites!), Acid, Explosions & Blades"
		"CERAMIC": return "Fragile — Shatters on any Strike, Kick, or Tremor"
		"CRYSTAL": return "Shatters under Seismic, Explosions, Acid, or Heavy Kinetic (Arc Burst!)"
		"IRON": return "Resists Fire · Melts under Vitriol Acid (2.5×), Thermal Shock, Lightning, Explosions & Seismic"
		"REINFORCED_STONE": return "Ultra-Hard Bedrock · Weak to Seismic Quakes, Acid + Smash, Explosions & Thermal Shock"
		_: return "Weak to Seismic Quakes (2.5×), Explosions (2×), Acid (Softens!), Heavy Boulders & Thermal Shock"

# ==============================================================================
# 1. UNIVERSAL WALL DESTRUCTION (ANY WALL ON THE MAP!)
# ==============================================================================

func damage_wall_at(p: Vector2i, raw_dmg: int, dmg_type: String = "MELEE", hit_dir: Vector2i = Vector2i.ZERO, silent_chip: bool = false) -> bool:
	if m == null or not m.walls.has(p):
		return false
	if p.x < 0 or p.y < 0 or p.x >= m.map_w or p.y >= m.map_h:
		return false
	if raw_dmg <= 0:
		return false

	# If wall has an unruptured pipe/grate hazard, high-impact hits rupture it first while also damaging the masonry!
	if m.wall_hazards.has(p) and not bool(m.wall_hazards[p].get("ruptured", false)):
		if dmg_type in ["MELEE", "KINETIC", "HEAVY_KINETIC", "EXPLOSION", "SEISMIC", "LIGHTNING", "ACID"]:
			m._rupture_wall_hazard(p)

	var ws: Dictionary = get_wall_info(p)
	var mat: String = str(ws["material"])
	var thermal_shock_bonus: int = 0

	# Track Thermal Shock (Superheated Fire/Explosion <-> Freezing Cold/Water shatters Stone & Iron!)
	if dmg_type in ["FIRE", "EXPLOSION"]:
		if int(ws["cold"]) > 0:
			thermal_shock_bonus = 30 if mat == "REINFORCED_STONE" else (28 if mat == "IRON" else 26)
			ws["cold"] = 0
			ws["heat"] = 1
		else:
			ws["heat"] = mini(3, int(ws["heat"]) + (2 if dmg_type == "EXPLOSION" else 1))
	elif dmg_type == "COLD":
		if int(ws["heat"]) > 0:
			thermal_shock_bonus = 30 if mat == "REINFORCED_STONE" else (28 if mat == "IRON" else 26)
			ws["heat"] = 0
			ws["cold"] = 1
		else:
			ws["cold"] = mini(2, int(ws["cold"]) + 1)

	var newly_softened: bool = false
	if dmg_type == "ACID" and not bool(ws["acid_softened"]):
		ws["acid_softened"] = true
		newly_softened = true

	var dmg: int = compute_material_damage(raw_dmg, mat, dmg_type, bool(ws["acid_softened"]))
	if thermal_shock_bonus > 0:
		dmg += thermal_shock_bonus
		m.combo.register_link("THERMAL SHOCK FRACTURE")
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("THERMAL_SHOCK", float(dmg), "Thermal Fracture")
		m.sfx.play_at("pillar_crumble", m._grid_to_world(p), -6.0, 1.22)
		m._spawn_hit_sparks(p, Color("#67e8f9"), 16)
		m._spawn_popup(p, "❄🔥 THERMAL SHOCK -%d!" % dmg, Color("#67e8f9"))
		m._log("❄🔥 Thermal Shock violently fractured the %s (-%d HP)!" % [str(ws["title"]), dmg])

	ws["hp"] = int(ws["hp"]) - dmg
	var hp_now: int = int(ws["hp"])
	var max_h: int = maxi(1, int(ws["max_hp"]))
	var hp_ratio: float = float(hp_now) / float(max_h)

	if hp_now <= 0:
		if bool(ws.get("acid_softened", false)) and m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("ACID_SOFTEN_BREACH", float(dmg), "Acid-Softened Breach")
		breach_any_wall(p, dmg_type, hit_dir)
		return true

	# Transition intact stone walls into visibly CRACKED state once weakened below 45% HP!
	var wkind_now: String = str(m.walls.get(p, "SOLID_STONE"))
	if not bool(ws["cracked"]) and hp_ratio <= 0.45:
		ws["cracked"] = true
		if wkind_now in ["SOLID_STONE", "MOSS_WALL"] and not is_outer_rim(p):
			m.walls[p] = "CRACKED_WALL"
			_refresh_2d_wall_sprite(p)
			m.mark_arch_tile_dirty(p)
		m.sfx.play_at("iron_wall_clank" if mat == "IRON" else "pillar_crumble", m._grid_to_world(p), -8.5, 1.18)
		m._spawn_hit_sparks(p, Color("#fbbf24"), 10)
		m._spawn_popup(p, "⛏ %s CRACKING! (%d/%d)" % [str(ws["title"]).to_upper(), hp_now, max_h], Color("#fbbf24"))
	elif newly_softened:
		m.sfx.play_at("acid_sizzle", m._grid_to_world(p), -8.5)
		m._spawn_hit_sparks(p, Color("#84cc16"), 10)
		m._spawn_popup(p, "🧪 CORRODED (%d/%d)" % [hp_now, max_h], Color("#84cc16"))
	elif not silent_chip and thermal_shock_bonus <= 0:
		var sp_col: Color = Color("#84cc16") if dmg_type == "ACID" else (Color("#38bdf8") if dmg_type == "LIGHTNING" else (Color("#fb923c") if dmg_type in ["FIRE", "EXPLOSION"] else Color("#cbd5e1")))
		m._spawn_hit_sparks(p, sp_col, 7 if dmg >= 6 else 4)
		if dmg >= 4 or dmg_type in ["ACID", "SEISMIC", "EXPLOSION", "HEAVY_KINETIC"]:
			var tag: String = "🧪" if dmg_type == "ACID" else ("💥" if dmg_type in ["EXPLOSION", "SEISMIC"] else ("⚡" if dmg_type == "LIGHTNING" else "⛏"))
			m._spawn_popup(p, "%s WALL -%d (%d/%d)" % [tag, dmg, hp_now, max_h], sp_col)
		else:
			m._spawn_popup(p, "⛏ -%d (%d/%d)" % [dmg, hp_now, max_h], Color("#94a3b8"))
		if m.diorama_3d != null and m.diorama_3d.active:
			m.diorama_3d.spawn_debris_3d(p, "IRON" if mat == "IRON" else "STONE", 3 if dmg >= 6 else 2, Vector2(hit_dir))

	# Tint 2D sprite & sync 3D wall damage overlay (glowing fissures / acid pitting / heated stone!)
	_apply_2d_wall_wear(p, ws)
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("sync_wall_wear_3d"):
		m.diorama_3d.sync_wall_wear_3d(p, ws)
	return false

func breach_any_wall(p: Vector2i, reason: String = "BREACH", hit_dir: Vector2i = Vector2i.ZERO) -> void:
	if m == null or not m.walls.has(p):
		return
	var was_outer: bool = is_outer_rim(p)
	var old_kind: String = str(m.walls.get(p, "SOLID_STONE"))
	var ws: Dictionary = wall_state.get(p, {})
	var mat: String = str(ws.get("material", "IRON" if old_kind in ["PORTCULLIS", "PORTCULLIS_GATE"] else "STONE"))
	var was_cracked: bool = (old_kind == "CRACKED_WALL")

	# If wall had unruptured pipe/grate, unleash its flood surge on breach!
	if m.wall_hazards.has(p) and not bool(m.wall_hazards[p].get("ruptured", false)):
		m._rupture_wall_hazard(p)
	m.wall_hazards.erase(p)

	# Remove wall from logical grid & free 2D wall node
	m.walls.erase(p)
	wall_state.erase(p)
	if m.wall_nodes.has(p):
		var raw_wn: Variant = m.wall_nodes[p]
		if is_instance_valid(raw_wn):
			(raw_wn as Node).queue_free()
		m.wall_nodes.erase(p)

	# Prune any wall sconces that were mounted on this destroyed wall
	for si in range(m.wall_sconces.size() - 1, -1, -1):
		if m.wall_sconces[si].get("pos") == p:
			m.wall_sconces.remove_at(si)

	# Determine elevation of newly carved tile (highest walkable open neighbor, or Abyssal Chasm if outer bedrock rim!)
	if was_outer:
		m.chasms[p] = true
		m.elevation[p] = 0
		if m.surface_layer != null and is_instance_valid(m.surface_layer) and m.art != null and m.art.chasm_tex != null:
			var ch_spr := Sprite2D.new()
			ch_spr.texture = m.art.chasm_tex
			ch_spr.scale = Vector2(0.5, 0.5)
			ch_spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			if m.chasm_mat != null:
				ch_spr.material = m.get_chasm_rim_material(p)
			ch_spr.position = m._grid_to_world(p)
			m.surface_layer.add_child(ch_spr)
			m.surface_nodes[p] = ch_spr
	else:
		var best_elev: int = 1
		var found_adj: bool = false
		for nd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var np: Vector2i = p + nd
			if np.x >= 0 and np.y >= 0 and np.x < m.map_w and np.y < m.map_h and not m.walls.has(np) and not m.chasms.has(np):
				var ne: int = int(m.elevation.get(np, 1))
				if not found_adj or ne > best_elev:
					best_elev = ne
					found_adj = true
		m.elevation[p] = best_elev
		_ensure_2d_floor_at(p, best_elev)

	# Refresh neighboring 2D walls (outer collar tiles bordering the new opening become full walls!)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var np2 := p + Vector2i(dx, dy)
			if m.walls.has(np2) and not m.wall_nodes.has(np2):
				m.wall_nodes[np2] = m._spawn_wall_with_occluder(np2)
			elif m.walls.has(np2):
				_refresh_2d_wall_sprite(np2)

	# Juice, audio, debris, shockwave & logging!
	var is_iron_w: bool = (mat == "IRON")
	var wall_w: Vector2 = m._grid_to_world(p)
	if m.sfx != null:
		m.sfx.play_at("iron_wall_clank" if is_iron_w else "pillar_crumble", wall_w, -5.0, 0.84 if was_outer else 1.0)
		m.sfx.trigger_door_spill(wall_w, true)
	m.shake_strength = maxf(m.shake_strength, 7.8 if was_outer else (6.5 if not was_cracked else 5.2))
	m._spawn_hit_sparks(p, Color("#38bdf8") if is_iron_w else Color("#e2e8f0"), 24)
	m._spawn_rubble_debris(p, 6 if was_outer else 4)
	m._spawn_shockwave(p, 165.0 if not was_cracked else 140.0, Color(0.95, 0.82, 0.58, 0.56), 0.022)
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_debris_3d(p, "IRON" if is_iron_w else "STONE", 16 if not was_cracked else 12, Vector2(hit_dir))
		if m.diorama_3d.has_method("clear_wall_wear_3d"):
			m.diorama_3d.clear_wall_wear_3d(p)
	# Always mark tile dirty (coalesced incremental chunk rebuild in 3D + FluidPhysics drainage cache invalidation!)
	m.mark_arch_tile_dirty(p)

	if was_outer:
		m.combo.register_link("BEDROCK ABYSS BREACH!")
		m._spawn_popup(p, "🌋 BEDROCK BREACHED → CHASM!", Color("#fde047"))
		m._log("🌋 Unbelievable! You shattered the outer bedrock rim — exposing a sheer Abyssal Chasm drop!")
	elif is_iron_w:
		m.combo.register_link("PORTCULLIS SHATTERED")
		m._spawn_popup(p, "💥 PORTCULLIS DESTROYED!", Color("#fde047"))
		m._log("💥 Heavy wrought-iron Portcullis melted/shattered apart (%s)!" % reason)
	elif not was_cracked:
		m.combo.register_link("SOLID WALL DEMOLISHED")
		m._spawn_popup(p, "💥 SOLID WALL DEMOLISHED!", Color("#fde047"))
		m._log("💥 Solid cathedral masonry collapsed into rubble (%s), carving a brand-new passage!" % reason)
	else:
		m._spawn_popup(p, "💥 WALL BREACHED!", Color("#fde047"))
		m._log("💥 Cracked stone wall shattered open, revealing a new flank!")

	# Leave a lingering dust/smoke cloud on non-chasm breached tiles if empty!
	if not was_outer and str(m.surfaces.get(p, "")) == "":
		m.surfaces[p] = "SMOKE"
		m.steam_timers[p] = 2
		m._set_surface(p, "SMOKE")

	m.queue_noise_alert(p, 12.0)
	m._wake_adjacent_dormant_fluids(p)
	m.mark_nav_dirty()
	m.mark_fov_dirty()

func _ensure_2d_floor_at(p: Vector2i, elev: int) -> void:
	if m.floor_nodes.has(p) or m.floor_layer == null or not is_instance_valid(m.floor_layer) or m.art == null:
		return
	var spr := Sprite2D.new()
	var v_idx: int = absi(p.x * 7 + p.y * 13)
	if elev >= 2 and m.art.floor_high_variants.size() > 0:
		spr.texture = m.art.floor_high_variants[v_idx % m.art.floor_high_variants.size()]
		spr.z_index = 2
	elif elev <= 0 and m.art.floor_sunken_variants.size() > 0:
		spr.texture = m.art.floor_sunken_variants[v_idx % m.art.floor_sunken_variants.size()]
		spr.z_index = -2
	elif m.art.floor_variants.size() > 0:
		spr.texture = m.art.floor_variants[v_idx % m.art.floor_variants.size()]
		spr.z_index = 0
	spr.scale = Vector2(0.5, 0.5)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if m.stone_mat != null:
		spr.material = m.stone_mat
	spr.position = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(elev))
	m.add_batched_floor_sprite(spr, "floor")
	m.floor_nodes[p] = [spr]
	m.arch.build_tile_cliffs(p)

func _refresh_2d_wall_sprite(p: Vector2i) -> void:
	if not m.walls.has(p):
		return
	if m.wall_nodes.has(p) and is_instance_valid(m.wall_nodes[p]):
		m.wall_nodes[p].queue_free()
	m.wall_nodes[p] = m._spawn_wall_with_occluder(p)
	if wall_state.has(p):
		_apply_2d_wall_wear(p, wall_state[p])

func _apply_2d_wall_wear(p: Vector2i, ws: Dictionary) -> void:
	if not m.wall_nodes.has(p) or not is_instance_valid(m.wall_nodes[p]):
		return
	var wn: Node2D = m.wall_nodes[p]
	var spr: Variant = wn.get_meta("wall_sprite", null)
	if not is_instance_valid(spr) or not (spr is CanvasItem):
		return
	var pct: float = clampf(float(ws["hp"]) / maxf(1.0, float(ws["max_hp"])), 0.0, 1.0)
	var col := Color(lerpf(0.65, 1.0, pct), lerpf(0.62, 1.0, pct), lerpf(0.62, 1.0, pct), 1.0)
	if bool(ws.get("acid_softened", false)):
		col = col.lerp(Color(0.68, 1.12, 0.48, 1.0), 0.42)
	elif int(ws.get("heat", 0)) > 0:
		col = col.lerp(Color(1.30, 0.72, 0.44, 1.0), 0.38)
	(spr as CanvasItem).modulate = col

# ==============================================================================
# 2. UNIVERSAL DOOR DESTRUCTION (BOTH WOOD AND IRON DOORS!)
# ==============================================================================

func damage_door_at(p: Vector2i, raw_dmg: int, dmg_type: String = "MELEE", hit_dir: Vector2i = Vector2i.ZERO) -> bool:
	if m == null or not m.doors.has(p) or raw_dmg <= 0:
		return false
	var ds: Dictionary = get_door_info(p)
	var mat: String = str(ds["material"])
	var thermal_bonus: int = 0

	if dmg_type in ["FIRE", "EXPLOSION"]:
		if int(ds["cold"]) > 0:
			thermal_bonus = 24
			ds["cold"] = 0
			ds["heat"] = 1
		else:
			ds["heat"] = mini(3, int(ds["heat"]) + 1)
	elif dmg_type == "COLD":
		if int(ds["heat"]) > 0:
			thermal_bonus = 24
			ds["heat"] = 0
			ds["cold"] = 1
		else:
			ds["cold"] = mini(2, int(ds["cold"]) + 1)

	if dmg_type == "ACID":
		ds["acid_softened"] = true

	# Wooden doors ignite on Fire & keep burning!
	if mat == "WOOD" and dmg_type == "FIRE" and not bool(ds["burning"]):
		ds["burning"] = true
		if not m.burn_fuel_timers.has(p):
			m.burn_fuel_timers[p] = 2

	var dmg: int = compute_material_damage(raw_dmg, mat, dmg_type, bool(ds["acid_softened"])) + thermal_bonus
	ds["hp"] = int(ds["hp"]) - dmg
	var hp_now: int = int(ds["hp"])
	var max_h: int = maxi(1, int(ds["max_hp"]))

	if hp_now <= 0:
		destroy_door_at(p, dmg_type, hit_dir)
		if thermal_bonus > 0:
			var w_tsd: Variant = m.get("wow")
			if w_tsd != null:
				w_tsd.on_thermal_shock(p)
		return true

	var sp_col: Color = Color("#84cc16") if dmg_type == "ACID" else (Color("#38bdf8") if dmg_type == "LIGHTNING" else (Color("#fb923c") if dmg_type in ["FIRE", "EXPLOSION"] else Color("#fbbf24")))
	m._spawn_hit_sparks(p, sp_col, 8)
	if mat == "IRON":
		m.sfx.play_at("acid_sizzle" if dmg_type == "ACID" else "iron_wall_clank", m._grid_to_world(p), -7.0)
	else:
		m.sfx.play_at("wood_crack", m._grid_to_world(p), -7.0)
	if thermal_bonus > 0:
		m.combo.register_link("THERMAL SHOCK DOOR")
		m._spawn_popup(p, "❄🔥 DOOR SHATTERED -%d (%d/%d)" % [dmg, hp_now, max_h], Color("#67e8f9"))
		var w_ts: Variant = m.get("wow")
		if w_ts != null:
			w_ts.on_thermal_shock(p)
	elif dmg_type == "ACID" and mat == "IRON":
		m._spawn_popup(p, "🧪 IRON MELTING -%d (%d/%d)" % [dmg, hp_now, max_h], Color("#84cc16"))
	elif dmg_type == "FIRE" and mat == "IRON":
		m._spawn_popup(p, "🔥 IRON SUPERHEATED (%d/%d)" % [hp_now, max_h], Color("#fb923c"))
	else:
		m._spawn_popup(p, "🚪 -%d (%d/%d)" % [dmg, hp_now, max_h], sp_col)
	if m.doors.has(p) and is_instance_valid(m.doors[p].get("sprite")):
		var dsp: CanvasItem = m.doors[p]["sprite"]
		var pct_d: float = clampf(float(hp_now) / float(max_h), 0.25, 1.0)
		dsp.modulate = Color(0.62, 1.15, 0.45, 1.0) if bool(ds["acid_softened"]) else Color(1.0, pct_d, pct_d, 1.0)
	return false

func destroy_door_at(p: Vector2i, reason: String = "SMASH", hit_dir: Vector2i = Vector2i.ZERO) -> void:
	if m == null or not m.doors.has(p):
		return
	var d_mat: String = str(m.doors[p].get("material", "WOOD"))
	var was_closed: bool = not bool(m.doors[p].get("open", false))
	var raw_dn: Variant = m.doors[p].get("node")
	if is_instance_valid(raw_dn):
		(raw_dn as Node).queue_free()
	m.doors.erase(p)
	door_state.erase(p)
	m.burn_fuel_timers.erase(p)

	var is_iron: bool = (d_mat == "IRON")
	var d_w: Vector2 = m._grid_to_world(p)
	if m.sfx != null:
		m.sfx.play_at("iron_wall_clank" if is_iron else "wood_collapse", d_w, -5.0, 0.85 if is_iron else 1.0)
		if was_closed:
			m.sfx.trigger_door_spill(d_w, true)
	m.shake_strength = maxf(m.shake_strength, 6.0 if is_iron else 4.6)
	m._spawn_hit_sparks(p, Color("#84cc16") if reason == "ACID" else (Color("#38bdf8") if is_iron else Color("#fb923c")), 18)
	if is_iron:
		m._spawn_rubble_debris(p, 4)
		m.combo.register_link("IRON DOOR DESTROYED")
		var msg_i: String = "🧪 IRON DOOR MELTED!" if reason == "ACID" else "💥 IRON DOOR BLOWN OFF HINGES!"
		m._spawn_popup(p, msg_i, Color("#84cc16") if reason == "ACID" else Color("#fde047"))
		m._log("💥 Heavy Iron Door completely destroyed (%s)!" % reason)
	else:
		m._spawn_wood_splinters(p)
		m.combo.register_link("WOOD DOOR SHATTERED")
		var msg_w: String = "🧪 DOOR DISSOLVED!" if reason == "ACID" else ("🔥 DOOR BURNED TO ASH!" if reason == "FIRE" else "💥 DOOR SHATTERED!")
		m._spawn_popup(p, msg_w, Color("#84cc16") if reason == "ACID" else Color("#fb923c"))
		m._log("💥 Wooden Door shattered (%s)!" % reason)
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_debris_3d(p, "IRON" if is_iron else "WOOD", 12, Vector2(hit_dir))
	m._wake_adjacent_dormant_fluids(p)
	m.mark_fluid_geom_dirty()
	m.mark_nav_dirty()
	m.mark_fov_dirty()

# ==============================================================================
# 3. UNIVERSAL INTERACTIVE PROP DAMAGE & EPIC DESTRUCTION PAYOFFS
# ==============================================================================

func damage_prop(ent: Dictionary, raw_dmg: int, dmg_type: String = "MELEE", hit_dir: Vector2i = Vector2i.ZERO) -> bool:
	if m == null or ent.is_empty() or ent.get("kind") != "PROP" or int(ent.get("hp", 0)) <= 0 or raw_dmg <= 0:
		return false
	var pk: String = str(ent.get("prop_kind", ""))
	var ep: Vector2i = ent["pos"]
	var mat: String = get_prop_material(ent)

	# Special immediate reactions for volatile/fragile props
	if pk == "OIL_CASK":
		if dmg_type in ["FIRE", "EXPLOSION", "LIGHTNING"]:
			m._detonate_oil_cask(ent, 1, 14)
			return true
		elif dmg_type in ["MELEE", "HEAVY_KINETIC", "ACID", "SEISMIC"]:
			m._rupture_oil_cask_at(ent, ep, false)
			return true

	# Thermal shock tracking on durable props (Boulder, Forge Anvil, Shrine, Prism, Brazier, Statue)
	var thermal_bonus: int = 0
	if dmg_type in ["FIRE", "EXPLOSION"]:
		if int(ent.get("cold_stacks", 0)) > 0:
			thermal_bonus = 24
			ent["cold_stacks"] = 0
			ent["heat_stacks"] = 1
		else:
			ent["heat_stacks"] = mini(3, int(ent.get("heat_stacks", 0)) + 1)
	elif dmg_type == "COLD":
		if int(ent.get("heat_stacks", 0)) > 0:
			thermal_bonus = 24
			ent["heat_stacks"] = 0
			ent["cold_stacks"] = 1
		else:
			ent["cold_stacks"] = mini(2, int(ent.get("cold_stacks", 0)) + 1)

	if dmg_type == "ACID":
		ent["acid_softened"] = true

	var dmg: int = compute_material_damage(raw_dmg, mat, dmg_type, bool(ent.get("acid_softened", false))) + thermal_bonus
	var col: Color = Color("#84cc16") if dmg_type == "ACID" else (Color("#67e8f9") if thermal_bonus > 0 else (Color("#fb923c") if dmg_type in ["FIRE", "EXPLOSION", "SEISMIC"] else Color("#fbbf24")))
	var lbl: String = "❄🔥 THERMAL -%d!" % dmg if thermal_bonus > 0 else ("🧪 MELT -%d" % dmg if dmg_type == "ACID" else ("💥 -%d" % dmg))
	var is_kin: bool = dmg_type in ["KINETIC", "HEAVY_KINETIC", "SEISMIC", "MELEE"]

	# If this kills a special prop, record destruction source & direction before _damage_entity dissolves it!
	ent["last_destroy_type"] = dmg_type
	ent["last_destroy_dir"] = hit_dir
	m._damage_entity(ent, dmg, col, lbl, is_kin)

	if int(ent.get("hp", 0)) <= 0:
		return true

	# Visual wear tint on damaged durable props (cracked stone / melted green iron / heated glow!)
	if ent.get("prop_rig3d") != null and is_instance_valid(ent["prop_rig3d"]) and m.diorama_3d != null:
		var pct_p: float = clampf(float(ent["hp"]) / maxf(1.0, float(ent.get("max_hp", 1))), 0.2, 1.0)
		if bool(ent.get("acid_softened", false)):
			m.diorama_3d._tint_prop_3d_materials(ent["prop_rig3d"], Color(0.68, 1.15, 0.48))
		elif int(ent.get("heat_stacks", 0)) > 0:
			m.diorama_3d._tint_prop_3d_materials(ent["prop_rig3d"], Color(1.32, 0.72, 0.42))
		elif pct_p < 0.65:
			m.diorama_3d._tint_prop_3d_materials(ent["prop_rig3d"], Color(0.76, 0.72, 0.70))
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_debris_3d(ep, "IRON" if mat == "IRON" else ("CRYSTAL" if mat == "CRYSTAL" else "STONE"), 3, Vector2(hit_dir))
	return false

func on_prop_destroyed_payoff(ent: Dictionary, pos_dead: Vector2i) -> void:
	## Called from Main._damage_entity right after any PROP reaches 0 HP and is removed!
	var pk: String = str(ent.get("prop_kind", ""))
	var reason: String = str(ent.get("last_destroy_type", "SMASH"))
	var hdir: Vector2i = ent.get("last_destroy_dir", Vector2i.ZERO)
	if m.diorama_3d != null and m.diorama_3d.active:
		var deb_k: String = "IRON" if pk in ["FORGE_ANVIL", "BRAZIER", "SNUFFED_BRAZIER", "CROWN"] else ("CRYSTAL" if pk in ["PRISM", "ARC_PYLON"] else "STONE")
		m.diorama_3d.spawn_debris_3d(pos_dead, deb_k, 14 if pk in ["FORGE_ANVIL", "BOULDER", "SHRINE"] else 10, Vector2(hdir))

	match pk:
		"FORGE_ANVIL":
			# THE GTA TRAIN PAYOFF: Shattering an immovable Forge Anvil erupts in a Molten Slag Supernova!
			m.combo.register_link("ANVIL SHATTERED!")
			m.sfx.play_at("boom", m._grid_to_world(pos_dead), -4.5, 0.78)
			m.shake_strength = maxf(m.shake_strength, 8.8)
			m._spawn_shockwave(pos_dead, 190.0, Color(1.0, 0.68, 0.18, 0.65), 0.025)
			m._spawn_scorch_scar(pos_dead, 1.55)
			m._spawn_hit_sparks(pos_dead, Color("#fde047"), 30)
			m._spawn_popup(pos_dead, "⚒💥 ANVIL SHATTERED! MOLTEN SUPERNOVA!", Color("#fde047"))
			m._log("⚒💥 LEGENDARY! You actually shattered the Heavy Iron Forge Anvil — unleashing a Molten Slag Supernova (+25 Slag)!")
			m.xp_total += 25
			m._refresh_hud()
			if m.realtime != null:
				m.realtime.refund_focus(45.0)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var tp: Vector2i = pos_dead + Vector2i(dx, dy)
					if not m.walls.has(tp) and not m.chasms.has(tp):
						if str(m.surfaces.get(tp, "")) == "OIL":
							m._ignite_connected_oil(tp, 14)
						elif str(m.surfaces.get(tp, "")) != "WET":
							m._set_surface(tp, "BURNING")
						var vic: Dictionary = m._get_entity_at(tp)
						if not vic.is_empty() and vic.get("kind") == "MONSTER":
							m._damage_entity(vic, 14, Color("#fde047"), "⚒ MOLTEN SHRAPNEL -14!", true)
			if m.realtime_mode and m.realtime != null:
				m.realtime.apply_blast_wave_3d(pos_dead, 2.8, 420.0)
			var w_as: Variant = m.get("wow")
			if w_as != null:
				w_as.on_anvil_shattered(pos_dead)
		"BOULDER":
			# Shattering a Granite Boulder bursts radial stone shrapnel damaging adjacent foes!
			m.combo.register_link("BOULDER SHATTERED")
			m.sfx.play_at("pillar_crumble", m._grid_to_world(pos_dead), -6.0, 1.05)
			m.shake_strength = maxf(m.shake_strength, 5.4)
			m._spawn_rubble_debris(pos_dead, 5)
			m._spawn_shockwave(pos_dead, 130.0, Color(0.84, 0.78, 0.68, 0.45), 0.018)
			m._spawn_popup(pos_dead, "🪨💥 BOULDER SHATTERED!", Color("#fde047"))
			m._log("🪨 Granite Boulder cracked apart in a radial shrapnel burst (%s)!" % reason)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var tp_b: Vector2i = pos_dead + Vector2i(dx, dy)
					var vb: Dictionary = m._get_entity_at(tp_b)
					if not vb.is_empty() and vb.get("kind") == "MONSTER":
						m._damage_entity(vb, 7, Color("#fbbf24"), "🪨 SHRAPNEL -7!", true)
		"PRISM", "ARC_PYLON":
			# Shattering a Prism or Arc Pylon unleashes a 360° Arc-Crystal Burst!
			m.combo.register_link("CRYSTAL ARC SHATTER")
			m.sfx.play_at("prism", m._grid_to_world(pos_dead), -5.0, 1.32)
			m.shake_strength = maxf(m.shake_strength, 5.2)
			m._spawn_shockwave(pos_dead, 150.0, Color(0.28, 0.84, 1.0, 0.58), 0.020)
			m._spawn_hit_sparks(pos_dead, Color("#38bdf8"), 22)
			m._spawn_popup(pos_dead, "◇⚡ CRYSTAL SHATTER BURST!", Color("#38bdf8"))
			m._log("◇⚡ Arcane %s shattered in a crackling 360° crystal discharge!" % ("Pylon" if pk == "ARC_PYLON" else "Prism"))
			var cond_s: Dictionary = {}
			var anv_s: Dictionary = {}
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var tp_c: Vector2i = pos_dead + Vector2i(dx, dy)
					if str(m.surfaces.get(tp_c, "")) == "WET" and not cond_s.has(tp_c):
						m._trigger_wet_conduction(tp_c, 7, cond_s, anv_s)
					var vc: Dictionary = m._get_entity_at(tp_c)
					if not vc.is_empty() and vc.get("kind") == "MONSTER":
						m._play_electrocute_fx(vc, 1)
						m._damage_entity(vc, 8, Color("#38bdf8"), "⚡ SHARD ARC -8!")
		"BRAZIER":
			# Smashing a Lit Brazier blasts molten coals in a 3×3 radius!
			m.combo.register_link("BRAZIER SHATTERED")
			m.sfx.play_at("fire", m._grid_to_world(pos_dead), -6.5)
			m._spawn_hit_sparks(pos_dead, Color("#fb923c"), 20)
			m._spawn_popup(pos_dead, "🔥 COALS EXPLODED!", Color("#fb923c"))
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var tp_z: Vector2i = pos_dead + Vector2i(dx, dy)
					if m.walls.has(tp_z) or m.chasms.has(tp_z):
						continue
					var s_z: String = str(m.surfaces.get(tp_z, ""))
					if s_z == "OIL" or m.oil_slick.has(tp_z) or m.oil_film.has(tp_z):
						m._ignite_connected_oil(tp_z, 13)
					elif m.air_gases.has(tp_z):
						m._detonate_explosive_gas(tp_z, 12)
					elif s_z != "WET" and s_z != "ICE" and absi(dx) + absi(dy) <= 1:
						m._set_surface(tp_z, "BURNING")
		"SNUFFED_BRAZIER":
			m._spawn_hit_sparks(pos_dead, Color("#94a3b8"), 12)
			m._spawn_popup(pos_dead, "💥 BRAZIER SMASHED!", Color("#cbd5e1"))
		"SHRINE":
			# Desecrating a Leyline Shrine ruptures its arcane core (+Focus + Slag + Shockwave!)
			m.combo.register_link("LEYLINE RUPTURE!")
			m.sfx.play_at("prism", m._grid_to_world(pos_dead), -4.5, 0.72)
			m.shake_strength = maxf(m.shake_strength, 7.2)
			m._spawn_shockwave(pos_dead, 185.0, Color(0.84, 0.36, 1.0, 0.65), 0.024)
			m._spawn_hit_sparks(pos_dead, Color("#e879f9"), 28)
			m._spawn_popup(pos_dead, "🔮💥 LEYLINE RUPTURE! (+100% FOCUS)", Color("#e879f9"))
			m._log("🔮💥 You shattered the Leyline Shrine! Wild arcane energy surges into you (+100% Focus, +18 Slag)!")
			m.xp_total += 18
			m._refresh_hud()
			if m.realtime != null:
				m.realtime.refund_focus(100.0)
				m.realtime.apply_blast_wave_3d(pos_dead, 3.0, 410.0)
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var tp_sh: Vector2i = pos_dead + Vector2i(dx, dy)
					var vsh: Dictionary = m._get_entity_at(tp_sh)
					if not vsh.is_empty() and vsh.get("kind") == "MONSTER":
						m._damage_entity(vsh, 10, Color("#e879f9"), "🔮 RUPTURE -10!")
		"CROWN":
			# Even the Crown of the Crucible isn't fake-invincible — smashing it triggers Iconoclast Ascension!
			m.has_crown = true
			m.combo.register_link("ICONOCLAST ASCENSION!")
			m.sfx.play_at("boom", m._grid_to_world(pos_dead), -4.0, 0.90)
			m.shake_strength = maxf(m.shake_strength, 9.0)
			m._spawn_shockwave(pos_dead, 210.0, Color(1.0, 0.88, 0.32, 0.70), 0.026)
			m._spawn_popup(pos_dead, "👑💥 CROWN SHATTERED — REBEL ASCENSION!", Color("#fde047"))
			m._log("👑💥 You shattered the Crown of the Crucible itself! Absorbing its golden shards unseals your escape!")
			m.xp_total += 50
			m._refresh_hud()

# ==============================================================================
# 4. UNIVERSAL 3D FURNITURE, ROOM CLUTTER & STATUE DESTRUCTION
# ==============================================================================

func register_3d_clutter(dress_nodes: Array) -> void:
	clutter_by_tile.clear()
	all_clutter.clear()
	_clutter_uid = 0
	for item in dress_nodes:
		var raw_n: Variant = item.get("node")
		if not is_instance_valid(raw_n):
			continue
		var p: Vector2i = item.get("pos", Vector2i(-1, -1))
		var kind: String = str(item.get("kind", "crate"))
		var spec: Dictionary = _clutter_spec(kind)
		_clutter_uid += 1
		var n3 := raw_n as Node3D
		var w2 := Vector2(n3.position.x / 2.0 * float(TILE_SIZE), n3.position.z / 2.0 * float(TILE_SIZE))
		var entry := {
			"id": "clut_%d" % _clutter_uid,
			"pos": p,
			"kind": kind,
			"name": str(spec["name"]),
			"material": str(spec["material"]),
			"hp": int(spec["hp"]),
			"max_hp": int(spec["hp"]),
			"lit_candle": bool(spec["lit_candle"]),
			"slag_drop": int(spec["slag_drop"]),
			"burning": 0,
			"acid_softened": false,
			"heat": 0,
			"cold": 0,
			"destroyed": false,
			"node": n3,
			"flame_node": null,
			"world_3d": n3.position,
			"world_2d": w2,
		}
		all_clutter.append(entry)
		if not clutter_by_tile.has(p):
			clutter_by_tile[p] = []
		(clutter_by_tile[p] as Array).append(entry)

func _clutter_spec(kind: String) -> Dictionary:
	match kind:
		"crate": return {"name": "Timber Supply Crate", "material": "WOOD", "hp": 10, "lit_candle": false, "slag_drop": 1}
		"chest": return {"name": "Ironbound Coffer", "material": "WOOD", "hp": 16, "lit_candle": false, "slag_drop": 4}
		"bookshelf": return {"name": "Cathedral Bookshelf", "material": "WOOD", "hp": 14, "lit_candle": false, "slag_drop": 2}
		"gothic_altar": return {"name": "Candlelit Gothic Altar", "material": "WOOD", "hp": 18, "lit_candle": true, "slag_drop": 3}
		"wood_bucket": return {"name": "Oak Bucket", "material": "WOOD", "hp": 7, "lit_candle": false, "slag_drop": 0}
		"clay_pot": return {"name": "Terracotta Amphora", "material": "CERAMIC", "hp": 6, "lit_candle": false, "slag_drop": 1}
		"bronze_urn": return {"name": "Reliquary Bronze Urn", "material": "CERAMIC", "hp": 10, "lit_candle": false, "slag_drop": 3}
		"candelabra": return {"name": "Lit Brass Candelabra", "material": "CERAMIC", "hp": 8, "lit_candle": true, "slag_drop": 1}
		"gothic_statue": return {"name": "Warrior-Saint Statue", "material": "STONE", "hp": 50, "lit_candle": false, "slag_drop": 6}
		_: return {"name": "Dungeon Furniture", "material": "WOOD", "hp": 10, "lit_candle": false, "slag_drop": 0}

func get_living_clutter_at(p: Vector2i) -> Dictionary:
	if not clutter_by_tile.has(p):
		return {}
	for c in clutter_by_tile[p]:
		if not bool(c.get("destroyed", false)):
			return c
	return {}

func damage_clutter_at(p: Vector2i, raw_dmg: int, dmg_type: String = "MELEE", hit_dir: Vector2i = Vector2i.ZERO) -> int:
	if not clutter_by_tile.has(p) or raw_dmg <= 0:
		return 0
	var hit_cnt: int = 0
	for c in (clutter_by_tile[p] as Array).duplicate():
		if bool(c.get("destroyed", false)):
			continue
		if _damage_clutter_entry(c, raw_dmg, dmg_type, hit_dir):
			hit_cnt += 1
	return hit_cnt

func damage_clutter_in_cone(origin_w: Vector2, aim_dir: Vector2, reach_px: float, min_dot: float, raw_dmg: int, dmg_type: String = "MELEE") -> int:
	var hits: int = 0
	var dir_i := Vector2i(signi(int(round(aim_dir.x))), signi(int(round(aim_dir.y))))
	for c in all_clutter.duplicate():
		if bool(c.get("destroyed", false)):
			continue
		var cw: Vector2 = c["world_2d"]
		var to_c: Vector2 = cw - origin_w
		var dist: float = to_c.length()
		if dist > reach_px + 22.0:
			continue
		if dist > 18.0 and to_c.normalized().dot(aim_dir) < min_dot:
			continue
		if _damage_clutter_entry(c, raw_dmg, dmg_type, dir_i):
			hits += 1
	return hits

func damage_clutter_in_radius(center: Vector2i, radius_tiles: float, raw_dmg: int, dmg_type: String = "EXPLOSION") -> int:
	var cw_c: Vector2 = m._grid_to_world(center)
	var max_px: float = radius_tiles * float(TILE_SIZE) + 20.0
	var hits: int = 0
	for c in all_clutter.duplicate():
		if bool(c.get("destroyed", false)):
			continue
		var cw: Vector2 = c["world_2d"]
		var diff: Vector2 = cw - cw_c
		if diff.length() <= max_px:
			var hdir := Vector2i(signi(int(round(diff.x))), signi(int(round(diff.y))))
			if _damage_clutter_entry(c, raw_dmg, dmg_type, hdir):
				hits += 1
	return hits

func _damage_clutter_entry(c: Dictionary, raw_dmg: int, dmg_type: String, hit_dir: Vector2i) -> bool:
	if bool(c.get("destroyed", false)):
		return false
	var mat: String = str(c["material"])
	var thermal_bonus: int = 0
	if dmg_type in ["FIRE", "EXPLOSION"]:
		if int(c["cold"]) > 0:
			thermal_bonus = 20
			c["cold"] = 0
			c["heat"] = 1
		else:
			c["heat"] = mini(3, int(c["heat"]) + 1)
	elif dmg_type == "COLD":
		if int(c["heat"]) > 0:
			thermal_bonus = 20
			c["heat"] = 0
			c["cold"] = 1
		else:
			c["cold"] = mini(2, int(c["cold"]) + 1)

	if dmg_type == "ACID":
		c["acid_softened"] = true

	# Flammable wooden furniture catches fire and keeps burning!
	if mat == "WOOD" and dmg_type in ["FIRE", "EXPLOSION", "LIGHTNING"] and int(c["burning"]) <= 0:
		c["burning"] = 3
		_attach_clutter_fire_3d(c)
		m._spawn_popup(c["pos"], "🔥 %s ON FIRE!" % str(c["name"]).to_upper(), Color("#fb923c"))

	var dmg: int = compute_material_damage(raw_dmg, mat, dmg_type, bool(c["acid_softened"])) + thermal_bonus
	c["hp"] = int(c["hp"]) - dmg
	var p: Vector2i = c["pos"]

	if int(c["hp"]) <= 0:
		_destroy_clutter_entry(c, dmg_type, hit_dir)
		return true

	# Shake / flash damaged clutter node in 3D!
	var raw_n: Variant = c.get("node")
	if is_instance_valid(raw_n):
		var n3 := raw_n as Node3D
		var orig_p: Vector3 = c["world_3d"]
		var jolt := Vector3(float(hit_dir.x) * 0.08, 0.04, float(hit_dir.y) * 0.08)
		n3.position = orig_p + jolt
		var tw := m.create_tween()
		tw.tween_property(n3, "position", orig_p, 0.14).set_ease(Tween.EASE_OUT)
		if m.diorama_3d != null and bool(c["acid_softened"]):
			m.diorama_3d._tint_prop_3d_materials(n3, Color(0.66, 1.15, 0.44))
		elif m.diorama_3d != null and int(c["burning"]) > 0:
			m.diorama_3d._tint_prop_3d_materials(n3, Color(1.28, 0.72, 0.42))
	m._spawn_hit_sparks(p, Color("#84cc16") if dmg_type == "ACID" else Color("#fbbf24"), 5)
	if mat == "STONE":
		m._spawn_popup(p, "🗿 %s (%d/%d)" % [str(c["name"]), int(c["hp"]), int(c["max_hp"])], Color("#cbd5e1"))
	return true

func _attach_clutter_fire_3d(c: Dictionary) -> void:
	var raw_n: Variant = c.get("node")
	if not is_instance_valid(raw_n) or m.diorama_3d == null:
		return
	if c.get("flame_node") != null and is_instance_valid(c["flame_node"]):
		return
	if m.diorama_3d._mats.has("fire"):
		var fl := Diorama3DBuilder._make_3d_flame_cluster(0.42, 0.72, m.diorama_3d._mats["fire"])
		fl.position = Vector3(0.0, 0.65, 0.0)
		(raw_n as Node3D).add_child(fl)
		c["flame_node"] = fl

func _destroy_clutter_entry(c: Dictionary, reason: String, hit_dir: Vector2i) -> void:
	if bool(c.get("destroyed", false)):
		return
	c["destroyed"] = true
	var p: Vector2i = c["pos"]
	var mat: String = str(c["material"])
	var kind: String = str(c["kind"])
	var was_burning: bool = int(c.get("burning", 0)) > 0
	var was_lit: bool = bool(c.get("lit_candle", false))
	var slag_v: int = int(c.get("slag_drop", 0))

	var raw_n: Variant = c.get("node")
	if is_instance_valid(raw_n):
		(raw_n as Node).queue_free()
	c["node"] = null
	c["flame_node"] = null

	var deb_kind: String = "WOOD" if mat == "WOOD" else ("STONE" if mat == "STONE" else "CERAMIC")
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_debris_3d(p, deb_kind, 12 if kind == "gothic_statue" else 7, Vector2(hit_dir))

	if mat == "WOOD":
		m.sfx.play_at("wood_crack", m._grid_to_world(p), -6.5)
		m._spawn_wood_splinters(p)
	elif mat == "STONE":
		m.sfx.play_at("pillar_crumble", m._grid_to_world(p), -5.5)
		m._spawn_rubble_debris(p, 5)
		m.combo.register_link("STATUE SHATTERED!")
	else:
		m.sfx.play_at("wood_crack", m._grid_to_world(p), -7.5, 1.38)
		m._spawn_hit_sparks(p, Color("#f59e0b"), 10)

	# Smashing a lit Candelabra, Candlelit Altar, or Burning Furniture spills flame onto the tile!
	if (was_lit or was_burning) and not m.walls.has(p) and not m.chasms.has(p):
		var cur_s: String = str(m.surfaces.get(p, ""))
		if cur_s == "OIL" or m.oil_slick.has(p) or m.oil_film.has(p):
			m._ignite_connected_oil(p, 13)
		elif m.air_gases.has(p):
			m._detonate_explosive_gas(p, 12)
		elif cur_s != "WET" and cur_s != "ICE":
			m._set_surface(p, "BURNING")
			m._spawn_popup(p, "🔥 %s IGNITED FLOOR!" % str(c["name"]).to_upper(), Color("#fb923c"))
	elif slag_v > 0:
		m.xp_total += slag_v
		m._refresh_hud()
		var p_txt: String = "🗿 STATUE SHATTERED! (+%d SLAG)" % slag_v if kind == "gothic_statue" else ("💥 %s (+%d SLAG)" % [str(c["name"]).to_upper(), slag_v])
		m._spawn_popup(p, p_txt, Color("#fde047"))
	else:
		m._spawn_popup(p, "💥 %s SMASHED!" % str(c["name"]).to_upper(), Color("#fbbf24"))

	m.queue_noise_alert(p, 7.5 if kind == "gothic_statue" else 4.0)

# ==============================================================================
# 5. EARTHQUAKE / SEISMIC WAVE & ELEMENTAL ENVIRONMENTAL TICKS
# ==============================================================================

func trigger_earthquake_wave(center: Vector2i, radius_tiles: int = 2, base_dmg: int = 14) -> void:
	## True structural Earthquake shockwave — crumbles walls, pillars, doors, boulders, statues & furniture!
	m.begin_sim_batch()
	m.shake_strength = maxf(m.shake_strength, 8.2)
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
		m.diorama_3d.add_camera_punch_3d(Vector2(0.0, 1.0), 0.45)

	# 1. Damage every wall & closed door in seismic radius (stronger closer to epicenter!)
	for dy in range(-radius_tiles, radius_tiles + 1):
		for dx in range(-radius_tiles, radius_tiles + 1):
			if dx == 0 and dy == 0:
				continue
			var dist_sq: int = dx * dx + dy * dy
			if dist_sq > radius_tiles * radius_tiles + 1:
				continue
			var tp: Vector2i = center + Vector2i(dx, dy)
			if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
				continue
			var falloff: float = 1.0 if (absi(dx) <= 1 and absi(dy) <= 1) else 0.62
			var tile_dmg: int = maxi(4, int(round(float(base_dmg) * falloff)))
			var hdir := Vector2i(signi(dx), signi(dy))
			if m.walls.has(tp):
				damage_wall_at(tp, tile_dmg, "SEISMIC", hdir)
			elif m.doors.has(tp):
				damage_door_at(tp, tile_dmg, "SEISMIC", hdir)

	# 2. Crumble props in seismic radius (Boulders, Anvils, Prisms, Braziers, Shrines, Pillars!)
	for ent in m.entities.duplicate():
		if int(ent.get("hp", 0)) <= 0 or ent.get("kind") != "PROP":
			continue
		var ep: Vector2i = ent["pos"]
		var d_cheb: int = maxi(absi(ep.x - center.x), absi(ep.y - center.y))
		if d_cheb <= radius_tiles:
			var pk: String = str(ent.get("prop_kind", ""))
			var hdir_e := Vector2i(signi(ep.x - center.x), signi(ep.y - center.y))
			if pk == "CRUMBLING_PILLAR":
				m._collapse_pillar(ent, hdir_e if hdir_e != Vector2i.ZERO else Vector2i(0, 1))
			else:
				var fall_e: float = 1.0 if d_cheb <= 1 else 0.65
				damage_prop(ent, maxi(4, int(round(float(base_dmg) * fall_e))), "SEISMIC", hdir_e)

	# 3. Shatter/jolt every cathedral furnishing & statue in seismic radius!
	damage_clutter_in_radius(center, float(radius_tiles) + 0.35, base_dmg, "SEISMIC")
	m.end_sim_batch()

func tick_environmental_corrosion_and_fire() -> void:
	## Runs on every fluid/fire chemistry heartbeat:
	## - Acid pools eat away at props standing in them AND adjacent walls, iron doors & furniture!
	## - Fire pools ignite/burn wooden furniture, heat adjacent stone/iron walls & damage props!
	## - Burning furniture continues burning & spreads flames to adjacent oil/carpets/floors!
	if m == null:
		return

	var acid_tiles: Array[Vector2i] = []
	var burn_tiles: Array[Vector2i] = []
	for sp_raw in m.surfaces.keys():
		var sk_e: String = str(m.surfaces[sp_raw])
		if sk_e == "ACID":
			acid_tiles.append(sp_raw)
		elif sk_e == "BURNING":
			burn_tiles.append(sp_raw)

	var has_burn_clutter: bool = false
	for c_chk in all_clutter:
		if not bool(c_chk.get("destroyed", false)) and int(c_chk.get("burning", 0)) > 0:
			has_burn_clutter = true
			break
	if acid_tiles.is_empty() and burn_tiles.is_empty() and not has_burn_clutter:
		return

	m.begin_sim_batch()
	var prop_by_tile: Dictionary = {}
	for e_p in m.entities:
		if int(e_p.get("hp", 0)) > 0 and e_p.get("kind") == "PROP":
			prop_by_tile[e_p["pos"]] = e_p

	# A) Standing ACID pools corrode props on them + adjacent walls, doors & furniture!
	var acid_walls_hit: Dictionary = {}
	var acid_doors_hit: Dictionary = {}
	for sp in acid_tiles:
		if str(m.surfaces.get(sp, "")) != "ACID":
			continue
		var prop_e: Dictionary = prop_by_tile.get(sp, {})
		if not prop_e.is_empty() and int(prop_e.get("hp", 0)) > 0:
			damage_prop(prop_e, 5, "ACID")
		if clutter_by_tile.has(sp):
			damage_clutter_at(sp, 5, "ACID")
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var np: Vector2i = sp + d
			if m.walls.has(np) and not acid_walls_hit.has(np):
				acid_walls_hit[np] = true
				damage_wall_at(np, 5, "ACID", d)
			elif m.doors.has(np) and not acid_doors_hit.has(np):
				acid_doors_hit[np] = true
				damage_door_at(np, 6, "ACID", d)

	# B) Standing BURNING tiles burn props, ignite clutter & superheat adjacent stone/iron walls!
	var fire_walls_hit: Dictionary = {}
	for fp in burn_tiles:
		if str(m.surfaces.get(fp, "")) != "BURNING":
			continue
		if clutter_by_tile.has(fp):
			damage_clutter_at(fp, 4, "FIRE")
		var f_ent: Dictionary = prop_by_tile.get(fp, {})
		if not f_ent.is_empty() and int(f_ent.get("hp", 0)) > 0:
			var fpk: String = str(f_ent.get("prop_kind", ""))
			if not (fpk in ["BRAZIER", "OIL_CASK"]):
				damage_prop(f_ent, 3, "FIRE")
		for d2 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var np2: Vector2i = fp + d2
			if m.walls.has(np2) and not fire_walls_hit.has(np2):
				fire_walls_hit[np2] = true
				var ws_h: Dictionary = get_wall_info(np2)
				ws_h["heat"] = mini(3, int(ws_h.get("heat", 0)) + 1)

	# C) Tick actively burning 3D furniture (bookshelves, crates, altars, chests)!
	if has_burn_clutter:
		for c in all_clutter.duplicate():
			if bool(c.get("destroyed", false)) or int(c.get("burning", 0)) <= 0:
				continue
			var cp: Vector2i = c["pos"]
			# Water/Ice quenches burning furniture (with Thermal Shock if superheated!)
			if str(m.surfaces.get(cp, "")) in ["WET", "ICE"]:
				c["burning"] = 0
				if is_instance_valid(c.get("flame_node")):
					(c["flame_node"] as Node).queue_free()
					c["flame_node"] = null
				m._spawn_popup(cp, "☁ QUENCHED!", Color("#e2e8f0"))
				continue
			# Burning furniture spreads fire onto its tile & adjacent oil/carpets!
			if not m.walls.has(cp) and not m.chasms.has(cp):
				var cs_now: String = str(m.surfaces.get(cp, ""))
				if cs_now == "OIL" or m.oil_slick.has(cp) or m.oil_film.has(cp):
					m._ignite_connected_oil(cp, 13)
				elif cs_now == "":
					m._set_surface(cp, "BURNING")
			c["burning"] = int(c["burning"]) - 1
			_damage_clutter_entry(c, 5, "FIRE", Vector2i.ZERO)
	m.end_sim_batch()

# ==============================================================================
# 6. INSPECTOR HELPERS (READABLE STRUCTURAL INTEGRITY & WEAKNESSES!)
# ==============================================================================

func get_wall_inspector_info(p: Vector2i) -> Dictionary:
	if not m.walls.has(p):
		return {}
	var ws: Dictionary = get_wall_info(p)
	var hp_now: int = int(ws["hp"])
	var max_h: int = int(ws["max_hp"])
	var mat: String = str(ws["material"])
	var status_tags := PackedStringArray()
	if bool(ws.get("acid_softened", false)):
		status_tags.append("🧪 ACID-SOFTENED (1.85× dmg)")
	if int(ws.get("heat", 0)) > 0:
		status_tags.append("🔥 SUPERHEATED (Hit w/ Water/Ice → Thermal Shock!)")
	elif int(ws.get("cold", 0)) > 0:
		status_tags.append("❄ FROST-STRESSED (Hit w/ Fire → Thermal Shock!)")
	if bool(ws.get("cracked", false)):
		status_tags.append("⛏ FRACTURED")
	var sub: String = _material_weakness_hint(mat)
	if not status_tags.is_empty():
		sub = " · ".join(status_tags) + "\n" + sub
	return {
		"title": "%s (%d/%d HP)" % [str(ws["title"]), hp_now, max_h],
		"body": sub,
		"accent": Color("#84cc16") if bool(ws.get("acid_softened", false)) else (Color("#fb923c") if int(ws.get("heat", 0)) > 0 else (Color("#fbbf24") if hp_now < max_h else Color("#94a3b8"))),
	}

func get_prop_inspector_suffix(ent: Dictionary) -> String:
	var mat: String = get_prop_material(ent)
	var hp_now: int = int(ent.get("hp", 1))
	var max_h: int = int(ent.get("max_hp", hp_now))
	var tags := PackedStringArray()
	tags.append("Material: %s (%d/%d HP)" % [mat.capitalize(), hp_now, max_h])
	if bool(ent.get("acid_softened", false)):
		tags.append("🧪 ACID-SOFTENED")
	if int(ent.get("heat_stacks", 0)) > 0:
		tags.append("🔥 SUPERHEATED")
	return " · ".join(tags) + " — " + _material_weakness_hint(mat)
