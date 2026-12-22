extends RefCounted
class_name FoundrySliceDirector

## Kinetic Crucible — Foundry Vertical Slice Director
## Owns campaign Foundry Play orchestration, 2D CanvasItem/SubViewport bypass in native 3D,
## F8 2D fallback hydration, Play-mode chrome hygiene (zero Map Studio clutter),
## and clean Phase 3 (Title Fly-In) & Phase 4 (3-Act Encounter Pacing) extension seams.

const FOUNDRY_SLICE_SLUG: String = "crucible_foundry_grand_01"
const TITLE_FLY_IN_DEFAULT_SEC: float = 1.6

var m: Node2D = null

# Phase 3 Title Fly-In Seams
var _title_fly_in_active: bool = false
var _title_fly_in_elapsed: float = 0.0
var _title_fly_in_duration: float = TITLE_FLY_IN_DEFAULT_SEC

# Phase 4 3-Act Encounter Pacing Seams
var _foundry_act: int = 1
var _act_elapsed: float = 0.0
var _triggered_ids: Dictionary = {}


func setup(main_ref: Node2D) -> void:
	m = main_ref
	_title_fly_in_active = false
	_title_fly_in_elapsed = 0.0
	_foundry_act = 1
	_act_elapsed = 0.0
	_triggered_ids.clear()


func start_foundry_slice(hero_id: String = "") -> void:
	if m == null:
		return
	var target_hid: String = hero_id.strip_edges().to_lower()
	if not target_hid.is_empty():
		var all_h: Array = []
		if m.has_method("_get_all_heroes"):
			all_h = m.call("_get_all_heroes") as Array
		else:
			var db_node: Node = m.get_node_or_null("/root/DataDB")
			if db_node != null:
				var raw_h: Variant = db_node.get("all_heroes")
				if raw_h is Array:
					all_h = raw_h as Array
		for hi: int in range(all_h.size()):
			var hd: Dictionary = all_h[hi] as Dictionary
			var hid: String = str(hd.get("id", "")).to_lower()
			var hname: String = str(hd.get("heroName", "")).to_lower()
			if hid == target_hid or hname == target_hid or (target_hid == "torvald" and hid == "crag_forge"):
				m.selected_hero_idx = hi
				break

	m.is_puzzle_mode = false
	m.is_sandbox_mode = false
	m.is_map_maker_mode = false
	if m.has_method("_start_new_run"):
		m.call("_start_new_run", FOUNDRY_SLICE_SLUG)
	enforce_play_mode_chrome()
	var d3: Node3D = m.get("diorama_3d") as Node3D
	var is_3d: bool = bool(m.get("diorama_3d_enabled")) and d3 != null and bool(d3.get("active"))
	sync_2d_bypass_state(is_3d)


func is_foundry_slice_active() -> bool:
	if m == null:
		return false
	if bool(m.get("is_puzzle_mode")) or bool(m.get("is_sandbox_mode")) or bool(m.get("is_map_maker_mode")):
		return false
	return str(m.get("active_campaign_map_slug")) == FOUNDRY_SLICE_SLUG


func sync_2d_bypass_state(is_3d_active: bool) -> void:
	if m == null:
		return
	var world_layer: CanvasItem = m.get_node_or_null("WorldLayer") as CanvasItem
	if world_layer != null and is_instance_valid(world_layer):
		world_layer.visible = not is_3d_active

	var target_proc: Node.ProcessMode = Node.PROCESS_MODE_DISABLED if is_3d_active else Node.PROCESS_MODE_INHERIT
	var layers: Array = [
		m.get("floor_layer"),
		m.get("surface_layer"),
		m.get("wall_layer"),
		m.get("entity_layer"),
		m.get("fx_layer"),
	]
	for raw_layer in layers:
		if is_instance_valid(raw_layer) and raw_layer is Node:
			var layer_n: Node = raw_layer as Node
			if layer_n is CanvasItem:
				(layer_n as CanvasItem).visible = not is_3d_active
			layer_n.process_mode = target_proc

	var raw_ents: Variant = m.get("entities")
	if is_3d_active:
		if raw_ents is Array:
			for raw_e in raw_ents as Array:
				if not (raw_e is Dictionary):
					continue
				var e: Dictionary = raw_e as Dictionary
				var prig: Variant = e.get("prop_rig3d")
				if is_instance_valid(prig) and prig is SubViewport:
					var prig_vp: SubViewport = prig as SubViewport
					if prig_vp.has_method("set_mounted_in_3d") and not bool(prig_vp.get("mounted_in_3d")):
						prig_vp.call("set_mounted_in_3d", true)
					prig_vp.size = Vector2i(2, 2)
					prig_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
					prig_vp.set_process(false)
				var rig3d: Variant = e.get("rig3d")
				if is_instance_valid(rig3d) and rig3d is SubViewport:
					var rig_vp: SubViewport = rig3d as SubViewport
					rig_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
					rig_vp.process_mode = Node.PROCESS_MODE_PAUSABLE
	else:
		if raw_ents is Array:
			for raw_e in raw_ents as Array:
				if not (raw_e is Dictionary):
					continue
				var e: Dictionary = raw_e as Dictionary
				var rig3d: Variant = e.get("rig3d")
				if is_instance_valid(rig3d) and rig3d is SubViewport:
					var rig_vp: SubViewport = rig3d as SubViewport
					rig_vp.process_mode = Node.PROCESS_MODE_INHERIT


