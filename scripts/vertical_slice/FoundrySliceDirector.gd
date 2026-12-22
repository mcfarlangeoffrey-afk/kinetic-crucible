extends RefCounted
class_name FoundrySliceDirector

## Kinetic Crucible — Foundry Vertical Slice Director
## Owns campaign Foundry Play orchestration, 2D CanvasItem/SubViewport bypass in native 3D,
## F8 2D fallback hydration, Play-mode chrome hygiene (zero Map Studio clutter),
## and clean Phase 3 (Title Fly-In) & Phase 4 (3-Act Encounter Pacing) extension seams.

const FOUNDRY_SLICE_SLUG: String = "crucible_foundry_grand_01"
const TITLE_FLY_IN_DEFAULT_SEC: float = 1.45

var m: Node2D = null

# Phase 3 Title Fly-In Seams
var _title_fly_in_active: bool = false
var _title_fly_in_elapsed: float = 0.0
var _title_fly_in_duration: float = TITLE_FLY_IN_DEFAULT_SEC
var _title_fly_in_raw_t: float = 0.0
var _title_fly_in_progress: float = 0.0
var _title_fly_in_snap_pending: bool = false

# Phase 4 3-Act Encounter Pacing Seams
var _foundry_act: int = 1
var _act_elapsed: float = 0.0
var _triggered_ids: Dictionary = {}
var _syncing_act: bool = false


func setup(main_ref: Node2D) -> void:
	m = main_ref
	_title_fly_in_active = false
	_title_fly_in_elapsed = 0.0
	_title_fly_in_raw_t = 0.0
	_title_fly_in_progress = 0.0
	_title_fly_in_snap_pending = false
	_foundry_act = 1
	_act_elapsed = 0.0
	_triggered_ids.clear()
	_syncing_act = false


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


static func ease_quintic_in_out(t: float) -> float:
	var u: float = clampf(t, 0.0, 1.0)
	return u * u * u * (u * (6.0 * u - 15.0) + 10.0)


func is_title_vista_active() -> bool:
	if m == null:
		return false
	var ui_ref: Variant = m.get("ui")
	if ui_ref == null or not bool(ui_ref.get("_title_open")):
		return false
	if not is_foundry_slice_active():
		return false
	var d3: Node3D = m.get("diorama_3d") as Node3D
	return bool(m.get("diorama_3d_enabled")) and d3 != null and bool(d3.get("active"))


func can_reuse_loaded_foundry_slice(hero_id: String = "") -> bool:
	if m == null:
		return false
	if not is_foundry_slice_active():
		return false
	if int(m.get("floor_turns")) != 0:
		return false
	if bool(m.get("is_puzzle_mode")) or bool(m.get("is_sandbox_mode")) or bool(m.get("is_map_maker_mode")):
		return false
	var p_ent_v: Variant = m.get("player_ent")
	if not (p_ent_v is Dictionary):
		return false
	var p_ent: Dictionary = p_ent_v as Dictionary
	if p_ent.is_empty() or int(p_ent.get("hp", 0)) <= 0:
		return false
	var f_nodes_v: Variant = m.get("floor_nodes")
	if not (f_nodes_v is Dictionary or f_nodes_v is Array):
		return false
	if (f_nodes_v is Dictionary and (f_nodes_v as Dictionary).is_empty()) or (f_nodes_v is Array and (f_nodes_v as Array).is_empty()):
		return false
	var sel_hid: String = ""
	var hd_v: Variant = m.get("hero_data")
	var hd_name: String = ""
	if hd_v is Dictionary:
		sel_hid = str((hd_v as Dictionary).get("id", "")).strip_edges().to_lower()
		hd_name = str((hd_v as Dictionary).get("heroName", "")).strip_edges().to_lower()
	var req_hid: String = hero_id.strip_edges().to_lower()
	if req_hid == "torvald":
		req_hid = "crag_forge"
	if not req_hid.is_empty() and req_hid != sel_hid and req_hid != hd_name:
		return false
	var ent_hid: String = str(p_ent.get("hero_id", "")).strip_edges().to_lower()
	var ent_name: String = str(p_ent.get("name", "")).strip_edges().to_lower()
	if not ent_hid.is_empty() and not sel_hid.is_empty():
		return ent_hid == sel_hid
	if not hd_name.is_empty():
		return ent_name == hd_name
	return false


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
	_title_fly_in_raw_t = 0.0
	_title_fly_in_progress = 0.0
	_title_fly_in_snap_pending = false
	_foundry_act = 1
	_act_elapsed = 0.0
	_triggered_ids.clear()
	_syncing_act = false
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

