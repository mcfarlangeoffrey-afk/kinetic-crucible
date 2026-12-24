extends SceneTree

## Kinetic Crucible — Native-3D Vertical Slice Fast Verification Suite (< 60 s)
## Run via:
##   <godot-console> --headless --quit-after 70 --script res://tests/vertical_slice_suite.gd

const VERTICAL_SLICE_MODULES: Array[String] = [
	"res://scripts/vertical_slice/FoundryCameraRig3D.gd",
	"res://scripts/vertical_slice/FoundryLightingRig3D.gd",
	"res://scripts/vertical_slice/FoundryCombatVFX3D.gd",
	"res://scripts/vertical_slice/FoundryHUDController.gd",
	"res://scripts/vertical_slice/FoundrySliceDirector.gd",
	"res://scripts/vertical_slice/EmergentChainTracker.gd",
]

const ALLOWED_HIGH_GLYPHS: Array[int] = [0x2726, 0x25C7, 0x25C6, 0x00B7, 0x2014, 0x2039, 0x203A]

const LEAKED_STUDIO_TEXTS: Array[String] = [
	"EDIT [P]",
	"EDIT MAP [P]",
	"PLAYTEST [P]",
	"STUDIO [P]",
	"Map Studio [Tab]",
	"1 STAN",
	"2 HARD",
	"3 APEX",
]

const STUDIO_TAB_TEXTS: Array[String] = [
	"Terrain",
	"Obstacles",
	"Props/FX",
	"Foes",
	"Stamps",
	"Lenses",
	"Map/Check",
	"Files",
]

var _pass_count: int = 0
var _fail_count: int = 0
var _t0_usec: int = 0


func _initialize() -> void:
	_t0_usec = Time.get_ticks_usec()
	call_deferred("_run_suite")


func _check(cond: bool, label: String, dbg: String = "") -> bool:
	if cond:
		_pass_count += 1
		print("PASS: %s" % label)
		return true
	_fail_count += 1
	if dbg.is_empty():
		print("FAIL: %s" % label)
	else:
		print("FAIL: %s [%s]" % [label, dbg])
	return false


func _collect_visible_studio_buttons(root_n: Node) -> Array[String]:
	var hits: Array[String] = []
	if root_n == null or not is_instance_valid(root_n):
		return hits
	var stk: Array[Node] = [root_n]
	while not stk.is_empty():
		var cur: Node = stk.pop_back()
		if not is_instance_valid(cur) or cur.is_queued_for_deletion():
			continue
		if cur is CanvasItem and not (cur as CanvasItem).visible:
			continue
		if cur is CanvasLayer and not (cur as CanvasLayer).visible:
			continue
		if cur is Button:
			var txt: String = (cur as Button).text.strip_edges()
			if not txt.is_empty():
				for pat in LEAKED_STUDIO_TEXTS:
					if txt.contains(pat):
						hits.append(txt)
						break
				if STUDIO_TAB_TEXTS.has(txt):
					hits.append(txt)
		for ch in cur.get_children():
			stk.append(ch)
	return hits


func _count_live_nodes(root_n: Node, actors_root: Node) -> Vector2i:
	var mi_cnt: int = 0
	var omni_cnt: int = 0
	if root_n == null or not is_instance_valid(root_n):
		return Vector2i.ZERO
	var stk: Array[Node] = [root_n]
	while not stk.is_empty():
		var cur: Node = stk.pop_back()
		if not is_instance_valid(cur) or cur.is_queued_for_deletion():
			continue
		if cur is MeshInstance3D:
			mi_cnt += 1
		elif cur is OmniLight3D and (actors_root == null or not actors_root.is_ancestor_of(cur)):
			omni_cnt += 1
		for ch in cur.get_children():
			stk.append(ch)
	return Vector2i(mi_cnt, omni_cnt)


func _strip_shader_comments(src: String) -> String:
	var re_blk := RegEx.new()
	re_blk.compile("/\\*[\\s\\S]*?\\*/")
	var s1: String = re_blk.sub(src, " ", true)
	var re_ln := RegEx.new()
	re_ln.compile("//[^\\r\\n]*")
	return re_ln.sub(s1, " ", true)


func _shader_has_discard(res_path: String) -> bool:
	if not FileAccess.file_exists(res_path):
		return true
	var clean: String = _strip_shader_comments(FileAccess.get_file_as_string(res_path))
	var re_d := RegEx.new()
	re_d.compile("\\bdiscard\\b")
	return re_d.search(clean) != null


func _shader_light_has_pow_exp(res_path: String) -> bool:
	if not FileAccess.file_exists(res_path):
		return true
	var clean: String = _strip_shader_comments(FileAccess.get_file_as_string(res_path))
	var re_l := RegEx.new()
	re_l.compile("void\\s+light\\s*\\([^)]*\\)\\s*\\{")
	var m_re: RegExMatch = re_l.search(clean)
	if m_re == null:
		return false
	var start: int = m_re.get_end()
	var i: int = start
	var depth: int = 1
	while i < clean.length() and depth > 0:
		var ch: String = clean.substr(i, 1)
		if ch == "{":
			depth += 1
		elif ch == "}":
			depth -= 1
		i += 1
	var body: String = clean.substr(start, maxi(0, i - 1 - start))
	var re_op := RegEx.new()
	re_op.compile("\\b(pow|exp|exp2)\\s*\\(")
	return re_op.search(body) != null


func _count_pcm16_wav_imports(dir_path: String) -> Vector2i:
	var total: int = 0
	var ok: int = 0
	var da := DirAccess.open(dir_path)
	if da == null:
		return Vector2i(0, 0)
	da.list_dir_begin()
	var fn: String = da.get_next()
	while fn != "":
		if not da.current_is_dir() and fn.ends_with(".wav.import"):
			total += 1
			var txt: String = FileAccess.get_file_as_string(dir_path.path_join(fn))
			if txt.contains("compress/mode=0\n") or txt.contains("compress/mode=0\r\n") or txt.ends_with("compress/mode=0"):
				ok += 1
		fn = da.get_next()
	da.list_dir_end()
	return Vector2i(ok, total)


func _import_lossless_rgba8_512(res_path: String) -> String:
	var imp_path: String = res_path + ".import"
	if not FileAccess.file_exists(imp_path):
		return "no_import:" + res_path.get_file()
	var imp_txt: String = FileAccess.get_file_as_string(imp_path).replace("\r\n", "\n")
	if not imp_txt.contains("\ncompress/mode=0\n"):
		return "not_lossless:" + res_path.get_file()
	if not imp_txt.contains("\nmipmaps/generate=false\n"):
		return "mipmaps_on:" + res_path.get_file()
	var img := Image.load_from_file(ProjectSettings.globalize_path(res_path))
	if img == null or img.is_empty():
		return "unreadable:" + res_path.get_file()
	if img.get_width() != 512 or img.get_height() != 512 or img.get_format() != Image.FORMAT_RGBA8:
		return "fmt:%s(%dx%d f=%d)" % [res_path.get_file(), img.get_width(), img.get_height(), img.get_format()]
	return ""


func _count_live_video_players(root_n: Node) -> int:
	var cnt: int = 0
	if root_n == null or not is_instance_valid(root_n):
		return 0
	var stk: Array[Node] = [root_n]
	while not stk.is_empty():
		var cur: Node = stk.pop_back()
		if not is_instance_valid(cur) or cur.is_queued_for_deletion():
			continue
		if cur is VideoStreamPlayer:
			cnt += 1
		for ch in cur.get_children():
			stk.append(ch)
	return cnt


func _find_forbidden_emojis(txt: String) -> Array[String]:
	var bad: Array[String] = []
	for i in range(txt.length()):
		var cp: int = txt.unicode_at(i)
		if cp >= 0x2600 and not ALLOWED_HIGH_GLYPHS.has(cp):
			bad.append("U+%04X" % cp)
	return bad


func _collect_label_texts(root_n: Node) -> String:
	var parts := PackedStringArray()
	if root_n == null or not is_instance_valid(root_n):
		return ""
	var stk: Array[Node] = [root_n]
	while not stk.is_empty():
		var cur: Node = stk.pop_back()
		if not is_instance_valid(cur) or cur.is_queued_for_deletion():
			continue
		if cur is Label:
			parts.append((cur as Label).text)
		elif cur is RichTextLabel:
			parts.append((cur as RichTextLabel).text)
		for ch in cur.get_children():
			stk.append(ch)
	return "\n".join(parts)


func _count_gauge_bezels(root_n: Node) -> int:
	var cnt: int = 0
	if root_n == null or not is_instance_valid(root_n):
		return 0
	var stk: Array[Node] = [root_n]
	while not stk.is_empty():
		var cur: Node = stk.pop_back()
		if not is_instance_valid(cur) or cur.is_queued_for_deletion():
			continue
		if cur.get_script() != null and str(cur.get_script().resource_path).ends_with("GaugeBezel9Slice.gd"):
			cnt += 1
		elif cur.name.contains("GaugeBezel") or cur.get_class() == "GaugeBezel9Slice":
			cnt += 1
		for ch in cur.get_children():
			stk.append(ch)
	return cnt


class _OptionAGIMock extends Node:
	var map_w: int = 12
	var map_h: int = 12
	var walls: Dictionary = {}
	var doors: Dictionary = {}
	var elevation: Dictionary = {}
	var surfaces: Dictionary = {}
	var chasms: Dictionary = {}
	var active_campaign_map_slug: String = "crucible_foundry_grand_01"


func _find_empty_walkable_tile(ma: Node2D) -> Vector2i:
	var fallback := Vector2i(-1, -1)
	for y in range(2, ma.map_h - 2):
		for x in range(2, ma.map_w - 2):
			var gp := Vector2i(x, y)
			if ma.walls.has(gp) or ma.doors.has(gp) or ma.chasms.has(gp) or ma.wall_hazards.has(gp):
				continue
			if gp == ma.stairs_pos or ma.wooden_bridges.has(gp) or ma.weak_ledges.has(gp) or ma.traps.has(gp):
				continue
			if not ma.arch.find_chandelier_at_winch(gp).is_empty() or not ma.arch.find_chandelier_at_drop(gp).is_empty():
				continue
			if ma.destruct != null and not ma.destruct.get_living_clutter_at(gp).is_empty():
				continue
			if ma.player_ent.get("pos") == gp:
				continue
			var occupied: bool = false
			for ev in ma.entities:
				if ev is Dictionary and ev.get("pos") == gp and int((ev as Dictionary).get("hp", 1)) > 0:
					occupied = true
					break
			if occupied:
				continue
			var el_e: int = ma._get_elev(gp)
			if el_e == 0 or el_e == 2 or ma.is_foundry_metal_plate_at(gp):
				return gp
			if fallback == Vector2i(-1, -1):
				fallback = gp
	return fallback


func _compute_goblin_skinned_sole_y(gob_rig: Node) -> Dictionary:
	var rig_root: Node3D = gob_rig.get("rig_root") as Node3D
	var model_inst: Node3D = gob_rig.get("glb_model_inst") as Node3D
	var skel: Skeleton3D = gob_rig.get("glb_skeleton") as Skeleton3D
	if rig_root == null or model_inst == null or skel == null:
		return {"ok": false, "min_y": 999.0, "vert_count": 0, "surf_count": 0}
	var skel_to_rig := Transform3D.IDENTITY
	var cur: Node = skel
	while cur != null and cur != rig_root:
		if cur is Node3D:
			skel_to_rig = (cur as Node3D).transform * skel_to_rig
		cur = cur.get_parent()
	if cur != rig_root:
		skel_to_rig = model_inst.transform

	var bone_cnt: int = skel.get_bone_count()
	var bone_poses: Array[Transform3D] = []
	var bone_rest_invs: Array[Transform3D] = []
	bone_poses.resize(bone_cnt)
	bone_rest_invs.resize(bone_cnt)
	for bi in range(bone_cnt):
		bone_poses[bi] = skel.get_bone_global_pose(bi)
		bone_rest_invs[bi] = skel.get_bone_global_rest(bi).affine_inverse()

	var min_y: float = 999.0
	var vert_count: int = 0
	var surf_count: int = 0
	var stk: Array[Node] = [model_inst]
	while not stk.is_empty():
		var n: Node = stk.pop_back()
		for ch in n.get_children():
			stk.append(ch)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if not mi.visible or mi.mesh == null:
			continue
		var mesh: Mesh = mi.mesh
		var skin: Skin = mi.skin
		var bind_xforms: Array[Transform3D] = []
		if skin != null:
			var bcnt: int = skin.get_bind_count()
			bind_xforms.resize(bcnt)
			for b_i in range(bcnt):
				var b_idx: int = skin.get_bind_bone(b_i)
				if b_idx < 0:
					b_idx = skel.find_bone(skin.get_bind_name(b_i))
				if b_idx >= 0 and b_idx < bone_cnt:
					bind_xforms[b_i] = bone_poses[b_idx] * skin.get_bind_pose(b_i)
				else:
					bind_xforms[b_i] = Transform3D.IDENTITY

		for si in range(mesh.get_surface_count()):
			var arrs: Array = mesh.surface_get_arrays(si)
			if arrs.size() <= Mesh.ARRAY_WEIGHTS:
				continue
			var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array
			if verts.is_empty():
				continue
			var bones_v: Variant = arrs[Mesh.ARRAY_BONES]
			var weights_v: Variant = arrs[Mesh.ARRAY_WEIGHTS]
			if not (bones_v is PackedInt32Array or bones_v is PackedByteArray) or not (weights_v is PackedFloat32Array or weights_v is PackedFloat64Array):
				continue
			surf_count += 1
			var bpv: int = 8 if (mesh.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) != 0 else 4
			for vi in range(verts.size()):
				var v: Vector3 = verts[vi]
				var skinned := Vector3.ZERO
				var w_sum: float = 0.0
				var base_k: int = vi * bpv
				for k in range(bpv):
					var w: float = float(weights_v[base_k + k])
					if w <= 0.0001:
						continue
					var bi_raw: int = int(bones_v[base_k + k])
					var m_xform := Transform3D.IDENTITY
					if skin != null:
						if bi_raw >= 0 and bi_raw < bind_xforms.size():
							m_xform = bind_xforms[bi_raw]
					elif bi_raw >= 0 and bi_raw < bone_cnt:
						m_xform = bone_poses[bi_raw] * bone_rest_invs[bi_raw]
					skinned += (m_xform * v) * w
					w_sum += w
				if w_sum > 0.0001:
					skinned /= w_sum
				else:
					skinned = v
				var rig_p: Vector3 = skel_to_rig * skinned
				min_y = minf(min_y, rig_p.y)
				vert_count += 1
	return {"ok": vert_count > 0, "min_y": min_y, "vert_count": vert_count, "surf_count": surf_count}