func on_before_floor_build() -> void:
	_title_fly_in_active = false
	_title_fly_in_elapsed = 0.0
	_foundry_act = 1
	_act_elapsed = 0.0
	_triggered_ids.clear()
	enforce_play_mode_chrome()


func on_after_floor_build() -> void:
	if m == null:
		return
	var d3: Node3D = m.get("diorama_3d") as Node3D
	var is_3d: bool = bool(m.get("diorama_3d_enabled")) and d3 != null and bool(d3.get("active"))
	sync_2d_bypass_state(is_3d)
	enforce_play_mode_chrome()
	var ui_ref: Variant = m.get("ui")
	if ui_ref != null:
		if ui_ref.has_method("sync_portrait_display_mode"):
			ui_ref.call("sync_portrait_display_mode")
		if ui_ref.has_method("mediate_subtitle_and_whisper_rects") and m.is_inside_tree() and m.get_viewport() != null:
			ui_ref.call("mediate_subtitle_and_whisper_rects", m.get_viewport_rect().size)


func on_toggle_diorama_3d(is_3d_active: bool) -> void:
	sync_2d_bypass_state(is_3d_active)
	if not is_3d_active:
		hydrate_2d_fallback_on_f8()
	enforce_play_mode_chrome()


func hydrate_2d_fallback_on_f8() -> void:
	if m == null:
		return
	sync_2d_bypass_state(false)

	# Hydrate lightweight 3D-created BURNING tiles onto 2D surface layer
	var elem = m.get("elemental")
	var raw_surfs: Variant = m.get("surfaces")
	var raw_snodes: Variant = m.get("surface_nodes")
	if elem != null and raw_surfs is Dictionary and raw_snodes is Dictionary:
		var surfs: Dictionary = raw_surfs as Dictionary
		var snodes: Dictionary = raw_snodes as Dictionary
		for bp_2d in surfs.keys():
			if str(surfs.get(bp_2d, "")) == "BURNING":
				var raw_bs: Variant = snodes.get(bp_2d)
				if is_instance_valid(raw_bs) and (raw_bs as Node).get_child_count() == 0:
					elem.set_surface(bp_2d, "BURNING")

	# Restore PropRig3D FBO dimensions & wake visible CharacterRig3D SubViewports
	var raw_ents: Variant = m.get("entities")
	if raw_ents is Array:
		for raw_e in raw_ents as Array:
			if not (raw_e is Dictionary):
				continue
			var e: Dictionary = raw_e as Dictionary
			var prig: Variant = e.get("prop_rig3d")
			if is_instance_valid(prig) and prig is SubViewport:
				var prig_vp: SubViewport = prig as SubViewport
				if prig_vp.has_method("set_mounted_in_3d"):
					prig_vp.call("set_mounted_in_3d", false)
			var rig3d: Variant = e.get("rig3d")
			if is_instance_valid(rig3d) and rig3d is SubViewport:
				var rig_vp: SubViewport = rig3d as SubViewport
				var is_player: bool = (str(e.get("kind", "")) == "PLAYER")
				var in_fov: bool = is_player or (m.has_method("is_entity_in_fov") and bool(m.call("is_entity_in_fov", e)))
				if rig_vp.has_method("set_rig_sleeping"):
					rig_vp.call("set_rig_sleeping", not in_fov)
				rig_vp.set_process(in_fov)
				rig_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_player else (SubViewport.UPDATE_ONCE if in_fov else SubViewport.UPDATE_DISABLED)

	m.set("_fov_2d_synced_for_floor", false)
	if m.has_method("_recompute_fov_and_minimap"):
		m.call("_recompute_fov_and_minimap", true)


func _is_protected_hud_node(node: Node) -> bool:
	if m == null or node == null:
		return false
	if node == m.get("hud") or node == m.get("modal_overlay") or node == m.get("wow_ui"):
		return true
	if node == m.get("inspect_panel") or node == m.get("boss_bar_panel") or node == m.get("chain_status_panel"):
		return true
	if node == m.get("obj_panel") or node == m.get("stack_panel") or node == m.get("ctx_menu"):
		return true
	var raw_chrome: Variant = m.get("hud_chrome_nodes")
	if raw_chrome is Array:
		for hc in raw_chrome as Array:
			if hc == node:
				return true
			if is_instance_valid(hc) and hc is Node and (hc as Node).is_ancestor_of(node):
				return true
	var modal_n: Variant = m.get("modal_overlay")
	if is_instance_valid(modal_n) and modal_n is Node and (modal_n as Node).is_ancestor_of(node):
		return true
	return false


