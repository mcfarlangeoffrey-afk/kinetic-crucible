extends RefCounted
class_name FoundrySliceDirector

## Kinetic Crucible — Foundry Vertical Slice Director
## Owns campaign Foundry Play orchestration, 2D CanvasItem/SubViewport bypass in native 3D,
## F8 2D fallback hydration, Play-mode chrome hygiene (zero Map Studio clutter),
## and clean Phase 3 (Title Fly-In) & Phase 4 (3-Act Encounter Pacing) extension seams.

const FOUNDRY_SLICE_SLUG: String = "crucible_foundry_grand_01"
const TITLE_FLY_IN_DEFAULT_SEC: float = 1.85

const STALKER_BEAT1_END_SEC: float = 0.55
const STALKER_BEAT2_END_SEC: float = 1.75
const STALKER_BEAT3_END_SEC: float = 3.75
const STALKER_BEAT4_END_SEC: float = 4.75
const STALKER_BEAT5_END_SEC: float = 5.45
const STALKER_GIDEON_COVERUP_TEXT: String = "Just slag-pressure venting from the lower kilns. Keep moving—Severin's Crown won't wait."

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

# Wave 4 Real-Time Tempered Stalker Bulkhead Reveal State (zero timers)
var _stalker_reveal_active: bool = false
var _stalker_reveal_done: bool = false
var _stalker_reveal_elapsed: float = 0.0
var _stalker_reveal_beat: int = 0
var _stalker_beat_fired: int = 0
var _stalker_exit_pos: Vector2i = Vector2i(-1, -1)
var _stalker_scrape_accum: float = 0.0
var _stalker_fire_accum: float = 0.0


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
	reset_stalker_reveal()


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
	var ft_v: Variant = m.get("floor_turns")
	if ft_v != null and int(ft_v) != 0:
		return false
	if _foundry_act > 1 or _stalker_reveal_active or _stalker_reveal_done:
		return false
	if m.get("exit_unsealed_announced") == true or m.get("game_over") == true or m.get("has_crown") == true:
		return false
	for k_cnt in ["monsters_slain", "spells_cast", "floor_combos"]:
		var kv: Variant = m.get(k_cnt)
		if kv != null and int(kv) > 0:
			return false
	var tn_v: Variant = m.get("turn_num")
	if tn_v != null and int(tn_v) > 1:
		return false
	if m.get("is_puzzle_mode") == true or m.get("is_sandbox_mode") == true or m.get("is_map_maker_mode") == true:
		return false
	var liv_v: Variant = m.get("living")
	if liv_v != null and is_instance_valid(liv_v) and (liv_v is Object):
		var liv_o: Object = liv_v as Object
		var lact_v: Variant = liv_o.get("_act")
		if (lact_v != null and int(lact_v) > 1) or liv_o.get("_kael_slain") == true:
			return false
		if liv_o.get("clean_accident_awarded") == true or (liv_o.has_method("is_clean_accident_awarded") and bool(liv_o.call("is_clean_accident_awarded"))):
			return false
		if liv_o.has_method("get_thralls_freed_count") and int(liv_o.call("get_thralls_freed_count")) > 0:
			return false
	var ec_v: Variant = m.get("emergent_chains")
	if ec_v != null and is_instance_valid(ec_v) and (ec_v as Object).has_method("get_discovered_count"):
		if int((ec_v as Object).call("get_discovered_count")) > 0:
			return false
	var p_ent_v: Variant = m.get("player_ent")
	if not (p_ent_v is Dictionary):
		return false
	var p_ent: Dictionary = p_ent_v as Dictionary
	if p_ent.is_empty() or int(p_ent.get("hp", 0)) <= 0:
		return false
	var p_max_hp: int = int(p_ent.get("max_hp", 0))
	if p_max_hp > 0 and int(p_ent.get("hp", 0)) < p_max_hp:
		return false
	var raw_ents_r: Variant = m.get("entities")
	if raw_ents_r is Array:
		for re_v in raw_ents_r as Array:
			if not (re_v is Dictionary):
				continue
			var re_d := re_v as Dictionary
			if str(re_d.get("kind", "")) == "MONSTER" and str(re_d.get("id", "")) != "vs_dummy":
				var r_hp: int = int(re_d.get("hp", 0))
				var r_mhp: int = int(re_d.get("max_hp", r_hp))
				if r_hp <= 0 or (r_mhp > 0 and r_hp < r_mhp) or re_d.get("damaged_by_player_weapon") == true:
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
	reset_stalker_reveal()
	if m != null and is_instance_valid(m):
		var ui_b: Variant = m.get("ui")
		if ui_b != null and is_instance_valid(ui_b):
			var fhud_b: Variant = (ui_b as Object).get("foundry_hud")
			if fhud_b != null and (fhud_b as Object).has_method("reset_floor_hud_state"):
				(fhud_b as Object).call("reset_floor_hud_state")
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
	if _stalker_reveal_active:
		step_stalker_reveal(delta)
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
	var p_ent_v: Variant = m.get("player_ent")
	if p_ent_v is Dictionary and not (p_ent_v as Dictionary).is_empty() and m.has_method("_get_hero_camera_home") and m.get("cam") != null:
		var cam2d: Camera2D = m.get("cam") as Camera2D
		cam2d.position = m.call("_get_hero_camera_home") as Vector2
		cam2d.offset = Vector2.ZERO
		var tz: float = float(m.get("target_zoom"))
		cam2d.zoom = Vector2(tz, tz)
	var d3: Node3D = m.get("diorama_3d") as Node3D
	if d3 != null and is_instance_valid(d3):
		var rig: Variant = d3.get("camera_rig")
		if rig != null and rig.has_method("snap_to_gameplay_camera"):
			rig.call("snap_to_gameplay_camera")
			_title_fly_in_snap_pending = false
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
	if tid == "reset":
		reset_stalker_reveal()
		_triggered_ids.clear()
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

	if tid != "reset":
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
	if _foundry_act == 3 and prev_act < 3 and not _stalker_reveal_done and not _stalker_reveal_active:
		var ep_v: Variant = payload.get("exit_pos", m.get("stairs_pos") if (m != null and is_instance_valid(m)) else Vector2i(-1, -1))
		var ep: Vector2i = ep_v as Vector2i if ep_v is Vector2i else Vector2i(-1, -1)
		if ep.x >= 0 and ep.y >= 0:
			trigger_stalker_bulkhead_reveal(ep)


