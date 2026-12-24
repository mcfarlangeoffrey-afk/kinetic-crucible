extends RefCounted
class_name ArchitectureSystem

## Kinetic Crucible — Dungeon Architecture, Cliffs, Doors, Traps & Destructible Environment
## Owns walls, doors, sconces, elevation cliff geometry, weak ledges, crumbling pillars,
## pressurized wall grates/pipes, pressure-plate wall jets, arc pylons, and braziers.

const TILE_SIZE := 48

var m: Node2D
var _in_living_bridge: bool = false

func _init(host: Node2D) -> void:
	m = host

# ------------------------------------------------------------------------------
# Structural Geometry: Walls, Doors, Stairs, Sconces & Elevation Cliffs
# ------------------------------------------------------------------------------

func has_open_neighbor(p: Vector2i) -> bool:
	return has_open_neighbor_radius(p, 1)

func has_open_neighbor_radius(p: Vector2i, r: int = 2) -> bool:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var np := Vector2i(p.x + dx, p.y + dy)
			if np.x >= 0 and np.y >= 0 and np.x < m.map_w and np.y < m.map_h:
				if not m.walls.has(np):
					return true
	return false

func spawn_stairs_marker(p: Vector2i) -> void:
	var st_el: int = m._get_elev(p)
	var node := Node2D.new()
	node.position = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(st_el))
	node.z_index = 4 if st_el >= 2 else 1
	var spr := Sprite2D.new()
	spr.texture = m.art.stairs_tex
	var is_ss_stairs: bool = (m.art.stairs_tex != null and m.art.stairs_tex.get_width() >= 90)
	spr.scale = Vector2(0.5, 0.5) if is_ss_stairs else Vector2.ONE
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if is_ss_stairs else CanvasItem.TEXTURE_FILTER_NEAREST
	node.add_child(spr)

	var halo := Sprite2D.new()
	halo.texture = m.light_tex
	halo.material = m.add_blend_mat
	halo.modulate = Color(1.0, 0.78, 0.28, 0.42)
	halo.scale = Vector2(0.42, 0.42)
	node.add_child(halo)

	var gr: Sprite2D = m._make_godray_sprite(Vector2(96.0, 140.0), Color(1.0, 0.82, 0.42, 0.34))
	gr.position = Vector2(-18.0, -56.0)
	node.add_child(gr)

	var pl := PointLight2D.new()
	pl.name = "StairsLight"
	pl.texture = m.light_tex
	pl.color = Color("#fbbf24")
	pl.energy = 1.4
	pl.texture_scale = 2.2
	pl.height = 32.0
	node.add_child(pl)
	m.surface_layer.add_child(node)
	m.stairs_node = node

func spawn_wall_with_occluder(p: Vector2i) -> Node2D:
	# True 3/4 Architectural Autotiling: vertical brick face ONLY when floor is directly south!
	var has_floor_south: bool = (p.y + 1 < m.map_h) and not m.walls.has(Vector2i(p.x, p.y + 1))
	var is_inner_wall: bool = has_open_neighbor(p)
	var wkind: String = str(m.walls.get(p, "SOLID_STONE"))

	# Static 2-tile outer subterranean backing collar NEVER Y-sorts with actors & has no occluder/fixtures:
	# spawn directly as a lightweight Sprite2D in non-Y-sorted WallLayer (batches ~140 collars into 1 GPU draw call!)
	if not is_inner_wall:
		var collar := Sprite2D.new()
		collar.position = Vector2(p.x * TILE_SIZE + TILE_SIZE * 0.5, (p.y + 1) * TILE_SIZE - 24.0)
		collar.scale = Vector2(0.5, 0.5)
		collar.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		collar.texture = m.art.wall_top_crumbled_tex if m.art.wall_top_crumbled_tex != null else m.art.wall_top_tex
		collar.self_modulate = Color(0.78, 0.82, 0.92, 0.96)
		collar.light_mask = 0
		collar.set_meta("wall_sprite", collar)
		collar.set_meta("is_outer_collar", true)
		var target_wall_layer: Node2D = m.wall_layer if m.wall_layer != null else m.entity_layer
		target_wall_layer.add_child(collar)
		return collar

	var w_node := Node2D.new()
	w_node.position = Vector2(p.x * TILE_SIZE + TILE_SIZE * 0.5, (p.y + 1) * TILE_SIZE)
	var spr := Sprite2D.new()
	spr.scale = Vector2(0.5, 0.5)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if wkind == "CRACKED_WALL":
		spr.texture = m.art.wall_cracked_tex
		spr.position = Vector2(0.0, -31.0)
		spr.modulate = Color(1.22, 1.18, 1.10, 1.0)
	elif wkind == "PORTCULLIS_GATE":
		spr.texture = m.art.wall_portcullis_tex if m.art.wall_portcullis_tex != null else m.art.wall_tex
		spr.position = Vector2(0.0, -31.0)
		spr.modulate = Color(1.14, 1.16, 1.22, 1.0)
	elif wkind == "WATER_GRATE":
		var is_rup_w: bool = m.wall_hazards.has(p) and bool(m.wall_hazards[p].get("ruptured", false))
		spr.texture = m.art.wall_grate_ruptured_tex if is_rup_w else m.art.wall_water_grate_tex
		spr.position = Vector2(0.0, -31.0)
		spr.modulate = Color(1.16, 1.20, 1.24, 1.0)
	elif wkind == "OIL_PIPE":
		var is_rup_o: bool = m.wall_hazards.has(p) and bool(m.wall_hazards[p].get("ruptured", false))
		spr.texture = m.art.wall_grate_ruptured_tex if is_rup_o else m.art.wall_oil_pipe_tex
		spr.position = Vector2(0.0, -31.0)
		spr.modulate = Color(1.18, 1.14, 1.20, 1.0)
	elif has_floor_south:
		var is_mossy: bool = ((p.x * 13 + p.y * 7) % 3 == 0)
		spr.texture = m.art.wall_moss_tex if is_mossy else m.art.wall_tex
		spr.position = Vector2(0.0, -31.0)
	else:
		var is_outer_rim: bool = (p.y == 0 or p.y == m.map_h - 1 or not m.walls.has(p + Vector2i(0, -1)) or ((p.x * 11 + p.y * 19) % 3 == 0))
		spr.texture = m.art.wall_top_crumbled_tex if (is_outer_rim and m.art.wall_top_crumbled_tex != null) else m.art.wall_top_tex
		spr.position = Vector2(0.0, -24.0)
	w_node.add_child(spr)
	w_node.set_meta("wall_sprite", spr)
	w_node.set_meta("is_outer_collar", false)

	# Living dripping aqueduct water droplets under pressurized WATER_GRATE wall sluices (lightweight 2-drop emitter!)
	if wkind == "WATER_GRATE" and m.art.ember_tex != null and not (m.wall_hazards.has(p) and bool(m.wall_hazards[p].get("ruptured", false))):
		var drip := CPUParticles2D.new()
		drip.position = Vector2(0.0, -14.0)
		drip.texture = m.art.ember_tex
		drip.amount = 2
		drip.lifetime = 0.95
		drip.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		drip.emission_rect_extents = Vector2(9.0, 1.5)
		drip.direction = Vector2(0.0, 1.0)
		drip.spread = 8.0
		drip.initial_velocity_min = 6.0
		drip.initial_velocity_max = 14.0
		drip.gravity = Vector2(0.0, 38.0)
		drip.scale_amount_min = 0.18
		drip.scale_amount_max = 0.28
		drip.color = Color(0.55, 0.92, 1.0, 0.62)
		drip.z_index = 2
		w_node.add_child(drip)

	# Subtle receding corridor glow peering through Iron Portcullis bars!
	if wkind == "PORTCULLIS_GATE" and m.light_tex != null:
		var hall_glow := Sprite2D.new()
		hall_glow.texture = m.light_tex
		hall_glow.material = m.add_blend_mat
		var bm_col: Color = m.current_biome.get("mist", Color(0.32, 0.52, 0.72, 1.0))
		hall_glow.modulate = Color(bm_col.r * 0.75 + 0.18, bm_col.g * 0.75 + 0.18, bm_col.b * 0.85 + 0.20, 0.24)
		hall_glow.position = Vector2(0.0, -14.0)
		hall_glow.scale = Vector2(0.22, 0.18)
		w_node.add_child(hall_glow)

	# Inner walls bordering open space cast dynamic 2D shadows & live in Y-sorted EntityLayer!
	var occ := LightOccluder2D.new()
	var poly := OccluderPolygon2D.new()
	# CULL_CLOCKWISE lets front faces of walls (Cracked Walls, Pipes, Grates & Side Walls!) catch torch/lantern light while casting deep shadows BEHIND the wall!
	poly.cull_mode = OccluderPolygon2D.CULL_CLOCKWISE
	poly.polygon = PackedVector2Array([
		Vector2(-TILE_SIZE * 0.5 + 3.0, -TILE_SIZE + 2.0),
		Vector2(TILE_SIZE * 0.5 - 3.0, -TILE_SIZE + 2.0),
		Vector2(TILE_SIZE * 0.5 - 3.0, -TILE_SIZE + 22.0),
		Vector2(-TILE_SIZE * 0.5 + 3.0, -TILE_SIZE + 22.0),
	])
	occ.occluder = poly
	w_node.add_child(occ)
	w_node.set_meta("occluder", occ)
	m.entity_layer.add_child(w_node)
	return w_node

func spawn_door_node(d_spec: Dictionary) -> Node2D:
	var p: Vector2i = d_spec["pos"]
	var node := Node2D.new()
	node.position = Vector2(p.x * TILE_SIZE + TILE_SIZE * 0.5, (p.y + 1) * TILE_SIZE)
	var spr := Sprite2D.new()
	spr.texture = m.art.door_iron_tex if str(d_spec.get("material", "WOOD")) == "IRON" else m.art.door_wood_tex
	spr.scale = Vector2(0.5, 0.5)
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	spr.position = Vector2(0.0, -28.0)
	node.add_child(spr)
	if m.art.arch_lintel_tex != null:
		var lintel := Sprite2D.new()
		lintel.texture = m.art.arch_lintel_tex
		lintel.scale = Vector2(0.5, 0.5)
		lintel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		lintel.position = Vector2(0.0, -52.0)
		lintel.z_index = 2
		node.add_child(lintel)
	var occ := LightOccluder2D.new()
	var poly := OccluderPolygon2D.new()
	poly.cull_mode = OccluderPolygon2D.CULL_CLOCKWISE
	poly.polygon = PackedVector2Array([
		Vector2(-TILE_SIZE * 0.5 + 2.0, -TILE_SIZE + 4.0),
		Vector2(TILE_SIZE * 0.5 - 2.0, -TILE_SIZE + 4.0),
		Vector2(TILE_SIZE * 0.5 - 2.0, -TILE_SIZE + 24.0),
		Vector2(-TILE_SIZE * 0.5 + 2.0, -TILE_SIZE + 24.0),
	])
	occ.occluder = poly
	node.add_child(occ)
	m.entity_layer.add_child(node)
	d_spec["sprite"] = spr
	d_spec["occluder"] = occ
	return node

func toggle_door(p: Vector2i, force_open: bool = false, quiet: bool = true) -> void:
	if not m.doors.has(p):
		return
	var d: Dictionary = m.doors[p]
	if bool(d.get("barred", false)) and not bool(d.get("open", false)):
		m.sfx.play_at("exit_sealed_rattle", m._grid_to_world(p), -8.0)
		m._spawn_popup(p, "🔒 BARRED — BURN OR DROP-KICK!", Color("#fb923c"))
		m._log("🔒 This wooden door is barred from the far side! Burn it down with Fire, Oil, Carpet, or smash it with a Flying Drop-Kick!")
		return
	var now_open: bool = true if force_open else (not bool(d.get("open", false)))
	if not now_open:
		if not m.player_ent.is_empty():
			var p_in_door: bool = (m.player_ent.get("pos") == p)
			if not p_in_door and m.realtime_mode and m.realtime != null and m.player_ent.has("wpos"):
				var prad: float = maxf(2.0, float(m.player_ent.get("radius", 11.0)) - 1.0)
				if m.realtime._dist_sq_point_to_tile(m.player_ent["wpos"], p) < prad * prad:
					p_in_door = true
			if p_in_door:
				m._spawn_popup(p, "🚪 STEP CLEAR TO CLOSE", Color("#94a3b8"))
				return
		var occ_d: Dictionary = m._get_entity_at(p)
		if occ_d.is_empty() and m.realtime_mode and m.realtime != null:
			for oe_d in m.entities:
				if oe_d == m.player_ent or int(oe_d.get("hp", 0)) <= 0 or not oe_d.has("wpos"):
					continue
				var orad_d: float = maxf(2.0, float(oe_d.get("radius", 13.0)) - 1.0)
				if m.realtime._dist_sq_point_to_tile(oe_d["wpos"], p) < orad_d * orad_d:
					occ_d = oe_d
					break
		if not occ_d.is_empty():
			m._spawn_popup(p, "🚪 DOORWAY BLOCKED", Color("#94a3b8"))
			return
	d["open"] = now_open
	var is_iron_d: bool = str(d.get("material", "WOOD")) == "IRON"
	if d.get("sprite") != null and is_instance_valid(d["sprite"]):
		var sp: Sprite2D = d["sprite"]
		sp.visible = true
		if now_open:
			sp.texture = m.art.door_iron_open_tex if is_iron_d else m.art.door_wood_open_tex
		else:
			sp.texture = m.art.door_iron_tex if is_iron_d else m.art.door_wood_tex
	if d.get("occluder") != null and is_instance_valid(d["occluder"]):
		var oc: LightOccluder2D = d["occluder"]
		oc.visible = not now_open
	var door_w: Vector2 = m._grid_to_world(p)
	if m.sfx != null:
		m.sfx.play_at("gate_slide" if is_iron_d else "step_wood", door_w, -11.5 if quiet else -6.5)
		m.sfx.trigger_door_spill(door_w, now_open)
	m._spawn_popup(p, ("🚪 OPENED" if quiet else "🚪 BASHED OPEN!") if now_open else "🚪 CLOSED", Color("#fbbf24"))
	if now_open:
		m._wake_adjacent_dormant_fluids(p)
		_emit_chain_event("OBSTACLE_ACTUATED", {"kind": "DOOR", "pos": p, "open": true, "iron": is_iron_d})
	m.mark_fluid_geom_dirty()
	m.mark_nav_dirty()
	m.mark_fov_dirty()

func bash_door(p: Vector2i, source: String = "DASH") -> bool:
	if not m.doors.has(p):
		return false
	var d: Dictionary = m.doors[p]
	if bool(d.get("open", false)):
		return false
	var is_wood: bool = (str(d.get("material", "WOOD")) == "WOOD")
	if bool(d.get("barred", false)):
		if is_wood and source in ["DROP_KICK", "EARTHBREAKER"]:
			d["barred"] = false
		else:
			m.sfx.play_at("exit_sealed_rattle", m._grid_to_world(p), -7.5)
			m._spawn_popup(p, "🔒 BARRED!", Color("#fb923c"))
			return false
	toggle_door(p, true, false)
	m.combo.register_link("DOOR KICK" if source in ["KICK", "DROP_KICK", "EARTHBREAKER"] else "DOOR BASH")
	m.shake_strength = maxf(m.shake_strength, 3.8 if source == "DASH" else 4.8)
	m._spawn_hit_sparks(p, Color("#fbbf24") if not is_wood else Color("#d97706"), 12)
	if is_wood:
		m._spawn_wood_splinters(p)
	m.sfx.play_at("wood_crack" if is_wood else "iron_wall_clank", m._grid_to_world(p), -5.5)
	m.queue_noise_alert(p, 6.0 if source in ["KICK", "DROP_KICK"] else 5.5)
	return true

func breach_cracked_wall(p: Vector2i) -> void:
	if not m.walls.has(p):
		return
	if m.destruct != null:
		m.destruct.breach_any_wall(p, "BREACH")
		return
	if str(m.walls.get(p, "")) != "CRACKED_WALL":
		return
	m.walls.erase(p)
	if m.wall_nodes.has(p) and is_instance_valid(m.wall_nodes[p]):
		m.wall_nodes[p].queue_free()
		m.wall_nodes.erase(p)
	var cw_w: Vector2 = m._grid_to_world(p)
	if m.sfx != null:
		m.sfx.play_at("pillar_crumble", cw_w, -6.0)
		m.sfx.trigger_door_spill(cw_w, true)
	m._spawn_hit_sparks(p, Color("#94a3b8"), 20)
	m._spawn_rubble_debris(p, 4)
	m._spawn_shockwave(p, 140.0, Color(0.92, 0.84, 0.68, 0.52), 0.022)
	m._spawn_popup(p, "💥 WALL BREACHED!", Color("#fde047"))
	m._log("💥 Cracked stone wall shattered open, revealing a new flank!")
	m.queue_noise_alert(p, 11.0)
	m._wake_adjacent_dormant_fluids(p)
	m.mark_nav_dirty()
	m.mark_arch_tile_dirty(p)
	m.mark_fov_dirty()