func _is_leaked_map_studio_button(btn: Button) -> bool:
	var txt: String = btn.text.strip_edges()
	if txt.is_empty():
		return false
	if txt.contains("EDIT [P]") or txt.contains("EDIT MAP [P]") or txt.contains("PLAYTEST [P]"):
		return true
	if txt.contains("STUDIO [P]") or txt.contains("Map Studio [Tab]"):
		return true
	if txt == "1 STAN" or txt == "2 HARD" or txt == "3 APEX":
		return true
	return false


func enforce_play_mode_chrome() -> void:
	if m == null:
		return
	if bool(m.get("is_map_maker_mode")):
		return

	var mm_ui = m.get("map_maker_ui")
	if mm_ui != null and is_instance_valid(mm_ui):
		if mm_ui.has_method("set_visible_all"):
			mm_ui.call("set_visible_all", false)
		for prop_name: String in ["root_ctrl", "top_bar", "drawer_panel", "collapsed_btn", "status_bar"]:
			var raw_c: Variant = mm_ui.get(prop_name)
			if is_instance_valid(raw_c) and raw_c is CanvasItem:
				(raw_c as CanvasItem).visible = false

	# Scan visible CanvasLayers under Main to hide any leaked Map Studio controls without EVER hiding Main.hud
	var layers_to_scan: Array[CanvasLayer] = []
	var hud_layer: CanvasLayer = m.get("hud") as CanvasLayer
	if hud_layer != null and is_instance_valid(hud_layer) and hud_layer.visible:
		layers_to_scan.append(hud_layer)
	for child in m.get_children():
		if child is CanvasLayer and (child as CanvasLayer).visible and not layers_to_scan.has(child as CanvasLayer):
			layers_to_scan.append(child as CanvasLayer)

	for cl: CanvasLayer in layers_to_scan:
		var stk: Array[Node] = []
		for ch in cl.get_children():
			stk.append(ch)
		while not stk.is_empty():
			var cur: Node = stk.pop_back()
			if not is_instance_valid(cur) or cur.is_queued_for_deletion():
				continue
			if cur.name in ["MapMakerUIRoot", "StudioTopBar", "StudioCollapsedPill", "StudioCollapseBtn"]:
				if cur is CanvasItem and not _is_protected_hud_node(cur):
					(cur as CanvasItem).visible = false
					continue
			if cur is Button and (cur as Button).visible and not _is_protected_hud_node(cur):
				if _is_leaked_map_studio_button(cur as Button):
					var hide_target: Control = cur as Button
					var par: Node = cur.get_parent()
					while par != null and par != cl and not _is_protected_hud_node(par):
						if par.name in ["MapMakerUIRoot", "StudioTopBar"] and par is Control:
							hide_target = par as Control
							break
						par = par.get_parent()
					hide_target.visible = false
					continue
			for sub_ch in cur.get_children():
				stk.append(sub_ch)


func step_slice(delta: float) -> void:
	if _title_fly_in_active:
		step_title_fly_in(delta)
	if is_foundry_slice_active():
		step_act_pacing(delta)


# ==============================================================================
# Phase 3 Extension Seams: Title Fly-In
# ==============================================================================

func begin_title_fly_in() -> void:
	_title_fly_in_active = true
	_title_fly_in_elapsed = 0.0


func step_title_fly_in(delta: float) -> bool:
	if not _title_fly_in_active:
		return false
	_title_fly_in_elapsed += maxf(0.0, delta)
	if _title_fly_in_elapsed >= _title_fly_in_duration:
		finish_title_fly_in()
		return false
	return true


func finish_title_fly_in() -> void:
	_title_fly_in_active = false
	_title_fly_in_elapsed = 0.0


func is_title_fly_in_active() -> bool:
	return _title_fly_in_active


# ==============================================================================
# Phase 4 Extension Seams: 3-Act Encounter Pacing
# ==============================================================================

func get_foundry_act() -> int:
	return _foundry_act


func on_foundry_trigger(trigger_id: String, payload: Dictionary = {}) -> void:
	var tid: String = trigger_id.strip_edges()
	if tid.is_empty():
		return
	_triggered_ids[tid] = payload.duplicate()
	if payload.has("act"):
		_foundry_act = clampi(int(payload.get("act", _foundry_act)), 1, 3)
	elif tid == "act_2" or tid == "overseer_engaged":
		_foundry_act = maxi(_foundry_act, 2)
	elif tid == "act_3" or tid == "thermal_shock":
		_foundry_act = 3


func step_act_pacing(delta: float) -> void:
	_act_elapsed += maxf(0.0, delta)


func dispose() -> void:
	m = null
	_triggered_ids.clear()
	_title_fly_in_active = false
	_title_fly_in_elapsed = 0.0
	_act_elapsed = 0.0