func step_act_pacing(delta: float) -> void:
	_act_elapsed += maxf(0.0, delta)


# ==============================================================================
# Wave 4: Real-Time Tempered Stalker Bulkhead Reveal (Zero Timers)
# ==============================================================================

func reset_stalker_reveal() -> void:
	_stalker_reveal_active = false
	_stalker_reveal_done = false
	_stalker_reveal_elapsed = 0.0
	_stalker_reveal_beat = 0
	_stalker_beat_fired = 0
	_stalker_exit_pos = Vector2i(-1, -1)
	_stalker_scrape_accum = 0.0
	_stalker_fire_accum = 0.0
	var vfx_n: Node3D = _get_wow_vfx_node()
	if vfx_n != null and vfx_n.has_method("set_stalker_reveal_pose"):
		vfx_n.call("set_stalker_reveal_pose", false)
	if not is_equal_approx(Engine.time_scale, 1.0):
		Engine.time_scale = 1.0


func is_stalker_reveal_active() -> bool:
	return _stalker_reveal_active


func get_stalker_reveal_beat() -> int:
	return _stalker_reveal_beat


func _get_wow_vfx_node() -> Node3D:
	if m == null or not is_instance_valid(m):
		return null
	var d3: Node3D = m.get("diorama_3d") as Node3D
	if d3 == null or not is_instance_valid(d3):
		return null
	var wv: Variant = d3.call("get_wow_vfx") if d3.has_method("get_wow_vfx") else d3.get("wow_vfx")
	if is_instance_valid(wv) and wv is Node3D:
		return wv as Node3D
	return null