func attach_wall_chains(w_node: Node2D) -> void:
	# Sculpted dark-iron wall anchor plates, interlocking chain links & hanging shackle cuffs (swaying gently in drafts!)
	for cx in [-11.0, 9.0]:
		var anchor := Polygon2D.new()
		anchor.polygon = PackedVector2Array([Vector2(cx - 2.5, -29.0), Vector2(cx + 5.5, -29.0), Vector2(cx + 5.5, -24.0), Vector2(cx - 2.5, -24.0)])
		anchor.color = Color("#1b212c")
		w_node.add_child(anchor)
		var sway_pivot := Node2D.new()
		sway_pivot.position = Vector2(cx + 1.5, -25.0)
		w_node.add_child(sway_pivot)
		var ring := Line2D.new()
		ring.closed = true
		ring.width = 1.6
		ring.default_color = Color("#64748b")
		ring.points = PackedVector2Array([Vector2(-1.5, 0.0), Vector2(1.5, 0.0), Vector2(1.5, 3.0), Vector2(-1.5, 3.0)])
		sway_pivot.add_child(ring)
		var links: int = 4 if cx < 0.0 else 3
		for li in range(links):
			var ly: float = 3.0 + float(li) * 5.2
			var lnk := Line2D.new()
			lnk.closed = true
			lnk.width = 1.4
			lnk.default_color = Color("#475569") if (li % 2 == 0) else Color("#2d3645")
			var lw: float = 2.4 if (li % 2 == 0) else 1.4
			lnk.points = PackedVector2Array([
				Vector2(-lw, ly),
				Vector2(lw, ly),
				Vector2(lw, ly + 4.4),
				Vector2(-lw, ly + 4.4),
			])
			sway_pivot.add_child(lnk)
		# Heavy iron shackle cuff dangling at chain end
		var cuff_y: float = 3.0 + float(links) * 5.2
		var cuff := Line2D.new()
		cuff.closed = true
		cuff.width = 2.0
		cuff.default_color = Color("#526074")
		cuff.points = PackedVector2Array([
			Vector2(-3.0, cuff_y),
			Vector2(3.0, cuff_y),
			Vector2(2.5, cuff_y + 4.5),
			Vector2(-2.5, cuff_y + 4.5),
		])
		sway_pivot.add_child(cuff)
		w_node.set_meta("sway_node", sway_pivot)
		w_node.set_meta("sway_phase", float(w_node.position.x * 0.07 + cx * 0.13))
		m.sway_props.append({"node": sway_pivot, "phase": float(w_node.position.x * 0.07 + cx * 0.13), "amp": 0.038, "speed": 1.45})

func attach_broken_sconce(w_node: Node2D) -> void:
	var soot := Polygon2D.new()
	soot.polygon = PackedVector2Array([Vector2(-6, -34), Vector2(6, -34), Vector2(4, -22), Vector2(-4, -22)])
	soot.color = Color(0.03, 0.03, 0.04, 0.42)
	w_node.add_child(soot)
	var plate := Polygon2D.new()
	plate.polygon = PackedVector2Array([Vector2(-4, -25), Vector2(4, -25), Vector2(3, -12), Vector2(-3, -12)])
	plate.color = Color("#161b24")
	w_node.add_child(plate)
	var stub := Polygon2D.new()
	stub.polygon = PackedVector2Array([Vector2(-2, -29), Vector2(2.5, -28), Vector2(1.5, -20), Vector2(-2.2, -20)])
	stub.rotation = 0.24
	stub.color = Color("#241b16")
	w_node.add_child(stub)

func attach_wall_banner(w_node: Node2D, chapter: int) -> void:
	# Weathered gothic heraldic wall tapestry with forged crossbar, tarnished brass trim & gentle draft sway!
	var pal: Array[Color] = [
		Color("#5a1822"), # Ch 1 Undercroft deep burgundy
		Color("#6b2615"), # Ch 2 Ember Crypts scorched rust
		Color("#153d4a"), # Ch 3 Flooded Cisterns deep sea-teal
		Color("#341e59"), # Ch 4 Mirror Catacombs royal indigo
		Color("#4a1814"), # Ch 5 Obsidian Foundry iron-crimson
		Color("#6b4c14"), # Ch 6 Throne Sanctum imperial ochre
	]
	var cloth_c: Color = pal[clampi(chapter - 1, 0, pal.size() - 1)]
	var trim_c := Color("#b89146") if chapter != 3 else Color("#6ea8b8")
	var rod := Polygon2D.new()
	rod.polygon = PackedVector2Array([Vector2(-12, -40), Vector2(12, -40), Vector2(12, -37.5), Vector2(-12, -37.5)])
	rod.color = Color("#3b4352")
	w_node.add_child(rod)
	var sway_pivot := Node2D.new()
	sway_pivot.position = Vector2(0.0, -38.0)
	w_node.add_child(sway_pivot)
	var shadow := Polygon2D.new()
	shadow.polygon = PackedVector2Array([Vector2(-9, 1), Vector2(11, 1), Vector2(11, 29), Vector2(1, 23), Vector2(-9, 28)])
	shadow.color = Color(0.01, 0.01, 0.02, 0.44)
	sway_pivot.add_child(shadow)
	var cloth := Polygon2D.new()
	cloth.polygon = PackedVector2Array([Vector2(-9, 0), Vector2(9, 0), Vector2(9, 27), Vector2(0, 21), Vector2(-9, 26)])
	cloth.color = cloth_c
	sway_pivot.add_child(cloth)
	var trim := Line2D.new()
	trim.width = 1.4
	trim.default_color = trim_c
	trim.points = PackedVector2Array([Vector2(-7.2, 2), Vector2(-7.2, 23.5), Vector2(0, 18.8), Vector2(7.2, 24.5), Vector2(7.2, 2)])
	sway_pivot.add_child(trim)
	var emblem := Polygon2D.new()
	emblem.polygon = PackedVector2Array([Vector2(0, 6), Vector2(3.8, 11.5), Vector2(0, 17), Vector2(-3.8, 11.5)])
	emblem.color = trim_c
	sway_pivot.add_child(emblem)
	var ph: float = float(w_node.position.x * 0.05 + w_node.position.y * 0.03)
	w_node.set_meta("sway_node", sway_pivot)
	w_node.set_meta("sway_phase", ph)
	m.sway_props.append({"node": sway_pivot, "phase": ph, "amp": 0.048, "speed": 1.65})

# ------------------------------------------------------------------------------
# World Immersion Architectural Dressing: Gatehouse, Floor Grates, Clerestory, Archways & Corner Clutter
# ------------------------------------------------------------------------------

func spawn_entry_gatehouse(p: Vector2i) -> void:
	if not m.floor_nodes.has(p) or m.walls.has(p) or m.chasms.has(p):
		return
	var el: int = m._get_elev(p)
	var wpos: Vector2 = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(el))
	var base_z: int = 3 if el >= 2 else (1 if el == 1 else -1)
	var arr: Array = m.floor_nodes[p]

	if m.art.entry_stairs_tex != null:
		var st := Sprite2D.new()
		st.texture = m.art.entry_stairs_tex
		st.scale = Vector2(0.5, 0.5)
		st.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		st.position = wpos
		st.z_index = base_z
		m.floor_layer.add_child(st)
		arr.append(st)

	if m.art.arch_lintel_tex != null:
		var arch_l := Sprite2D.new()
		arch_l.texture = m.art.arch_lintel_tex
		arch_l.scale = Vector2(0.52, 0.52)
		arch_l.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		arch_l.position = wpos + Vector2(0.0, -24.0)
		arch_l.z_index = base_z + 2
		m.floor_layer.add_child(arch_l)
		arr.append(arch_l)

	if m.light_tex != null:
		var shaft_halo := Sprite2D.new()
		shaft_halo.texture = m.light_tex
		shaft_halo.material = m.add_blend_mat
		var halo_col := Color(0.86, 0.90, 1.0, 0.24)
		shaft_halo.modulate = halo_col
		shaft_halo.set_meta("base_modulate", halo_col)
		shaft_halo.position = wpos + Vector2(0.0, -14.0)
		shaft_halo.scale = Vector2(0.42, 0.34)
		shaft_halo.z_index = base_z + 1
		m.floor_layer.add_child(shaft_halo)
		arr.append(shaft_halo)

func spawn_floor_grate(p: Vector2i, emit_steam: bool = false) -> void:
	if not m.floor_nodes.has(p) or m.walls.has(p) or m.chasms.has(p):
		return
	var el: int = m._get_elev(p)
	var wpos: Vector2 = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(el))
	var base_z: int = 3 if el >= 2 else (1 if el == 1 else -1)
	var arr: Array = m.floor_nodes[p]

	if m.art.floor_grate_tex != null:
		var gr := Sprite2D.new()
		gr.texture = m.art.floor_grate_tex
		gr.scale = Vector2(0.5, 0.5)
		gr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		gr.position = wpos
		gr.z_index = base_z
		m.add_batched_floor_sprite(gr, "grate")
		arr.append(gr)

	# Lightweight subterranean rising steam wisps (strictly capped at <= 4 active emitters per floor for 60 FPS Intel Iris Xe!)
	if emit_steam and m.grate_steam_count < 4 and m.art.ember_tex != null:
		m.grate_steam_count += 1
		var stm := CPUParticles2D.new()
		stm.position = wpos + Vector2(0.0, -4.0)
		stm.texture = m.art.ember_tex
		stm.amount = 4
		stm.lifetime = 2.3
		stm.preprocess = 1.1
		stm.direction = Vector2(0.18, -1.0)
		stm.spread = 24.0
		stm.initial_velocity_min = 7.0
		stm.initial_velocity_max = 15.0
		stm.gravity = Vector2(2.0, -4.0)
		stm.scale_amount_min = 0.95
		stm.scale_amount_max = 1.95
		stm.color = Color(0.74, 0.82, 0.90, 0.22)
		stm.z_index = base_z + 2
		m.floor_layer.add_child(stm)
		arr.append(stm)

func spawn_clerestory_shaft(p: Vector2i, col: Color) -> void:
	if m.fx_layer == null or not is_instance_valid(m.fx_layer):
		return
	var el: int = m._get_elev(p)
	var ray: Sprite2D = m._make_godray_sprite(Vector2(112.0, 178.0), col)
	ray.position = m._grid_to_world(p) + Vector2(-22.0, -74.0 + m._elev_y_offset(el))
	m.fx_layer.add_child(ray)
	m.clerestory_nodes.append({"pos": p, "node": ray, "color": col})

func spawn_open_archways() -> void:
	if m.art.arch_lintel_tex == null:
		return
	var placed_arch: Dictionary = {}
	for p_raw in m.floor_nodes.keys():
		var p: Vector2i = p_raw
		if m.walls.has(p) or m.chasms.has(p) or m.doors.has(p) or m.wooden_bridges.has(p) or p == m.entry_pos or p == m.stairs_pos:
			continue
		if placed_arch.has(p):
			continue
		var w_left: bool = m.walls.has(p + Vector2i(-1, 0))
		var w_right: bool = m.walls.has(p + Vector2i(1, 0))
		var w_north: bool = m.walls.has(p + Vector2i(0, -1))
		var w_south: bool = m.walls.has(p + Vector2i(0, 1))
		var open_n: bool = (not w_north) and (not m.chasms.has(p + Vector2i(0, -1)))
		var open_s: bool = (not w_south) and (not m.chasms.has(p + Vector2i(0, 1)))
		var open_w: bool = (not w_left) and (not m.chasms.has(p + Vector2i(-1, 0)))
		var open_e: bool = (not w_right) and (not m.chasms.has(p + Vector2i(1, 0)))

		# 1) N-S 1-tile open stone archway flanked by solid stone walls on East & West (opening into a room!)
		if w_left and w_right and open_n and open_s:
			var opens_to_room: bool = (
				(not m.walls.has(p + Vector2i(-1, -1)) or not m.walls.has(p + Vector2i(1, -1))) or
				(not m.walls.has(p + Vector2i(-1, 1)) or not m.walls.has(p + Vector2i(1, 1)))
			)
			if opens_to_room and not placed_arch.has(p + Vector2i(0, -1)) and not placed_arch.has(p + Vector2i(0, 1)):
				var el: int = m._get_elev(p)
				var arch_s := Sprite2D.new()
				arch_s.texture = m.art.arch_lintel_tex
				arch_s.scale = Vector2(0.5, 0.5)
				arch_s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
				arch_s.position = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(el) - 24.0)
				arch_s.z_index = 4 if el >= 2 else 2
				m.add_batched_floor_sprite(arch_s, "arch")
				(m.floor_nodes[p] as Array).append(arch_s)
				placed_arch[p] = true
				continue

		# 2) N-S 2-tile wide vaulted colonnade archway (left tile flanked West, right tile pr flanked East!)
		if w_left and not w_right and (open_n or open_s):
			var pr: Vector2i = p + Vector2i(1, 0)
			if not placed_arch.has(pr) and m.floor_nodes.has(pr) and not m.walls.has(pr) and not m.doors.has(pr) and not m.chasms.has(pr) and not m.wooden_bridges.has(pr) and pr != m.entry_pos and pr != m.stairs_pos and m.walls.has(pr + Vector2i(1, 0)):
				var pr_open_n: bool = (not m.walls.has(pr + Vector2i(0, -1))) and (not m.chasms.has(pr + Vector2i(0, -1)))
				var pr_open_s: bool = (not m.walls.has(pr + Vector2i(0, 1))) and (not m.chasms.has(pr + Vector2i(0, 1)))
				var is_portal_pair: bool = (open_n and open_s and pr_open_n and pr_open_s) or (
					(open_n and open_s) and (pr_open_n or pr_open_s) and (m.doors.has(p + Vector2i(0, -1)) or m.doors.has(p + Vector2i(0, 1)))
				)
				if is_portal_pair and not placed_arch.has(p + Vector2i(0, -1)) and not placed_arch.has(p + Vector2i(0, 1)):
					var el2: int = m._get_elev(p)
					var mid_w: Vector2 = (m._grid_to_world(p) + m._grid_to_world(pr)) * 0.5
					var arch2 := Sprite2D.new()
					arch2.texture = m.art.arch_lintel_tex
					arch2.scale = Vector2(0.96, 0.54)
					arch2.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
					arch2.position = mid_w + Vector2(0.0, m._elev_y_offset(el2) - 25.0)
					arch2.z_index = 4 if el2 >= 2 else 2
					m.add_batched_floor_sprite(arch2, "arch")
					(m.floor_nodes[p] as Array).append(arch2)
					placed_arch[p] = true
					placed_arch[pr] = true
					continue

		# 3) E-W 1-tile open room chokepoint / ramp gateway (flanked by solid stone walls North & South!)
		if w_north and w_south and open_w and open_e:
			var opens_ew: bool = (
				(not m.walls.has(p + Vector2i(-1, -1)) or not m.walls.has(p + Vector2i(-1, 1))) or
				(not m.walls.has(p + Vector2i(1, -1)) or not m.walls.has(p + Vector2i(1, 1)))
			)
			if opens_ew and not placed_arch.has(p + Vector2i(-1, 0)) and not placed_arch.has(p + Vector2i(1, 0)):
				var el_ew: int = m._get_elev(p)
				var arch_ew := Sprite2D.new()
				arch_ew.texture = m.art.arch_lintel_tex
				arch_ew.scale = Vector2(0.50, 0.48)
				arch_ew.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
				arch_ew.position = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(el_ew) - 22.0)
				arch_ew.z_index = 4 if el_ew >= 2 else 2
				m.add_batched_floor_sprite(arch_ew, "arch")
				(m.floor_nodes[p] as Array).append(arch_ew)
				placed_arch[p] = true