func begin_title_fly_in(duration_sec: float = TITLE_FLY_IN_DEFAULT_SEC) -> void:
	if m == null:
		return
	_title_fly_in_duration = maxf(0.05, duration_sec)
	_title_fly_in_elapsed = 0.0
	_title_fly_in_raw_t = 0.0
	_title_fly_in_progress = 0.0
	_title_fly_in_snap_pending = false
	var rm_on: bool = bool(m.get("reduced_motion_enabled"))
	var d3: Node3D = m.get("diorama_3d") as Node3D
	var is_3d: bool = bool(m.get("diorama_3d_enabled")) and d3 != null and bool(d3.get("active"))
	if rm_on or not is_3d:
		finish_title_fly_in()
		return
	_title_fly_in_active = true
	m.set("_pending_intro_pan", false)
	m.set("intro_pan_active", false)
	var sub_lbl_v: Variant = m.get("lbl_subtitle")
	if is_instance_valid(sub_lbl_v) and sub_lbl_v is CanvasItem:
		(sub_lbl_v as CanvasItem).visible = false
	var wui_v: Variant = m.get("wow_ui")
	if is_instance_valid(wui_v) and (wui_v as Object).has_method("hide_overlook_whisper"):
		(wui_v as Object).call("hide_overlook_whisper")
	var liv_v: Variant = m.get("living")
	if liv_v != null and is_instance_valid(liv_v) and not bool((liv_v as Object).get("_arrival_whisper_played")):
		(liv_v as Object).set("_arrival_whisper_timer", 1.20)
	var rig: Variant = d3.get("camera_rig")
	if rig != null and rig.has_method("begin_title_fly_in_transition"):
		rig.call("begin_title_fly_in_transition")
	if m.has_method("_recompute_fov_and_minimap"):
		m.call("_recompute_fov_and_minimap")


func step_title_fly_in(delta: float) -> bool:
	if not _title_fly_in_active:
		return false
	if m != null and bool(m.get("reduced_motion_enabled")):
		finish_title_fly_in()
		return false
	_title_fly_in_elapsed += maxf(0.0, delta)
	_title_fly_in_raw_t = clampf(_title_fly_in_elapsed / maxf(0.05, _title_fly_in_duration), 0.0, 1.0)
	_title_fly_in_progress = ease_quintic_in_out(_title_fly_in_raw_t)
	if _title_fly_in_raw_t >= 1.0 or _title_fly_in_elapsed >= _title_fly_in_duration:
		finish_title_fly_in()
		return false
	return true


func finish_title_fly_in() -> void:
	_title_fly_in_active = false
	_title_fly_in_elapsed = 0.0
	_title_fly_in_raw_t = 1.0
	_title_fly_in_progress = 1.0
	_title_fly_in_snap_pending = true
	if m == null:
		return
	m.set("_pending_intro_pan", false)
	m.set("intro_pan_active", false)
	var d3: Node3D = m.get("diorama_3d") as Node3D
	if d3 != null and is_instance_valid(d3):
		var rig: Variant = d3.get("camera_rig")
		if rig != null and rig.has_method("snap_to_gameplay_camera"):
			rig.call("snap_to_gameplay_camera")
			_title_fly_in_snap_pending = false
	var p_ent_v: Variant = m.get("player_ent")
	if p_ent_v is Dictionary and not (p_ent_v as Dictionary).is_empty() and m.has_method("_get_hero_camera_home") and m.get("cam") != null:
		var cam2d: Camera2D = m.get("cam") as Camera2D
		cam2d.position = m.call("_get_hero_camera_home") as Vector2
		cam2d.offset = Vector2.ZERO
		var tz: float = float(m.get("target_zoom"))
		cam2d.zoom = Vector2(tz, tz)
	if m.has_method("_recompute_fov_and_minimap"):
		m.call("_recompute_fov_and_minimap")
	if m.has_method("_refresh_hud"):
		m.call("_refresh_hud")
	var liv_fin: Variant = m.get("living")
	if liv_fin != null and is_instance_valid(liv_fin) and not bool((liv_fin as Object).get("_arrival_whisper_played")):
		(liv_fin as Object).set("_arrival_whisper_timer", 0.55)
	enforce_play_mode_chrome()


func is_title_fly_in_active() -> bool:
	return _title_fly_in_active


func get_title_fly_in_t() -> float:
	return _title_fly_in_raw_t


func get_title_fly_in_progress() -> float:
	return _title_fly_in_progress


# ==============================================================================
# Phase 4 Extension Seams: 3-Act Encounter Pacing
# ==============================================================================

func get_foundry_act() -> int:
	return _foundry_act


func set_foundry_act(act_idx: int, reason: String = "manual", payload: Dictionary = {}) -> void:
	var clamped: int = clampi(act_idx, 1, 3)
	var merged: Dictionary = payload.duplicate()
	merged["act"] = clamped
	var tid: String = reason.strip_edges()
	if tid.is_empty():
		tid = "act_%d" % clamped
	on_foundry_trigger(tid, merged)