func _resolve_exit_world_2d(exit_pos: Vector2i) -> Vector2:
	if exit_pos.x < 0 or exit_pos.y < 0:
		return Vector2.ZERO
	if m != null and is_instance_valid(m) and m.has_method("_grid_to_world"):
		var rv: Variant = m.call("_grid_to_world", exit_pos)
		if rv is Vector2:
			return rv as Vector2
	return Vector2((float(exit_pos.x) + 0.5) * 48.0, (float(exit_pos.y) + 0.5) * 48.0)


func _resolve_exit_world_3d(exit_pos: Vector2i) -> Vector3:
	if exit_pos.x < 0 or exit_pos.y < 0:
		return Vector3.ZERO
	if m != null and is_instance_valid(m):
		var d3: Node3D = m.get("diorama_3d") as Node3D
		if d3 != null and is_instance_valid(d3) and d3.has_method("tile_to_world_3d"):
			var tv: Variant = d3.call("tile_to_world_3d", exit_pos)
			if tv is Vector3:
				return tv as Vector3
		var ev_d: Variant = m.get("elevation")
		var ev_i: int = int((ev_d as Dictionary).get(exit_pos, 1)) if ev_d is Dictionary else 1
		return Vector3((float(exit_pos.x) + 0.5) * 2.0, float(clampi(ev_i, 0, 4)) * 1.15, (float(exit_pos.y) + 0.5) * 2.0)
	return Vector3((float(exit_pos.x) + 0.5) * 2.0, 1.15, (float(exit_pos.y) + 0.5) * 2.0)


func _resolve_stalker_yaw(exit_3d: Vector3) -> float:
	if m != null and is_instance_valid(m):
		var pe_v: Variant = m.get("player_ent")
		if pe_v is Dictionary:
			var pp_v: Variant = (pe_v as Dictionary).get("pos", Vector2i(-1, -1))
			if pp_v is Vector2i and (pp_v as Vector2i).x >= 0:
				var p3: Vector3 = _resolve_exit_world_3d(pp_v as Vector2i)
				var dx: float = p3.x - exit_3d.x
				var dz: float = p3.z - exit_3d.z
				if dx * dx + dz * dz > 0.04:
					return atan2(dx, dz)
	return 0.0


func _fire_stalker_beat_1_hush() -> void:
	if (_stalker_beat_fired & 1) != 0:
		return
	_stalker_beat_fired |= 1
	_stalker_reveal_beat = 1
	if m == null or not is_instance_valid(m):
		return
	var wui_v: Variant = m.get("wow_ui")
	if is_instance_valid(wui_v) and (wui_v as Object).has_method("hush_all_barks"):
		(wui_v as Object).call("hush_all_barks")
	var liv_v: Variant = m.get("living")
	if liv_v != null and is_instance_valid(liv_v):
		(liv_v as Object).set("_thrall_bark_cd", 6.0)
	var lp_v: Variant = m.get("live_portrait")
	if lp_v != null and is_instance_valid(lp_v):
		if (lp_v as Object).has_method("trigger_expression"):
			(lp_v as Object).call("trigger_expression", "DREAD", 0.95, 0.0)
		if (lp_v as Object).has_method("set_aim_look"):
			(lp_v as Object).call("set_aim_look", 0.0, -0.75)