func spawn_decor_prop(spec: Dictionary) -> void:
	var p: Vector2i = spec.get("pos", Vector2i(-1, -1))
	if not m.floor_nodes.has(p) or m.walls.has(p) or m.chasms.has(p) or m.doors.has(p):
		return
	var kind: String = str(spec.get("kind", "CRATE_STACK"))
	var tex: Texture2D = m.art.decor_crate_tex
	match kind:
		"WEAPON_RACK": tex = m.art.decor_rack_tex
		"ORE_CART": tex = m.art.decor_ore_cart_tex
		"SUPPLY_BARRELS": tex = m.art.decor_barrels_tex
		_: tex = m.art.decor_crate_tex
	if tex == null:
		return
	var el: int = m._get_elev(p)
	var off: Vector2 = spec.get("offset", Vector2.ZERO)
	# Auto-tuck tightly against adjacent perimeter walls while NEVER pushing props underneath the 3/4 North wall brick face!
	if off == Vector2.ZERO:
		if m.walls.has(p + Vector2i(0, -1)): off.y += (12.0 if el >= 2 else 2.0)
		elif m.walls.has(p + Vector2i(0, 1)): off.y += 7.0
		if m.walls.has(p + Vector2i(-1, 0)): off.x -= 8.0
		elif m.walls.has(p + Vector2i(1, 0)): off.x += 8.0
	elif m.walls.has(p + Vector2i(0, -1)):
		# Guard against clipping underneath overhanging North 3/4 masonry (especially on z=2 High Dais with -20px lift!)
		var min_ny: float = 10.0 if el >= 2 else 0.0
		off.y = maxf(off.y, min_ny)
	var base_w: Vector2 = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(el)) + off
	var base_z: int = 3 if el >= 2 else (1 if el == 1 else -1)
	var arr: Array = m.floor_nodes[p]

	if m.art.soft_shadow_tex != null:
		var sh := Sprite2D.new()
		sh.texture = m.art.soft_shadow_tex
		sh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sh.position = base_w + Vector2(0.0, 9.0)
		sh.scale = Vector2(0.54, 0.36)
		var sh_col := Color(1.0, 1.0, 1.0, 0.56)
		sh.modulate = sh_col
		sh.set_meta("base_modulate", sh_col)
		sh.z_index = base_z
		m.add_batched_floor_sprite(sh, "decor_sh")
		arr.append(sh)

	var sp := Sprite2D.new()
	sp.texture = tex
	sp.scale = Vector2(0.46, 0.46)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sp.position = base_w + Vector2(0.0, -3.0)
	sp.z_index = base_z + 1
	m.add_batched_floor_sprite(sp, "decor")
	arr.append(sp)

func build_tile_cliffs(p: Vector2i) -> void:
	if not m.floor_nodes.has(p) or m.walls.has(p):
		return
	var elev: int = m._get_elev(p)
	var arr_l: Array = m.floor_nodes[p]
	var y_off: float = m._elev_y_offset(elev)
	var cliff_z: int = 3 if elev >= 2 else 1

	var south_p := p + Vector2i(0, 1)
	var south_is_down_ramp: bool = m.ramps.has(south_p) and (m.ramps[south_p] as Vector2i) == Vector2i(0, 1)
	var south_is_horiz_ramp: bool = m.ramps.has(south_p) and (m.ramps[south_p] as Vector2i).x != 0
	if not m.walls.has(south_p) and not south_is_down_ramp and m._get_elev(south_p) < elev:
		var c_south := Sprite2D.new()
		c_south.texture = m.art.cliff_south_tex
		# When directly north of a horizontal E-W ramp, trim the retaining stone face to the exact 20px drop so it seals the seam without burying the ramp steps!
		c_south.scale = Vector2(0.5, 0.25) if south_is_horiz_ramp else Vector2(0.5, 0.5)
		c_south.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if m.stone_mat != null:
			c_south.material = m.stone_mat
		c_south.position = m._grid_to_world(p) + Vector2(0.0, float(TILE_SIZE) * 0.5 + y_off + (10.5 if south_is_horiz_ramp else 21.0))
		c_south.z_index = cliff_z
		if elev <= 1:
			var cs_col := Color(0.76, 0.80, 0.88, 1.0)
			c_south.modulate = cs_col
			c_south.set_meta("base_modulate", cs_col)
		c_south.set_meta("is_cliff", true)
		m.add_batched_floor_sprite(c_south, "cliff")
		arr_l.append(c_south)
		if (not south_is_horiz_ramp) and m.art.cliff_moss_tex != null and not m.weak_ledges.has(p) and (absi(p.x * 17 + p.y * 23) % 8 < 3):
			var cmoss := Sprite2D.new()
			cmoss.texture = m.art.cliff_moss_tex
			cmoss.scale = Vector2(0.5, 0.5)
			cmoss.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			cmoss.flip_h = ((p.x + p.y) % 2 == 0)
			cmoss.position = m._grid_to_world(p) + Vector2(0.0, float(TILE_SIZE) * 0.5 + y_off + 19.0)
			var cm_col := Color(0.84, 0.88, 0.82, 0.90)
			cmoss.modulate = cm_col
			cmoss.set_meta("base_modulate", cm_col)
			cmoss.z_index = cliff_z + 1
			cmoss.set_meta("is_cliff", true)
			m.add_batched_floor_sprite(cmoss, "cliff_moss")
			arr_l.append(cmoss)

	var east_p := p + Vector2i(1, 0)
	var east_is_down_ramp: bool = m.ramps.has(east_p) and (m.ramps[east_p] as Vector2i) == Vector2i(1, 0)
	if not m.walls.has(east_p) and not east_is_down_ramp and m._get_elev(east_p) < elev:
		var c_east := Sprite2D.new()
		c_east.texture = m.art.cliff_side_tex
		c_east.scale = Vector2(0.5, 0.5)
		c_east.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if m.stone_mat != null:
			c_east.material = m.stone_mat
		c_east.position = m._grid_to_world(p) + Vector2(float(TILE_SIZE) * 0.5 + 12.0, y_off)
		c_east.z_index = cliff_z
		c_east.set_meta("is_cliff", true)
		m.add_batched_floor_sprite(c_east, "cliff")
		arr_l.append(c_east)

	var west_p := p + Vector2i(-1, 0)
	var west_is_down_ramp: bool = m.ramps.has(west_p) and (m.ramps[west_p] as Vector2i) == Vector2i(-1, 0)
	if not m.walls.has(west_p) and not west_is_down_ramp and m._get_elev(west_p) < elev:
		var c_west := Sprite2D.new()
		c_west.texture = m.art.cliff_side_tex
		c_west.scale = Vector2(0.5, 0.5)
		c_west.flip_h = true
		c_west.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if m.stone_mat != null:
			c_west.material = m.stone_mat
		c_west.position = m._grid_to_world(p) + Vector2(-float(TILE_SIZE) * 0.5 - 12.0, y_off)
		c_west.z_index = cliff_z
		c_west.set_meta("is_cliff", true)
		m.add_batched_floor_sprite(c_west, "cliff")
		arr_l.append(c_west)

	if elev <= 0 and m.walls.has(p + Vector2i(0, -1)):
		var c_nw := Sprite2D.new()
		c_nw.texture = m.art.cliff_south_tex
		c_nw.scale = Vector2(0.5, 0.5)
		c_nw.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if m.stone_mat != null:
			c_nw.material = m.stone_mat
		c_nw.position = Vector2(p.x * TILE_SIZE + TILE_SIZE * 0.5, p.y * TILE_SIZE + 21.0)
		var cnw_col := Color(0.66, 0.72, 0.84, 1.0)
		c_nw.modulate = cnw_col
		c_nw.set_meta("base_modulate", cnw_col)
		c_nw.z_index = -1
		c_nw.set_meta("is_cliff", true)
		m.add_batched_floor_sprite(c_nw, "cliff")
		arr_l.append(c_nw)

func attach_wall_sconce(w_node: Node2D, wall_pos: Vector2i) -> void:
	# Forged wrought-iron gothic wall sconce: soot plume on stone + iron wall plate + flared iron cradle + charred oak torch + live shader flame!
	var soot := Polygon2D.new()
	soot.polygon = PackedVector2Array([Vector2(-7.5, -45), Vector2(7.5, -45), Vector2(5.5, -24), Vector2(-5.5, -24)])
	soot.color = Color(0.02, 0.015, 0.02, 0.50)
	w_node.add_child(soot)

	var wall_plate := Polygon2D.new()
	wall_plate.polygon = PackedVector2Array([Vector2(-4.5, -26), Vector2(4.5, -26), Vector2(3.5, -10), Vector2(0, -8), Vector2(-3.5, -10)])
	wall_plate.color = Color("#1a202c")
	w_node.add_child(wall_plate)

	var rim_hi := Line2D.new()
	rim_hi.width = 1.2
	rim_hi.default_color = Color("#64748b")
	rim_hi.points = PackedVector2Array([Vector2(-4.0, -25.5), Vector2(4.0, -25.5)])
	w_node.add_child(rim_hi)

	var shaft := Polygon2D.new()
	shaft.polygon = PackedVector2Array([Vector2(-2.2, -29), Vector2(2.2, -29), Vector2(1.5, -15), Vector2(-1.5, -15)])
	shaft.color = Color("#4a2d18")
	w_node.add_child(shaft)

	var cradle := Polygon2D.new()
	cradle.polygon = PackedVector2Array([Vector2(-5.2, -28), Vector2(5.2, -28), Vector2(3.6, -22), Vector2(-3.6, -22)])
	cradle.color = Color("#2b3342")
	w_node.add_child(cradle)

	var ember_tip := Polygon2D.new()
	ember_tip.polygon = PackedVector2Array([Vector2(-3.2, -29.5), Vector2(3.2, -29.5), Vector2(2.4, -27.2), Vector2(-2.4, -27.2)])
	ember_tip.color = Color("#fb923c")
	if m.unshaded_mat != null:
		ember_tip.material = m.unshaded_mat
	w_node.add_child(ember_tip)

	var flame: Sprite2D = m._make_fire_flame_sprite(Vector2(24.0, 32.0), float(w_node.position.x * 0.13), 3.3, 1.55)
	flame.position = Vector2(0.0, -34.0)
	w_node.add_child(flame)

	var flame_halo := Sprite2D.new()
	flame_halo.texture = m.light_tex
	flame_halo.material = m.add_blend_mat
	flame_halo.modulate = Color(1.55, 0.72, 0.20, 0.44)
	flame_halo.position = Vector2(0, -30)
	flame_halo.scale = Vector2(0.30, 0.30)
	w_node.add_child(flame_halo)

	var sparks := CPUParticles2D.new()
	sparks.position = Vector2(0, -34)
	sparks.texture = m.art.ember_tex
	sparks.amount = 8
	sparks.lifetime = 0.90
	sparks.direction = Vector2(0, -1)
	sparks.spread = 32.0
	sparks.initial_velocity_min = 12.0
	sparks.initial_velocity_max = 28.0
	sparks.gravity = Vector2(0, -14)
	sparks.scale_amount_min = 0.22
	sparks.scale_amount_max = 0.48
	sparks.color_ramp = m._make_ember_gradient()
	w_node.add_child(sparks)

	var pl := PointLight2D.new()
	pl.position = Vector2(0, -20)
	pl.texture = m.light_tex
	pl.color = Color("#fb923c")
	pl.energy = 1.32
	pl.texture_scale = 2.15
	pl.height = 30.0
	w_node.add_child(pl)

	m.wall_sconces.append({"pos": wall_pos, "flame": flame, "light": pl, "halo": flame_halo, "sparks": sparks})

func react_nearby_wall_sconces(center: Vector2i, kind: String) -> void:
	for sc in m.wall_sconces:
		var sp: Vector2i = sc["pos"]
		if absi(sp.x - center.x) + absi(sp.y - center.y) > 5:
			continue
		var raw_pl: Variant = sc.get("light")
		var raw_fl: Variant = sc.get("flame")
		if not is_instance_valid(raw_pl) or not is_instance_valid(raw_fl):
			continue
		var pl: PointLight2D = raw_pl
		var fl: Sprite2D = raw_fl
		var tw := m.create_tween()
		tw.set_parallel(true)
		if kind == "FLARE":
			tw.tween_property(pl, "energy", 2.45, 0.14)
			tw.tween_property(fl, "scale", Vector2(0.76, 0.98), 0.14)
			var back := tw.chain()
			back.set_parallel(true)
			back.tween_property(pl, "energy", 1.32, 0.45)
			back.tween_property(fl, "scale", Vector2(24.0 / 48.0, 32.0 / 48.0), 0.45)
		else:
			tw.tween_property(pl, "energy", 0.38, 0.16)
			tw.tween_property(fl, "scale", Vector2(0.24, 0.30), 0.16)
			m._spawn_hit_sparks(sp + Vector2i(0, 1), Color("#e2e8f0"), 4)
			var back := tw.chain()
			back.set_parallel(true)
			back.tween_property(pl, "energy", 1.32, 0.65)
			back.tween_property(fl, "scale", Vector2(24.0 / 48.0, 32.0 / 48.0), 0.65)

# ------------------------------------------------------------------------------
# Traps, Pressure-Plate Wall Jets & Destructible Environment Architecture
# ------------------------------------------------------------------------------

func search_for_traps(radius: int) -> int:
	var pp: Vector2i = m.player_ent["pos"]
	var found: int = 0
	for tp in m.traps.keys():
		var tr: Dictionary = m.traps[tp]
		if bool(tr.get("disarmed", false)) or bool(tr.get("revealed", false)):
			continue
		var d: int = maxi(absi(tp.x - pp.x), absi(tp.y - pp.y))
		if d <= radius:
			tr["revealed"] = true
			spawn_trap_visual(tr)
			m._spawn_popup(tp, "⚠ %s!" % str(tr["kind"]), Color("#facc15"))
			found += 1
	return found

func spawn_trap_visual(tr: Dictionary) -> void:
	if tr.get("node") != null and is_instance_valid(tr["node"]):
		return
	var tp: Vector2i = tr["pos"]
	var el: int = m._get_elev(tp)
	var node := Node2D.new()
	node.position = m._grid_to_world(tp) + Vector2(0.0, m._elev_y_offset(el))
	if str(tr.get("kind", "")) == "PRESSURE_PLATE":
		node.z_index = 4 if el >= 2 else 2
		if tr.has("nozzle_pos"):
			var np: Vector2i = tr["nozzle_pos"]
			var noz_world: Vector2 = m._grid_to_world(np) + Vector2(0.0, 12.0)
			var rel_noz: Vector2 = noz_world - node.position
			var conduit := Line2D.new()
			conduit.width = 2.0
			conduit.default_color = Color(0.62, 0.46, 0.24, 0.44)
			conduit.points = PackedVector2Array([Vector2.ZERO, rel_noz])
			conduit.z_index = -1
			node.add_child(conduit)
			var vent := ColorRect.new()
			vent.position = rel_noz + Vector2(-7.0, -18.0)
			vent.size = Vector2(14.0, 10.0)
			vent.color = Color("#1e242e")
			node.add_child(vent)
			var slit := ColorRect.new()
			slit.position = rel_noz + Vector2(-4.0, -15.0)
			slit.size = Vector2(8.0, 4.0)
			slit.color = Color("#ea580c") if str(tr.get("jet_kind", "")) == "WALL_FLAME_JET" else Color("#7dd3fc")
			node.add_child(slit)
		var pspr := Sprite2D.new()
		pspr.texture = m.art.pressure_plate_tex
		pspr.scale = Vector2(0.5, 0.5)
		pspr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		node.add_child(pspr)
		m.floor_layer.add_child(node)
	else:
		# Diegetic sculpted forged-iron caltrops / bronze tripwire alarm bell (replaces raw Unicode emojis!)
		if str(tr["kind"]) == "CALTROPS":
			for off_c in [Vector2(-7.0, 2.0), Vector2(6.0, -3.0), Vector2(0.0, 5.0)]:
				var spk := Polygon2D.new()
				spk.position = off_c
				spk.polygon = PackedVector2Array([Vector2(0.0, -6.0), Vector2(4.5, 4.0), Vector2(-4.5, 4.0)])
				spk.color = Color("#94a3b8")
				node.add_child(spk)
				var tip := Polygon2D.new()
				tip.position = off_c
				tip.polygon = PackedVector2Array([Vector2(0.0, -6.0), Vector2(2.0, -1.0), Vector2(-2.0, -1.0)])
				tip.color = Color("#e2e8f0")
				node.add_child(tip)
		else:
			var wire := Line2D.new()
			wire.points = PackedVector2Array([Vector2(-15.0, 2.0), Vector2(15.0, -2.0)])
			wire.width = 1.6
			wire.default_color = Color(0.95, 0.76, 0.30, 0.72)
			node.add_child(wire)
			var bell := Polygon2D.new()
			bell.polygon = PackedVector2Array([Vector2(0.0, -7.0), Vector2(6.0, 3.0), Vector2(-6.0, 3.0)])
			bell.color = Color("#d99b38")
			node.add_child(bell)
		m.surface_layer.add_child(node)
	tr["node"] = node