func _is_foundry_act_context() -> bool:
	if is_foundry_slice_active():
		return true
	if m == null or not is_instance_valid(m):
		return true
	if bool(m.get("is_puzzle_mode")) or bool(m.get("is_sandbox_mode")):
		return false
	var slug_ok: bool = str(m.get("active_campaign_map_slug")) == FOUNDRY_SLICE_SLUG
	if slug_ok:
		return true
	if m.has_method("is_foundry_floor") and bool(m.call("is_foundry_floor")):
		return true
	var cb_v: Variant = m.get("current_biome")
	if cb_v is String:
		var cb_s: String = str(cb_v).strip_edges().to_upper()
		if cb_s == "FOUNDRY":
			return true
		if not cb_s.is_empty():
			return false
	elif cb_v is Dictionary:
		var cb_d: Dictionary = cb_v as Dictionary
		var cb_chap: int = int(cb_d.get("chapter", 0))
		var cb_id: String = str(cb_d.get("id", "")).strip_edges().to_upper()
		if cb_chap >= 5 or cb_id == "FOUNDRY":
			return true
		if cb_chap in [1, 2, 3, 4] and cb_id != "FOUNDRY":
			return false
	if m.has_method("is_foundry_chapter"):
		return bool(m.call("is_foundry_chapter"))
	var liv: Variant = m.get("living")
	if liv != null and is_instance_valid(liv):
		var liv_obj: Object = liv as Object
		if liv_obj.has_method("is_active_foundry") and bool(liv_obj.call("is_active_foundry")):
			return true
		if liv_obj.has_method("is_active") and bool(liv_obj.call("is_active")):
			return true
	return false


func on_foundry_trigger(trigger_id: String, payload: Dictionary = {}) -> void:
	var tid: String = trigger_id.strip_edges()
	if tid.is_empty():
		return
	if not _is_foundry_act_context():
		_foundry_act = 1
		return
	var target_act: int = _foundry_act
	if payload.has("act"):
		target_act = clampi(int(payload.get("act", _foundry_act)), 1, 3)
	elif tid == "act_2" or tid == "overseer_engaged" or tid == "overstoke":
		target_act = maxi(_foundry_act, 2)
	elif tid == "act_3" or tid == "thermal_shock" or tid == "unsealed":
		target_act = 3
	elif tid == "act_1" or tid == "reset":
		target_act = 1

	_triggered_ids[tid] = payload.duplicate()

	if _syncing_act:
		return
	_syncing_act = true

	var prev_act: int = _foundry_act
	_foundry_act = target_act
	if _foundry_act != prev_act:
		_act_elapsed = 0.0

	if m != null and is_instance_valid(m):
		var liv: Variant = m.get("living")
		if liv != null and is_instance_valid(liv) and not bool((liv as Object).get("_syncing_act")):
			var liv_obj: Object = liv as Object
			if liv_obj.has_method("sync_foundry_act_from_director"):
				liv_obj.call("sync_foundry_act_from_director", _foundry_act, tid)
			elif _foundry_act == 2 and liv_obj.has_method("on_overstoke"):
				liv_obj.call("on_overstoke")
			elif _foundry_act == 3 and liv_obj.has_method("_enter_act3_unsealed"):
				liv_obj.call("_enter_act3_unsealed")

		var d3: Node3D = m.get("diorama_3d") as Node3D
		if d3 != null and is_instance_valid(d3):
			if d3.has_method("set_foundry_act"):
				d3.call("set_foundry_act", _foundry_act)
			var lr: Variant = d3.get("lighting_rig")
			var want_immediate: bool = (
				bool(payload.get("immediate", false))
				or bool(m.get("reduced_motion_enabled"))
				or (DisplayServer.get_name() == "headless" and not bool(payload.get("smooth", false)))
			)
			if lr != null and want_immediate and (lr as Object).has_method("apply_living_env_mood"):
				(lr as Object).call("apply_living_env_mood", 0.0, true)

		var ui_ref: Variant = m.get("ui")
		if ui_ref != null and is_instance_valid(ui_ref):
			var fhud: Variant = (ui_ref as Object).get("foundry_hud")
			if fhud != null and (fhud as Object).has_method("sync_phase4_chain_panel"):
				(fhud as Object).call("sync_phase4_chain_panel")

	_syncing_act = false


func step_act_pacing(delta: float) -> void:
	_act_elapsed += maxf(0.0, delta)


func dispose() -> void:
	m = null
	_triggered_ids.clear()
	_syncing_act = false
	_title_fly_in_active = false
	_title_fly_in_elapsed = 0.0
	_title_fly_in_raw_t = 0.0
	_title_fly_in_progress = 0.0
	_title_fly_in_snap_pending = false
	_act_elapsed = 0.0