func _fire_stalker_beat_2_scrape(exit_w2: Vector2, exit_3d: Vector3, yaw: float) -> void:
	if (_stalker_beat_fired & 2) != 0:
		return
	_stalker_beat_fired |= 2
	_stalker_reveal_beat = 2
	if m != null and is_instance_valid(m):
		var sfx_v: Variant = m.get("sfx")
		if is_instance_valid(sfx_v) and sfx_v is Node:
			var sfx_n: Node = sfx_v as Node
			if sfx_n.has_method("play_at"):
				sfx_n.call("play_at", "deep_shaft_scrape", exit_w2, -4.0, 0.96, true)
			elif sfx_n.has_method("play"):
				sfx_n.call("play", "deep_shaft_scrape", -4.5, 0.96, true)
	var vfx_n: Node3D = _get_wow_vfx_node()
	if vfx_n != null:
		if vfx_n.has_method("spawn_stalker_claw_scrape"):
			var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
			vfx_n.call("spawn_stalker_claw_scrape", exit_3d, fwd, 0.5)
		if vfx_n.has_method("trigger_structural_shudder"):
			vfx_n.call("trigger_structural_shudder", exit_3d, 0.65)


func _fire_stalker_beat_3_climb_fire(exit_3d: Vector3) -> void:
	if (_stalker_beat_fired & 4) != 0:
		return
	_stalker_beat_fired |= 4
	_stalker_reveal_beat = 3
	var vfx_n: Node3D = _get_wow_vfx_node()
	if vfx_n != null and vfx_n.has_method("spawn_stalker_fire_erupt"):
		vfx_n.call("spawn_stalker_fire_erupt", exit_3d + Vector3(0.0, 0.12, 0.0))


func _fire_stalker_beat_4_shriek_vanish(exit_w2: Vector2, exit_3d: Vector3) -> void:
	if (_stalker_beat_fired & 8) != 0:
		return
	_stalker_beat_fired |= 8
	_stalker_reveal_beat = 4
	if m != null and is_instance_valid(m):
		var sfx_v: Variant = m.get("sfx")
		if is_instance_valid(sfx_v) and sfx_v is Node:
			var sfx_n: Node = sfx_v as Node
			var shriek_ok: bool = false
			if sfx_n.has_method("play_cue"):
				shriek_ok = bool(sfx_n.call("play_cue", "stalker_shaft_shriek", exit_w2, {"spatial": true, "force": true, "gain_db": -2.5}))
				if not shriek_ok:
					shriek_ok = bool(sfx_n.call("play_cue", "kael_phase2_roar", exit_w2, {"spatial": true, "force": true, "pitch_mult": 1.38, "gain_db": -3.5}))
			if not shriek_ok and sfx_n.has_method("play_at"):
				sfx_n.call("play_at", "deep_shaft_scrape", exit_w2, -3.5, 1.35, true)
	var vfx_n: Node3D = _get_wow_vfx_node()
	if vfx_n != null:
		if vfx_n.has_method("spawn_bell_ring"):
			vfx_n.call("spawn_bell_ring", exit_3d + Vector3(0.0, 0.45, 0.0), Color(0.95, 0.34, 0.08, 0.72))
		if vfx_n.has_method("trigger_chasm_bats"):
			vfx_n.call("trigger_chasm_bats", exit_3d)


func _fire_stalker_beat_5_gideon_coverup(exit_w2: Vector2) -> void:
	if (_stalker_beat_fired & 16) != 0:
		return
	_stalker_beat_fired |= 16
	_stalker_reveal_beat = 5
	if m == null or not is_instance_valid(m):
		return
	var sfx_v: Variant = m.get("sfx")
	if is_instance_valid(sfx_v) and sfx_v is Node and (sfx_v as Node).has_method("play_voice_line"):
		var sfx_n: Node = sfx_v as Node
		var vr: Variant = sfx_n.call("play_voice_line", "gideon_act3_coverup_01", exit_w2, {"speaker": "gideon", "force": true})
		if bool(sfx_n.get("enabled")) and vr is Dictionary:
			var vr_d := vr as Dictionary
			if not bool(vr_d.get("played_audio", false)) and vr_d.get("line") is Dictionary and not (vr_d.get("line") as Dictionary).is_empty():
				sfx_n.set("last_played_key", "gideon_act3_coverup_01")
	var wui_v: Variant = m.get("wow_ui")
	if is_instance_valid(wui_v) and (wui_v as Object).has_method("show_tether_whisper"):
		(wui_v as Object).call("show_tether_whisper", STALKER_GIDEON_COVERUP_TEXT, 5.2)