func check_trap_trigger(p: Vector2i, victim: Dictionary = {}) -> void:
	if not m.traps.has(p):
		return
	var tr: Dictionary = m.traps[p]
	if bool(tr.get("disarmed", false)):
		return
	var target: Dictionary = m.player_ent if victim.is_empty() else victim
	var tkind: String = str(tr.get("kind", ""))
	if tkind == "PRESSURE_PLATE":
		if target.get("kind") == "PROP" and not (str(target.get("prop_kind", "")) in ["BOULDER", "OIL_CASK"]):
			return
		if m.pressure_plate_cooldowns.has(p):
			return
		m.pressure_plate_cooldowns[p] = 1
		var suppress_trap: bool = (target.get("kind") == "MONSTER" and not m.is_monster_player_engaged(target))
		if suppress_trap:
			m.begin_env_autonomous()
		fire_wall_jet(tr, target)
		if suppress_trap:
			m.end_env_autonomous()
		return
	if target.get("kind") == "PROP":
		return
	tr["revealed"] = true
	tr["disarmed"] = true
	if is_instance_valid(tr.get("node")):
		tr["node"].queue_free()
	tr["node"] = null
	if tkind == "CALTROPS":
		m.sfx.play("slash")
		if target["kind"] == "PLAYER":
			m._damage_entity(m.player_ent, 4, Color("#f43f5e"), "▲ CALTROPS -4!")
			m._log("▲ Stepped on hidden Caltrops (-4 HP)! Press Space occasionally to Search.")
		else:
			m.combo.register_link("TRAP SPRING")
			m._damage_entity(target, 5, Color("#facc15"), "▲ CALTROPS -5!")
			m._log("▲ %s triggered hidden Caltrops (-5 HP)!" % str(target.get("name", "Foe")))
	else:
		m.sfx.play("boom", -8.0)
		var woken: int = CombatSilQ.alert_monsters_by_noise(p, 12, m.entities)
		m._spawn_popup(p, "🔔 ALARM! (%d WOKEN)" % woken, Color("#facc15"))
		m._log("🔔 Triggered an Alarm Bell! %d nearby monster(s) alerted!" % woken)

func fire_wall_jet(tr: Dictionary, _trigger_ent: Dictionary) -> void:
	var plate_p: Vector2i = tr["pos"]
	var nozzle_p: Vector2i = tr.get("nozzle_pos", plate_p)
	var jdir: Vector2i = tr.get("jet_dir", Vector2i(0, 1))
	var jkind: String = str(tr.get("jet_kind", "WALL_FLAME_JET"))
	var lane: Array[Vector2i] = []
	var beam_pts: Array[Vector2i] = [nozzle_p]
	for step_i in range(1, 7):
		var tp: Vector2i = nozzle_p + jdir * step_i
		if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
			break
		if m.walls.has(tp) or (m.doors.has(tp) and not bool(m.doors[tp].get("open", false))):
			break
		lane.append(tp)
		beam_pts.append(tp)
	if lane.is_empty():
		return

	if jkind == "WALL_FLAME_JET":
		m.combo.register_link("WALL FLAME JET")
		m.sfx.play("fire", -9.0)
		m.shake_strength = maxf(m.shake_strength, 5.2)
		m._spawn_popup(plate_p, "⚙ CLICK → 🔥 FLAME JET!", Color("#fb923c"))
		m._log("⚙ Pressure Plate triggered a Wall Flame Jet!")
		m._spawn_beam_vfx(beam_pts, Color("#f97316"))
		var jet_p := CPUParticles2D.new()
		jet_p.position = m._grid_to_world(nozzle_p) + Vector2(0.0, 6.0)
		jet_p.texture = m.art.ember_tex
		jet_p.one_shot = true
		jet_p.explosiveness = 0.78
		jet_p.amount = 28
		jet_p.lifetime = 0.46
		jet_p.direction = Vector2(float(jdir.x), float(jdir.y))
		jet_p.spread = 18.0
		jet_p.initial_velocity_min = 145.0
		jet_p.initial_velocity_max = 250.0
		jet_p.scale_amount_min = 0.38
		jet_p.scale_amount_max = 0.90
		jet_p.color_ramp = m._make_ember_gradient()
		m.fx_layer.add_child(jet_p)
		jet_p.emitting = true
		m.get_tree().create_timer(0.68).timeout.connect(jet_p.queue_free)
		var hit_ids: Dictionary = {}
		for tp in lane:
			var cur_s: String = str(m.surfaces.get(tp, ""))
			if cur_s == "OIL" or m.oil_slick.has(tp) or m.oil_film.has(tp):
				m._ignite_connected_oil(tp, 13)
			elif cur_s == "WET":
				m.surfaces[tp] = "STEAM"
				m.steam_timers[tp] = 4
				m.liquid_volume.erase(tp)
				m._fade_waterfalls_from(tp)
				m._set_surface(tp, "STEAM")
				m._refresh_surface_neighbors(tp)
			elif cur_s == "ICE":
				m._melt_ice_patch(tp)
			elif not m.chasms.has(tp):
				m._set_surface(tp, "BURNING")
				m.burn_timers[tp] = maxi(int(m.burn_timers.get(tp, 0)), 3)
			var he: Dictionary = m._get_entity_at(tp)
			if not he.is_empty() and not hit_ids.has(he["id"]):
				hit_ids[he["id"]] = true
				var hpk: String = str(he.get("prop_kind", ""))
				if hpk == "OIL_CASK":
					m._detonate_oil_cask(he, 1, 14)
				elif hpk == "SNUFFED_BRAZIER":
					relight_brazier(he)
				elif he["kind"] == "PLAYER":
					m._play_fire_engulf_fx(m.player_ent, 1)
					m._damage_player_hazard(4 if m.depth == 1 else 5, Color("#f97316"), "🔥 FLAME JET -%d!", true)
				elif he["kind"] == "MONSTER":
					m._play_fire_engulf_fx(he, 1)
					m._damage_entity(he, 8, Color("#f97316"), "🔥 FLAME JET -8")
	else:
		m.combo.register_link("WALL GALE VENT")
		m.sfx.play("wind", -9.0)
		m.shake_strength = maxf(m.shake_strength, 4.5)
		m._spawn_popup(plate_p, "⚙ CLICK → 💨 GALE VENT!", Color("#7dd3fc"))
		m._log("⚙ Pressure Plate triggered a Wall Gale Vent!")
		m._spawn_beam_vfx(beam_pts, Color("#bae6fd"))
		m._pulse_nearby_flames_wind(plate_p, jdir)
		var push_list: Array = []
		var seen_ids: Dictionary = {}
		var surged_liquid: bool = false
		for tp in lane:
			var he: Dictionary = m._get_entity_at(tp)
			if not he.is_empty() and not seen_ids.has(he["id"]):
				seen_ids[he["id"]] = true
				push_list.append(he)
			var cur_s: String = str(m.surfaces.get(tp, ""))
			if not surged_liquid and cur_s in ["WET", "OIL"] and (he.is_empty() or not (str(he.get("prop_kind", "")) in ["BOULDER", "OIL_CASK"])):
				surged_liquid = true
				m._trigger_liquid_wave(tp, jdir, cur_s)
			elif cur_s in ["SMOKE", "STEAM"] and he.is_empty():
				m._trigger_cloud_gust(tp, jdir, cur_s)
		for he in push_list:
			if int(he.get("hp", 0)) > 0 and not m._is_immovable(he):
				m._slide_entity(he, jdir, 4, 1, 4)

func collapse_pillar(pillar: Dictionary, collapse_dir: Vector2i = Vector2i(0, 1)) -> void:
	if pillar.is_empty() or bool(pillar.get("collapsed", false)):
		return
	m.begin_sim_batch()
	pillar["collapsed"] = true
	pillar["hp"] = 0
	var cp: Vector2i = pillar["pos"]
	var raw_pn: Variant = pillar.get("node")
	if is_instance_valid(raw_pn):
		(raw_pn as Node).queue_free()
	pillar["node"] = null
	m.entities.erase(pillar)
	m.mark_nav_dirty()

	var topple_dir: Vector2i = collapse_dir if collapse_dir != Vector2i.ZERO else Vector2i(0, 1)
	if topple_dir.x != 0 and topple_dir.y != 0:
		topple_dir = Vector2i(signi(topple_dir.x), 0) if absi(topple_dir.x) >= absi(topple_dir.y) else Vector2i(0, signi(topple_dir.y))

	m.combo.register_link("PILLAR COLLAPSE")
	_emit_chain_event("CHANDELIER_OR_PILLAR_COLLAPSE", {"source": "CRUMBLING_PILLAR", "pos": cp, "dir": topple_dir})
	_emit_chain_event("OBSTACLE_ACTUATED", {"kind": "CRUMBLING_PILLAR", "pos": cp})
	m.sfx.play_at("pillar_crumble", m._grid_to_world(cp), -6.5)
	m.shake_strength = maxf(m.shake_strength, 6.2 if m.depth == 1 else 7.6)
	m.trigger_hitstop(0.042)
	m._do_hitstop(0.032, 0.24)
	m._spawn_shockwave(cp, 145.0, Color(0.86, 0.78, 0.64, 0.44), 0.018)
	m._spawn_hit_sparks(cp, Color("#cbd5e1"), 18)
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_debris_3d(cp, "STONE", 14)
	m._spawn_popup(cp, "🏛 DOMINO PILLAR FALL!", Color("#fde047"))
	m._log("🏛 Load-bearing Domino Pillar toppled 3 tiles in the impact direction, crushing everything in its path!")

	var hit_ids: Dictionary = {}
	var domino_chain: Array = []
	var topple_lane: Array[Vector2i] = []

	# 1) Directional 3-Tile Toppling Column Sweep (14 kinetic dmg, snaps bridges, breaches cracked walls, & chains pillars!)
	for step_i in range(1, 4):
		var tp: Vector2i = cp + topple_dir * step_i
		if tp.x <= 0 or tp.y <= 0 or tp.x >= m.map_w - 1 or tp.y >= m.map_h - 1:
			break
		if m.walls.has(tp):
			if str(m.walls.get(tp, "")) == "CRACKED_WALL":
				breach_cracked_wall(tp)
			else:
				if m.destruct != null:
					m.destruct.damage_wall_at(tp, 16, "SEISMIC", topple_dir)
				if m.walls.has(tp):
					break
		if m.doors.has(tp) and m.destruct != null:
			m.destruct.damage_door_at(tp, 16, "HEAVY_KINETIC", topple_dir)
		if m.destruct != null:
			m.destruct.damage_clutter_at(tp, 16, "SEISMIC", topple_dir)
		topple_lane.append(tp)
		if m.wooden_bridges.has(tp):
			damage_or_collapse_bridge(tp, "PILLAR", true)
		if m.weak_ledges.has(tp):
			collapse_weak_ledge(tp)
		if m.chasms.has(tp):
			continue
		m._spawn_rubble_debris(tp, 3)
		m._spawn_hit_sparks(tp, Color("#e2e8f0"), 7)
		if str(m.surfaces.get(tp, "")) == "" and not (m.doors.has(tp) and not bool(m.doors[tp].get("open", false))):
			m.surfaces[tp] = "SMOKE"
			m.steam_timers[tp] = 3
			m._set_surface(tp, "SMOKE")
		var v: Dictionary = m._get_entity_at(tp)
		if not v.is_empty() and not hit_ids.has(v["id"]):
			hit_ids[v["id"]] = true
			var vpk: String = str(v.get("prop_kind", ""))
			if vpk == "CRUMBLING_PILLAR" and not bool(v.get("collapsed", false)):
				domino_chain.append(v)
			elif v["kind"] == "PLAYER":
				m._damage_player_hazard(5 if m.depth == 1 else 7, Color("#fb923c"), "🏛 PILLAR CRUSH -%d!", false)
			elif v["kind"] == "MONSTER":
				m._damage_entity(v, 14, Color("#fde047"), "🏛 DOMINO CRUSH -14!", true)
				m.complete_accident_challenge("domino_kill")
			elif vpk == "OIL_CASK":
				m._rupture_oil_cask_at(v, v["pos"], false)
			elif v["kind"] == "PROP" and m.destruct != null:
				m.destruct.damage_prop(v, 14, "SEISMIC", topple_dir)

	# Visual falling stone column silhouette stretching along topple_dir!
	if not topple_lane.is_empty() and m.fx_layer != null and is_instance_valid(m.fx_layer):
		var col_ln := Line2D.new()
		col_ln.z_index = 26
		col_ln.width = 18.0
		col_ln.default_color = Color(0.68, 0.64, 0.56, 0.88)
		var p0: Vector2 = m._grid_to_world(cp) + Vector2(0.0, m._elev_y_offset(m._get_elev(cp)) - 8.0)
		var p1: Vector2 = m._grid_to_world(topple_lane[topple_lane.size() - 1]) + Vector2(0.0, m._elev_y_offset(m._get_elev(topple_lane[topple_lane.size() - 1])) - 4.0)
		col_ln.points = PackedVector2Array([p0, p1])
		m.fx_layer.add_child(col_ln)
		var ctw := m.create_tween()
		ctw.tween_property(col_ln, "modulate:a", 0.0, 0.36).set_ease(Tween.EASE_IN)
		ctw.tween_callback(col_ln.queue_free)

	# 2) Immediate 3×3 Base Rockfall (adjacent splash + smoke dust)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var tp := cp + Vector2i(dx, dy)
			if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
				continue
			if m.walls.has(tp) or m.chasms.has(tp) or not m._has_blast_los(cp, tp):
				continue
			m._spawn_rubble_debris(tp, 2)
			if m.weak_ledges.has(tp):
				collapse_weak_ledge(tp)
			if str(m.surfaces.get(tp, "")) == "" and not (m.doors.has(tp) and not bool(m.doors[tp].get("open", false))):
				m.surfaces[tp] = "SMOKE"
				m.steam_timers[tp] = 3
				m._set_surface(tp, "SMOKE")
			var v: Dictionary = m._get_entity_at(tp)
			if not v.is_empty() and not hit_ids.has(v["id"]):
				hit_ids[v["id"]] = true
				var vpk: String = str(v.get("prop_kind", ""))
				if v["kind"] == "PLAYER":
					m._damage_player_hazard(4 if m.depth == 1 else 6, Color("#fb923c"), "🪨 ROCKFALL -%d!", false)
				elif v["kind"] == "MONSTER":
					m._damage_entity(v, 10, Color("#fde047"), "🪨 ROCKFALL -10", true)
					if int(v.get("hp", 0)) <= 0:
						m.complete_accident_challenge("domino_kill")
				elif vpk == "OIL_CASK":
					m._rupture_oil_cask_at(v, v["pos"], false)

	# 3) Pillar-to-Pillar Domino Chain!
	for next_pil in domino_chain:
		if not bool(next_pil.get("collapsed", false)):
			m.combo.register_link("PILLAR DOMINO CHAIN")
			collapse_pillar(next_pil, topple_dir)

	var drop_cands: Array[Vector2i] = []
	if topple_dir != Vector2i.ZERO:
		drop_cands.append(cp + topple_dir)
	drop_cands.append(cp)
	for dp in drop_cands:
		if dp.x <= 0 or dp.y <= 0 or dp.x >= m.map_w - 1 or dp.y >= m.map_h - 1:
			continue
		if not m.walls.has(dp) and not m.chasms.has(dp) and not (m.doors.has(dp) and not bool(m.doors[dp].get("open", false))) and m._get_entity_at(dp).is_empty():
			var b_col: Dictionary = m._spawn_entity(DungeonGen._make_boulder("boulder_col_%d_%d" % [m.turn_num, m.rng.randi_range(1, 99999)], dp))
			if m.realtime_mode and m.realtime != null:
				m.realtime.init_entity(b_col)
				if topple_dir != Vector2i.ZERO:
					m.realtime.apply_impulse(b_col, Vector2(topple_dir).normalized() * 310.0, 4)
			break

	m.queue_noise_alert(cp, 11.0)
	if m.realtime_mode and m.realtime != null:
		m.realtime.apply_blast_wave_3d(cp, 2.4, 290.0)
	m._wake_adjacent_dormant_fluids(cp)
	m.mark_fov_dirty()
	m.end_sim_batch()
	m._rebuild_active_telegraphs()

# ------------------------------------------------------------------------------
# Tier-2 Set-Pieces: Destructible Wooden Bridges & Hanging Iron Chandeliers
# ------------------------------------------------------------------------------

func spawn_wooden_bridge(p: Vector2i) -> void:
	if not m.wooden_bridges.has(p) or m.floor_layer == null or not is_instance_valid(m.floor_layer):
		return
	var b: Dictionary = m.wooden_bridges[p]
	var raw_old: Variant = b.get("node")
	if is_instance_valid(raw_old):
		(raw_old as Node).queue_free()

	var root := Node2D.new()
	root.position = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(m._get_elev(p)))
	root.z_index = 2

	# Abyssal pit dark backdrop visible through plank seams
	var pit := Sprite2D.new()
	pit.texture = m.art.chasm_tex
	pit.scale = Vector2(0.5, 0.5)
	pit.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if m.chasm_mat != null:
		pit.material = m.get_chasm_rim_material(p)
	pit.z_index = -1
	root.add_child(pit)

	# Determine span direction (E-W default vs N-S) & render supersampled 96px normal-mapped weathered oak deck!
	var span_ew: bool = (m.wooden_bridges.has(p + Vector2i(1, 0)) or m.wooden_bridges.has(p + Vector2i(-1, 0)) or m.chasms.has(p + Vector2i(0, -1)) or m.chasms.has(p + Vector2i(0, 1)))
	var deck := Sprite2D.new()
	deck.texture = m.art.bridge_plank_h_tex if span_ew else m.art.bridge_plank_v_tex
	deck.scale = Vector2(0.5, 0.5)
	deck.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	deck.z_index = 1
	root.add_child(deck)

	m.floor_layer.add_child(root)
	b["node"] = root