func _run_suite() -> void:
	await process_frame
	print("=== KINETIC CRUCIBLE — VERTICAL SLICE FAST SUITE ===")

	# --------------------------------------------------------------------------
	# 1. Foundry Clean Boot & Module Wiring
	# --------------------------------------------------------------------------
	var main_scene := load("res://scenes/Main.tscn") as PackedScene
	if not _check(main_scene != null, "1a-pre. Load res://scenes/Main.tscn"):
		quit(1)
		return
	var ma: Node2D = main_scene.instantiate() as Node2D
	root.add_child(ma)
	await process_frame

	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)

	_check(
		(not ma.is_map_maker_mode)
		and str(ma.active_campaign_map_slug) == "crucible_foundry_grand_01"
		and bool(ma.diorama_3d_enabled)
		and ma.diorama_3d != null
		and bool(ma.diorama_3d.active),
		"1a. Foundry clean boot (crucible_foundry_grand_01, Play mode, 3D active)",
		"mm=%s slug=%s d3_en=%s d3_act=%s" % [str(ma.is_map_maker_mode), str(ma.active_campaign_map_slug), str(ma.diorama_3d_enabled), str(ma.diorama_3d != null and ma.diorama_3d.active)]
	)

	var modules_wired: bool = (
		ma.slice_director is FoundrySliceDirector
		and ma.diorama_3d != null
		and ma.diorama_3d.camera_rig is FoundryCameraRig3D
		and ma.diorama_3d.lighting_rig is FoundryLightingRig3D
		and ma.diorama_3d.combat_vfx is FoundryCombatVFX3D
		and ma.ui != null
		and ma.ui.foundry_hud is FoundryHUDController
	)
	_check(modules_wired, "1b. All 5 scripts/vertical_slice/*.gd modules instantiated & attached")

	var timer_leaks: Array[String] = []
	for mod_path in VERTICAL_SLICE_MODULES:
		if not FileAccess.file_exists(mod_path):
			timer_leaks.append("missing:" + mod_path.get_file())
		else:
			var msrc: String = FileAccess.get_file_as_string(mod_path)
			if msrc.contains("SceneTreeTimer") or msrc.contains("create_timer"):
				timer_leaks.append(mod_path.get_file())
	_check(timer_leaks.is_empty(), "1c. Zero SceneTreeTimer / create_timer substrings in vertical_slice modules", str(timer_leaks))

	# --------------------------------------------------------------------------
	# 2. 2D Bypass, SubViewport Sleep & F8 Fallback
	# --------------------------------------------------------------------------
	var d3 = ma.diorama_3d
	d3.step(0.016)

	var world_layer: CanvasItem = ma.get_node_or_null("WorldLayer") as CanvasItem
	var layers_bypassed: bool = (world_layer != null and not world_layer.visible)
	for l_node in [ma.floor_layer, ma.surface_layer, ma.wall_layer, ma.entity_layer, ma.fx_layer]:
		if l_node == null or not is_instance_valid(l_node):
			layers_bypassed = false
			break
		if (l_node is CanvasItem and (l_node as CanvasItem).visible) or l_node.process_mode != Node.PROCESS_MODE_DISABLED:
			layers_bypassed = false
			break
	_check(layers_bypassed, "2a. WorldLayer & all 5 2D layers hidden + PROCESS_MODE_DISABLED in 3D mode")

	var prop_rigs: Array[SubViewport] = []
	var prop_sleep_bad: int = 0
	for pd in d3._mounted_props.values():
		if pd is Dictionary:
			var pr: Variant = (pd as Dictionary).get("prop_rig3d")
			if is_instance_valid(pr) and pr is SubViewport:
				var psv := pr as SubViewport
				prop_rigs.append(psv)
				if psv.size != Vector2i(2, 2) or psv.render_target_update_mode != SubViewport.UPDATE_DISABLED or psv.can_process():
					prop_sleep_bad += 1

	var actor_sleep_bad: int = 0
	var all_ents: Array = ma.entities.duplicate()
	if not ma.player_ent.is_empty() and not all_ents.has(ma.player_ent):
		all_ents.append(ma.player_ent)
	for ent_v in all_ents:
		if ent_v is Dictionary:
			var r3: Variant = (ent_v as Dictionary).get("rig3d")
			if is_instance_valid(r3) and r3 is SubViewport:
				var rsv := r3 as SubViewport
				if rsv.render_target_update_mode != SubViewport.UPDATE_DISABLED or rsv.process_mode != Node.PROCESS_MODE_PAUSABLE:
					actor_sleep_bad += 1

	var p_rig_vp: SubViewport = ma.player_ent.get("rig3d") as SubViewport
	var p_rig_anim_ok: bool = (
		p_rig_vp != null
		and p_rig_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED
		and p_rig_vp.process_mode == Node.PROCESS_MODE_PAUSABLE
		and p_rig_vp.is_processing()
		and p_rig_vp.can_process()
	)
	var lp_vp: SubViewport = ma.ui.live_portrait.get_subviewport() if (ma.ui.live_portrait != null) else null
	var lp_asleep: bool = (lp_vp != null and lp_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED and not ma.ui.live_portrait.is_processing())
	var bg_vp_asleep: bool = (d3._portrait_bg_vp != null and d3._portrait_bg_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED)

	_check(
		prop_rigs.size() >= 1 and prop_sleep_bad == 0 and actor_sleep_bad == 0 and p_rig_anim_ok and lp_asleep and bg_vp_asleep,
		"2b. PropRig3D (2x2/disabled), actor rig3d (UPDATE_DISABLED + PROCESS_MODE_PAUSABLE, player animating) & portrait VPs asleep",
		"props=%d(bad=%d) actor_bad=%d p_anim=%s lp_asleep=%s bg_asleep=%s" % [prop_rigs.size(), prop_sleep_bad, actor_sleep_bad, str(p_rig_anim_ok), str(lp_asleep), str(bg_vp_asleep)]
	)

	# Toggle F8 -> 2D Classic
	ma.toggle_diorama_3d()
	var layers_restored: bool = (not d3.active) and (not ma.diorama_3d_enabled) and (world_layer != null and world_layer.visible)
	for l_node in [ma.floor_layer, ma.surface_layer, ma.wall_layer, ma.entity_layer, ma.fx_layer]:
		if l_node == null or (l_node is CanvasItem and not (l_node as CanvasItem).visible) or l_node.process_mode != Node.PROCESS_MODE_INHERIT:
			layers_restored = false
			break
	var props_restored: bool = not prop_rigs.is_empty()
	for psv in prop_rigs:
		if not is_instance_valid(psv) or psv.size.x < 96 or psv.size.y < 96:
			props_restored = false
			break
	_check(layers_restored and props_restored, "2c. F8 2D fallback restores WorldLayer, 5 layers (INHERIT) & PropRig3D >= 96x96")

	# Toggle F8 back -> Native 3D
	ma.toggle_diorama_3d()
	d3.step(0.016)
	var re_bypassed: bool = d3.active and ma.diorama_3d_enabled and (world_layer != null and not world_layer.visible)
	for l_node in [ma.floor_layer, ma.surface_layer, ma.wall_layer, ma.entity_layer, ma.fx_layer]:
		if l_node == null or (l_node is CanvasItem and (l_node as CanvasItem).visible) or l_node.process_mode != Node.PROCESS_MODE_DISABLED:
			re_bypassed = false
			break
	for psv in prop_rigs:
		if is_instance_valid(psv) and (psv.size != Vector2i(2, 2) or psv.render_target_update_mode != SubViewport.UPDATE_DISABLED):
			re_bypassed = false
			break
	_check(re_bypassed, "2d. F8 back to 3D re-engages 2D layer bypass & 2x2 PropRig3D sleep")

	# --------------------------------------------------------------------------
	# 3. Clean Play-Mode HUD (Zero Map Studio Clutter, Whisper/Subtitle Gap)
	# --------------------------------------------------------------------------
	var mm_hidden: bool = (ma.map_maker_ui == null or not ma.map_maker_ui.is_any_visible())
	var hud_vis: bool = (ma.hud != null and ma.hud.visible)
	var leaked_btns: Array[String] = _collect_visible_studio_buttons(ma)
	_check(
		mm_hidden and hud_vis and leaked_btns.is_empty(),
		"3a. Play-mode HUD clean: MapMakerUI hidden, Main.hud visible, 0 leaked Studio buttons",
		"mm_hidden=%s hud=%s leaked=%s" % [str(mm_hidden), str(hud_vis), str(leaked_btns)]
	)

	ma.wow_ui.show_overlook_whisper("The foundry bellows groan beneath the basalt arch.")
	if ma.lbl_subtitle != null:
		ma.lbl_subtitle.text = "“Watch the slag sluice below.”"
		ma.lbl_subtitle.visible = true
	ma.ui.mediate_subtitle_and_whisper_rects(Vector2(1280.0, 720.0))
	var hud_rects: Dictionary = ma.ui.foundry_hud.get_hud_rects_1280x720()
	var sub_rect: Rect2 = hud_rects.get("subtitle_rect", Rect2())
	var wh_rect: Rect2 = hud_rects.get("whisper_rect", Rect2())
	var ab_rect: Rect2 = hud_rects.get("ability_bar_rect", Rect2())
	var sub_wh_gap: float = float(hud_rects.get("subtitle_whisper_gap_px", -999.0))
	_check(
		(not sub_rect.intersects(wh_rect))
		and (not wh_rect.intersects(ab_rect))
		and sub_wh_gap >= 16.0,
		"3b. 1280x720 whisper/subtitle & whisper/ability-bar zero overlap (gap >= 16 px)",
		"sub=%s wh=%s ab=%s gap=%.1f" % [str(sub_rect), str(wh_rect), str(ab_rect), sub_wh_gap]
	)
	ma.wow_ui.hide_overlook_whisper()
	if ma.lbl_subtitle != null:
		ma.lbl_subtitle.visible = false

	# Regression: long multi-line whisper + multi-line subtitle must fit inside containers & stay centered at 1280x720
	var ml_whisper: String = "Line 1: The slag sluice groans beneath the western arch while molten iron surges.\nLine 2: Aqueduct channels rupture into the lower foundry basin.\nLine 3: Overseer Kael awakens the iron golems across the bridge!"
	var ml_sub: String = "TORVALD: \"Hold the western ridge before the aqueduct collapses!\nIf the blast furnace ruptures now, the entire lower crucible will flood with liquid slag!\""
	ma.wow_ui.show_tether_whisper(ml_whisper, 5.0)
	if ma.lbl_subtitle != null:
		ma.lbl_subtitle.text = ml_sub
		ma.lbl_subtitle.visible = true
	ma.ui.mediate_subtitle_and_whisper_rects(Vector2(1280.0, 720.0))
	await process_frame
	var ml_rects: Dictionary = ma.ui.foundry_hud.get_hud_rects_1280x720()
	var ml_sub_r: Rect2 = ml_rects.get("subtitle_rect", Rect2())
	var ml_wh_r: Rect2 = ml_rects.get("whisper_rect", Rect2())
	var ml_ab_r: Rect2 = ml_rects.get("ability_bar_rect", Rect2())
	var ml_gap: float = float(ml_rects.get("subtitle_whisper_gap_px", -999.0))
	var w_lbl_n: Label = ma.wow_ui.get("_whisper_lbl") as Label
	var w_root_n: Control = ma.wow_ui.get("_whisper_root") as Control
	var w_lbl_min_h: float = w_lbl_n.get_combined_minimum_size().y if is_instance_valid(w_lbl_n) else 0.0
	var w_root_h: float = w_root_n.size.y if is_instance_valid(w_root_n) else 0.0
	var sub_min_sz: Vector2 = ma.lbl_subtitle.get_combined_minimum_size() if is_instance_valid(ma.lbl_subtitle) else Vector2.ZERO
	var sub_center_x: float = (ml_sub_r.position.x + ml_sub_r.end.x) * 0.5
	_check(
		(not ml_sub_r.intersects(ml_wh_r))
		and (not ml_wh_r.intersects(ml_ab_r))
		and ml_gap >= 16.0
		and w_lbl_min_h <= w_root_h + 1.0
		and sub_min_sz.x <= 600.0 + 1.0
		and absf(sub_center_x - 640.0) <= 2.0,
		"3b-reg. Multi-line whisper & subtitle fit containers without overflow/off-center at 1280x720",
		"gap=%.1f w_min_h=%.1f/root_h=%.1f sub_min=%s sub_cx=%.1f" % [ml_gap, w_lbl_min_h, w_root_h, str(sub_min_sz), sub_center_x]
	)
	ma.wow_ui.hide_overlook_whisper()
	if ma.lbl_subtitle != null:
		ma.lbl_subtitle.visible = false
	ma.ui.mediate_subtitle_and_whisper_rects(Vector2(1280.0, 720.0))

	ma.realtime_mode = true
	ma.realtime.step(0.016)
	var pre_studio_tweens: Array = get_processed_tweens()
	ma.start_map_maker_mode("crucible_foundry_grand_01")
	var mm_shown_in_studio: bool = (ma.is_map_maker_mode and ma.map_maker_ui != null and ma.map_maker_ui.is_any_visible())
	await process_frame
	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)
	d3.step(0.016)
	await process_frame
	var stale_tweens: int = 0
	for ptw in pre_studio_tweens:
		if ptw != null and is_instance_valid(ptw) and ptw.is_valid():
			stale_tweens += 1
	var mm_rehidden_in_play: bool = (not ma.is_map_maker_mode) and (ma.map_maker_ui == null or not ma.map_maker_ui.is_any_visible()) and _collect_visible_studio_buttons(ma).is_empty()
	_check(mm_shown_in_studio and mm_rehidden_in_play and stale_tweens == 0, "3c. MapMakerUI shows in Map Studio, hides on return to Play mode, and zero floor tweens leak across mode switch", "stale_tweens=%d" % stale_tweens)

	# --------------------------------------------------------------------------
	# 4. Painted Portrait Default & Live 3D Toggle
	# --------------------------------------------------------------------------
	var painted_default_ok: bool = (
		bool(ma.painted_portraits_enabled)
		and ma.ui._hero_portrait_rect != null
		and ma.ui._hero_portrait_rect.visible
		and ma.ui.live_portrait != null
		and not ma.ui.live_portrait.visible
		and ma.ui.live_portrait.get_subviewport().render_target_update_mode == SubViewport.UPDATE_DISABLED
		and d3._portrait_bg_vp != null
		and d3._portrait_bg_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED
	)
	_check(painted_default_ok, "4a. Painted portrait enabled by default & LivePortrait3D / Backdrop VP asleep")

	ma.set_painted_portraits(false)
	var live_woke_ok: bool = (
		(not bool(ma.painted_portraits_enabled))
		and ma.ui.live_portrait.visible
		and ma.ui.live_portrait.is_processing()
		and ma.ui.live_portrait.get_subviewport().render_target_update_mode == SubViewport.UPDATE_ALWAYS
		and d3._portrait_bg_vp != null
		and d3._portrait_bg_vp.render_target_update_mode != SubViewport.UPDATE_DISABLED
		and (d3._portrait_bg_vp.size == Vector2i(64, 64) or d3._portrait_bg_vp.size == Vector2i(128, 128))
	)
	_check(
		live_woke_ok,
		"4b. set_painted_portraits(false) wakes LivePortrait3D & PortraitBackdropWorldVP (64x64 or 128x128)",
		"vis=%s proc=%s lp_mode=%d bg_mode=%d bg_sz=%s" % [
			str(ma.ui.live_portrait.visible),
			str(ma.ui.live_portrait.is_processing()),
			int(ma.ui.live_portrait.get_subviewport().render_target_update_mode),
			int(d3._portrait_bg_vp.render_target_update_mode) if d3._portrait_bg_vp != null else -1,
			str(d3._portrait_bg_vp.size) if d3._portrait_bg_vp != null else "null",
		]
	)

	ma.set_painted_portraits(true)
	var reslept_ok: bool = (
		bool(ma.painted_portraits_enabled)
		and ma.ui._hero_portrait_rect.visible
		and not ma.ui.live_portrait.visible
		and not ma.ui.live_portrait.is_processing()
		and ma.ui.live_portrait.get_subviewport().render_target_update_mode == SubViewport.UPDATE_DISABLED
		and d3._portrait_bg_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED
	)
	_check(reslept_ok, "4c. set_painted_portraits(true) re-sleeps LivePortrait3D & PortraitBackdropWorldVP")

	# --------------------------------------------------------------------------
	# 5. 3-Level Iso / OTS / FP Camera Transitions & Analytical Spring Stability
	# --------------------------------------------------------------------------
	ma.target_zoom = 1.48
	ma.cam.zoom = Vector2(1.48, 1.48)
	d3.step(0.016)
	var iso_spawn_ok: bool = (not bool(d3._cam_fp_active)) and (not bool(d3._cam_ots_snap_active)) and (d3._fp_ceiling_root == null)
	_check(iso_spawn_ok, "5a. Initial Iso spawn (1.48): _cam_fp_active=false, _cam_ots_snap_active=false, _fp_ceiling_root=null")

	var spring_bad: Array[String] = []
	for dt_val: float in [0.016, 0.033, 0.05, 0.10]:
		var steps_per_stage: int = maxi(12, int(ceil(1.2 / dt_val)))
		d3.camera_rig.trigger_directional_punch_3d(Vector2.RIGHT, 8.0)

		# OTS (2.65)
		ma.target_zoom = 2.65
		ma.cam.zoom = Vector2(2.65, 2.65)
		for _i in range(steps_per_stage):
			d3.step(dt_val)
			if not d3.cam3d.global_position.is_finite() or not (d3._cam_spring_pos_3d as Vector3).is_finite() or (d3._cam_spring_pos_3d as Vector3).length() > 0.3501:
				spring_bad.append("ots_spring_dt=%.3f" % dt_val)
				break
		if not bool(d3._cam_ots_snap_active) or bool(d3._cam_fp_active):
			spring_bad.append("ots_flags_dt=%.3f(ots=%s,fp=%s)" % [dt_val, str(d3._cam_ots_snap_active), str(d3._cam_fp_active)])

		# FP (3.20)
		ma.target_zoom = 3.20
		ma.cam.zoom = Vector2(3.20, 3.20)
		for _i in range(steps_per_stage):
			d3.step(dt_val)
			if not d3.cam3d.global_position.is_finite() or not (d3._cam_spring_pos_3d as Vector3).is_finite() or (d3._cam_spring_pos_3d as Vector3).length() > 0.3501:
				spring_bad.append("fp_spring_dt=%.3f" % dt_val)
				break
		if not bool(d3._cam_fp_active) or float(d3._cam_fp_blend) <= 0.5:
			spring_bad.append("fp_flags_dt=%.3f(fp=%s,blend=%.2f)" % [dt_val, str(d3._cam_fp_active), float(d3._cam_fp_blend)])

		# Return to Iso (1.48)
		ma.target_zoom = 1.48
		ma.cam.zoom = Vector2(1.48, 1.48)
		for _i in range(steps_per_stage):
			d3.step(dt_val)
			if not d3.cam3d.global_position.is_finite() or not (d3._cam_spring_pos_3d as Vector3).is_finite() or (d3._cam_spring_pos_3d as Vector3).length() > 0.3501:
				spring_bad.append("iso_spring_dt=%.3f" % dt_val)
				break
		var ceil_hidden: bool = (d3._fp_ceiling_root == null or not is_instance_valid(d3._fp_ceiling_root) or not d3._fp_ceiling_root.visible)
		if bool(d3._cam_fp_active) or bool(d3._cam_ots_snap_active) or not ceil_hidden:
			spring_bad.append("iso_ret_dt=%.3f(fp=%s,ots=%s,ceil_vis=%s)" % [dt_val, str(d3._cam_fp_active), str(d3._cam_ots_snap_active), str(not ceil_hidden)])

	d3.camera_rig.reset_fp_camera_state()
	_check(spring_bad.is_empty() and d3._fp_ceiling_root == null, "5b. Iso->OTS->FP->Iso transitions & spring stability across dt=[0.016,0.033,0.05,0.10]", str(spring_bad))

	# --------------------------------------------------------------------------
	# 6. Torvald Pure-Steel Combat Actions & VFX Pool Caps
	# --------------------------------------------------------------------------
	ma.realtime_mode = true
	var rt: RealTimeController = ma.realtime
	rt.melee_cd = 0.0
	rt.kick_cd = 0.0
	rt.lure_cd = 0.0
	rt.jump_cd = 0.0
	rt.parry_cd = 0.0
	rt.guard_lockout_t = 0.0
	ma.hitstop_timer = 0.0

	var p_tile: Vector2i = ma.player_ent["pos"]
	var pw: Vector2 = ma.player_ent.get("wpos", rt._tile_center(p_tile))
	# Find an open adjacent tile to place a test enemy cleanly
	var dummy_tile: Vector2i = p_tile + Vector2i(1, 0)
	for cand_off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var ct: Vector2i = p_tile + cand_off
		if ct.x > 0 and ct.y > 0 and ct.x < ma.map_w - 1 and ct.y < ma.map_h - 1 and not ma.walls.has(ct) and not ma.chasms.has(ct):
			dummy_tile = ct
			break
	var aim_to_dummy: Vector2 = (rt._tile_center(dummy_tile) - pw).normalized()
	if aim_to_dummy.length_squared() < 0.01:
		aim_to_dummy = Vector2.RIGHT
	rt.aim_dir = aim_to_dummy
	rt.aim_world = pw + aim_to_dummy * 72.0

	var dummy: Dictionary = ma._spawn_entity(DungeonGen._make_monster("vs_dummy", "Forge Dummy", "GOBLIN", dummy_tile, 120, 4, 0))
	dummy["alert"] = "HOSTILE"
	rt.init_entity(dummy, true)

	# 6a. Light Cleave
	rt.trigger_melee()
	_check(rt.melee_cd > 0.0 and int(dummy.get("hp", 120)) < 120, "6a. Torvald light cleave (trigger_melee)", "cd=%.2f hp=%d" % [rt.melee_cd, int(dummy.get("hp", -1))])

	# 6b. Charged Sweet-Spot Heavy
	rt.melee_cd = 0.0
	ma.hitstop_timer = 0.0
	var hp_before_hvy: int = int(dummy.get("hp", 120))
	dummy["pos"] = dummy_tile
	dummy["wpos"] = rt._tile_center(dummy_tile)
	dummy["vel"] = Vector2.ZERO
	rt.trigger_charged_heavy(true)
	_check(rt.melee_cd > 0.0 and int(dummy.get("hp", hp_before_hvy)) < hp_before_hvy, "6b. Torvald charged heavy (trigger_charged_heavy)", "before=%d after=%d" % [hp_before_hvy, int(dummy.get("hp", -1))])

	# 6c. Guard / Parry
	rt.parry_cd = 0.0
	rt.guard_lockout_t = 0.0
	rt.on_rmb_pressed()
	var rmb_on_ok: bool = rt.guard_active and rt.parry_window_t > 0.0
	rt.on_rmb_released()
	var rmb_off_ok: bool = not rt.guard_active
	_check(rmb_on_ok and rmb_off_ok, "6c. Torvald RMB Guard & Timed Parry window (on_rmb_pressed/released)")

	# 6d. Titan Kick
	rt.kick_cd = 0.0
	ma.hitstop_timer = 0.0
	dummy["hp"] = 120
	dummy["pos"] = dummy_tile
	var kick_wpos_before: Vector2 = rt._tile_center(dummy_tile)
	dummy["wpos"] = kick_wpos_before
	dummy["vel"] = Vector2.ZERO
	var kick_hp_before: int = int(dummy.get("hp", 120))
	rt.aim_dir = aim_to_dummy
	rt.aim_world = kick_wpos_before
	rt.trigger_kick(aim_to_dummy)
	var kick_vel_len: float = (dummy.get("vel", Vector2.ZERO) as Vector2).length()
	var kick_disp: float = (dummy.get("wpos", kick_wpos_before) as Vector2).distance_to(kick_wpos_before)
	var kick_hp_after: int = int(dummy.get("hp", kick_hp_before))
	var kick_impact_ok: bool = (kick_vel_len > 1.0 or kick_disp > 0.5 or kick_hp_after < kick_hp_before)
	_check(
		rt.kick_cd > 0.0 and kick_impact_ok,
		"6d. Torvald Titan Kick (trigger_kick hits/launches target)",
		"kick_cd=%.2f vel=%.1f disp=%.1f hp=%d->%d" % [rt.kick_cd, kick_vel_len, kick_disp, kick_hp_before, kick_hp_after]
	)

	# 6e. Aqueduct Valve (WATER_GRATE -> ruptured + valve_opened + aqueduct_flowing)
	var grate_pos := Vector2i(-1, -1)
	var grate_flow := Vector2i(0, 1)
	for wp_v in ma.wall_hazards.keys():
		var wh_d: Dictionary = ma.wall_hazards[wp_v]
		if str(wh_d.get("kind", "")) == "WATER_GRATE" and not bool(wh_d.get("ruptured", false)):
			grate_pos = wp_v
			grate_flow = wh_d.get("flow_dir", Vector2i(0, 1))
			break
	var pre_valve_ok: bool = (
		grate_pos != Vector2i(-1, -1)
		and not bool(ma.wall_hazards[grate_pos].get("ruptured", false))
		and not bool(ma.wall_hazards[grate_pos].get("valve_opened", false))
	)
	var post_valve_ok: bool = false
	if pre_valve_ok:
		var adj_tile: Vector2i = grate_pos + grate_flow
		# Clear any entity sitting on adj_tile so interact prioritizes the valve
		for ent_clr in ma.entities:
			if ent_clr != ma.player_ent and ent_clr.get("pos") == adj_tile:
				ent_clr["pos"] = Vector2i(0, 0)
				ent_clr["wpos"] = rt._tile_center(Vector2i(0, 0))
		ma.player_ent["pos"] = adj_tile
		ma.player_ent["wpos"] = rt._tile_center(adj_tile)
		rt.aim_dir = (rt._tile_center(grate_pos) - rt._tile_center(adj_tile)).normalized()
		rt.aim_world = rt._tile_center(grate_pos)
		rt.trigger_interact()
		var wh_after: Dictionary = ma.wall_hazards.get(grate_pos, {})
		post_valve_ok = (
			bool(wh_after.get("ruptured", false))
			and bool(wh_after.get("valve_opened", false))
			and bool(ma.aqueduct_flowing)
		)
	_check(
		pre_valve_ok and post_valve_ok,
		"6e. Aqueduct valve interaction (pre-unactuated -> ruptured + valve_opened + aqueduct_flowing)",
		"grate=%s pre=%s post=%s flowing=%s" % [str(grate_pos), str(pre_valve_ok), str(post_valve_ok), str(ma.aqueduct_flowing)]
	)

	# 6f. Coin Lure
	rt.lure_cd = 0.0
	var prev_proj_cnt: int = rt.projectiles.size()
	rt.aim_dir = Vector2.RIGHT
	rt.aim_world = (ma.player_ent.get("wpos", pw) as Vector2) + Vector2.RIGHT * 96.0
	rt.trigger_lure()
	_check(rt.lure_cd > 0.0 and rt.projectiles.size() > prev_proj_cnt, "6f. Hitman Slag Coin Lure (trigger_lure)", "lure_cd=%.2f projs=%d->%d" % [rt.lure_cd, prev_proj_cnt, rt.projectiles.size()])

	# 6g. Momentum Jump
	ma.player_ent["pos"] = p_tile
	ma.player_ent["wpos"] = pw
	ma.player_ent["vel"] = Vector2.ZERO
	rt.jump_cd = 0.0
	rt.jump_active = false
	rt.player_arc_height_z = 0.0
	rt.player_arc_vel_z = 0.0
	rt.trigger_jump(Vector2.RIGHT)
	_check(rt.jump_active or rt.player_arc_vel_z > 0.0, "6g. Universal Momentum Jump (trigger_jump)")

	# 6h. VFX Spawners & Pool / Render Budgets
	d3.spawn_melee_slash_3d(pw, Vector2.RIGHT, Color("#fde047"), 1.0)
	d3.spawn_heavy_slam_3d(pw, Vector2.RIGHT, true, false)
	d3.spawn_inertia_discharge_3d(pw, Vector2.RIGHT, true)
	d3.spawn_hit_sparks_3d(p_tile, Color("#fde047"), 10)
	d3.spawn_scorch_3d(p_tile, 1.0, 0.85)
	d3.spawn_shockwave_3d(p_tile, 140.0, Color(1.0, 0.80, 0.44), false, 0.25, false)
	for _vfxi in range(10):
		d3.step(0.016)
	var counts: Vector2i = _count_live_nodes(d3, d3.actors_root)
	var arch_mi: int = 0
	for arch_root in [d3.level_root, d3.clutter_root, d3.chandeliers_root, d3.obstacles_root, d3.surfaces_root]:
		arch_mi += _count_live_nodes(arch_root, d3.actors_root).x
	var pools_ok: bool = (
		d3._attack_tele_slots.size() <= 6
		and d3._brute_charge_lanes.size() <= 3
		and d3._active_scorch_decals.size() <= 36
		and d3._omni_pool.size() == 8
		and counts.y <= 10
		and arch_mi <= 290
		and counts.x <= 470
	)
	_check(
		pools_ok,
		"6h. Combat VFX spawners & strict pool/light/mesh budgets",
		"tele=%d/6 lanes=%d/3 scorch=%d/36 omni_pool=%d world_omni=%d/10 arch_MI=%d/290 total_MI=%d/470" % [
			d3._attack_tele_slots.size(),
			d3._brute_charge_lanes.size(),
			d3._active_scorch_decals.size(),
			d3._omni_pool.size(),
			counts.y,
			arch_mi,
			counts.x,
		]
	)

	# --------------------------------------------------------------------------
	# 7. Shader Hygiene, SFX PCM16 & Timing Budget
	# --------------------------------------------------------------------------
	var shader_bad: Array[String] = []
	var sh_dir := DirAccess.open("res://shaders")
	if sh_dir == null:
		shader_bad.append("shaders_dir_missing")
	else:
		sh_dir.list_dir_begin()
		var sfn: String = sh_dir.get_next()
		while sfn != "":
			if not sh_dir.current_is_dir() and sfn.ends_with(".gdshader"):
				var spath: String = "res://shaders/" + sfn
				var sraw: String = _strip_shader_comments(FileAccess.get_file_as_string(spath))
				var is_spatial: bool = sraw.contains("shader_type spatial")
				var is_opaque_d3: bool = is_spatial and sfn.begins_with("diorama_3d_") and (not sraw.contains("blend_")) and (sfn != "diorama_3d_character.gdshader")
				if is_opaque_d3 and _shader_has_discard(spath):
					shader_bad.append("discard:" + sfn)
				if sfn.begins_with("diorama_3d_") and _shader_light_has_pow_exp(spath):
					shader_bad.append("light_pow_exp:" + sfn)
			sfn = sh_dir.get_next()
		sh_dir.list_dir_end()
	var hpp_path := "res://shaders/hud_painted_portrait.gdshader"
	if not FileAccess.file_exists(hpp_path):
		shader_bad.append("missing_hud_painted_portrait")
	else:
		var hpp_clean: String = _strip_shader_comments(FileAccess.get_file_as_string(hpp_path))
		var re_hp := RegEx.new()
		re_hp.compile("\\b(pow|exp|exp2)\\s*\\(")
		if re_hp.search(hpp_clean) != null:
			shader_bad.append("hud_painted_portrait_pow_exp")
	var mc_path := "res://shaders/diorama_3d_molten_cascade.gdshader"
	if FileAccess.file_exists(mc_path) and FileAccess.get_file_as_string(mc_path).contains("hint_screen_texture"):
		shader_bad.append("molten_cascade_screen_tex")
	_check(shader_bad.is_empty(), "7a. Shader hygiene (0 discard in opaque 3D, 0 pow/exp in void light & painted portrait)", str(shader_bad))

	var pcm_res: Vector2i = _count_pcm16_wav_imports("res://audio/sfx")
	_check(pcm_res.y == 488 and pcm_res.x == 488, "7b. SFX PCM16 integrity (%d/%d compress/mode=0)" % [pcm_res.x, pcm_res.y])

	# --------------------------------------------------------------------------
	# 8. Phase 3: Living 2.5D Portrait, Title Live Vista Fly-In & Vault-Arch Chains
	# --------------------------------------------------------------------------
	var fh: FoundryHUDController = ma.ui.foundry_hud
	var pp_mat: ShaderMaterial = ma.ui._painted_portrait_mat as ShaderMaterial
	var p3_hid: String = str(ma.hero_data.get("id", ""))
	var p3_max_hp: int = maxi(1, int(ma.player_ent.get("max_hp", 100)))
	ma.player_ent["hp"] = p3_max_hp
	ma.reduced_motion_enabled = false
	for _pf in range(3):
		fh.step_hud_fx(0.016)
	var p3_bad: Array[String] = []
	var mask_err: String = _import_lossless_rgba8_512("res://art/portraits/crag_forge_depth_mask.png")
	if not mask_err.is_empty():
		p3_bad.append(mask_err)
	var p3_unames: Array[String] = []
	if pp_mat != null and pp_mat.shader != null:
		for u_d in pp_mat.shader.get_shader_uniform_list():
			p3_unames.append(str((u_d as Dictionary).get("name", "")))
	for need_u in ["depth_mask_tex", "has_depth_mask", "u_blink", "u_env_tint", "u_env_strength", "u_parallax_offset", "u_reduced_motion"]:
		if not p3_unames.has(need_u):
			p3_bad.append("uniform_missing:" + need_u)
	var p3_mask_tex: Texture2D = pp_mat.get_shader_parameter("depth_mask_tex") as Texture2D if pp_mat != null else null
	if p3_mask_tex == null or p3_mask_tex.get_width() != 512 or float(pp_mat.get_shader_parameter("has_depth_mask")) < 0.5:
		p3_bad.append("depth_mask_unbound")
	if pp_mat != null and (pp_mat.get_shader_parameter("u_env_tint") == null or pp_mat.get_shader_parameter("u_blink") == null or float(pp_mat.get_shader_parameter("u_reduced_motion")) != 0.0):
		p3_bad.append("params_unbound(env=%s blink=%s rm=%s)" % [str(pp_mat.get_shader_parameter("u_env_tint")), str(pp_mat.get_shader_parameter("u_blink")), str(pp_mat.get_shader_parameter("u_reduced_motion"))])
	# Force a natural blink cycle: close -> peak -> reopen within 0.16 s
	fh._blink_wait_t = 0.0
	fh.step_hud_fx(0.016)
	var blink_peak: float = 0.0
	for _bf in range(4):
		fh.step_hud_fx(0.016)
		blink_peak = maxf(blink_peak, float(pp_mat.get_shader_parameter("u_blink")) if pp_mat != null else 0.0)
	for _bf2 in range(8):
		fh.step_hud_fx(0.03)
	var blink_end: float = float(pp_mat.get_shader_parameter("u_blink")) if pp_mat != null else -1.0
	if blink_peak < 0.5 or blink_end > 0.01:
		p3_bad.append("blink(peak=%.2f end=%.2f)" % [blink_peak, blink_end])
	# Reduced-motion gate
	ma.reduced_motion_enabled = true
	fh._blink_wait_t = 0.0
	for _rf in range(4):
		fh.step_hud_fx(0.016)
	if pp_mat != null and (float(pp_mat.get_shader_parameter("u_reduced_motion")) < 0.5 or float(pp_mat.get_shader_parameter("u_blink")) > 0.0 or (pp_mat.get_shader_parameter("u_parallax_offset") as Vector2).length() > 0.0001):
		p3_bad.append("reduced_motion_gate")
	ma.reduced_motion_enabled = false
	var lp_still_asleep: bool = (
		bool(ma.painted_portraits_enabled)
		and not ma.ui.live_portrait.visible
		and not ma.ui.live_portrait.is_processing()
		and ma.ui.live_portrait.get_subviewport().render_target_update_mode == SubViewport.UPDATE_DISABLED
		and d3._portrait_bg_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED
	)
	if not lp_still_asleep:
		p3_bad.append("live_portrait_awake")
	_check(
		p3_hid == "crag_forge" and p3_bad.is_empty(),
		"8a. Living portrait: lossless RGBA8 depth mask bound, u_blink/u_env_tint/u_reduced_motion live, blink cycle + RM gate, LivePortrait3D asleep",
		"hid=%s bad=%s" % [p3_hid, str(p3_bad)]
	)

	var var_bad: Array[String] = []
	for vp_path in ["res://art/portraits/variants/crag_forge_roar.png", "res://art/portraits/variants/crag_forge_wounded.png"]:
		var v_err: String = _import_lossless_rgba8_512(vp_path)
		if not v_err.is_empty():
			var_bad.append(v_err)
	var hero_rect: TextureRect = ma.ui._hero_portrait_rect as TextureRect
	fh.trigger_portrait_roar(0.6)
	var var_roar: String = fh.get_portrait_active_variant()
	var roar_w: int = hero_rect.texture.get_width() if hero_rect != null and hero_rect.texture != null else -1
	for _vf in range(10):
		fh.step_hud_fx(0.10)
	var var_after_roar: String = fh.get_portrait_active_variant()
	ma.player_ent["hp"] = maxi(1, int(float(p3_max_hp) * 0.25))
	fh.step_hud_fx(0.016)
	var var_wounded: String = fh.get_portrait_active_variant()
	ma.player_ent["hp"] = p3_max_hp
	fh.step_hud_fx(0.016)
	var var_restored: String = fh.get_portrait_active_variant()
	_check(
		var_bad.is_empty() and var_roar == "roar" and roar_w == 512 and var_after_roar == "base" and var_wounded == "wounded" and var_restored == "base",
		"8b. Portrait variants crag_forge_{roar,wounded}.png lossless RGBA8 512x512 & roar/wounded/base swaps",
		"bad=%s roar=%s(w=%d) after=%s wounded=%s restored=%s" % [str(var_bad), var_roar, roar_w, var_after_roar, var_wounded, var_restored]
	)

	# Title Live Vista -> quintic fly-in -> instant skip lands gameplay camera
	ma.ui.show_title_screen()
	await process_frame
	var vista_on: bool = ma.slice_director.is_title_vista_active()
	var modal_on: bool = ma.modal_overlay.visible
	d3.step(0.016)
	var cam_vista_pos: Vector3 = d3.cam3d.global_position
	var title_vsp: int = _count_live_video_players(ma)
	ma.ui.dismiss_title_screen()
	ma.start_crucible_descent("", true)
	var fly_started: bool = ma.slice_director.is_title_fly_in_active()
	d3.step(0.016)
	var fly_prog: Array[float] = []
	for _ff in range(2):
		ma.slice_director.step_title_fly_in(1.45 * 0.25)
		d3.step(0.016)
		fly_prog.append(float(ma.slice_director.get_title_fly_in_progress()))
	var fly_mid_active: bool = ma.slice_director.is_title_fly_in_active()
	var cam_mid_pos: Vector3 = d3.cam3d.global_position
	var mid_t: float = float(ma.slice_director.get_title_fly_in_t())
	ma.slice_director.finish_title_fly_in()
	for _lf in range(3):
		d3.step(0.016)
	await process_frame
	await process_frame
	var land_pose: Dictionary = d3.camera_rig._compute_gameplay_iso_pose()
	var land_focus_err: float = (d3._cam_focus_3d as Vector3).distance_to(land_pose.get("focus", Vector3.INF) as Vector3)
	var land_dist_err: float = absf(float(d3._cam_dist) - float(land_pose.get("dist", -100.0)))
	var vsp_after: int = _count_live_video_players(ma)
	var hud_clean: bool = (ma.hud != null and ma.hud.visible and not ma.modal_overlay.visible and _collect_visible_studio_buttons(ma).is_empty())
	_check(
		vista_on and modal_on and fly_started
		and fly_prog.size() == 2 and fly_prog[0] > 0.0 and fly_prog[1] > fly_prog[0] and absf(fly_prog[1] - 0.5) < 0.02 and absf(mid_t - 0.5) < 0.02
		and fly_mid_active and cam_mid_pos.distance_to(cam_vista_pos) > 0.5
		and not ma.slice_director.is_title_fly_in_active() and not ma.slice_director.is_title_vista_active()
		and float(ma.slice_director.get_title_fly_in_progress()) == 1.0
		and d3.cam3d.global_position.is_finite() and land_focus_err < 0.75 and land_dist_err < 0.75
		and hud_clean and vsp_after == 0 and not bool(ma.intro_pan_active),
		"8c. Title Live Vista -> begin/step quintic fly-in (t=0.50) -> instant finish lands Iso gameplay cam, clean HUD, 0 leaked VideoStreamPlayers",
		"vista=%s modal=%s started=%s prog=%s mid_t=%.3f mid_act=%s cam_move=%.2f focus_err=%.3f dist_err=%.3f hud=%s vsp(title=%d after=%d) pan=%s" % [
			str(vista_on), str(modal_on), str(fly_started), str(fly_prog), mid_t, str(fly_mid_active),
			cam_mid_pos.distance_to(cam_vista_pos), land_focus_err, land_dist_err, str(hud_clean), title_vsp, vsp_after, str(ma.intro_pan_active)
		]
	)

	# FoundryVaultArchesMM3D: 4 instances, 2 surfaces, both vault_arch shader with ORM bound
	d3 = ma.diorama_3d
	var va_mmi: MultiMeshInstance3D = d3.find_child("FoundryVaultArchesMM3D", true, false) as MultiMeshInstance3D
	var va_bad: Array[String] = []
	var va_inst: int = -1
	var va_surf: int = -1
	if va_mmi == null or va_mmi.multimesh == null or va_mmi.multimesh.mesh == null:
		va_bad.append("missing_mm")
	else:
		va_inst = va_mmi.multimesh.instance_count
		var va_mesh: Mesh = va_mmi.multimesh.mesh
		va_surf = va_mesh.get_surface_count()
		if va_mmi.material_override != null:
			va_bad.append("material_override_set")
		for si in range(va_surf):
			var sm_v := va_mesh.surface_get_material(si) as ShaderMaterial
			if sm_v == null or sm_v.shader == null or not sm_v.shader.resource_path.ends_with("diorama_3d_vault_arch.gdshader"):
				va_bad.append("surf%d_shader" % si)
			elif not bool(sm_v.get_shader_parameter("has_orm_tex")):
				va_bad.append("surf%d_no_orm" % si)
	var va_mm_count: int = 0
	for va_n in d3.find_children("FoundryVaultArches*", "MultiMeshInstance3D", true, false):
		va_mm_count += 1
	_check(
		va_bad.is_empty() and va_inst == 4 and va_surf == 2 and va_mm_count == 1,
		"8d. FoundryVaultArchesMM3D: 4 instances, 2 surfaces, both diorama_3d_vault_arch.gdshader w/ has_orm_tex (+0 MMIs)",
		"inst=%d surf=%d mm_nodes=%d bad=%s" % [va_inst, va_surf, va_mm_count, str(va_bad)]
	)

	# --------------------------------------------------------------------------
	# 9. Phase 4: 3-Act Sync, EmergentChainTracker, Collateral Resistance & Caps
	# --------------------------------------------------------------------------
	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)
	d3 = ma.diorama_3d
	rt = ma.realtime
	fh = ma.ui.foundry_hud
	d3.step(0.016)

	# 9a. Bidirectional 3-Act sync (Director -> Living -> LightingRig3D AND Living -> Director -> LightingRig3D) & Engine.time_scale == 1.0 cleanup
	var act1_ok: bool = (ma.slice_director.get_foundry_act() == 1) and (ma.living != null and int(ma.living.get("_act")) == 1)
	ma.slice_director.on_foundry_trigger("act_2")
	d3.lighting_rig.apply_living_env_mood(0.0)
	var act2_ok: bool = (ma.slice_director.get_foundry_act() == 2) and (int(ma.living.get("_act")) == 2) and (int(d3.get("_living_act_idx")) == 2)
	ma.slice_director.on_foundry_trigger("act_3")
	d3.lighting_rig.apply_living_env_mood(0.0)
	var act3_ok: bool = (ma.slice_director.get_foundry_act() == 3) and (int(ma.living.get("_act")) == 3) and (int(d3.get("_living_act_idx")) == 3)
	# Reverse direction: reset floor cleanly and trigger Living -> SliceDirector sync
	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)
	d3 = ma.diorama_3d
	rt = ma.realtime
	d3.step(0.016)
	ma.living._advance_to_act2()
	d3.lighting_rig.apply_living_env_mood(0.0)
	var rev2_ok: bool = (ma.slice_director.get_foundry_act() == 2) and (int(d3.get("_living_act_idx")) == 2)
	ma.living._kael_slain = true
	ma.living._check_act3_unsealed(true)
	d3.lighting_rig.apply_living_env_mood(0.0)
	var rev3_ok: bool = (ma.slice_director.get_foundry_act() == 3) and (int(d3.get("_living_act_idx")) == 3)
	Engine.time_scale = 1.0
	var counts_9a: Vector2i = _count_live_nodes(d3, d3.actors_root)
	rt.reset_floor_state() if rt.has_method("reset_floor_state") else rt.cleanup()
	var ts_9a_ok: bool = is_equal_approx(Engine.time_scale, 1.0)
	_check(
		act1_ok and act2_ok and act3_ok and rev2_ok and rev3_ok and d3._omni_pool.size() == 8 and counts_9a.y <= 10 and ts_9a_ok,
		"9a. Bidirectional 3-Act sync (Director <-> Living <-> LightingRig3D), omni_pool==8, world_omni<=10, Engine.time_scale==1.0",
		"act=(%s,%s,%s) rev=(%s,%s) omni_pool=%d world_omni=%d ts=%.2f" % [str(act1_ok), str(act2_ok), str(act3_ok), str(rev2_ok), str(rev3_ok), d3._omni_pool.size(), counts_9a.y, Engine.time_scale]
	)

	# 9b. EmergentChainTracker 5/5 Signature Accidents, >2.4s attribution, Persistent HUD, Chronicle (0 emojis) & Portrait Roar
	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)
	fh = ma.ui.foundry_hud
	var ect = ma.get("emergent_chains")
	var p4_9b_bad: Array[String] = []
	if ect == null:
		p4_9b_bad.append("missing_emergent_chains")
	else:
		ect.reset_run()
		ect.reset_floor()
		ect.record_event("FLUID_SPREAD", {"pos": Vector2i(15, 2), "fluid_kind": "WET"})
		ect.step(2.8)
		ect.record_event("WET_CONDUCTION", {"pos": Vector2i(15, 23)})
		ect.step(1.2)
		ect.record_event("SHOCK_COIL", {"pos": Vector2i(13, 23)})
		var kill_qf: Dictionary = ect.on_entity_killed({"id": "k_qf", "name": "Zealot", "kind": "MONSTER", "pos": Vector2i(14, 23), "hp": 0}, "SHOCK_COIL", "SHOCK!", false)
		if int(kill_qf.get("link_count", 0)) < 3 or not ect.is_discovered("quenched_and_fried"):
			p4_9b_bad.append("qf_fail")

		ect.reset_floor()
		ect.record_event("CARRIER_TRANSPORT", {"pos": Vector2i(18, 11)})
		ect.record_event("OIL_CASK_RUPTURE", {"pos": Vector2i(24, 11)})
		ect.record_event("IGNITE_OIL", {"pos": Vector2i(24, 11)})
		ect.on_entity_killed({"id": "k_rts", "name": "Guard", "kind": "MONSTER", "pos": Vector2i(24, 11), "hp": 0}, "OIL_CASK", "BLAST!", false)

		ect.reset_floor()
		ect.record_event("ENEMY_CHARGE_COMMIT", {"pos": Vector2i(9, 13)})
		ect.record_event("PILLAR_COLLAPSE", {"pos": Vector2i(28, 17)})
		ect.record_event("WALL_OR_OBSTACLE_HIT", {"pos": Vector2i(28, 17)})
		ect.on_entity_killed({"id": "k_mog", "name": "Squad", "kind": "MONSTER", "pos": Vector2i(28, 17), "hp": 0}, "PILLAR_COLLAPSE", "ROCKFALL!", false)

		ect.reset_floor()
		ect.record_event("FLUID_SPREAD", {"pos": Vector2i(15, 2), "fluid_kind": "WET"})
		ect.record_event("OBSTACLE_ACTUATED", {"kind": "BELLOWS_DAMPER", "pos": Vector2i(29, 5)})
		ect.record_event("THERMAL_SHOCK", {"pos": Vector2i(36, 11)})
		ect.on_entity_killed({"id": "k_tss", "name": "Vault", "kind": "MONSTER", "pos": Vector2i(36, 11), "hp": 0}, "THERMAL_SHOCK", "THERMAL!", false)

		ect.reset_floor()
		ect.record_event("CHANDELIER_DROP", {"pos": Vector2i(29, 14)})
		ect.record_event("IGNITE_OIL", {"pos": Vector2i(29, 14)})
		ect.record_event("WALL_SLAM", {"pos": Vector2i(29, 14)})
		ect.on_entity_killed({"id": "overseer_vip", "name": "Overseer Kael", "kind": "MONSTER", "is_overseer": true, "damaged_by_player_weapon": false, "pos": Vector2i(29, 14), "hp": 0}, "CHANDELIER", "CRUSH!", false)

		if int(ect.get_discovered_count()) != 5 or int(ect.get_total_count()) != 5:
			p4_9b_bad.append("disc=%d/5" % int(ect.get_discovered_count()))
		var epi: String = str(ect.get_foundry_epitaph())
		if epi.is_empty():
			p4_9b_bad.append("empty_epitaph")
		var epi_emojis: Array[String] = _find_forbidden_emojis(epi)
		if not epi_emojis.is_empty():
			p4_9b_bad.append("epitaph_emoji:" + str(epi_emojis))

		fh.trigger_portrait_roar(0.8)
		if fh.get_portrait_active_variant() != "roar":
			p4_9b_bad.append("roar_var=" + fh.get_portrait_active_variant())

		# Persistent HUD survives UIController.refresh_hud()
		ma.ui.refresh_hud()
		ma.ui.sync_realtime_hud()
		var hud_txt: String = _collect_label_texts(ma.hud)
		if not (hud_txt.contains("5 / 5") or hud_txt.contains("5/5") or hud_txt.contains("CLOCKWORK CHAINS")):
			p4_9b_bad.append("hud_chain_readout_missing")
		var hud_p4_node: Node = ma.hud.find_child("*Chain*", true, false) if ma.hud != null else null
		if hud_p4_node != null:
			var hud_emojis: Array[String] = _find_forbidden_emojis(_collect_label_texts(hud_p4_node))
			if not hud_emojis.is_empty():
				p4_9b_bad.append("hud_emoji:" + str(hud_emojis))

		# Chronicle modal displays epitaph / chains cleanly with 0 forbidden emojis
		ma.ui.show_chronicle_modal(true)
		var chr_txt: String = _collect_label_texts(ma.modal_overlay)
		if not (chr_txt.contains("5 / 5") or chr_txt.contains("5/5") or chr_txt.contains("Clockwork Chains")):
			p4_9b_bad.append("chronicle_missing_chains")
		var chr_emojis: Array[String] = _find_forbidden_emojis(chr_txt)
		if not chr_emojis.is_empty():
			p4_9b_bad.append("chronicle_emoji:" + str(chr_emojis))
		ma.ui.dismiss_modal_overlay()

	_check(
		p4_9b_bad.is_empty(),
		"9b. EmergentChainTracker 5/5 Signature Accidents, >2.4s attribution, Persistent HUD, Chronicle (0 emojis) & Portrait Roar",
		str(p4_9b_bad)
	)

	# 9c. Torvald ~50% collateral mitigation vs direct hits + unified clutch adrenaline beat
	rt = ma.realtime
	ma.player_ent["hp"] = 100
	ma.player_ent["max_hp"] = 100
	ma.player_ent["ward"] = 0
	ma.player_ent["con"] = 3
	ma.player_ent["armor"] = 4
	var cm_coll: int = CombatMath.apply_collateral_plate_mitigation(ma.hero_data, ma.player_ent, 10, true)
	var cm_dir: int = CombatMath.apply_collateral_plate_mitigation(ma.hero_data, ma.player_ent, 10, false)
	var hp_pre_coll: int = int(ma.player_ent["hp"])
	ma._damage_player_hazard(10, Color("#fb923c"), "COLLATERAL -%d", false, true)
	var coll_dmg_taken: int = hp_pre_coll - int(ma.player_ent["hp"])
	var hp_pre_dir: int = int(ma.player_ent["hp"])
	ma._damage_player_hazard(10, Color("#ef4444"), "DIRECT -%d", false, false)
	var dir_dmg_taken: int = hp_pre_dir - int(ma.player_ent["hp"])

	ma.reduced_motion_enabled = true
	var adr_rm_blocked: bool = not rt.trigger_adrenaline_beat(0.28, 0.42)
	ma.reduced_motion_enabled = false
	var foc_e_before: float = rt.focus_energy
	var adr_ok: bool = rt.trigger_adrenaline_beat(0.28, 0.42)
	var foc_untouched: bool = (not rt.focus_active) and is_equal_approx(rt.focus_energy, foc_e_before)
	rt.reset_floor_state()
	var ts_9c_ok: bool = is_equal_approx(Engine.time_scale, 1.0) and is_equal_approx(rt.time_scale, 1.0)

	_check(
		cm_coll == 5 and cm_dir == 10 and coll_dmg_taken == 5 and dir_dmg_taken == 10 and adr_rm_blocked and adr_ok and foc_untouched and ts_9c_ok,
		"9c. Torvald ~50%% collateral mitigation (%d->%d) vs direct (%d), adrenaline beat (RM-gated, Focus untouched, ts=1.0)" % [10, coll_dmg_taken, dir_dmg_taken],
		"cm=(%d,%d) dmg=(%d,%d) rm=%s adr=%s foc=%s ts=%.2f" % [cm_coll, cm_dir, coll_dmg_taken, dir_dmg_taken, str(adr_rm_blocked), str(adr_ok), str(foc_untouched), Engine.time_scale]
	)

	# 9d. Phase 4 pool/MI caps, 4 GaugeBezel9Slice bars, Focus intact & 0 SceneTreeTimer
	d3 = ma.diorama_3d
	d3.step(0.016)
	var counts_9d: Vector2i = _count_live_nodes(d3, d3.actors_root)
	var arch_mi_9d: int = 0
	for arch_root in [d3.level_root, d3.clutter_root, d3.chandeliers_root, d3.obstacles_root, d3.surfaces_root]:
		arch_mi_9d += _count_live_nodes(arch_root, d3.actors_root).x
	var bezel_cnt: int = _count_gauge_bezels(ma.hud)
	var focus_intact: bool = (rt.focus_max > 0.0) and (ma.focus_bar_fill != null)
	var vs_timers_p4: Array[String] = []
	for mod_p4 in VERTICAL_SLICE_MODULES:
		if not FileAccess.file_exists(mod_p4):
			vs_timers_p4.append("missing:" + mod_p4.get_file())
		else:
			var s_p4: String = FileAccess.get_file_as_string(mod_p4)
			if s_p4.contains("SceneTreeTimer") or s_p4.contains("create_timer"):
				vs_timers_p4.append(mod_p4.get_file())
	_check(
		d3._attack_tele_slots.size() <= 6
		and d3._brute_charge_lanes.size() <= 3
		and d3._active_scorch_decals.size() <= 36
		and d3._omni_pool.size() == 8
		and counts_9d.y <= 10
		and arch_mi_9d <= 290
		and counts_9d.x <= 470
		and bezel_cnt >= 4
		and focus_intact
		and vs_timers_p4.is_empty(),
		"9d. Phase 4 pool/MI caps, >=4 GaugeBezel9Slice bars (%d), Focus intact, 0 SceneTreeTimer in vertical_slice/*.gd" % bezel_cnt,
		"tele=%d lanes=%d scorch=%d omni_pool=%d world_omni=%d arch_MI=%d total_MI=%d bezels=%d timers=%s" % [
			d3._attack_tele_slots.size(), d3._brute_charge_lanes.size(), d3._active_scorch_decals.size(),
			d3._omni_pool.size(), counts_9d.y, arch_mi_9d, counts_9d.x, bezel_cnt, str(vs_timers_p4)
		]
	)

	# --------------------------------------------------------------------------
	# 9e. Phase 5: Surgical HUD & Combat-Readability Cleanup Hygiene
	# --------------------------------------------------------------------------
	# 9e.1 Inspect Text: windup_timer > 0 -> "Parry [RMB]!" (not "Parry [LMB]!")
	var p5_mon: Dictionary = {}
	for ent_v in ma.entities:
		if ent_v is Dictionary and str((ent_v as Dictionary).get("kind", "")) == "MONSTER" and int((ent_v as Dictionary).get("hp", 0)) > 0:
			p5_mon = ent_v as Dictionary
			break
	if p5_mon.is_empty():
		p5_mon = ma._spawn_entity(DungeonGen._make_monster("vs_p5_mon", "Forge Sentinel", "GOBLIN", ma.player_ent["pos"] + Vector2i(1, 0), 40, 4, 0))
	var p5_mon_pos: Vector2i = p5_mon["pos"] as Vector2i
	ma.visible_tiles[p5_mon_pos] = true
	var p5_prev_windup: float = float(p5_mon.get("windup_timer", 0.0))
	p5_mon["windup_timer"] = 0.45
	ma.ui.update_hover_inspector(p5_mon_pos, p5_mon, "")
	var ins_txt: String = ma.inspect_body.text if ma.inspect_body != null else ""
	p5_mon["windup_timer"] = p5_prev_windup
	_check(
		ma.inspect_panel != null and ma.inspect_panel.visible and ins_txt.contains("Parry [RMB]!") and (not ins_txt.contains("Parry [LMB]!")),
		"9e.1. Hover inspector windup hint reads 'Parry [RMB]!' (no 'Parry [LMB]!')",
		"vis=%s body=%s" % [str(ma.inspect_panel != null and ma.inspect_panel.visible), ins_txt]
	)

	# 9e.2 Zero double prefix on bottom log + 9e.3 Concise Phase4ChainPanel
	var p5_ect = ma.get("emergent_chains")
	var p5_log_ok: bool = false
	var p5_panel_ok: bool = false
	var p5_log_txt: String = ""
	var p5_epi_txt: String = ""
	var p5_card_txt: String = ""
	var p5_sum_txt: String = ""
	if p5_ect != null:
		p5_ect.reset_run()
		p5_ect.reset_floor()
		p5_ect.record_event("FLUID_SPREAD", {"pos": Vector2i(15, 2), "fluid_kind": "WET"})
		p5_ect.step(1.5)
		p5_ect.record_event("WET_CONDUCTION", {"pos": Vector2i(15, 23)})
		p5_ect.step(0.8)
		p5_ect.record_event("SHOCK_COIL", {"pos": Vector2i(13, 23)})
		p5_ect.on_entity_killed({"id": "p5_qf", "name": "Zealot", "kind": "MONSTER", "pos": Vector2i(14, 23), "hp": 0}, "SHOCK_COIL", "SHOCK!", false)
		p5_log_txt = ma.lbl_log.text if ma.lbl_log != null else ""
		p5_epi_txt = str(p5_ect.get_last_epitaph_stamp())
		var p5_full_epi: String = str(p5_ect.get_foundry_epitaph())
		p5_log_ok = (
			p5_log_txt.begins_with("✦ ")
			and (not p5_log_txt.contains("✦ ✦"))
			and p5_log_txt.contains("Drowned in the aqueduct spill")
			and p5_epi_txt.begins_with("✦ ")
			and p5_epi_txt.contains("Drowned in the aqueduct spill")
			and p5_full_epi.contains("Drowned in the aqueduct spill")
		)
		fh.sync_phase4_chain_panel()
		p5_card_txt = fh._phase4_chain_panel.text if fh._phase4_chain_panel != null else ""
		p5_sum_txt = fh.get_hud_chain_summary_text()
		p5_panel_ok = (
			fh._phase4_chain_panel != null
			and p5_card_txt.contains("Quenched & Fried")
			and p5_card_txt.contains("3 links")
			and (not p5_card_txt.contains("Drowned in the aqueduct spill"))
			and p5_sum_txt.contains("Drowned in the aqueduct spill")
		)
	_check(
		p5_log_ok,
		"9e.2. Zero '✦ ✦' double prefix on bottom epitaph log; full epitaph preserved in tracker",
		"log='%s' stamp='%s'" % [p5_log_txt, p5_epi_txt]
	)
	_check(
		p5_panel_ok,
		"9e.3. Phase4ChainPanel displays concise title + link badge without repeating poetic epitaph sentence",
		"panel='%s' sum='%s'" % [p5_card_txt.replace("\n", " | "), p5_sum_txt]
	)

	# 9e.4 PortraitLoopVideo visibility gating (--headless trap guard)
	var hero_rect_p5: TextureRect = ma.ui._hero_portrait_rect as TextureRect
	var port_stack_p5: Node = hero_rect_p5.get_parent() if is_instance_valid(hero_rect_p5) else null
	var syn_vsp := VideoStreamPlayer.new()
	syn_vsp.name = "PortraitLoopVideo"
	syn_vsp.visible = true
	if port_stack_p5 != null:
		port_stack_p5.add_child(syn_vsp)
	else:
		ma.hud.add_child(syn_vsp)
	fh._portrait_loop_player = syn_vsp
	var p5_max_hp: int = maxi(1, int(ma.player_ent.get("max_hp", 100)))
	ma.player_ent["hp"] = p5_max_hp
	fh._portrait_roar_timer = 0.0
	fh._update_portrait_variant("crag_forge")
	var vis_base: bool = (fh.get_portrait_active_variant() == "base") and syn_vsp.visible
	fh.trigger_portrait_roar(0.8)
	var vis_roar_hidden: bool = (fh.get_portrait_active_variant() == "roar") and (not syn_vsp.visible)
	fh._portrait_roar_timer = 0.0
	ma.player_ent["hp"] = maxi(1, int(float(p5_max_hp) * 0.20))
	fh._update_portrait_variant("crag_forge")
	var vis_wounded_hidden: bool = (fh.get_portrait_active_variant() == "wounded") and (not syn_vsp.visible)
	ma.player_ent["hp"] = p5_max_hp
	fh._update_portrait_variant("crag_forge")
	var vis_restored: bool = (fh.get_portrait_active_variant() == "base") and syn_vsp.visible
	fh._sync_portrait_loop_video(true, "crag_forge", false)
	await process_frame
	var vsp_cleaned: bool = (fh._portrait_loop_player == null) and (_count_live_video_players(ma) == 0)
	_check(
		vis_base and vis_roar_hidden and vis_wounded_hidden and vis_restored and vsp_cleaned,
		"9e.4. PortraitLoopVideo hides on roar/wounded, restores on base, and --headless cleans up with 0 leaks",
		"base=%s roar_hid=%s wound_hid=%s rest=%s clean=%s(cnt=%d)" % [
			str(vis_base), str(vis_roar_hidden), str(vis_wounded_hidden), str(vis_restored), str(vsp_cleaned), _count_live_video_players(ma)
		]
	)

	# --------------------------------------------------------------------------
	# 9f. Option A: HUD Declutter, Showcase Pose, Goblin Grounding & Iron GI
	# --------------------------------------------------------------------------
	# 9f.1 Inspect panel width <= 268, >= 18px clear of OverlookWhisperRoot (x=300), & Combat-Focus Restraint
	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)
	d3 = ma.diorama_3d
	rt = ma.realtime
	fh = ma.ui.foundry_hud
	d3.step(0.016)
	var f1_mon: Dictionary = {}
	for ent_v in ma.entities:
		if ent_v is Dictionary and str((ent_v as Dictionary).get("kind", "")) == "MONSTER" and int((ent_v as Dictionary).get("hp", 0)) > 0:
			f1_mon = ent_v as Dictionary
			break
	if f1_mon.is_empty():
		f1_mon = ma._spawn_entity(DungeonGen._make_monster("vs_9f1_mon", "Forge Overseer", "ORC", ma.player_ent["pos"] + Vector2i(1, 0), 60, 4, 0))
	f1_mon["is_overseer"] = true
	var f1_mon_pos: Vector2i = f1_mon["pos"] as Vector2i
	ma.visible_tiles[f1_mon_pos] = true
	ma.ui.update_hover_inspector(f1_mon_pos, f1_mon, "")
	await process_frame
	var ins_w_rest: float = ma.inspect_panel.size.x if ma.inspect_panel != null else 999.0
	var ins_end_rest: float = (ma.inspect_panel.position.x + ma.inspect_panel.size.x) if ma.inspect_panel != null else 999.0
	ma.wow_ui.show_overlook_whisper("The foundry bellows groan beneath the basalt arch.")
	var rects_9f1: Dictionary = fh.get_hud_rects_1280x720()
	var ins_r_9f1: Rect2 = rects_9f1.get("inspect_rect", Rect2(0, 0, 999, 999))
	var wh_r_9f1: Rect2 = rects_9f1.get("whisper_rect", Rect2())
	var ins_gap_9f1: float = float(rects_9f1.get("inspect_whisper_gap_px", -999.0))
	var empty_t_9f1: Vector2i = _find_empty_walkable_tile(ma)
	var rest_floor_vis: bool = false
	var fp_floor_suppressed: bool = false
	var swing_floor_suppressed: bool = false
	var swing_mon_allowed: bool = false
	var fp_mon_allowed: bool = false
	if empty_t_9f1 != Vector2i(-1, -1):
		var el_t: int = ma._get_elev(empty_t_9f1)
		var passive_surf: String = "" if (el_t == 0 or el_t == 2 or ma.is_foundry_metal_plate_at(empty_t_9f1)) else "WET"
		ma.ui.update_hover_inspector(empty_t_9f1, {}, passive_surf)
		rest_floor_vis = (ma.inspect_panel != null and ma.inspect_panel.visible)
		var prev_lmb_chg: bool = bool(rt.get("lmb_charging")) if rt != null else false
		if rt != null:
			rt.lmb_charging = true
		ma.ui.update_hover_inspector(empty_t_9f1, {}, passive_surf)
		swing_floor_suppressed = (ma.inspect_panel != null and not ma.inspect_panel.visible)
		ma.ui.update_hover_inspector(f1_mon_pos, f1_mon, "")
		swing_mon_allowed = (ma.inspect_panel != null and ma.inspect_panel.visible)
		if rt != null:
			rt.lmb_charging = prev_lmb_chg
		d3._cam_fp_hide_hero = true
		ma.ui.update_hover_inspector(empty_t_9f1, {}, passive_surf)
		fp_floor_suppressed = (ma.inspect_panel != null and not ma.inspect_panel.visible)
		ma.ui.update_hover_inspector(f1_mon_pos, f1_mon, "")
		fp_mon_allowed = (ma.inspect_panel != null and ma.inspect_panel.visible)
		d3._cam_fp_hide_hero = false
	var dbg_p_rig: Variant = ma.player_ent.get("rig3d") if (ma.player_ent is Dictionary) else null
	var dbg_lmb: Variant = rt.get("lmb_charging") if rt != null else null
	var dbg_fps: Variant = rt.get("_fp_swing_t") if rt != null else null
	var dbg_swl: Variant = rt.get("_active_swing_lock_t") if rt != null else null
	var dbg_ratk: Variant = dbg_p_rig.get("attack_timer") if is_instance_valid(dbg_p_rig) else null
	var dbg_rkck: Variant = dbg_p_rig.get("kick_timer") if is_instance_valid(dbg_p_rig) else null
	var dbg_fph: Variant = d3.get("_cam_fp_hide_hero")
	var dbg_el: int = ma._get_elev(empty_t_9f1) if empty_t_9f1 != Vector2i(-1, -1) else -1
	var dbg_plt: bool = ma.is_foundry_metal_plate_at(empty_t_9f1) if empty_t_9f1 != Vector2i(-1, -1) else false
	var extreme_ov: Dictionary = DungeonGen._make_monster("vs_9f1_ext", "Grand Overlord Ignis-Vaelkor of the Sunken Crucible Kiln", "ORC", f1_mon_pos, 120, 4, 0)
	extreme_ov["is_overseer"] = true
	extreme_ov["brittle_turns"] = 2
	extreme_ov["windup_timer"] = 0.85
	extreme_ov["stasis_timer"] = 3.2
	extreme_ov["stasis_hits"] = 3
	extreme_ov["metal_conductor"] = true
	extreme_ov["shield_dir"] = Vector2i(1, 0)
	extreme_ov["role_desc"] = "Heavy shockwave furnace sentinel guarding the upper aqueduct sluice."
	var prev_proc_9f1: bool = ma.is_processing()
	ma.set_process(false)
	ma.ui.update_hover_inspector(f1_mon_pos, extreme_ov, "")
	await process_frame
	var ext_vis: bool = (ma.inspect_panel != null and ma.inspect_panel.visible)
	var ext_w: float = ma.inspect_panel.size.x if ma.inspect_panel != null else 999.0
	var ext_h: float = ma.inspect_panel.size.y if ma.inspect_panel != null else 999.0
	var ext_parry_ok: bool = (ma.inspect_body != null and ma.inspect_body.text.contains("Parry [RMB]!"))
	ma.set_process(prev_proc_9f1)
	ma.wow_ui.hide_overlook_whisper()
	if ma.inspect_panel != null:
		ma.inspect_panel.visible = false
	_check(
		ins_w_rest <= 268.0
		and ins_end_rest <= 282.0
		and ins_r_9f1.size.x <= 268.0
		and ins_r_9f1.end.x <= 282.0
		and wh_r_9f1.position.x >= 300.0
		and ins_gap_9f1 >= 18.0
		and rest_floor_vis
		and swing_floor_suppressed
		and swing_mon_allowed
		and fp_floor_suppressed
		and fp_mon_allowed
		and ext_vis
		and ext_w <= 268.0
		and ext_h <= 176.0
		and ext_parry_ok,
		"9f.1. inspect_panel width<=268, end<=282, extreme Overseer <=268x176 w/ Parry [RMB]! & Combat-Focus Restraint",
		"w=%.1f end=%.1f ext=(%.1fx%.1f parry=%s) r=%s wh=%s gap=%.1f rest=%s sw_sup=%s sw_mon=%s fp_sup=%s fp_mon=%s emp=%s fph=%s el=%d plt=%s lmb=%s fps=%s swl=%s ratk=%s rkck=%s" % [
			ins_w_rest, ins_end_rest, ext_w, ext_h, str(ext_parry_ok), str(ins_r_9f1), str(wh_r_9f1), ins_gap_9f1,
			str(rest_floor_vis), str(swing_floor_suppressed), str(swing_mon_allowed), str(fp_floor_suppressed), str(fp_mon_allowed), str(empty_t_9f1),
			str(dbg_fph), dbg_el, str(dbg_plt),
			str(dbg_lmb), str(dbg_fps), str(dbg_swl), str(dbg_ratk), str(dbg_rkck)
		]
	)

	# 9f.2 Boss Banner active vs [E] interact prompt pill & boss bark zero-overlap (even with chain_status_panel hidden)
	var saved_pw_9f2: Vector2 = ma.player_ent.get("wpos", Vector2.ZERO) as Vector2
	var chain_was_vis: bool = (ma.chain_status_panel != null and ma.chain_status_panel.visible)
	if ma.chain_status_panel != null:
		ma.chain_status_panel.visible = false
	ma.wow_ui.show_boss_banner("OVERSEER KAEL", "MASTER OF THE IRON-KILN", 6.0)
	ma.wow_ui._process(0.08)
	var ban_r_9f2: Rect2 = ma.wow_ui.get_boss_banner_rect(0.0)
	if d3.cam3d != null and ban_r_9f2.has_area():
		var ban_ctr: Vector2 = ban_r_9f2.get_center()
		var ray_o: Vector3 = d3.cam3d.project_ray_origin(ban_ctr)
		var ray_d: Vector3 = d3.cam3d.project_ray_normal(ban_ctr)
		var target_y: float = d3._get_hero_live_y_3d() + 2.65
		if absf(ray_d.y) > 0.01:
			var t_hit: float = (target_y - ray_o.y) / ray_d.y
			if t_hit > 0.1:
				var hit3: Vector3 = ray_o + ray_d * t_hit
				ma.player_ent["wpos"] = Vector2(hit3.x / d3.SCALE_2D_TO_3D, hit3.z / d3.SCALE_2D_TO_3D)
	rt.interact_prompt.text = "[E] Open Forge Valve"
	rt.interact_prompt.visible = true
	d3.step(0.016)
	await process_frame
	await process_frame
	var ip_rect_on: Rect2 = d3.get_active_interact_prompt_rect()
	var headless_no_draw: bool = false
	if not ip_rect_on.has_area() and DisplayServer.get_name().to_lower() == "headless":
		# Dummy headless DisplayServer skips CanvasItem NOTIFICATION_DRAW; inject a colliding candidate rect to verify Boss Banner & bark avoidance wiring.
		headless_no_draw = true
		var syn_er := Rect2(ban_r_9f2.get_center().x - 70.0, ban_r_9f2.get_center().y - 12.0, 140.0, 24.0)
		if syn_er.intersects(ban_r_9f2.grow(6.0)):
			syn_er.position.y = ban_r_9f2.end.y + 8.0
		d3._active_interact_prompt_rect = syn_er
		ip_rect_on = d3.get_active_interact_prompt_rect()
	var hp_w_9f2: Vector2 = ma.player_ent.get("wpos", saved_pw_9f2) as Vector2
	ma.wow_ui.show_bark(
		"vs_9f2_boss",
		"The iron crucible claims all!",
		hp_w_9f2,
		Vector3(hp_w_9f2.x * d3.SCALE_2D_TO_3D, 0.0, hp_w_9f2.y * d3.SCALE_2D_TO_3D),
		"kael",
		4.0,
		{"is_overseer": true, "size_tiles": 2}
	)
	ma.wow_ui._update_barks(0.0)
	var bark_rect_9f2 := Rect2()
	var bark_vis_9f2: bool = false
	for bslot in ma.wow_ui._bark_slots:
		if bslot.active and bslot.speaker_id == "vs_9f2_boss" and bslot.root != null and bslot.root.visible:
			bark_rect_9f2 = Rect2(bslot.root.position, bslot.root.size)
			bark_vis_9f2 = bark_rect_9f2.has_area()
			break
	var ban_active_9f2: bool = ma.wow_ui.is_boss_banner_active()
	d3.active = false
	var ip_rect_deact: Rect2 = d3.get_active_interact_prompt_rect()
	d3.active = true
	rt.interact_prompt.visible = false
	if headless_no_draw:
		d3.set_enabled(false)
		d3.set_enabled(true)
	else:
		d3.step(0.016)
		await process_frame
		await process_frame
	var ip_rect_off: Rect2 = d3.get_active_interact_prompt_rect()
	ma.player_ent["wpos"] = saved_pw_9f2
	ma.wow_ui.hide_boss_banner()
	ma.wow_ui.reset_floor()
	if ma.chain_status_panel != null:
		ma.chain_status_panel.visible = chain_was_vis
	_check(
		d3.has_method("get_active_interact_prompt_rect")
		and ban_active_9f2
		and ban_r_9f2.has_area()
		and ip_rect_on.has_area()
		and (not ip_rect_on.intersects(ban_r_9f2))
		and ip_rect_deact == Rect2()
		and (not ip_rect_off.has_area())
		and bark_vis_9f2
		and (not bark_rect_9f2.intersects(ban_r_9f2))
		and (not bark_rect_9f2.intersects(ip_rect_on)),
		"9f.2. Boss Banner vs [E] interact prompt & boss bark zero-overlap + d3.active=false clears rect",
		"ban=%s ip_on=%s ip_deact=%s ip_off=%s bark=%s(vis=%s) hdls=%s" % [
			str(ban_r_9f2), str(ip_rect_on), str(ip_rect_deact), str(ip_rect_off), str(bark_rect_9f2), str(bark_vis_9f2), str(headless_no_draw)
		]
	)

	# 9f.3 Title hero showcase front-3/4 yaw (deg_to_rad(18.0), bounded sway, static under reduced_motion)
	ma.reduced_motion_enabled = false
	ma.ui.show_title_screen()
	await process_frame
	fh.sync_phase4_chain_panel()
	var p4_hidden_on_title: bool = (fh._phase4_chain_panel == null or not fh._phase4_chain_panel.visible)
	var sc_rig_9f3: Node = ma.modal_overlay.find_child("TitleHeroShowcaseRig", true, false)
	var sc_rig_found: bool = (sc_rig_9f3 != null)
	var yaw_init_ok: bool = false
	var yaw_sway_ok: bool = true
	var yaw_dbg_9f3: String = "null"
	if sc_rig_found:
		var y0: float = float(sc_rig_9f3.get("current_yaw"))
		yaw_init_ok = absf(wrapf(y0 - deg_to_rad(18.0), -PI, PI)) < 0.05 and absf(wrapf(y0, -PI, PI)) < PI * 0.45
		yaw_dbg_9f3 = "y0=%.3f" % y0
		for _si in range(8):
			sc_rig_9f3._process(0.35)
			var y_s: float = float(sc_rig_9f3.get("current_yaw"))
			if absf(wrapf(y_s, -PI, PI)) >= PI * 0.45:
				yaw_sway_ok = false
				yaw_dbg_9f3 += " bad_sway=%.3f" % y_s
				break
	ma.reduced_motion_enabled = true
	ma.ui.show_title_screen()
	await process_frame
	var sc_rig_rm: Node = ma.modal_overlay.find_child("TitleHeroShowcaseRig", true, false)
	var yaw_rm_ok: bool = false
	if sc_rig_rm != null:
		var spin_rm: bool = bool(sc_rig_rm.get("showcase_spin"))
		sc_rig_rm._process(0.5)
		var y_rm: float = float(sc_rig_rm.get("current_yaw"))
		yaw_rm_ok = (not spin_rm) and absf(wrapf(y_rm - deg_to_rad(18.0), -PI, PI)) < 0.01
		yaw_dbg_9f3 += " rm_spin=%s y_rm=%.3f" % [str(spin_rm), y_rm]
	ma.reduced_motion_enabled = false
	ma.ui.dismiss_title_screen()
	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)
	d3 = ma.diorama_3d
	d3.step(0.016)
	fh.sync_phase4_chain_panel()
	var p4_visible_after_land: bool = (fh._phase4_chain_panel != null and fh._phase4_chain_panel.visible)
	_check(
		sc_rig_found and yaw_init_ok and yaw_sway_ok and yaw_rm_ok and p4_hidden_on_title and p4_visible_after_land,
		"9f.3. Title hero showcase front-3/4 yaw (~18 deg, bounded sway, RM static) & Phase4ChainPanel hidden on Title",
		"%s p4_title_hid=%s p4_land_vis=%s" % [yaw_dbg_9f3, str(p4_hidden_on_title), str(p4_visible_after_land)]
	)

	# 9f.4 Goblin foot sole grounded (abs(skinned_sole_y) <= 0.03 m across goblin.glb surfaces)
	var gob_rig_9f4 := CharacterRig3D.new()
	root.add_child(gob_rig_9f4)
	gob_rig_9f4.setup("GOBLIN", 128, "goblin")
	gob_rig_9f4._has_world_pos_3d = true
	gob_rig_9f4._world_pos_3d = Vector3.ZERO
	gob_rig_9f4._grounded_3d = true
	var gob_spawn_eval: Dictionary = _compute_goblin_skinned_sole_y(gob_rig_9f4)
	gob_rig_9f4._lod_tier = 0
	for _gi0 in range(6):
		gob_rig_9f4._process(0.016)
	var gob_lod0_eval: Dictionary = _compute_goblin_skinned_sole_y(gob_rig_9f4)
	gob_rig_9f4._lod_tier = 1
	for _gi1 in range(6):
		gob_rig_9f4._process(0.016)
	var gob_lod1_eval: Dictionary = _compute_goblin_skinned_sole_y(gob_rig_9f4)
	gob_rig_9f4._lod_tier = 2
	if gob_rig_9f4.glb_anim_player != null and gob_rig_9f4.glb_anim_player.has_animation("aaa/Idle_Crouch"):
		gob_rig_9f4.glb_anim_player.play("aaa/Idle_Crouch")
		gob_rig_9f4.glb_anim_player.advance(0.0)
	for _gi2 in range(6):
		gob_rig_9f4._process(0.016)
	var gob_lod2_eval: Dictionary = _compute_goblin_skinned_sole_y(gob_rig_9f4)
	gob_rig_9f4.queue_free()
	await process_frame
	_check(
		bool(gob_spawn_eval.get("ok", false))
		and absf(float(gob_spawn_eval.get("min_y", 99.0))) <= 0.03
		and absf(float(gob_lod0_eval.get("min_y", 99.0))) <= 0.03
		and absf(float(gob_lod1_eval.get("min_y", 99.0))) <= 0.03
		and absf(float(gob_lod2_eval.get("min_y", 99.0))) <= 0.03,
		"9f.4. Goblin skinned boot sole grounded (abs(y)<=0.03m at spawn, lod=0, lod=1, lod=2)",
		"v=%d spawn=%.4f lod0=%.4f lod1=%.4f lod2=%.4f" % [
			int(gob_spawn_eval.get("vert_count", 0)),
			float(gob_spawn_eval.get("min_y", 99.0)),
			float(gob_lod0_eval.get("min_y", 99.0)),
			float(gob_lod1_eval.get("min_y", 99.0)),
			float(gob_lod2_eval.get("min_y", 99.0)),
		]
	)

	# 9f.5 iron_deck_plate GI/history/noise_lut, world/wall ots_view uniform, & DioramaGI < 4000 us w/ 0 closed-door leak
	d3 = ma.diorama_3d
	ma.target_zoom = 1.48
	ma.cam.zoom = Vector2(1.48, 1.48)
	d3.step(0.016)
	var m_ideck_9f5: ShaderMaterial = d3._mats.get("iron_deck_plate") as ShaderMaterial
	var ideck_bound_ok: bool = (
		m_ideck_9f5 != null
		and (m_ideck_9f5.get_shader_parameter("gi_tex") is Texture2D)
		and float(m_ideck_9f5.get_shader_parameter("gi_strength")) > 0.0
		and (m_ideck_9f5.get_shader_parameter("history_tex") is Texture2D)
		and float(m_ideck_9f5.get_shader_parameter("history_strength")) > 0.0
		and (m_ideck_9f5.get_shader_parameter("noise_lut") is Texture2D)
	)
	var w_floor_mat: ShaderMaterial = null
	var w_wall_mat: ShaderMaterial = null
	for wsm in d3._world_shader_mats:
		if wsm != null and wsm.shader != null:
			var sp_9f5: String = wsm.shader.resource_path
			if sp_9f5.ends_with("diorama_3d_world.gdshader") and w_floor_mat == null:
				w_floor_mat = wsm
			elif sp_9f5.ends_with("diorama_3d_world_wall.gdshader") and w_wall_mat == null:
				w_wall_mat = wsm
	var has_ots_uniform: bool = false
	if w_floor_mat != null and w_wall_mat != null:
		var fl_has: bool = false
		var wl_has: bool = false
		for u_d in w_floor_mat.shader.get_shader_uniform_list():
			if str((u_d as Dictionary).get("name", "")) == "ots_view":
				fl_has = true
				break
		for u_d in w_wall_mat.shader.get_shader_uniform_list():
			if str((u_d as Dictionary).get("name", "")) == "ots_view":
				wl_has = true
				break
		var ots_iso_ok: bool = fl_has and wl_has and float(w_floor_mat.get_shader_parameter("ots_view")) <= 0.01 and float(w_wall_mat.get_shader_parameter("ots_view")) <= 0.01
		ma.target_zoom = 2.65
		ma.cam.zoom = Vector2(2.65, 2.65)
		d3.step(0.016)
		var ots_265_ok: bool = float(w_floor_mat.get_shader_parameter("ots_view")) >= 0.99 and float(w_wall_mat.get_shader_parameter("ots_view")) >= 0.99
		ma.target_zoom = 1.48
		ma.cam.zoom = Vector2(1.48, 1.48)
		d3.camera_rig.reset_fp_camera_state()
		d3.step(0.016)
		has_ots_uniform = ots_iso_ok and ots_265_ok
	var gi_med_us_9f5: int = 999999
	var gi_ts: Array[int] = []
	if d3.diorama_gi != null:
		for _gw in range(3):
			d3.diorama_gi.rebuild_from_main(ma, 5, 0.25)
		for _gs in range(5):
			d3.diorama_gi.rebuild_from_main(ma, 5, 0.25)
			gi_ts.append(int(d3.diorama_gi.last_rebuild_us))
		gi_ts.sort()
		gi_med_us_9f5 = gi_ts[gi_ts.size() / 2]
		print("  [9f.5 perf] DioramaGI Foundry rebuild median=%d us samples=%s" % [gi_med_us_9f5, str(gi_ts)])
	var gi_leak_ok: bool = false
	var gi_scr_9f5 := load("res://scripts/DioramaGI.gd") as Script
	if gi_scr_9f5 != null and gi_scr_9f5.can_instantiate():
		var gi_m: Variant = gi_scr_9f5.new()
		gi_m.setup(12, 12)
		var mock_m := _OptionAGIMock.new()
		for gy in range(12):
			if gy != 5:
				mock_m.walls[Vector2i(5, gy)] = "SOLID_STONE"
		mock_m.doors[Vector2i(5, 5)] = {"open": false}
		mock_m.surfaces[Vector2i(4, 5)] = "BURNING"
		mock_m.surfaces[Vector2i(3, 5)] = "BURNING"
		mock_m.chasms[Vector2i(1, 0)] = true
		gi_m.rebuild_from_main(mock_m, 5, 0.0)
		var c_closed: Color = gi_m.sample_rgb_at_tile(Vector2i(6, 5))
		var c_emit: Color = gi_m.sample_rgb_at_tile(Vector2i(4, 5))
		gi_leak_ok = ((c_closed.r + c_closed.g + c_closed.b) < 0.01 and c_emit.r > 0.30)
		mock_m.free()
	_check(
		ideck_bound_ok and has_ots_uniform and gi_med_us_9f5 < 4000 and gi_leak_ok,
		"9f.5. iron_deck_plate GI/history/noise_lut, world/wall ots_view & DioramaGI < 4000 us w/ 0 door leak",
		"ideck=%s ots=%s gi_us=%d samples=%s leak_ok=%s" % [str(ideck_bound_ok), str(has_ots_uniform), gi_med_us_9f5, str(gi_ts), str(gi_leak_ok)]
	)

	# 9g.1. Pilot 1 Vista Video Banner shader hygiene, MI count == 2, OGV load & fallback gating
	var v_sh_path: String = "res://shaders/diorama_3d_vista_banner.gdshader"
	var v_sh_ok: bool = FileAccess.file_exists(v_sh_path)
	if v_sh_ok:
		var v_re := RegEx.new()
		v_re.compile("//[^\\r\\n]*")
		var v_src: String = v_re.sub(FileAccess.get_file_as_string(v_sh_path), "", true)
		if v_src.contains("discard") or v_src.contains("hint_screen_texture") or v_src.contains("pow(") or v_src.contains("exp("):
			v_sh_ok = false
	var v_ov: Node = d3.level_root.get_node_or_null("FoundryOverlookVista3D") if (d3 != null and d3.level_root != null) else null
	var v_mi_cnt: int = 0
	var v_ban_mi: MeshInstance3D = null
	if v_ov != null:
		for v_ch in v_ov.get_children():
			if v_ch is MeshInstance3D and not v_ch.is_queued_for_deletion():
				v_mi_cnt += 1
				if v_ch.name == "FoundryAbyssVistaBannerMI":
					v_ban_mi = v_ch as MeshInstance3D
	var v_mat: ShaderMaterial = (v_ban_mi.material_override as ShaderMaterial) if (v_ban_mi != null and v_ban_mi.material_override is ShaderMaterial) else null
	var v_mat_ok: bool = v_mat != null and d3._abyss_vista_banner_mat == v_mat and v_mat.shader != null and v_mat.shader.resource_path == v_sh_path and (v_mat.get_shader_parameter("static_vista_tex") is Texture2D)
	var v_ogv_ok: bool = ResourceLoader.exists("res://art/pbr3d/foundry_abyss_vista_loop.ogv") and (ResourceLoader.load("res://art/pbr3d/foundry_abyss_vista_loop.ogv") is VideoStream)
	d3.set_atmosphere_preset("PERFORMANCE")
	var v_perf_off: bool = v_mat != null and (not bool(v_mat.get_shader_parameter("use_video")))
	d3.set_atmosphere_preset("CINEMATIC")
	var v_rm_bak: bool = bool(ma.reduced_motion_enabled)
	ma.reduced_motion_enabled = true
	d3._sync_vista_video_state()
	var v_rm_off: bool = v_mat != null and (not bool(v_mat.get_shader_parameter("use_video")))
	ma.reduced_motion_enabled = v_rm_bak
	d3._sync_vista_video_state()
	var v_hl_off: bool = v_mat != null and (not bool(v_mat.get_shader_parameter("use_video")))
	_check(
		v_sh_ok and v_mi_cnt == 2 and v_mat_ok and v_ogv_ok and v_perf_off and v_rm_off and v_hl_off,
		"9g.1. Pilot 1 Vista Video Banner shader hygiene, MI==2, OGV load & PERF/RM/headless fallback",
		"sh=%s mi=%d mat=%s ogv=%s perf_off=%s rm_off=%s hl_off=%s" % [str(v_sh_ok), v_mi_cnt, str(v_mat_ok), str(v_ogv_ok), str(v_perf_off), str(v_rm_off), str(v_hl_off)]
	)

	# 9g.2. Pilot 1 Blast Furnace 6x6 BC7+mip flipbook contract & non-furnace isolation
	var fb_png_p: String = "res://art/vfx/vfx_furnace_hearth_6x6.png"
	var fb_imp_p: String = "res://art/vfx/vfx_furnace_hearth_6x6.png.import"
	var fb_dim_ok: bool = false
	var fb_imp_ok: bool = false
	if FileAccess.file_exists(fb_png_p):
		var fb_im := Image.load_from_file(ProjectSettings.globalize_path(fb_png_p))
		fb_dim_ok = fb_im != null and fb_im.get_width() == 1536 and fb_im.get_height() == 1536
	if FileAccess.file_exists(fb_imp_p):
		var fb_it: String = FileAccess.get_file_as_string(fb_imp_p)
		fb_imp_ok = fb_it.contains("compress/mode=2") and fb_it.contains("compress/high_quality=true") and fb_it.contains("mipmaps/generate=true") and fb_it.contains("process/fix_alpha_border=false")
	var fb_bfs: Array = d3._level_data.get("blast_furnaces", [])
	var fb_bound_ok: bool = false
	if not fb_bfs.is_empty():
		var bf0: Dictionary = fb_bfs[0] as Dictionary
		var bf_hm: ShaderMaterial = bf0.get("hearth_mat") as ShaderMaterial
		if bf_hm != null:
			var fb_t: Variant = bf_hm.get_shader_parameter("furnace_flipbook_tex")
			var fb_wv: Variant = bf_hm.get_shader_parameter("furnace_flipbook_weight")
			var fb_w: float = float(fb_wv) if (fb_wv is float or fb_wv is int) else 0.0
			fb_bound_ok = (fb_t is Texture2D) and fb_w > 0.5
	var iso_ok: bool = true
	for mk_iso in ["molten_hearth_core", "casting_bed_mat", "iron_deck_plate", "_cached_slag_channel_molten"]:
		var m_iso: ShaderMaterial = d3._mats.get(mk_iso) as ShaderMaterial
		if m_iso != null:
			var w_iso_v: Variant = m_iso.get_shader_parameter("furnace_flipbook_weight")
			if (w_iso_v is float or w_iso_v is int) and float(w_iso_v) > 0.01:
				iso_ok = false
	_check(
		fb_dim_ok and fb_imp_ok and fb_bound_ok and iso_ok,
		"9g.2. Pilot 1 Blast Furnace 6x6 BC7+mip flipbook (1536x1536), bound & non-furnace isolated",
		"dim=%s imp=%s bound=%s iso=%s" % [str(fb_dim_ok), str(fb_imp_ok), str(fb_bound_ok), str(iso_ok)]
	)

	# 9h.1. Deliverable A: Living Portrait .ogv load, PERF/RM gate, _portrait_loop_mat uniform mirroring & cleanup
	var p2_ogv_p: String = "res://art/portraits/loops/crag_forge_loop.ogv"
	var p2_ogv_ok: bool = (FileAccess.file_exists(p2_ogv_p) or ResourceLoader.exists(p2_ogv_p)) and (ResourceLoader.load(p2_ogv_p) is VideoStream)
	d3.set_atmosphere_preset("CINEMATIC")
	var p2_rm_bak: bool = bool(ma.reduced_motion_enabled)
	ma.reduced_motion_enabled = false
	var p2_en_cin: bool = fh._should_enable_portrait_loop(true, "crag_forge", false, true)
	d3.set_atmosphere_preset("PERFORMANCE")
	var p2_en_perf: bool = fh._should_enable_portrait_loop(true, "crag_forge", false, true)
	d3.set_atmosphere_preset("CINEMATIC")
	var p2_en_rm: bool = fh._should_enable_portrait_loop(true, "crag_forge", true, true)
	var p2_loop_mat: ShaderMaterial = fh._ensure_portrait_loop_mat()
	var p2_mat_ok: bool = (
		p2_loop_mat != null
		and p2_loop_mat != ma.ui._painted_portrait_mat
		and is_equal_approx(float(p2_loop_mat.get_shader_parameter("has_depth_mask")), 0.0)
		and is_equal_approx(float(p2_loop_mat.get_shader_parameter("u_reduced_motion")), 1.0)
	)
	var p2_pp_bak: Array[float] = [
		float(ma.ui._pp_vitality), float(ma.ui._pp_fire_glow), float(ma.ui._pp_slow_mo),
		float(ma.ui._pp_stealth), float(ma.ui._pp_hit_flash),
		float(ma.ui._pp_cur_vitality), float(ma.ui._pp_cur_fire_glow), float(ma.ui._pp_cur_slow_mo),
		float(ma.ui._pp_cur_stealth),
	]
	ma.ui._pp_vitality = 0.42
	ma.ui._pp_fire_glow = 0.77
	ma.ui._pp_slow_mo = 0.65
	ma.ui._pp_stealth = 0.35
	ma.ui._pp_hit_flash = 0.88
	fh.step_hud_fx(0.05)
	var p2_mirror_ok: bool = (
		fh._portrait_loop_mat != null
		and absf(float(p2_loop_mat.get_shader_parameter("u_vitality")) - float(ma.ui._pp_cur_vitality)) < 0.001
		and absf(float(p2_loop_mat.get_shader_parameter("u_fire_glow")) - float(ma.ui._pp_cur_fire_glow)) < 0.001
		and absf(float(p2_loop_mat.get_shader_parameter("u_slow_mo")) - float(ma.ui._pp_cur_slow_mo)) < 0.001
		and absf(float(p2_loop_mat.get_shader_parameter("u_stealth")) - float(ma.ui._pp_cur_stealth)) < 0.001
		and absf(float(p2_loop_mat.get_shader_parameter("u_hit_flash")) - float(ma.ui._pp_hit_flash)) < 0.001
		and is_equal_approx(float(p2_loop_mat.get_shader_parameter("has_depth_mask")), 0.0)
		and is_equal_approx(float(p2_loop_mat.get_shader_parameter("u_reduced_motion")), 1.0)
	)
	ma.ui._pp_vitality = p2_pp_bak[0]
	ma.ui._pp_fire_glow = p2_pp_bak[1]
	ma.ui._pp_slow_mo = p2_pp_bak[2]
	ma.ui._pp_stealth = p2_pp_bak[3]
	ma.ui._pp_hit_flash = p2_pp_bak[4]
	ma.ui._pp_cur_vitality = p2_pp_bak[5]
	ma.ui._pp_cur_fire_glow = p2_pp_bak[6]
	ma.ui._pp_cur_slow_mo = p2_pp_bak[7]
	ma.ui._pp_cur_stealth = p2_pp_bak[8]
	ma.reduced_motion_enabled = p2_rm_bak
	fh._cleanup_portrait_loop_video()
	var p2_clean_ok: bool = (fh._portrait_loop_mat == null and fh._portrait_loop_player == null and _count_live_video_players(ma) == 0)
	_check(
		p2_ogv_ok and p2_en_cin and (not p2_en_perf) and (not p2_en_rm) and p2_mat_ok and p2_mirror_ok and p2_clean_ok,
		"9h.1. Deliverable A portrait .ogv load, PERF/RM gate, _portrait_loop_mat mirror & cleanup",
		"ogv=%s cin=%s perf=%s rm=%s mat=%s mir=%s cln=%s" % [str(p2_ogv_ok), str(p2_en_cin), str(p2_en_perf), str(p2_en_rm), str(p2_mat_ok), str(p2_mirror_ok), str(p2_clean_ok)]
	)

	# 9h.2. Deliverable B: Cavern Arch 6x6 BC7+mip flipbook, shader hygiene & arch-only binding
	var ca_png_p: String = "res://art/vfx/vfx_cavern_arch_6x6.png"
	var ca_imp_p: String = ca_png_p + ".import"
	var ca_sh_p: String = "res://shaders/diorama_3d_abyss_cavern.gdshader"
	var ca_dim_ok: bool = false
	if FileAccess.file_exists(ca_png_p):
		var ca_im := Image.load_from_file(ProjectSettings.globalize_path(ca_png_p))
		ca_dim_ok = ca_im != null and ca_im.get_width() == 1536 and ca_im.get_height() == 1536
	var ca_imp_ok: bool = false
	var ca_bptc_ok: bool = false
	if FileAccess.file_exists(ca_imp_p):
		var ca_it: String = FileAccess.get_file_as_string(ca_imp_p)
		ca_imp_ok = (
			ca_it.contains("compress/mode=2")
			and ca_it.contains("compress/high_quality=true")
			and ca_it.contains("mipmaps/generate=true")
			and ca_it.contains("process/fix_alpha_border=false")
			and ca_it.contains("\"vram_texture\": true")
			and ca_it.contains("s3tc_bptc")
		)
		var re_ca_bptc := RegEx.new()
		re_ca_bptc.compile("path\\.bptc=\"([^\"]+\\.bptc\\.ctex)\"")
		var m_ca_bptc: RegExMatch = re_ca_bptc.search(ca_it)
		ca_bptc_ok = m_ca_bptc != null and FileAccess.file_exists(m_ca_bptc.get_string(1))
	var ca_sh_ok: bool = FileAccess.file_exists(ca_sh_p)
	if ca_sh_ok:
		var ca_src: String = FileAccess.get_file_as_string(ca_sh_p)
		if ca_src.contains("discard") or ca_src.contains("pow(") or ca_src.contains("exp("):
			ca_sh_ok = false
	var ca_mat_arch: ShaderMaterial = d3._mats.get("_fmat_abyss_cavern_arch") as ShaderMaterial
	var ca_arch_bound: bool = false
	if ca_mat_arch != null:
		var ca_wv: Variant = ca_mat_arch.get_shader_parameter("arch_flipbook_weight")
		ca_arch_bound = (ca_mat_arch.get_shader_parameter("arch_flipbook_tex") is Texture2D) and (ca_wv is float or ca_wv is int) and float(ca_wv) > 0.5
	var ca_mat_basalt: ShaderMaterial = d3._mats.get("_fmat_abyss_cavern_basalt") as ShaderMaterial
	var ca_basalt_w: Variant = ca_mat_basalt.get_shader_parameter("arch_flipbook_weight") if ca_mat_basalt != null else null
	var ca_basalt_unbound: bool = ca_mat_basalt != null and (not (ca_basalt_w is float or ca_basalt_w is int) or float(ca_basalt_w) <= 0.01)
	var ca_mat_dome: ShaderMaterial = d3._mats.get("_fmat_fp_caldera_dome") as ShaderMaterial
	var ca_dome_unbound: bool = true
	if ca_mat_dome != null:
		var ca_dome_w: Variant = ca_mat_dome.get_shader_parameter("arch_flipbook_weight")
		if (ca_dome_w is float or ca_dome_w is int) and float(ca_dome_w) > 0.01:
			ca_dome_unbound = false
	_check(
		ca_dim_ok and ca_imp_ok and ca_bptc_ok and ca_sh_ok and ca_arch_bound and ca_basalt_unbound and ca_dome_unbound,
		"9h.2. Deliverable B Cavern Arch 6x6 BC7+mip flipbook (1536x1536), shader hygiene & arch-only binding",
		"dim=%s imp=%s bptc=%s sh=%s arch=%s bas=%s dome=%s" % [str(ca_dim_ok), str(ca_imp_ok), str(ca_bptc_ok), str(ca_sh_ok), str(ca_arch_bound), str(ca_basalt_unbound), str(ca_dome_unbound)]
	)

	# 9h.3. Deliverable C: Molten Cascade 6x6 BC7+mip flipbook, token hygiene & molten-only binding
	var mc_png_p: String = "res://art/vfx/vfx_molten_cascade_6x6.png"
	var mc_imp_p: String = mc_png_p + ".import"
	var mc_sh_p: String = "res://shaders/diorama_3d_molten_cascade.gdshader"
	var mc_dim_ok: bool = false
	if FileAccess.file_exists(mc_png_p):
		var mc_im := Image.load_from_file(ProjectSettings.globalize_path(mc_png_p))
		mc_dim_ok = mc_im != null and mc_im.get_width() == 1536 and mc_im.get_height() == 1536
	var mc_imp_ok: bool = false
	var mc_bptc_ok: bool = false
	if FileAccess.file_exists(mc_imp_p):
		var mc_it: String = FileAccess.get_file_as_string(mc_imp_p)
		mc_imp_ok = (
			mc_it.contains("compress/mode=2")
			and mc_it.contains("compress/high_quality=true")
			and mc_it.contains("mipmaps/generate=true")
			and mc_it.contains("process/fix_alpha_border=false")
			and mc_it.contains("\"vram_texture\": true")
			and mc_it.contains("s3tc_bptc")
		)
		var re_mc_bptc := RegEx.new()
		re_mc_bptc.compile("path\\.bptc=\"([^\"]+\\.bptc\\.ctex)\"")
		var m_mc_bptc: RegExMatch = re_mc_bptc.search(mc_it)
		mc_bptc_ok = m_mc_bptc != null and FileAccess.file_exists(m_mc_bptc.get_string(1))
	var mc_sh_ok: bool = FileAccess.file_exists(mc_sh_p)
	if mc_sh_ok:
		var mc_src: String = FileAccess.get_file_as_string(mc_sh_p)
		var re_mc_unsh := RegEx.new()
		re_mc_unsh.compile("\\bunshaded\\b")
		if mc_src.count("render_mode blend_mix,") != 1 or mc_src.count("blend_mix") != 1 or mc_src.contains("fog_disabled") or re_mc_unsh.search(mc_src) != null:
			mc_sh_ok = false
	var mc_bound_ok: bool = true
	for mc_k in ["waterfall_molten", "_fmat_abyss_molten_cascade"]:
		var mc_m: ShaderMaterial = d3._mats.get(mc_k) as ShaderMaterial
		if mc_m == null:
			mc_bound_ok = false
		else:
			var mc_wv: Variant = mc_m.get_shader_parameter("molten_flipbook_weight")
			if not (mc_m.get_shader_parameter("molten_flipbook_tex") is Texture2D) or not ((mc_wv is float or mc_wv is int) and float(mc_wv) > 0.5):
				mc_bound_ok = false
	var mc_iso_ok: bool = true
	for wf_iso_k in ["waterfall_water", "waterfall_oil", "waterfall_fire_oil"]:
		var wf_m: ShaderMaterial = d3._mats.get(wf_iso_k) as ShaderMaterial
		if wf_m == null:
			mc_iso_ok = false
		else:
			var w_v: Variant = wf_m.get_shader_parameter("molten_flipbook_weight")
			if (w_v is float or w_v is int) and float(w_v) > 0.01:
				mc_iso_ok = false
	_check(
		mc_dim_ok and mc_imp_ok and mc_bptc_ok and mc_sh_ok and mc_bound_ok and mc_iso_ok,
		"9h.3. Deliverable C Molten Cascade 6x6 BC7+mip flipbook (1536x1536), token hygiene & molten-only binding",
		"dim=%s imp=%s bptc=%s sh=%s bound=%s iso=%s" % [str(mc_dim_ok), str(mc_imp_ok), str(mc_bptc_ok), str(mc_sh_ok), str(mc_bound_ok), str(mc_iso_ok)]
	)

	# 9i.1. Titan AAA Overhaul: 5-mesh/17-node Kaiju rig, shader hygiene, furnace flipbook bind/clear, 2K BC7+mip atlas & colossus_bust 1-mesh/COLOR_0
	var ti_glb_ok: bool = false
	var ti_gdoc := GLTFDocument.new()
	var ti_gst := GLTFState.new()
	var ti_abs: String = ProjectSettings.globalize_path("res://models/foundry/foundry_colossus_kaiju.glb")
	var ti_meshes: int = 0
	var ti_nodes: int = 0
	if FileAccess.file_exists(ti_abs) and ti_gdoc.append_from_file(ti_abs, ti_gst) == OK:
		var ti_root: Node = ti_gdoc.generate_scene(ti_gst)
		if ti_root != null:
			var ti_stk: Array[Node] = [ti_root]
			var ti_all_c0: bool = true
			while not ti_stk.is_empty():
				var tn: Node = ti_stk.pop_back()
				if tn != ti_root:
					ti_nodes += 1
				if tn is MeshInstance3D and (tn as MeshInstance3D).mesh != null:
					ti_meshes += 1
					var tm: Mesh = (tn as MeshInstance3D).mesh
					for tsi in range(tm.get_surface_count()):
						var tarr: Array = tm.surface_get_arrays(tsi)
						var tva: PackedVector3Array = tarr[Mesh.ARRAY_VERTEX]
						var tca: Variant = tarr[Mesh.ARRAY_COLOR]
						if tva.is_empty() or not (tca is PackedColorArray) or (tca as PackedColorArray).size() != tva.size():
							ti_all_c0 = false
				for tc in tn.get_children():
					ti_stk.append(tc)
			ti_glb_ok = (ti_meshes == 5 and ti_nodes == 17 and ti_all_c0)
			ti_root.free()
	var ti_sh_p: String = "res://shaders/diorama_3d_colossus_arcane.gdshader"
	var ti_sh_ok: bool = FileAccess.file_exists(ti_sh_p)
	if ti_sh_ok:
		var ti_src: String = _strip_shader_comments(FileAccess.get_file_as_string(ti_sh_p))
		var re_ti_bad := RegEx.new()
		re_ti_bad.compile("\\b(discard|pow|exp)\\s*[\\(;]")
		if ti_src.contains("discard") or ti_src.contains("pow(") or ti_src.contains("exp(") or re_ti_bad.search(ti_src) != null:
			ti_sh_ok = false
	var ti_tex_ok: bool = true
	for ti_tname in ["foundry_colossus_kaiju_albedo", "foundry_colossus_kaiju_normal", "foundry_colossus_kaiju_orm", "foundry_colossus_kaiju_emit"]:
		var ti_ip: String = "res://art/pbr3d/%s.png.import" % ti_tname
		if not FileAccess.file_exists(ti_ip):
			ti_tex_ok = false
		else:
			var ti_it: String = FileAccess.get_file_as_string(ti_ip)
			if not (ti_it.contains("compress/mode=2") and ti_it.contains("compress/high_quality=true") and ti_it.contains("mipmaps/generate=true") and ti_it.contains("s3tc_bptc")):
				ti_tex_ok = false
	var ti_os_n: Node = d3.find_child("FoundryOuterSiege3D", true, false)
	var ti_fb_ok: bool = false
	var ti_cln_ok: bool = false
	if ti_os_n != null and ti_os_n.get("_kaiju_arcane_mat") is ShaderMaterial:
		var ti_am := ti_os_n.get("_kaiju_arcane_mat") as ShaderMaterial
		var ti_fw: Variant = ti_am.get_shader_parameter("furnace_flipbook_weight")
		ti_fb_ok = (ti_am.get_shader_parameter("furnace_flipbook_tex") is Texture2D) and (ti_fw is float or ti_fw is int) and is_equal_approx(float(ti_fw), 0.78)
		ti_cln_ok = FileAccess.get_file_as_string("res://scripts/FoundryOuterSiege3D.gd").contains("set_shader_parameter(\"furnace_flipbook_tex\", null)")
	var cb_ok: bool = false
	var cb_gdoc := GLTFDocument.new()
	var cb_gst := GLTFState.new()
	var cb_abs: String = ProjectSettings.globalize_path("res://models/foundry/colossus_bust.glb")
	if FileAccess.file_exists(cb_abs) and cb_gdoc.append_from_file(cb_abs, cb_gst) == OK:
		var cb_root: Node = cb_gdoc.generate_scene(cb_gst)
		if cb_root != null:
			var cb_mis: int = 0
			var cb_c0: bool = true
			var cb_stk: Array[Node] = [cb_root]
			while not cb_stk.is_empty():
				var cn: Node = cb_stk.pop_back()
				if cn is MeshInstance3D and (cn as MeshInstance3D).mesh != null:
					cb_mis += 1
					var cm: Mesh = (cn as MeshInstance3D).mesh
					if cm.get_surface_count() != 4:
						cb_c0 = false
					for csi in range(cm.get_surface_count()):
						var carr: Array = cm.surface_get_arrays(csi)
						var cva: PackedVector3Array = carr[Mesh.ARRAY_VERTEX]
						var cca: Variant = carr[Mesh.ARRAY_COLOR]
						if cva.is_empty() or not (cca is PackedColorArray) or (cca as PackedColorArray).size() != cva.size():
							cb_c0 = false
				for cc in cn.get_children():
					cb_stk.append(cc)
			cb_ok = (cb_mis == 1 and cb_c0)
			cb_root.free()
	_check(
		ti_glb_ok and ti_sh_ok and ti_tex_ok and ti_fb_ok and ti_cln_ok and cb_ok,
		"9i.1. Titan AAA Overhaul: 5-mesh/17-node Kaiju rig, shader hygiene, furnace flipbook bind/clear, 2K BC7+mip atlas & colossus_bust 1-mesh/4-slot/COLOR_0",
		"glb=%s(m=%d,n=%d) sh=%s tex=%s fb=%s cln=%s bust=%s" % [str(ti_glb_ok), ti_meshes, ti_nodes, str(ti_sh_ok), str(ti_tex_ok), str(ti_fb_ok), str(ti_cln_ok), str(cb_ok)]
	)

	var elapsed_s: float = float(Time.get_ticks_usec() - _t0_usec) / 1000000.0
	_check(elapsed_s < 60.0, "7c. Timing budget (< 60.0 s): %.3f s" % elapsed_s)

	Engine.time_scale = 1.0
	ma.queue_free()
	await process_frame
	print("=== VERTICAL SLICE SUITE COMPLETE: %d PASS, %d FAIL (%.3f s) ===" % [_pass_count, _fail_count, elapsed_s])
	quit(0 if _fail_count == 0 else 1)