func trigger_stalker_bulkhead_reveal(exit_pos: Vector2i = Vector2i(-1, -1)) -> void:
	if m == null or not is_instance_valid(m):
		return
	var resolved_pos: Vector2i = exit_pos
	if resolved_pos.x < 0 or resolved_pos.y < 0:
		var sp_v: Variant = m.get("stairs_pos")
		if sp_v is Vector2i:
			resolved_pos = sp_v as Vector2i
	if resolved_pos.x < 0 or resolved_pos.y < 0:
		resolved_pos = Vector2i(0, 0)

	_stalker_exit_pos = resolved_pos
	_stalker_reveal_elapsed = 0.0
	_stalker_reveal_beat = 0
	_stalker_beat_fired = 0
	_stalker_scrape_accum = 0.0
	_stalker_fire_accum = 0.0

	var d3: Node3D = m.get("diorama_3d") as Node3D
	var is_3d: bool = bool(m.get("diorama_3d_enabled")) and d3 != null and bool(d3.get("active"))
	var rm_on: bool = bool(m.get("reduced_motion_enabled"))
	var is_headless: bool = (DisplayServer.get_name() == "headless")

	if rm_on or is_headless or not is_3d:
		var exit_w2: Vector2 = _resolve_exit_world_2d(resolved_pos)
		var exit_3d: Vector3 = _resolve_exit_world_3d(resolved_pos)
		var yaw: float = _resolve_stalker_yaw(exit_3d)
		_fire_stalker_beat_1_hush()
		_fire_stalker_beat_2_scrape(exit_w2, exit_3d, yaw)
		_fire_stalker_beat_3_climb_fire(exit_3d)
		_fire_stalker_beat_4_shriek_vanish(exit_w2, exit_3d)
		_fire_stalker_beat_5_gideon_coverup(exit_w2)
		var vfx_n: Node3D = _get_wow_vfx_node()
		if vfx_n != null and vfx_n.has_method("set_stalker_reveal_pose"):
			vfx_n.call("set_stalker_reveal_pose", false)
		_stalker_reveal_active = false
		_stalker_reveal_done = true
		if not is_equal_approx(Engine.time_scale, 1.0):
			Engine.time_scale = 1.0
		return

	_stalker_reveal_active = true
	_stalker_reveal_done = false
	_fire_stalker_beat_1_hush()