func damage_or_collapse_bridge(p: Vector2i, reason: String = "DAMAGE", instant_snap: bool = false, dmg: int = 3) -> void:
	if not m.wooden_bridges.has(p):
		return
	var b: Dictionary = m.wooden_bridges[p]
	if bool(b.get("collapsed", false)):
		return
	if _in_living_bridge:
		return
	var lv_br: Variant = m.get("living") if (is_instance_valid(m) and m is Node and "living" in m) else null
	if lv_br != null and bool(lv_br.is_active_foundry()):
		var bmap: Variant = lv_br.get("_bridge_tile_to_idx")
		if not (bmap is Dictionary) or (bmap as Dictionary).has(p):
			_in_living_bridge = true
			if reason == "FIRE":
				lv_br.on_fire_at_tile(p)
			elif instant_snap or reason == "BOULDER" or reason == "HEAVY_ROLL" or reason == "EXPLOSION" or reason == "PILLAR" or reason == "CHANDELIER" or reason == "ACID":
				lv_br.on_boulder_or_heavy_hit_tile(p)
			elif reason != "SLASH":
				# Light non-melee external hit (SLASH is forwarded via RealTimeController -> on_melee_swing).
				var raw_pe: Variant = m.get("player_ent")
				lv_br.on_melee_swing(raw_pe if raw_pe is Dictionary else {}, [p])
			_in_living_bridge = false
			return
	if instant_snap:
		collapse_wooden_bridge(p, reason)
		return
	if reason == "FIRE":
		var rem_b: int = int(b.get("burning", 0))
		if rem_b <= 0:
			b["burning"] = 2
			var raw_bn: Variant = b.get("node")
			if is_instance_valid(raw_bn):
				(raw_bn as CanvasItem).modulate = Color(1.42, 0.74, 0.36, 1.0)
			m.combo.register_link("BURNING BRIDGE")
			m._spawn_popup(p, "🔥 BRIDGE BURNING!", Color("#fb923c"))
		else:
			rem_b -= 1
			b["burning"] = rem_b
			if rem_b <= 0:
				collapse_wooden_bridge(p, "FIRE")
	else:
		b["hp"] = int(b.get("hp", 6)) - dmg
		m._spawn_wood_splinters(p)
		if int(b["hp"]) <= 0:
			collapse_wooden_bridge(p, reason)
		else:
			m.sfx.play_at("wood_crack", m._grid_to_world(p), -6.5)
			var raw_bn2: Variant = b.get("node")
			if is_instance_valid(raw_bn2):
				(raw_bn2 as CanvasItem).modulate = Color(0.78, 0.66, 0.56, 1.0)
			m._spawn_popup(p, "🪓 BRIDGE CRACKING (%d HP)" % int(b["hp"]), Color("#fbbf24"))

func collapse_wooden_bridge(p: Vector2i, _reason: String = "COLLAPSE") -> void:
	if not m.wooden_bridges.has(p):
		return
	m.begin_sim_batch()
	# Cascade structural collapse across the connected timber bridge span (up to 6 planks)!
	var span: Array[Vector2i] = []
	var seen: Dictionary = {p: true}
	var q: Array[Vector2i] = [p]
	var head: int = 0
	while head < q.size() and span.size() < 6:
		var cur: Vector2i = q[head]
		head += 1
		span.append(cur)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var np: Vector2i = cur + d
			if m.wooden_bridges.has(np) and not seen.has(np):
				seen[np] = true
				q.append(np)

	m.combo.register_link("BRIDGE COLLAPSE")
	_emit_chain_event("ROPE_SNAPPED", {"kind": "WOODEN_BRIDGE", "pos": p})
	_emit_chain_event("OBSTACLE_ACTUATED", {"kind": "WOODEN_BRIDGE", "pos": p, "span_count": span.size()})
	m.sfx.play_at("wood_collapse", m._grid_to_world(p), -6.0)
	m.shake_strength = maxf(m.shake_strength, 6.2)
	m._spawn_shockwave(p, 150.0, Color(0.86, 0.62, 0.34, 0.48), 0.018)
	m._spawn_popup(p, "🌉 BRIDGE COLLAPSED!", Color("#fde047"))
	m._log("🌉 Timber bridge splintered and collapsed into the Abyssal Chasm!")

	for bp in span:
		var b: Dictionary = m.wooden_bridges.get(bp, {})
		if not b.is_empty():
			b["collapsed"] = true
			var raw_n: Variant = b.get("node")
			if is_instance_valid(raw_n):
				(raw_n as Node).queue_free()
			b["node"] = null
		m.wooden_bridges.erase(bp)
		m._clear_surface_at(bp)
		m.chasms[bp] = true
		m.elevation[bp] = 0
		if m.surface_layer != null and is_instance_valid(m.surface_layer):
			var ch_spr := Sprite2D.new()
			ch_spr.texture = m.art.chasm_tex
			ch_spr.scale = Vector2(0.5, 0.5)
			ch_spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			if m.chasm_mat != null:
				ch_spr.material = m.get_chasm_rim_material(bp)
			ch_spr.position = m._grid_to_world(bp)
			m.surface_layer.add_child(ch_spr)
			m.surface_nodes[bp] = ch_spr
		m._spawn_wood_splinters(bp)

	# Plunge any creatures or props caught on the collapsed span!
	var plunged_ids: Dictionary = {}
	for bp in span:
		for e in m.entities.duplicate():
			if int(e.get("hp", 0)) <= 0 or plunged_ids.has(e["id"]):
				continue
			var ep: Vector2i = e["pos"]
			var sz_t: int = int(e.get("size_tiles", 1))
			var on_plank: bool = (bp.x >= ep.x and bp.x < ep.x + sz_t and bp.y >= ep.y and bp.y < ep.y + sz_t)
			if not on_plank:
				continue
			plunged_ids[e["id"]] = true
			if e["kind"] == "PLAYER":
				if m.realtime_mode and m.realtime != null and m.realtime.is_player_invulnerable():
					if not m.realtime.trigger_phantom_graze(m._grid_to_world(bp)):
						m._spawn_popup(bp, "⚡ DASHED CLEAR!", Color("#38bdf8"))
					continue
				# Rescue-scramble player onto nearest safe adjacent floor tile with minor fall damage
				var safe_p: Vector2i = _find_nearest_safe_floor(bp)
				if safe_p != Vector2i(-1, -1):
					e["pos"] = safe_p
					if m.realtime_mode and m.realtime != null:
						e["wpos"] = m.realtime._tile_center(safe_p)
						e["vel"] = Vector2.ZERO
						m.realtime._sync_entity_visual(e, 1.0)
				m._damage_player_hazard(5, Color("#fb923c"), "🌉 SCRAMBLED CLEAR -%d!")
			elif e["kind"] == "MONSTER":
				m.combo.register_link("BRIDGE PLUNGE")
				if m.realtime_mode and m.realtime != null:
					m.realtime.refund_focus(22.0)
				m._damage_entity(e, 999, Color("#c084fc"), "🌉 BRIDGE PLUNGE!")
				m.complete_accident_challenge("bridge_kill")
			else:
				m._damage_entity(e, 999, Color("#c084fc"), "🌉 PLUNGED!")

	m.queue_noise_alert(p, 9.5)
	m.mark_fluid_geom_dirty()
	m.mark_nav_dirty()
	m.mark_fov_dirty()
	m.end_sim_batch()

func _find_nearest_safe_floor(origin: Vector2i) -> Vector2i:
	for r in range(1, 5):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var cand := origin + Vector2i(dx, dy)
				if cand.x <= 0 or cand.y <= 0 or cand.x >= m.map_w - 1 or cand.y >= m.map_h - 1:
					continue
				if not m.walls.has(cand) and not m.chasms.has(cand) and not m.wooden_bridges.has(cand):
					return cand
	return Vector2i(-1, -1)

func spawn_chandelier(ch: Dictionary) -> void:
	if m.surface_layer == null or not is_instance_valid(m.surface_layer) or m.fx_layer == null or not is_instance_valid(m.fx_layer):
		return
	var cp: Vector2i = ch["pos"]
	var wp: Vector2i = ch["winch_pos"]
	var cw: Vector2 = m._grid_to_world(cp) + Vector2(0.0, m._elev_y_offset(m._get_elev(cp)))
	var ww: Vector2 = m._grid_to_world(wp) + Vector2(0.0, m._elev_y_offset(m._get_elev(wp)))

	# 1) Soft dual-layer feathered floor shadow + warm overhead golden candle light pool (zero harsh comic rings!)
	var shadow_node := Node2D.new()
	shadow_node.position = cw
	shadow_node.z_index = 2
	if m.art.soft_shadow_tex != null:
		var sh_spr := Sprite2D.new()
		sh_spr.texture = m.art.soft_shadow_tex
		sh_spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sh_spr.scale = Vector2(1.18, 1.10)
		sh_spr.modulate = Color(1.0, 1.0, 1.0, 0.56)
		shadow_node.add_child(sh_spr)
	var pool_glow := Sprite2D.new()
	pool_glow.texture = m.light_tex
	pool_glow.material = m.add_blend_mat
	pool_glow.modulate = Color(1.0, 0.72, 0.24, 0.20)
	pool_glow.scale = Vector2(0.52, 0.36)
	shadow_node.add_child(pool_glow)
	m.surface_layer.add_child(shadow_node)
	ch["node"] = shadow_node

	# 2) Real 3D-to-2D Sculpted Hanging Wrought-Iron Candle Chandelier (sways gently in Main._process!)
	# In True 3D Diorama mode, skip spawning the hidden 160x160 2D PropRig3D SubViewport (created lazily on F9 2D toggle!).
	var ring_node := Node2D.new()
	ring_node.position = cw + Vector2(0.0, -48.0)
	ring_node.z_index = 36
	# 2 live animated shader candle flickers on front rim + soft golden additive halo!
	for foff in [Vector2(-16.0, -2.0), Vector2(15.0, -1.0)]:
		var cfl: Sprite2D = m._make_fire_flame_sprite(Vector2(11.0, 14.0), foff.x * 0.31, 3.6, 1.35)
		cfl.position = foff
		ring_node.add_child(cfl)
	var ch_halo := Sprite2D.new()
	ch_halo.texture = m.light_tex
	ch_halo.material = m.add_blend_mat
	ch_halo.modulate = Color(1.35, 0.82, 0.28, 0.30)
	ch_halo.scale = Vector2(0.38, 0.30)
	ring_node.add_child(ch_halo)
	var ch_light := PointLight2D.new()
	ch_light.texture = m.light_tex
	ch_light.color = Color("#fbbf24")
	ch_light.energy = 1.45
	ch_light.texture_scale = 2.30
	ch_light.height = 52.0
	ring_node.add_child(ch_light)
	m.fx_layer.add_child(ring_node)
	ch["ring_node"] = ring_node
	ch["light"] = ch_light
	ch["base_ring_pos"] = ring_node.position
	if not m.diorama_3d_enabled:
		ensure_chandelier_2d_rig(ch)

	# 3) Taut Braided Hemp Rope Line connecting Winch Anchor -> Overhead Chandelier Ring
	var rope := Line2D.new()
	rope.z_index = 35
	rope.width = 2.4
	rope.default_color = Color(0.76, 0.60, 0.34, 0.86)
	rope.points = PackedVector2Array([ww + Vector2(0.0, -6.0), ring_node.position + Vector2(0.0, -12.0)])
	m.fx_layer.add_child(rope)
	ch["rope_line"] = rope

	# 4) Sculpted Interactive Forged-Iron Pulley Winch Anchor at winch_pos
	var winch := Node2D.new()
	winch.position = ww
	winch.z_index = 5
	if m.art.soft_shadow_tex != null:
		var wsh := Sprite2D.new()
		wsh.texture = m.art.soft_shadow_tex
		wsh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		wsh.position = Vector2(0.0, 8.0)
		wsh.scale = Vector2(0.46, 0.36)
		winch.add_child(wsh)
	var plate := Polygon2D.new()
	plate.polygon = PackedVector2Array([Vector2(-11, -9), Vector2(11, -9), Vector2(13, 10), Vector2(-13, 10)])
	plate.color = Color("#262b36")
	winch.add_child(plate)
	var bevel_p := Line2D.new()
	bevel_p.closed = true
	bevel_p.width = 1.4
	bevel_p.default_color = Color("#64748b")
	bevel_p.points = plate.polygon
	winch.add_child(bevel_p)
	var drum := Polygon2D.new()
	drum.polygon = PackedVector2Array([Vector2(-7, -5), Vector2(7, -5), Vector2(7, 4), Vector2(-7, 4)])
	drum.color = Color("#785226")
	winch.add_child(drum)
	var gear := Line2D.new()
	gear.closed = true
	gear.width = 2.2
	gear.default_color = Color("#f59e0b")
	var gpts := PackedVector2Array()
	for gi in range(8):
		var ga: float = TAU * float(gi) / 8.0
		gpts.append(Vector2(cos(ga) * 8.0, sin(ga) * 8.0))
	gear.points = gpts
	winch.add_child(gear)
	var wlbl := Label.new()
	wlbl.text = "⚓"
	wlbl.position = Vector2(-8.0, -28.0)
	wlbl.add_theme_font_size_override("font_size", 13)
	wlbl.add_theme_color_override("font_color", Color("#fef08a"))
	m._style_outlined_label(wlbl, 3)
	winch.add_child(wlbl)
	m.surface_layer.add_child(winch)
	ch["winch_node"] = winch
	if not ch.has("swing_ang"):
		ch["swing_ang"] = Vector2.ZERO
	if not ch.has("swing_vel"):
		ch["swing_vel"] = Vector2.ZERO
	ch["drop_target_pos"] = cp

func ensure_chandelier_2d_rig(ch: Dictionary) -> void:
	if ch.is_empty() or bool(ch.get("dropped", false)):
		return
	var raw_rn: Variant = ch.get("ring_node")
	if not is_instance_valid(raw_rn):
		return
	var ring_node: Node2D = raw_rn as Node2D
	var existing_rig: Variant = ch.get("prop_rig_2d")
	if is_instance_valid(existing_rig):
		var er := existing_rig as SubViewport
		er.size = Vector2i(160, 160)
		er.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		er.process_mode = Node.PROCESS_MODE_INHERIT
		return
	var ch_rig := PropRig3D.new()
	ch_rig.name = "Chandelier2DRig"
	ch_rig.setup("CHANDELIER", 160, "NE")
	ring_node.add_child(ch_rig)
	ring_node.move_child(ch_rig, 0)
	var ch_spr := Sprite2D.new()
	ch_spr.texture = ch_rig.get_texture()
	ch_spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	ch_spr.scale = Vector2(0.56, 0.56)
	if m.outline_3d_shader != null:
		var cmat := ShaderMaterial.new()
		cmat.shader = m.outline_3d_shader
		cmat.set_shader_parameter("emissive_tint", Vector3(1.0, 0.78, 0.28))
		cmat.set_shader_parameter("emissive_strength", 0.95)
		cmat.set_shader_parameter("rim_boost", 0.22)
		ch_spr.material = cmat
	ring_node.add_child(ch_spr)
	ring_node.move_child(ch_spr, 1)
	ch["prop_rig_2d"] = ch_rig
	ch["spr_2d"] = ch_spr

func sync_chandeliers_for_visual_mode(is_3d: bool) -> void:
	if m == null:
		return
	for ch in m.chandeliers:
		if bool(ch.get("dropped", false)):
			continue
		if is_3d:
			var raw_rig: Variant = ch.get("prop_rig_2d")
			if is_instance_valid(raw_rig):
				var sv := raw_rig as SubViewport
				sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
				sv.size = Vector2i(2, 2)
				sv.process_mode = Node.PROCESS_MODE_DISABLED
				if sv.get_parent() != null:
					sv.get_parent().remove_child(sv)
				sv.queue_free()
			ch.erase("prop_rig_2d")
			var raw_spr: Variant = ch.get("spr_2d")
			if is_instance_valid(raw_spr):
				var sn := raw_spr as Node
				if sn.get_parent() != null:
					sn.get_parent().remove_child(sn)
				sn.queue_free()
			ch.erase("spr_2d")
		else:
			ensure_chandelier_2d_rig(ch)

func find_chandelier_at_winch(p: Vector2i) -> Dictionary:
	for ch in m.chandeliers:
		if not bool(ch.get("dropped", false)) and ch["winch_pos"] == p:
			return ch
	return {}

func find_chandelier_at_drop(p: Vector2i) -> Dictionary:
	for ch in m.chandeliers:
		if not bool(ch.get("dropped", false)) and ch["pos"] == p:
			return ch
	return {}

func drop_chandelier(ch: Dictionary, _source: String = "WINCH") -> void:
	if ch.is_empty() or bool(ch.get("dropped", false)):
		return
	ch["dropped"] = true
	var orig_cp: Vector2i = ch["pos"]
	var cp: Vector2i = orig_cp
	var wp: Vector2i = ch["winch_pos"]
	var sw_v: Vector2 = ch.get("swing_vel", Vector2.ZERO)
	var sw_a: Vector2 = ch.get("swing_ang", Vector2.ZERO)
	var is_pendulum_crash: bool = false
	var swing_dir: Vector2 = sw_v if sw_v.length() > 0.45 else sw_a
	if sw_v.length() > 0.45 or sw_a.length() > 0.20:
		var step_n: Vector2 = swing_dir.normalized()
		var reach_t: int = 2 if (sw_v.length() > 1.55 or sw_a.length() > 0.44) else 1
		var best_cp: Vector2i = orig_cp
		for st_i in range(1, reach_t + 1):
			var cand := Vector2i(orig_cp.x + int(round(step_n.x * float(st_i))), orig_cp.y + int(round(step_n.y * float(st_i))))
			if cand.x <= 0 or cand.y <= 0 or cand.x >= m.map_w - 1 or cand.y >= m.map_h - 1:
				break
			if m.walls.has(cand) or (m.doors.has(cand) and not bool(m.doors[cand].get("open", false))):
				break
			best_cp = cand
		if best_cp != orig_cp:
			cp = best_cp
			is_pendulum_crash = true
	ch["drop_target_pos"] = cp

	var raw_rope: Variant = ch.get("rope_line")
	if is_instance_valid(raw_rope):
		(raw_rope as Node).queue_free()
	ch["rope_line"] = null

	var raw_sh: Variant = ch.get("node")
	if is_instance_valid(raw_sh):
		(raw_sh as Node).queue_free()
	ch["node"] = null

	var raw_wn: Variant = ch.get("winch_node")
	if is_instance_valid(raw_wn):
		(raw_wn as CanvasItem).modulate = Color(0.45, 0.45, 0.50, 0.65)

	var raw_rig_d: Variant = ch.get("prop_rig_2d")
	if is_instance_valid(raw_rig_d):
		var sv_d := raw_rig_d as SubViewport
		sv_d.render_target_update_mode = SubViewport.UPDATE_DISABLED
		sv_d.size = Vector2i(2, 2)
		sv_d.process_mode = Node.PROCESS_MODE_DISABLED
	ch.erase("prop_rig_2d")
	ch.erase("spr_2d")
	var raw_ring: Variant = ch.get("ring_node")
	if is_instance_valid(raw_ring):
		var rn: Node2D = raw_ring
		var impact_w: Vector2 = m._grid_to_world(cp) + Vector2(0.0, m._elev_y_offset(m._get_elev(cp)))
		var dtw := m.create_tween()
		dtw.set_parallel(true)
		dtw.tween_property(rn, "position", impact_w, 0.14).set_ease(Tween.EASE_IN)
		dtw.tween_property(rn, "scale", Vector2(1.45, 1.45), 0.14)
		dtw.chain().tween_property(rn, "modulate:a", 0.0, 0.18)
		dtw.chain().tween_callback(rn.queue_free)
	ch["ring_node"] = null

	m._spawn_hit_sparks(wp, Color("#fde047"), 12)
	m._spawn_popup(wp, "⛓ ROPE SNAPPED!", Color("#fde047"))
	m.sfx.play_at("rope_snap", m._grid_to_world(wp), -7.0)
	_emit_chain_event("ROPE_SNAPPED", {"kind": "CHANDELIER_WINCH", "pos": wp, "source": _source})
	_emit_chain_event("CHANDELIER_OR_PILLAR_COLLAPSE", {"source": "CHANDELIER", "pos": cp, "orig_pos": orig_cp, "id": str(ch.get("id", ""))})
	_emit_chain_event("OBSTACLE_ACTUATED", {"kind": "CHANDELIER", "pos": cp})

	m.combo.register_link("PENDULUM CRASH!" if is_pendulum_crash else "CHANDELIER DROP")
	if is_pendulum_crash and m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.record_physics_event("PENDULUM_CRASH", 0.0, "Offset crash at %s" % str(cp))
	m.sfx.play_at("chandelier_crash", m._grid_to_world(cp), -5.5, 1.0, true)
	m.shake_strength = maxf(m.shake_strength, 8.8 if is_pendulum_crash else 8.2)
	m.trigger_hitstop(0.054 if is_pendulum_crash else 0.050)
	m._do_hitstop(0.04, 0.20)
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
		m.diorama_3d.add_camera_punch_3d(swing_dir.normalized() if swing_dir.length_squared() > 0.01 else Vector2(0.0, 1.0), 0.48 if is_pendulum_crash else 0.34)
	m._spawn_shockwave(cp, 175.0, Color(1.0, 0.78, 0.30, 0.55), 0.022)
	m._spawn_scorch_scar(cp, 1.35)
	m._spawn_hit_sparks(cp, Color("#fb923c"), 26)
	var is_foundry_ch: bool = (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) >= 5
	var chand_id: String = str(ch.get("id", ""))
	var keep_molten: bool = true
	var lv_ld: Variant = m.get("living") if (is_instance_valid(m) and m is Node and "living" in m) else null
	if lv_ld != null:
		keep_molten = bool(lv_ld.on_chandelier_dropped(chand_id, cp))
	if is_foundry_ch:
		if keep_molten:
			m._spawn_popup(cp, "MOLTEN LADLE DROPPED!", Color("#fde047"))
			m._log("Overhead Gantry Molten Ladle crashed down in a wave of white-hot iron!")
		else:
			m._spawn_popup(cp, "EMPTY LADLE CRASH!", Color("#cbd5e1"))
			m._log("Empty Overhead Gantry Molten Ladle crashed down in a heavy iron impact!")
	else:
		m._spawn_popup(cp, "🕯 PENDULUM CRASH!" if is_pendulum_crash else "🕯 CHANDELIER CRASH!", Color("#fde047"))
		m._log("🕯 Swinging Iron Chandelier hurled sideways into a blazing 3×3 Pendulum Crash!" if is_pendulum_crash else "🕯 Wrought-Iron Chandelier plummeted in a blazing 3×3 crash!")

	var hit_ids: Dictionary = {}
	var oil_ignites: Array[Vector2i] = []
	m.begin_sim_batch()
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var tp: Vector2i = cp + Vector2i(dx, dy)
			if tp.x <= 0 or tp.y <= 0 or tp.x >= m.map_w - 1 or tp.y >= m.map_h - 1:
				continue
			if m.walls.has(tp):
				if m.destruct != null:
					m.destruct.damage_wall_at(tp, 12, "SEISMIC", Vector2i(signi(dx), signi(dy)))
				if m.walls.has(tp):
					continue
			if m.doors.has(tp) and m.destruct != null:
				m.destruct.damage_door_at(tp, 14, "HEAVY_KINETIC", Vector2i(signi(dx), signi(dy)))
			if m.destruct != null:
				m.destruct.damage_clutter_at(tp, 16, "HEAVY_KINETIC", Vector2i(signi(dx), signi(dy)))
			if m.wooden_bridges.has(tp):
				damage_or_collapse_bridge(tp, "CHANDELIER", true)
			if m.weak_ledges.has(tp):
				collapse_weak_ledge(tp)
			if m.chasms.has(tp):
				continue
			if m.air_gases.has(tp):
				m._detonate_explosive_gas(tp, 14)
			var cur_s: String = str(m.surfaces.get(tp, ""))
			if cur_s == "OIL" or m.oil_slick.has(tp) or m.oil_film.has(tp):
				oil_ignites.append(tp)
			elif cur_s == "WET":
				m.surfaces[tp] = "STEAM"
				m.steam_timers[tp] = 4
				m.liquid_volume.erase(tp)
				m._set_surface(tp, "STEAM")
			elif cur_s == "ICE":
				m._melt_ice_patch(tp)
			elif absi(dx) + absi(dy) <= 1:
				m._set_surface(tp, "BURNING")
				m.burn_timers[tp] = maxi(int(m.burn_timers.get(tp, 0)), 3)
			# WOW #4 (Ch. V-VI): Overhead Molten Ladle splashes a living 3x3 pool of temporary Molten Iron (8.0s)!
			if is_foundry_ch and keep_molten and not m.walls.has(tp) and not m.chasms.has(tp):
				if cur_s == "OIL" or m.oil_slick.has(tp) or m.oil_film.has(tp):
					m._spawn_popup(tp, "MOLTEN FLASH!", Color("#fb923c"))
				if cur_s != "WET":
					m.quenched_casting_beds.erase(tp)
					m.hot_casting_beds[tp] = true
					if not m.is_permanent_casting_bed(tp):
						m.ladle_molten_timers[tp] = 8.0
				else:
					m._spawn_popup(tp, "QUENCH STEAM!", Color("#e2e8f0"))

			var v: Dictionary = m._get_entity_at(tp)
			if not v.is_empty() and not hit_ids.has(v["id"]):
				hit_ids[v["id"]] = true
				var vpk: String = str(v.get("prop_kind", ""))
				if v["kind"] == "MONSTER":
					m._play_fire_engulf_fx(v, 2)
					v["_last_hit_by_ladle"] = true
					m._damage_entity(v, 16, Color("#fde047"), "🕯 CRUSHED -16!", true)
					v.erase("_last_hit_by_ladle")
					if m.realtime_mode and m.realtime != null:
						m.realtime.refund_focus(25.0)
					m.complete_accident_challenge("chandelier_kill")
				elif v["kind"] == "PLAYER":
					m._play_fire_engulf_fx(v, 1)
					m._damage_player_hazard(7, Color("#fb923c"), "🕯 CHANDELIER -%d!", true)
				elif vpk == "OIL_CASK":
					m._detonate_oil_cask(v, 1, 14)
				elif vpk == "CRUMBLING_PILLAR":
					var pdir := Vector2i(signi(dx), signi(dy))
					collapse_pillar(v, pdir if pdir != Vector2i.ZERO else Vector2i(0, 1))
				elif vpk == "SNUFFED_BRAZIER":
					relight_brazier(v)
				elif v["kind"] == "PROP" and m.destruct != null:
					m.destruct.damage_prop(v, 14, "HEAVY_KINETIC", Vector2i(signi(dx), signi(dy)))

	for op in oil_ignites:
		if str(m.surfaces.get(op, "")) == "OIL" or m.oil_slick.has(op) or m.oil_film.has(op):
			m._ignite_connected_oil(op, 14)

	m.queue_noise_alert(cp, 11.0)
	if m.realtime_mode and m.realtime != null:
		m.realtime.apply_blast_wave_3d(cp, 2.5, 300.0)
	m.mark_fov_dirty()
	m.end_sim_batch()
	var w_ld: Variant = m.get("wow")
	if w_ld != null:
		w_ld.on_ladle_dropped(cp, str(ch.get("id", "")))

func collapse_weak_ledge(p: Vector2i) -> void:
	if not m.weak_ledges.has(p):
		return
	m.weak_ledges.erase(p)
	if m.weak_ledge_nodes.has(p):
		var raw_wn: Variant = m.weak_ledge_nodes[p]
		if m.floor_nodes.has(p):
			(m.floor_nodes[p] as Array).erase(raw_wn)
		if is_instance_valid(raw_wn):
			(raw_wn as Node).queue_free()
		m.weak_ledge_nodes.erase(p)

	var old_el: int = m._get_elev(p)
	var new_el: int = maxi(0, old_el - 1)
	m.elevation[p] = new_el
	rebuild_local_cliffs(p, old_el, new_el)

	m.combo.register_link("LEDGE COLLAPSE")
	_emit_chain_event("OBSTACLE_ACTUATED", {"kind": "WEAK_LEDGE", "pos": p, "new_elev": new_el})
	m.sfx.play_at("pillar_crumble", m._grid_to_world(p), -8.0, 1.12)
	m.shake_strength = maxf(m.shake_strength, 5.5)
	m._spawn_rubble_debris(p, 4)
	m._spawn_hit_sparks(p, Color("#cbd5e1"), 11)
	m._spawn_shockwave(p, 125.0, Color(0.88, 0.78, 0.62, 0.38), 0.015)
	m._spawn_popup(p, "⛰ LEDGE COLLAPSED!", Color("#fb923c"))
	m._log("⛰ Fractured cliff lip collapsed (%d → %d), carving a permanent spillway notch!" % [old_el, new_el])

	var v: Dictionary = m._get_entity_at(p)
	if not v.is_empty():
		m._tween_entity_pos(v, old_el, new_el)
		if v["kind"] == "MONSTER":
			m._damage_entity(v, 8, Color("#f43f5e"), "⬇ PLUNGE -8!")
		elif v["kind"] == "PLAYER":
			m._damage_player_hazard(6, Color("#f43f5e"), "⬇ PLUNGE -%d!", false)

	m._wake_dormant_fluid(p)
	m._wake_adjacent_dormant_fluids(p)
	m.mark_arch_tile_dirty(p)
	m.mark_nav_dirty()

func rebuild_local_cliffs(center: Vector2i, old_el: int, new_el: int) -> void:
	var dim_col := Color(0.28, 0.32, 0.44, 1.0)
	var dy_shift: float = m._elev_y_offset(new_el) - m._elev_y_offset(old_el)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var tp := center + Vector2i(dx, dy)
			if not m.floor_nodes.has(tp) or m.walls.has(tp):
				continue
			var arr: Array = m.floor_nodes[tp]
			for i in range(arr.size() - 1, -1, -1):
				var raw_n: Variant = arr[i]
				if not is_instance_valid(raw_n):
					arr.remove_at(i)
				elif (raw_n as Node).has_meta("is_cliff"):
					(raw_n as Node).queue_free()
					arr.remove_at(i)
			if tp == center and arr.size() > 0 and is_instance_valid(arr[0]):
				var base_tile: Sprite2D = arr[0]
				var v_idx: int = absi(tp.x * 7 + tp.y * 13) % m.art.floor_variants.size()
				if new_el >= 2 and m.art.floor_high_variants.size() > 0:
					base_tile.texture = m.art.floor_high_variants[v_idx % m.art.floor_high_variants.size()]
					base_tile.z_index = 2
				elif new_el <= 0 and m.art.floor_sunken_variants.size() > 0:
					base_tile.texture = m.art.floor_sunken_variants[v_idx % m.art.floor_sunken_variants.size()]
					base_tile.z_index = -2
				else:
					base_tile.texture = m.art.floor_variants[v_idx]
					base_tile.z_index = 0
				base_tile.position = m._grid_to_world(tp) + Vector2(0.0, m._elev_y_offset(new_el))
				for j in range(1, arr.size()):
					if is_instance_valid(arr[j]) and arr[j] is Node2D:
						(arr[j] as Node2D).position.y += dy_shift
			build_tile_cliffs(tp)
			var is_vis: bool = m.visible_tiles.has(tp)
			var is_exp: bool = m.explored_tiles.has(tp)
			for n2 in arr:
				if is_instance_valid(n2) and n2 is CanvasItem:
					(n2 as CanvasItem).visible = is_exp
					(n2 as CanvasItem).modulate = Color.WHITE if is_vis else dim_col
	if m.surfaces.has(center):
		m._set_surface(center, str(m.surfaces[center]))
		m._refresh_surface_neighbors(center)

func _is_prime_tile_open(tp: Vector2i) -> bool:
	if tp.x <= 0 or tp.y <= 0 or tp.x >= m.map_w - 1 or tp.y >= m.map_h - 1:
		return false
	if m.walls.has(tp) or m.chasms.has(tp):
		return false
	if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
		return false
	return true

func _append_stepped_line_tiles(a: Vector2i, b: Vector2i, out: Dictionary, vol: int) -> void:
	var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps == 0:
		out[a] = maxi(int(out.get(a, 0)), vol)
		return
	var prev: Vector2i = a
	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		var cur := Vector2i(int(round(lerpf(float(a.x), float(b.x), t))), int(round(lerpf(float(a.y), float(b.y), t))))
		if i > 0 and absi(cur.x - prev.x) == 1 and absi(cur.y - prev.y) == 1:
			var prev_e: int = m._get_elev(prev)
			var b1 := Vector2i(cur.x, prev.y)
			var b2 := Vector2i(prev.x, cur.y)
			var b1_ok: bool = _is_prime_tile_open(b1) and m._get_elev(b1) <= prev_e
			var b2_ok: bool = _is_prime_tile_open(b2) and m._get_elev(b2) <= prev_e
			if b1_ok:
				out[b1] = maxi(int(out.get(b1, 0)), vol)
			elif b2_ok:
				out[b2] = maxi(int(out.get(b2, 0)), vol)
			elif _is_prime_tile_open(b1):
				out[b1] = maxi(int(out.get(b1, 0)), vol)
			elif _is_prime_tile_open(b2):
				out[b2] = maxi(int(out.get(b2, 0)), vol)
		out[cur] = maxi(int(out.get(cur, 0)), vol)
		prev = cur