func step_stalker_reveal(delta: float) -> bool:
	if not _stalker_reveal_active:
		return false
	if m == null or not is_instance_valid(m):
		reset_stalker_reveal()
		return false
	if bool(m.get("reduced_motion_enabled")):
		trigger_stalker_bulkhead_reveal(_stalker_exit_pos)
		return false

	var cur_ts: float = maxf(0.05, Engine.time_scale)
	var dt: float = clampf(maxf(0.0, delta) / cur_ts, 0.0, 0.1)
	_stalker_reveal_elapsed += dt
	var t: float = _stalker_reveal_elapsed

	var exit_w2: Vector2 = _resolve_exit_world_2d(_stalker_exit_pos)
	var exit_3d: Vector3 = _resolve_exit_world_3d(_stalker_exit_pos)
	var yaw: float = _resolve_stalker_yaw(exit_3d)
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var vfx_n: Node3D = _get_wow_vfx_node()

	if t < STALKER_BEAT1_END_SEC:
		_fire_stalker_beat_1_hush()
	elif t < STALKER_BEAT2_END_SEC:
		_fire_stalker_beat_2_scrape(exit_w2, exit_3d, yaw)
		var u2: float = clampf((t - STALKER_BEAT1_END_SEC) / (STALKER_BEAT2_END_SEC - STALKER_BEAT1_END_SEC), 0.0, 1.0)
		var pose_y2: float = lerpf(exit_3d.y - 1.55, exit_3d.y - 0.72, u2)
		if vfx_n != null and vfx_n.has_method("set_stalker_reveal_pose"):
			vfx_n.call("set_stalker_reveal_pose", true, Vector3(exit_3d.x, pose_y2, exit_3d.z) - fwd * 0.35, yaw, Vector3(0.95, 0.95, 0.95))
		_stalker_scrape_accum += dt
		if _stalker_scrape_accum >= 0.18:
			_stalker_scrape_accum = 0.0
			if vfx_n != null and vfx_n.has_method("spawn_stalker_claw_scrape"):
				vfx_n.call("spawn_stalker_claw_scrape", exit_3d, fwd, u2)
	elif t < STALKER_BEAT3_END_SEC:
		_fire_stalker_beat_3_climb_fire(exit_3d)
		var u3: float = clampf((t - STALKER_BEAT2_END_SEC) / (STALKER_BEAT3_END_SEC - STALKER_BEAT2_END_SEC), 0.0, 1.0)
		var climb_u: float = clampf(u3 / 0.35, 0.0, 1.0)
		var pose_y3: float = lerpf(exit_3d.y - 0.72, exit_3d.y + 0.02, 1.0 - pow(1.0 - climb_u, 2.0))
		var walk_d: float = lerpf(-0.35, 1.35, u3)
		var sway_yaw: float = yaw + sin(u3 * PI * 3.0) * 0.14
		var stalk_pos := Vector3(exit_3d.x, pose_y3, exit_3d.z) + fwd * walk_d
		if vfx_n != null and vfx_n.has_method("set_stalker_reveal_pose"):
			vfx_n.call("set_stalker_reveal_pose", true, stalk_pos, sway_yaw, Vector3.ONE)
		_stalker_fire_accum += dt
		if _stalker_fire_accum >= 0.22:
			_stalker_fire_accum = 0.0
			if vfx_n != null and vfx_n.has_method("spawn_stalker_fire_erupt"):
				vfx_n.call("spawn_stalker_fire_erupt", Vector3(stalk_pos.x, exit_3d.y + 0.08, stalk_pos.z))
	elif t < STALKER_BEAT4_END_SEC:
		_fire_stalker_beat_4_shriek_vanish(exit_w2, exit_3d)
		var u4: float = clampf((t - STALKER_BEAT3_END_SEC) / (STALKER_BEAT4_END_SEC - STALKER_BEAT3_END_SEC), 0.0, 1.0)
		if u4 < 0.78:
			var plunge_y: float = lerpf(exit_3d.y + 0.02, exit_3d.y - 2.25, u4 / 0.78)
			var sc4: float = lerpf(1.0, 0.70, u4 / 0.78)
			if vfx_n != null and vfx_n.has_method("set_stalker_reveal_pose"):
				vfx_n.call("set_stalker_reveal_pose", true, Vector3(exit_3d.x, plunge_y, exit_3d.z) + fwd * lerpf(1.35, 0.15, u4), yaw, Vector3(sc4, sc4, sc4))
		else:
			if vfx_n != null and vfx_n.has_method("set_stalker_reveal_pose"):
				vfx_n.call("set_stalker_reveal_pose", false)
		if not is_equal_approx(Engine.time_scale, 1.0):
			Engine.time_scale = 1.0
	else:
		if vfx_n != null and vfx_n.has_method("set_stalker_reveal_pose"):
			vfx_n.call("set_stalker_reveal_pose", false)
		if not is_equal_approx(Engine.time_scale, 1.0):
			Engine.time_scale = 1.0
		_fire_stalker_beat_5_gideon_coverup(exit_w2)
		if t >= STALKER_BEAT5_END_SEC:
			_stalker_reveal_active = false
			_stalker_reveal_done = true
			return false
	return true


func dispose() -> void:
	reset_stalker_reveal()
	m = null
	_triggered_ids.clear()
	_syncing_act = false
	_title_fly_in_active = false
	_title_fly_in_elapsed = 0.0
	_title_fly_in_raw_t = 0.0
	_title_fly_in_progress = 0.0
	_title_fly_in_snap_pending = false
	_act_elapsed = 0.0