func prime_aqueduct_spillway(wp: Vector2i, is_surge: bool = false, is_initial_prime: bool = false, silent_init: bool = false) -> int:
	if m == null or not m.wall_hazards.has(wp):
		return 0
	var is_silent: bool = silent_init or is_initial_prime or bool(m.get("_silent_floor_init"))
	var wh: Dictionary = m.wall_hazards[wp]
	if str(wh.get("kind", "")) != "WATER_GRATE":
		return 0
	var flow_dir: Vector2i = wh.get("flow_dir", Vector2i(0, 1))
	var out_p: Vector2i = wp + flow_dir
	var candidates: Dictionary = {}
	var has_player: bool = not m.player_ent.is_empty()
	var player_tp: Vector2i = m.player_ent.get("pos", Vector2i(-99, -99)) if has_player else Vector2i(-99, -99)
	var dirs4: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]

	for fl_v in m.waterfall_flumes:
		var fl: Dictionary = fl_v as Dictionary
		if (fl.get("source_hazard", Vector2i(-1, -1)) as Vector2i) != wp:
			continue
		var entries: Array = fl.get("entry_tiles", [])
		for et_v in entries:
			var et: Vector2i = et_v as Vector2i
			candidates[et] = maxi(int(candidates.get(et, 0)), 2)
		var wps: Array = fl.get("waypoints", [])
		if not entries.is_empty() and not wps.is_empty():
			_append_stepped_line_tiles(entries[entries.size() - 1] as Vector2i, wps[0] as Vector2i, candidates, 2)
		for wi in range(wps.size()):
			var wpa: Vector2i = wps[wi] as Vector2i
			if wi + 1 < wps.size():
				_append_stepped_line_tiles(wpa, wps[wi + 1] as Vector2i, candidates, 2)
			else:
				candidates[wpa] = maxi(int(candidates.get(wpa, 0)), 2)
		var land_p: Vector2i = fl.get("landing_tile", Vector2i(-1, -1))
		if land_p != Vector2i(-1, -1):
			if not wps.is_empty():
				_append_stepped_line_tiles(wps[wps.size() - 1] as Vector2i, land_p, candidates, 2)
			candidates[land_p] = maxi(int(candidates.get(land_p, 0)), 2)
			var land_z: int = m._get_elev(land_p)
			var splash_added: int = 0
			for sd in dirs4:
				var sp: Vector2i = land_p + sd
				if candidates.has(sp) or not _is_prime_tile_open(sp) or m._get_elev(sp) > land_z:
					continue
				if is_initial_prime and has_player and sp == player_tp:
					continue
				if is_initial_prime and m.has_method("is_tile_hot_casting_bed") and m.is_tile_hot_casting_bed(sp):
					continue
				candidates[sp] = 2 if is_surge else 1
				splash_added += 1
				if splash_added >= 4:
					break
		for se_v in fl.get("side_entry_tiles", []):
			var se_tp: Vector2i = se_v as Vector2i
			candidates[se_tp] = maxi(int(candidates.get(se_tp, 0)), 2 if is_surge else 1)

	# Include SPILLWAY_GUTTER scenic runs connected to this aqueduct stream (fixed-point flood).
	var gutters: Array = []
	for sl_v in m.scenic_landmarks:
		var sl: Dictionary = sl_v as Dictionary
		if str(sl.get("kind", "")) != "SPILLWAY_GUTTER":
			continue
		var g_pos: Vector2i = sl.get("pos", Vector2i(-1, -1))
		var g_dir: Vector2i = sl.get("dir", Vector2i(0, 1))
		var g_len: int = maxi(1, int(sl.get("length", 1)))
		if g_pos.x < 0 or g_pos.y < 0:
			continue
		var span: Array[Vector2i] = []
		for gi in range(g_len):
			span.append(g_pos + g_dir * gi)
		gutters.append(span)
	if not gutters.is_empty():
		var anchors: Dictionary = candidates.duplicate()
		anchors[out_p] = 2
		var added_g: Array[bool] = []
		added_g.resize(gutters.size())
		for ai in range(gutters.size()):
			added_g[ai] = false
		var progressed: bool = true
		while progressed:
			progressed = false
			for gi in range(gutters.size()):
				if added_g[gi]:
					continue
				var span: Array = gutters[gi]
				var linked: bool = false
				for gtp_v in span:
					var gtp: Vector2i = gtp_v as Vector2i
					if anchors.has(gtp):
						linked = true
						break
					for sd in dirs4:
						if anchors.has(gtp + sd):
							linked = true
							break
					if linked:
						break
				if linked:
					added_g[gi] = true
					progressed = true
					for gtp_v2 in span:
						var gtp2: Vector2i = gtp_v2 as Vector2i
						anchors[gtp2] = 2
						candidates[gtp2] = maxi(int(candidates.get(gtp2, 0)), 2 if is_surge else 1)

	if candidates.is_empty() and not is_initial_prime and not is_surge:
		return 0
	candidates[out_p] = maxi(int(candidates.get(out_p, 0)), 2)

	var changed: Array[Vector2i] = []
	for tp_v in candidates.keys():
		var tp: Vector2i = tp_v as Vector2i
		if not _is_prime_tile_open(tp):
			continue
		if is_initial_prime and has_player and tp == player_tp:
			continue
		if is_initial_prime and m.has_method("is_tile_hot_casting_bed") and m.is_tile_hot_casting_bed(tp):
			continue
		var tvol: int = clampi(int(candidates[tp]), 1, 2)
		var cur_s: String = str(m.surfaces.get(tp, ""))
		if cur_s == "WET":
			var old_v: int = int(m.liquid_volume.get(tp, 0))
			m.dormant_preplaced_fluids.erase(tp)
			if old_v < tvol:
				m.liquid_volume[tp] = tvol
				if m.elemental != null and m.elemental.has_method("sync_surface_visual"):
					m.elemental.sync_surface_visual(tp)
				changed.append(tp)
		elif cur_s in ["", "STEAM", "SMOKE"]:
			m.liquid_volume[tp] = tvol
			m._set_surface(tp, "WET", is_silent)
			m.dormant_preplaced_fluids.erase(tp)
			changed.append(tp)

	for ctp in changed:
		m._refresh_surface_neighbors(ctp)
	return changed.size()

func _collect_oil_pipe_spray_plan(out_p: Vector2i, flow_dir: Vector2i) -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	if flow_dir == Vector2i.ZERO:
		return plan
	var jet_vols: Array[int] = [3, 2, 1]
	var prev_e: int = m._get_elev(out_p)
	for ji in range(jet_vols.size()):
		var jp: Vector2i = out_p + flow_dir * (ji + 1)
		if not _is_prime_tile_open(jp):
			break
		var je: int = m._get_elev(jp)
		if je > prev_e:
			break
		prev_e = je
		plan.append({"pos": jp, "vol": jet_vols[ji]})
	return plan

func _apply_oil_pipe_spray_plan(plan: Array[Dictionary]) -> void:
	for item in plan:
		var jp: Vector2i = item["pos"] as Vector2i
		var amt: int = int(item["vol"])
		if amt <= 0 or not _is_prime_tile_open(jp):
			continue
		var cur_s: String = str(m.surfaces.get(jp, ""))
		var ignite_now: bool = false
		if cur_s == "WET":
			m.oil_slick[jp] = int(m.oil_slick.get(jp, 0)) + amt
			m.oil_film.erase(jp)
			if m.burning_oil_water.has(jp):
				ignite_now = true
			m._sync_surface_visual(jp)
			m._wake_adjacent_dormant_fluids(jp)
			m._refresh_surface_neighbors(jp)
		else:
			if cur_s == "BURNING":
				ignite_now = true
			elif cur_s == "ICE":
				m.frozen_volume.erase(jp)
			var prev_v: int = int(m.liquid_volume.get(jp, 0)) if cur_s == "OIL" else 0
			m.surfaces[jp] = "OIL"
			m.liquid_volume[jp] = prev_v + amt
			m._set_surface(jp, "OIL")
			m._wake_adjacent_dormant_fluids(jp)
			m._refresh_surface_neighbors(jp)
			var j_ent: Dictionary = m._get_entity_at(jp)
			if not j_ent.is_empty():
				var jpk: String = str(j_ent.get("prop_kind", ""))
				if jpk == "OIL_CASK":
					m._sync_cask_buoyancy(j_ent)
				elif jpk == "BRAZIER":
					ignite_now = true
		if ignite_now:
			m._ignite_connected_oil(jp, 13)

func _sweep_entities_on_aqueduct_surge(wp: Vector2i, out_p: Vector2i, flow_dir: Vector2i) -> void:
	if m == null or m.entities.is_empty():
		return
	var entry_to_flume: Dictionary = {}
	for fl_v in m.waterfall_flumes:
		var fl: Dictionary = fl_v as Dictionary
		if (fl.get("source_hazard", Vector2i(-1, -1)) as Vector2i) != wp:
			continue
		for et_v in fl.get("entry_tiles", []):
			entry_to_flume[et_v as Vector2i] = fl
		if not entry_to_flume.has(out_p):
			entry_to_flume[out_p] = fl
	var push_dir: Vector2 = Vector2(float(flow_dir.x), float(flow_dir.y)).normalized()
	if push_dir.length_squared() < 0.01:
		push_dir = Vector2.DOWN
	for ent in m.entities.duplicate():
		if int(ent.get("hp", 0)) <= 0 or ent == m.player_ent or str(ent.get("kind", "")) == "PLAYER":
			continue
		if m._is_immovable(ent):
			continue
		if str(ent.get("kind", "")) == "PROP" and str(ent.get("prop_kind", "")) in ["STATUE", "SHRINE", "CROWN", "BRAZIER"]:
			continue
		var ep: Vector2i = ent.get("pos", Vector2i(-99, -99))
		if entry_to_flume.has(ep):
			var fl_hit: Dictionary = entry_to_flume[ep] as Dictionary
			ent["flume_cd"] = 0.0
			ent["launch_source"] = "FLOOD"
			if m.realtime != null and m.realtime.has_method("launch_entity_down_flume"):
				if m.realtime.launch_entity_down_flume(ent, fl_hit, false):
					continue
			if m.realtime != null:
				m.realtime.apply_impulse(ent, push_dir * 320.0, 4)
			else:
				ent["vel"] = (ent.get("vel", Vector2.ZERO) as Vector2) + push_dir * 320.0
		elif ep == out_p:
			ent["launch_source"] = "FLOOD"
			if m.realtime != null:
				m.realtime.apply_impulse(ent, push_dir * 320.0, 4)
			else:
				ent["vel"] = (ent.get("vel", Vector2.ZERO) as Vector2) + push_dir * 320.0

func rupture_wall_hazard(wp: Vector2i, via_valve: bool = false) -> void:
	if not m.wall_hazards.has(wp):
		return
	var h: Dictionary = m.wall_hazards[wp]
	if bool(h.get("ruptured", false)):
		return
	var hkind: String = str(h.get("kind", "WATER_GRATE"))
	var is_oil: bool = (hkind == "OIL_PIPE")
	var was_continuous: bool = (not is_oil) and bool(h.get("continuous_flow", false))
	h["ruptured"] = true
	h["valve_opened"] = via_valve
	m.walls[wp] = "SOLID_STONE"

	if m.wall_nodes.has(wp) and is_instance_valid(m.wall_nodes[wp]) and m.wall_nodes[wp].has_meta("wall_sprite"):
		var w_spr: Sprite2D = m.wall_nodes[wp].get_meta("wall_sprite")
		if is_instance_valid(w_spr) and m.art.wall_grate_ruptured_tex != null:
			w_spr.texture = m.art.wall_grate_ruptured_tex

	if not is_oil:
		h["continuous_flow"] = true
		m.aqueduct_flowing = true
	var liq_kind: String = "OIL" if is_oil else "WET"
	var inject_vol: int = 8 if is_oil else 10
	var flow_dir: Vector2i = h.get("flow_dir", Vector2i(0, 1))
	var out_p: Vector2i = wp + flow_dir
	var out_open: bool = _is_prime_tile_open(out_p)
	var oil_spray_plan: Array[Dictionary] = []
	if is_oil and out_open:
		oil_spray_plan = _collect_oil_pipe_spray_plan(out_p, flow_dir)
	var display_vol: int = inject_vol
	for sp_it in oil_spray_plan:
		display_vol += int(sp_it["vol"])

	if was_continuous:
		m.combo.register_link("AQUEDUCT SURGE")
	else:
		m.combo.register_link("OIL VALVE OPENED" if (is_oil and via_valve) else ("AQUEDUCT VALVE" if via_valve else ("OIL PIPE RUPTURE" if is_oil else "AQUEDUCT BREACH")))
	if m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.record_physics_event("OIL_PIPE_RUPTURE" if is_oil else ("AQUEDUCT_SURGE" if was_continuous else "AQUEDUCT_BREACH"), 0.0, "Flood current active")
	if via_valve:
		m.sfx.play_at("brass_clutch", m._grid_to_world(wp), -6.5, 0.94)
		if hkind == "WATER_GRATE" or hkind == "OIL_PIPE":
			if m.diorama_3d != null and is_instance_valid(m.diorama_3d) and m.diorama_3d.has_method("spin_valve_wheel_3d"):
				m.diorama_3d.call("spin_valve_wheel_3d", wp)
			if m.has_method("play_entity_foundry_action") and not m.player_ent.is_empty():
				m.play_entity_foundry_action(m.player_ent, "Wheel_Crank_Heavy", 0.08)
	if is_oil:
		m.sfx.play_at("oil", m._grid_to_world(wp), -7.5)
	else:
		m.sfx.play_at("aqueduct_open", m._grid_to_world(wp), -4.5, 1.0, true)
	m.shake_strength = maxf(m.shake_strength, 5.2 if was_continuous else (3.6 if via_valve else 4.8))
	m._spawn_shockwave(out_p, 130.0 if was_continuous else 115.0, Color(0.64, 0.34, 0.92, 0.36) if is_oil else Color(0.28, 0.82, 1.0, 0.38), 0.014)
	m._spawn_hit_sparks(out_p, Color("#a855f7") if is_oil else Color("#67e8f9" if was_continuous else "#38bdf8"), 16 if was_continuous else 12)
	if was_continuous and out_open and m.diorama_3d != null and m.diorama_3d.has_method("spawn_flume_foam_burst_3d") and m.realtime != null:
		m.diorama_3d.spawn_flume_foam_burst_3d(m._grid_to_world(out_p), m.realtime._elev_to_y3(m._get_elev(out_p)))
	var pop_txt: String = ""
	if was_continuous:
		pop_txt = "🌊 AQUEDUCT SURGE!"
	elif via_valve:
		pop_txt = "⚙ OIL VALVE OPENED! (%du)" % display_vol if is_oil else "⚙ AQUEDUCT VALVE OPENED! (%du)" % display_vol
	else:
		pop_txt = "🛢 OIL GUSH! (%du)" % display_vol if is_oil else "💧 AQUEDUCT RUPTURED! (%du)" % display_vol
	m._spawn_popup(wp, pop_txt, Color("#c084fc") if is_oil else Color("#67e8f9" if was_continuous else "#38bdf8"))
	if was_continuous:
		m._log("🌊 Hydraulic Surge! Aqueduct pressure spikes across the spillway!")
	elif via_valve:
		m._log("⚙ Turned the Oil Pipe Valve — %d conserved units of Oil burst forth!" % display_vol if is_oil else "⚙ Turned the Aqueduct Sluice Valve — %d conserved units of Water surge forth!" % display_vol)
	else:
		m._log("🛢 Ruptured the Wall Oil Pipe — %d conserved units of Oil burst forth!" % display_vol if is_oil else "💧 Ruptured the Wall Aqueduct Grate — %d conserved units of Water surge forth!" % display_vol)

	var spout := CPUParticles2D.new()
	spout.position = m._grid_to_world(wp) + Vector2(0.0, 4.0)
	spout.texture = m.art.ember_tex
	spout.one_shot = true
	spout.explosiveness = 0.62
	spout.amount = 34
	spout.lifetime = 0.56
	spout.direction = Vector2(float(flow_dir.x), float(flow_dir.y))
	spout.spread = 28.0
	spout.initial_velocity_min = 75.0
	spout.initial_velocity_max = 165.0
	spout.gravity = Vector2(0.0, 140.0)
	spout.scale_amount_min = 0.45
	spout.scale_amount_max = 1.05
	spout.color = Color(0.24, 0.14, 0.36, 0.92) if is_oil else Color(0.42, 0.86, 1.0, 0.82)
	m.fx_layer.add_child(spout)
	spout.emitting = true
	m.get_tree().create_timer(0.80).timeout.connect(spout.queue_free)

	if out_p.x > 0 and out_p.y > 0 and out_p.x < m.map_w - 1 and out_p.y < m.map_h - 1 and not m.walls.has(out_p) and not m.chasms.has(out_p):
		if m.realtime != null:
			m.realtime.register_flood_current(out_p, flow_dir, 6 if was_continuous else 4, 3.6 if was_continuous else 3.0, liq_kind)
		_emit_chain_event("OBSTACLE_ACTUATED", {"kind": hkind, "pos": wp, "via_valve": via_valve, "continuous": was_continuous})
		_emit_chain_event("FLUID_SPREAD", {"kind": liq_kind, "fluid_kind": liq_kind, "pos": out_p, "source": hkind, "via_valve": via_valve, "continuous": was_continuous})
		if was_continuous and not is_oil:
			_emit_chain_event("AQUEDUCT_FLOW", {"pos": out_p, "source": hkind, "continuous": true})
		var cur_s: String = str(m.surfaces.get(out_p, ""))
		var ignite_now: bool = false
		if is_oil and cur_s == "WET":
			# Oil pipe pouring onto Water floats directly on top (oil_slick)!
			m.oil_slick[out_p] = int(m.oil_slick.get(out_p, 0)) + inject_vol
			m.oil_film.erase(out_p)
			if m.burning_oil_water.has(out_p):
				ignite_now = true
			m._sync_surface_visual(out_p)
			m._wake_adjacent_dormant_fluids(out_p)
			m._refresh_surface_neighbors(out_p)
			if not oil_spray_plan.is_empty():
				_apply_oil_pipe_spray_plan(oil_spray_plan)
			if bool(m.realtime_mode) and m.realtime != null and m.realtime.has_method("trigger_fluid_micro_wake"):
				m.realtime.call("trigger_fluid_micro_wake", out_p)
			if ignite_now:
				m._ignite_connected_oil(out_p, 13)
			return
		elif (not is_oil) and cur_s == "OIL":
			# Water grate pouring onto Oil slips underneath and lifts Oil onto oil_slick!
			var prev_o_vol: int = maxi(1, int(m.liquid_volume.get(out_p, 1)))
			m.oil_slick[out_p] = int(m.oil_slick.get(out_p, 0)) + prev_o_vol
			m.oil_film.erase(out_p)
			m.liquid_volume.erase(out_p)
		elif cur_s == "BURNING":
			if is_oil:
				ignite_now = true
			else:
				m.burn_timers.erase(out_p)
				m.burn_fuel_timers.erase(out_p)
				inject_vol = maxi(1, inject_vol - 1)
				m.sfx.play_steam(1)
		elif cur_s == "ICE":
			m.frozen_volume.erase(out_p)
		var prev_v: int = int(m.liquid_volume.get(out_p, 0)) if str(m.surfaces.get(out_p, "")) == liq_kind else 0
		m.surfaces[out_p] = liq_kind
		m.liquid_volume[out_p] = prev_v + inject_vol
		m._set_surface(out_p, liq_kind)
		m._wake_adjacent_dormant_fluids(out_p)
		m._refresh_surface_neighbors(out_p)
		if is_oil and not oil_spray_plan.is_empty():
			_apply_oil_pipe_spray_plan(oil_spray_plan)
		if bool(m.realtime_mode) and m.realtime != null and m.realtime.has_method("trigger_fluid_micro_wake"):
			m.realtime.call("trigger_fluid_micro_wake", out_p)
		var out_e: Dictionary = m._get_entity_at(out_p)
		if not out_e.is_empty():
			var opk: String = str(out_e.get("prop_kind", ""))
			if opk == "OIL_CASK":
				m._sync_cask_buoyancy(out_e)
			elif opk == "BRAZIER" and is_oil:
				ignite_now = true
		if ignite_now:
			m._ignite_connected_oil(out_p, 13)
	if not is_oil:
		prime_aqueduct_spillway(wp, was_continuous, false)
		if was_continuous:
			_sweep_entities_on_aqueduct_surge(wp, out_p, flow_dir)
		if m.has_method("check_thermal_shock_cataclysm"):
			m.check_thermal_shock_cataclysm(out_p)

func disarm_trap(p: Vector2i) -> void:
	if not m.traps.has(p):
		return
	var tr: Dictionary = m.traps[p]
	if bool(tr.get("disarmed", false)):
		return
	tr["disarmed"] = true
	if is_instance_valid(tr.get("node")):
		tr["node"].queue_free()
	tr["node"] = null
	m.xp_total += 10
	m.sfx.play_at("brass_clutch", m._grid_to_world(p), -7.5, 1.12)
	m._spawn_popup(p, "🔧 DISARMED (+10 XP)", Color("#4ade80"))
	m._log("🔧 Disarmed %s trap! (+10 XP)" % str(tr["kind"]))
	m._end_player_turn()

# ------------------------------------------------------------------------------
# Interactive Architectural Props: Braziers & Arcane Bridge Pylons
# ------------------------------------------------------------------------------

func snuff_brazier(ent: Dictionary) -> void:
	snuff_brazier_silent(ent)
	m.sfx.play_at("void_snuff", m._grid_to_world(ent["pos"]), -8.0)
	m._spawn_popup(ent["pos"], "🌑 SNUFFED!", Color("#94a3b8"))
	if m.realtime_mode and m.realtime != null and m.realtime.apex != null and m.realtime.apex.nyx != null:
		m.realtime.apex.nyx.on_light_snuff()
	m._log("🌑 Snuffed the Brazier — darkness falls for Sil-Q stealth backstabs!")
	m._end_player_turn()

func snuff_brazier_silent(ent: Dictionary) -> void:
	var was_lit_brazier: bool = (str(ent.get("prop_kind", "")) == "BRAZIER" and bool(ent.get("lit", true)))
	if ent.get("light") != null and is_instance_valid(ent["light"]):
		ent["light"].queue_free()
		ent["light"] = null
	if ent.get("glow_halo") != null and is_instance_valid(ent["glow_halo"]):
		ent["glow_halo"].queue_free()
		ent["glow_halo"] = null
	for fx_k in ["fire_flame", "fire_smoke", "fire_embers", "fire_haze"]:
		if ent.get(fx_k) != null and is_instance_valid(ent[fx_k]):
			ent[fx_k].queue_free()
			ent[fx_k] = null
	ent["prop_kind"] = "SNUFFED_BRAZIER"
	ent["lit"] = false
	ent["name"] = "Tipped Brazier" if bool(ent.get("tipped", false)) else "Snuffed Brazier"
	if ent.get("prop_rig3d") != null and is_instance_valid(ent["prop_rig3d"]):
		ent["prop_rig3d"].set_snuffed()
	if ent.get("sprite") != null and is_instance_valid(ent["sprite"]):
		var sp: Sprite2D = ent["sprite"]
		sp.modulate = Color(0.45, 0.45, 0.52, 1.0)
		if sp.material is ShaderMaterial:
			(sp.material as ShaderMaterial).set_shader_parameter("emissive_strength", 0.0)
	if was_lit_brazier and m != null:
		var w_sb: Variant = m.get("wow")
		if w_sb != null:
			w_sb.on_brazier_snuffed(ent.get("pos", Vector2i(-1, -1)) as Vector2i)

func relight_brazier(ent: Dictionary) -> void:
	if str(ent.get("prop_kind", "")) != "SNUFFED_BRAZIER" or bool(ent.get("tipped", false)):
		return
	ent["prop_kind"] = "BRAZIER"
	ent["lit"] = true
	ent["name"] = "Lit Brazier"
	if ent.get("prop_rig3d") != null and is_instance_valid(ent["prop_rig3d"]):
		ent["prop_rig3d"].set_lit()
	if ent.get("sprite") != null and is_instance_valid(ent["sprite"]):
		var sp: Sprite2D = ent["sprite"]
		sp.modulate = Color.WHITE
		if sp.material is ShaderMaterial:
			(sp.material as ShaderMaterial).set_shader_parameter("emissive_strength", 1.15)
	if is_instance_valid(ent.get("node")):
		var node: Node2D = ent["node"]
		if ent.get("light") == null or not is_instance_valid(ent["light"]):
			var pl := PointLight2D.new()
			pl.texture = m.light_tex
			pl.color = ent.get("light_color", Color("#fb923c"))
			pl.energy = float(ent.get("base_light_energy", 1.8))
			pl.texture_scale = float(ent.get("base_light_scale", 2.9))
			pl.height = 44.0
			pl.shadow_enabled = true
			pl.shadow_filter = PointLight2D.SHADOW_FILTER_NONE
			pl.shadow_color = Color(0.02, 0.03, 0.07, 0.72)
			node.add_child(pl)
			ent["light"] = pl
		if ent.get("glow_halo") == null or not is_instance_valid(ent["glow_halo"]):
			var halo := Sprite2D.new()
			halo.texture = m.light_tex
			halo.material = m.add_blend_mat
			var lc: Color = ent.get("light_color", Color("#fb923c"))
			halo.modulate = Color(lc.r * 1.4, lc.g * 1.4, lc.b * 1.4, 0.36)
			halo.position = Vector2(0, -18)
			var bscale: float = float(ent.get("glow_base_scale", 0.36))
			halo.scale = Vector2(bscale, bscale)
			node.add_child(halo)
			ent["glow_halo"] = halo
		if ent.get("fire_flame") == null or not is_instance_valid(ent["fire_flame"]):
			var f_spr: Sprite2D = m._make_fire_flame_sprite(Vector2(46.0, 46.0), float(str(ent.get("id", "b")).hash() % 29), 2.9, 0.96)
			f_spr.position = Vector2(0.0, -37.0)
			node.add_child(f_spr)
			ent["fire_flame"] = f_spr
		if m.heat_haze_shader != null and (ent.get("fire_haze") == null or not is_instance_valid(ent["fire_haze"])):
			var hh: Sprite2D = m._make_heat_haze_sprite(Vector2(48.0, 48.0), m.rng.randf_range(0.0, 50.0), 0.0036)
			hh.position = Vector2(0.0, -56.0)
			hh.z_index = 18
			node.add_child(hh)
			ent["fire_haze"] = hh
		if ent.get("fire_smoke") == null or not is_instance_valid(ent["fire_smoke"]):
			var smoke := CPUParticles2D.new()
			smoke.position = Vector2(0.0, -44.0)
			smoke.texture = m.art.ember_tex
			smoke.amount = 8
			smoke.lifetime = 1.5
			smoke.direction = Vector2(0.15, -1.0)
			smoke.spread = 26.0
			smoke.initial_velocity_min = 10.0
			smoke.initial_velocity_max = 22.0
			smoke.gravity = Vector2(4.0, -8.0)
			smoke.scale_amount_min = 0.85
			smoke.scale_amount_max = 1.65
			smoke.color_ramp = m._make_smoke_gradient()
			node.add_child(smoke)
			ent["fire_smoke"] = smoke
		if ent.get("fire_embers") == null or not is_instance_valid(ent["fire_embers"]):
			var parts := CPUParticles2D.new()
			parts.texture = m.art.ember_tex
			parts.amount = 18
			parts.lifetime = 1.05
			parts.position = Vector2(0, -28)
			parts.direction = Vector2(0, -1)
			parts.spread = 42.0
			parts.initial_velocity_min = 18.0
			parts.initial_velocity_max = 46.0
			parts.gravity = Vector2(0, -16)
			parts.scale_amount_min = 0.25
			parts.scale_amount_max = 0.58
			parts.color_ramp = m._make_ember_gradient()
			node.add_child(parts)
			ent["fire_embers"] = parts
	m.sfx.play("fire", -10.0)
	m._spawn_hit_sparks(ent["pos"], Color("#fb923c"), 10)
	m._spawn_popup(ent["pos"], "🔥 RELIT!", Color("#fde047"))
	m._log("🔥 Relit the Brazier!")

func activate_arc_pylon(pylon: Dictionary) -> void:
	if bool(pylon.get("powered", false)):
		return
	pylon["powered"] = true
	var ppos: Vector2i = pylon["pos"]
	m.combo.register_link("PYLON POWERED")
	_emit_chain_event("ARC_PYLON", {"pos": ppos})
	_emit_chain_event("OBSTACLE_ACTUATED", {"kind": "ARC_PYLON", "pos": ppos})
	m.shake_strength = maxf(m.shake_strength, 5.8)
	m.sfx.play("prism", -9.0)
	m._spawn_hit_sparks(ppos, Color("#fde047"), 16)
	m._spawn_popup(ppos, "⚡ BRIDGE EXTENDED!", Color("#fde047"))
	if pylon.get("prop_rig3d") != null and is_instance_valid(pylon["prop_rig3d"]):
		pylon["prop_rig3d"].set_powered(true)
	if pylon.get("sprite") != null and is_instance_valid(pylon["sprite"]):
		var p_sp: Sprite2D = pylon["sprite"]
		if p_sp.material is ShaderMaterial:
			(p_sp.material as ShaderMaterial).set_shader_parameter("emissive_strength", 1.55)
		p_sp.modulate = Color("#fde047")
	if pylon.get("pylon_lbl") != null and is_instance_valid(pylon["pylon_lbl"]):
		var plbl: Label = pylon["pylon_lbl"]
		plbl.text = "⚡ POWERED"
		plbl.add_theme_color_override("font_color", Color("#fde047"))
	if pylon.get("light") != null and is_instance_valid(pylon["light"]):
		var pl: PointLight2D = pylon["light"]
		pl.color = Color("#fde047")
		pl.energy = 2.6
		pl.texture_scale = 4.2
	for cl_v in pylon.get("conduit_lines", []):
		if is_instance_valid(cl_v) and cl_v is Line2D:
			var cl_l: Line2D = cl_v
			cl_l.default_color = Color(1.0, 0.88, 0.35, 0.92)
			cl_l.width = 4.5

	var btiles: Array = pylon.get("bridge_tiles", [])
	for bt_v in btiles:
		var bt: Vector2i = bt_v
		if m.chasms.has(bt):
			m.chasms.erase(bt)
		if m.surface_nodes.has(bt) and is_instance_valid(m.surface_nodes[bt]):
			m.surface_nodes[bt].queue_free()
			m.surface_nodes.erase(bt)
		m.elevation[bt] = 1
		if m.floor_nodes.has(bt):
			var fl_arr: Array = m.floor_nodes[bt]
			for fn in fl_arr:
				if is_instance_valid(fn) and fn is Sprite2D:
					var fs: Sprite2D = fn
					fs.self_modulate = Color(1.24, 1.34, 1.50, 1.0)
					var orig_y: float = fs.position.y
					fs.position.y = orig_y + 18.0
					var btw := m.create_tween()
					btw.tween_property(fs, "position:y", orig_y, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var b_wpos: Vector2 = m._grid_to_world(bt)
		for side_x in [-21.0, 21.0]:
			var rail := ColorRect.new()
			rail.position = b_wpos + Vector2(side_x - 1.5, -22.0)
			rail.size = Vector2(3.0, 44.0)
			rail.color = Color("#38bdf8")
			rail.z_index = 4
			m.floor_layer.add_child(rail)
		m._spawn_hit_sparks(bt, Color("#38bdf8"), 16)
		m._spawn_footstep_dust(b_wpos + Vector2(0.0, 12.0))
	m.mark_fluid_geom_dirty()
	m.mark_fov_dirty()
	m._log("⚡ Arcane Pylon powered! A solid Stone Bridge rises across the Abyssal Chasm!")


func _emit_chain_event(event_kind: String, payload: Dictionary = {}) -> void:
	if m != null and m.has_method("record_chain_event"):
		m.call("record_chain_event", event_kind, payload)


func snap_winch_or_cable(p: Vector2i, source: String = "KINETIC") -> bool:
	for ch_v in m.chandeliers:
		var ch: Dictionary = ch_v as Dictionary
		if bool(ch.get("dropped", false)):
			continue
		if ch.get("winch_pos", Vector2i(-1, -1)) == p or ch.get("pos", Vector2i(-1, -1)) == p:
			drop_chandelier(ch, source)
			return true
	if m.wooden_bridges.has(p) and not bool(m.wooden_bridges[p].get("collapsed", false)):
		collapse_wooden_bridge(p, source)
		return true
	return false


func jam_arch_mechanism(p: Vector2i, weight_kg: float = 100.0) -> bool:
	if m.doors.has(p):
		var d: Dictionary = m.doors[p]
		d["jammed"] = true
		d["jam_weight"] = weight_kg
		_emit_chain_event("OBSTACLE_ACTUATED", {"kind": "DOOR_JAMMED", "pos": p, "weight": weight_kg})
		return true
	for ch_v in m.chandeliers:
		var ch: Dictionary = ch_v as Dictionary
		if not bool(ch.get("dropped", false)) and (ch.get("winch_pos", Vector2i(-1, -1)) == p or ch.get("pos", Vector2i(-1, -1)) == p):
			if weight_kg >= 180.0:
				drop_chandelier(ch, "OVERWEIGHT_SNAP")
			else:
				ch["winch_jammed"] = true
				_emit_chain_event("OBSTACLE_ACTUATED", {"kind": "WINCH_JAMMED", "pos": p, "weight": weight_kg})
			return true
	return false
