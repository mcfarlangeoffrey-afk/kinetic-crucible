extends RefCounted
class_name MapMakerOverlays

## Kinetic Crucible — Live 2D-Projected 3D Map Studio Overlay Renderer
## Strictly 2D CanvasItem drawing on `ctrl` via `Camera3D.unproject_position()`
## (zero MeshInstance3D / OmniLight3D nodes; active only while `mm.is_editing`).
##
## Layers:
##   1. Core authoring overlays (rad-6 hover grid, Spawn/Exit, Chandelier<->Winch,
##      Plate<->Nozzle with FLAME/GALE tags, obstacle lanes + switch/pulley wires +
##      SEAL_LOCK -> EXIT, patrol splines, 1.4t/2.0t/4.5t rulers, validator/exploit pins,
##      room_meta dashed named wing rects, waterfall_flumes cyan splines + [E] markers).
##   2. Tier-0 drag / shape / marquee / stamp ghost previews.
##   3. Bypass & Route Lens (`show_routes`).
##   4. LOS-Clipped Guard Vision Lens (`show_vision`).
##   5. Rube Goldberg Synergy & Runoff Lens (`show_synergy`).
##   6. Dead-Sector & Chasm-Gap Lens (`show_dead_sectors`).
##   7. South-Wall Occlusion Lens (`show_occlusion`).
##   8. Animated Timing Scrubber (`timeline_t`, `timeline_playing`).
##   9. Playtest Ghost Breadcrumb Trail (`show_ghost_trail`).
##  10. Clickable 2D Blueprint Minimap (`show_minimap`).

const Schema = preload("res://scripts/MapSchema.gd")
const Builder = preload("res://scripts/Diorama3DBuilder.gd")

const TILE_SIZE := 48.0
const TILE_3D := 2.0

const MINIMAP_MAX_W := 196.0
const MINIMAP_MAX_H := 128.0
const MINIMAP_MARGIN_X := 14.0
const MINIMAP_MARGIN_BOTTOM := 142.0
const MINIMAP_PAD := 4.0

# Exact RealTimeController.gd:7518-7603 vision constants
const VISION_LIT_TILES := 6.0
const VISION_DARK_TILES := 3.0
const VISION_PROX_TILES := 1.25
const VISION_HALF_COS := 0.62
const VISION_HALF_ANGLE := 0.902052 # acos(0.62) ~= 51.68 deg
const VISION_RAYS := 11
const PATROL_PREVIEW_SPEED := 1.65 # tiles/sec
const PATROL_PREVIEW_WAIT := 0.80  # sec dwell per waypoint

const BEHIND_PT := Vector2(-9999.0, -9999.0)
const CARDINALS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]
const DRAG_BRUSHES: Array[String] = [
	"T_SUNKEN", "T_FLOOR", "T_HIGH", "T_TIER3", "T_TIER4",
	"T_WALL", "T_CRACKED", "T_PORTCULLIS", "T_CHASM", "T_BRIDGE",
	"T_WEAK_LEDGE", "T_CARPET", "T_GRATE",
	"S_WET", "S_OIL", "S_ACID", "S_ICE", "S_GAS", "S_CLEAR",
]
const DIR_BRUSHES: Array[String] = [
	"T_RAMP", "T_WATER_GRATE", "T_OIL_PIPE",
	"O_FLAME_VENT", "O_SHOCK_COIL", "O_SAW_TRACK", "O_RAIL_SHUTTLE",
	"O_BELLOWS_DAMPER", "O_SLAG_SLUICE",
	"SC_BELLOWS", "SC_CASTING_BED", "SC_GANTRY_CRANE", "SC_ORE_RAIL",
	"SC_INGOT_STACK", "SC_SLAG_CHANNEL", "SC_SPILLWAY_GUTTER",
	"SC_MOLTEN_CASCADE", "SC_WATERFALL",
]
const LANE_OBSTACLES: Array[String] = [
	"FLAME_VENT", "SHOCK_COIL", "SAW_TRACK", "RAIL_SHUTTLE",
	"BELLOWS_DAMPER", "SLAG_SLUICE",
]
const PERIODIC_OBSTACLES: Array[String] = [
	"FLAME_VENT", "SHOCK_COIL", "FORGE_PISTON", "SAW_TRACK",
	"RAIL_SHUTTLE", "FORGE_HOIST", "BELLOWS_DAMPER", "SLAG_SLUICE",
]
const ROUTE_COLORS: Array[Color] = [
	Color(0.22, 0.74, 0.97, 0.42),
	Color(0.20, 0.83, 0.60, 0.40),
	Color(0.65, 0.55, 0.98, 0.38),
	Color(0.40, 0.91, 0.98, 0.36),
]

# Cached blueprint minimap texture (rebuilt only when dirty)
var _minimap_dirty: bool = true
var _minimap_tex: ImageTexture = null
var _minimap_w: int = 0
var _minimap_h: int = 0
var _minimap_diff: int = 1
var _minimap_doc_id: String = ""

# Per-hover / per-geometry overlay caches (invalidated on doc sig change or mark_minimap_dirty)
var _last_geom_sig: String = ""
var _runoff_cache: Dictionary = {}
var _prism_cache: Dictionary = {}
var _occlusion_cache_sig: String = ""
var _occlusion_strong: Array[Vector2i] = []
var _occlusion_soft: Array[Vector2i] = []

# Static method probe cache for MapSchema.evaluate_obstacle_cycle
var _schema_has_eval_cycle: int = -1

# ==============================================================================
# Public Contract API
# ==============================================================================

func mark_minimap_dirty() -> void:
	_minimap_dirty = true
	_runoff_cache.clear()
	_prism_cache.clear()
	_occlusion_cache_sig = ""

func get_minimap_rect(vp_size: Vector2) -> Rect2:
	var y_top: float = maxf(8.0, vp_size.y - MINIMAP_MARGIN_BOTTOM)
	return Rect2(MINIMAP_MARGIN_X, y_top, MINIMAP_MAX_W, MINIMAP_MAX_H)

func is_point_over_minimap(vp_pt: Vector2, vp_size: Vector2) -> bool:
	return get_minimap_rect(vp_size).has_point(vp_pt)

func minimap_point_to_tile(vp_pt: Vector2, vp_size: Vector2, doc: Dictionary) -> Vector2i:
	var mw: int = maxi(1, int(doc.get("map_w", 36)))
	var mh: int = maxi(1, int(doc.get("map_h", 24)))
	var outer: Rect2 = get_minimap_rect(vp_size)
	var inner: Rect2 = _get_minimap_inner_rect(outer, mw, mh)
	var u: float = clampf((vp_pt.x - inner.position.x) / maxf(1.0, inner.size.x), 0.0, 0.99999)
	var v: float = clampf((vp_pt.y - inner.position.y) / maxf(1.0, inner.size.y), 0.0, 0.99999)
	return Vector2i(clampi(int(floor(u * float(mw))), 0, mw - 1), clampi(int(floor(v * float(mh))), 0, mh - 1))

func predict_fluid_runoff(doc: Dictionary, origin: Vector2i, flow_dir: Vector2i, max_tiles: int = 48) -> Dictionary:
	var tiles: Array[Vector2i] = []
	var basin_tiles: Array[Vector2i] = []
	var chasm_drops: Array[Vector2i] = []
	if doc.is_empty():
		return {"tiles": tiles, "basin_tiles": basin_tiles, "chasm_drops": chasm_drops}

	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {}) as Dictionary
	var doors: Dictionary = doc.get("doors", {}) as Dictionary
	var chasms: Dictionary = doc.get("chasms", {}) as Dictionary
	var elev: Dictionary = doc.get("elevation", {}) as Dictionary
	var ramps: Dictionary = doc.get("ramps", {}) as Dictionary
	var cap: int = maxi(1, max_tiles)

	var pref_dir: Vector2i = flow_dir if flow_dir != Vector2i.ZERO else Vector2i(0, 1)
	if absi(pref_dir.x) + absi(pref_dir.y) != 1:
		pref_dir = Vector2i(signi(pref_dir.x), 0) if absi(pref_dir.x) >= absi(pref_dir.y) else Vector2i(0, signi(pref_dir.y))
	if pref_dir == Vector2i.ZERO:
		pref_dir = Vector2i(0, 1)

	var start_p: Vector2i = origin
	if walls.has(start_p):
		start_p = origin + pref_dir
	if not _in_bounds(start_p, mw, mh):
		return {"tiles": tiles, "basin_tiles": basin_tiles, "chasm_drops": chasm_drops}
	if _is_fluid_blocked(start_p, walls, doors, mw, mh):
		return {"tiles": tiles, "basin_tiles": basin_tiles, "chasm_drops": chasm_drops}
	if chasms.has(start_p):
		chasm_drops.append(start_p)
		return {"tiles": tiles, "basin_tiles": basin_tiles, "chasm_drops": chasm_drops}

	# Prefer flow_dir first, then remaining 3 cardinals
	var dirs: Array[Vector2i] = [pref_dir]
	for cd in CARDINALS:
		if cd != pref_dir:
			dirs.append(cd)

	var visited: Dictionary = {}
	var drop_seen: Dictionary = {}
	var down_q: Array[Vector2i] = []
	var flat_q: Array[Vector2i] = []
	var dh: int = 0
	var fh: int = 0

	visited[start_p] = true
	flat_q.append(start_p)

	while (dh < down_q.size() or fh < flat_q.size()) and tiles.size() < cap:
		var cur: Vector2i
		if dh < down_q.size():
			cur = down_q[dh]
			dh += 1
		else:
			cur = flat_q[fh]
			fh += 1

		tiles.append(cur)
		var cur_e: int = int(elev.get(cur, 1))
		if cur_e <= 0:
			basin_tiles.append(cur)
		if tiles.size() >= cap:
			break

		for d in dirs:
			var np: Vector2i = cur + d
			if visited.has(np) or _is_fluid_blocked(np, walls, doors, mw, mh):
				continue
			if chasms.has(np):
				if not drop_seen.has(np):
					drop_seen[np] = true
					chasm_drops.append(np)
				continue
			var ne: int = int(elev.get(np, 1))
			if ne > cur_e:
				continue
			if ne == cur_e and _is_uphill_ramp_from_tier(np, cur_e, elev, ramps):
				continue
			visited[np] = true
			if ne < cur_e:
				down_q.append(np)
			else:
				flat_q.append(np)

	return {"tiles": tiles, "basin_tiles": basin_tiles, "chasm_drops": chasm_drops}

func trace_prism_rays(doc: Dictionary, start_pos: Vector2i, max_bounces: int = 6) -> Array[Dictionary]:
	var ori: String = "NE"
	for pr_raw in doc.get("props", []):
		if not (pr_raw is Dictionary):
			continue
		var pr: Dictionary = pr_raw as Dictionary
		if str(pr.get("prop_kind", "")) == "PRISM" and _to_vec2i(pr.get("pos", Vector2i(-99, -99))) == start_pos:
			ori = str(pr.get("orientation", "NE"))
			break
	return _trace_prism_rays_with_ori(doc, start_pos, ori, max_bounces)

func draw_3d_overlay(mm, ctrl: Control, cam3d: Camera3D, font: Font, disp_font: Font) -> void:
	if mm == null or ctrl == null or cam3d == null:
		return
	if not _mm_bool(mm, "is_editing", false):
		return
	var doc: Dictionary = _mm_dict(mm, "doc")
	if doc.is_empty():
		return

	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	if mw <= 0 or mh <= 0:
		return

	var f_ui: Font = font if font != null else ThemeDB.fallback_font
	var f_disp: Font = disp_font if disp_font != null else f_ui
	var vp_size: Vector2 = ctrl.get_viewport_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = ctrl.size
	var now_s: float = float(Time.get_ticks_msec()) * 0.001

	_sync_doc_caches(doc)

	var diff: int = clampi(_mm_int(mm, "active_difficulty", 1), 1, 3)
	var hover_tile: Vector2i = _mm_vec2i(mm, "hover_tile", Vector2i(-1, -1))
	var active_brush: String = _mm_str(mm, "active_brush_id", "T_WALL")
	var brush_size: int = maxi(1, _mm_int(mm, "brush_size", 1))
	var brush_dir: Vector2i = _mm_vec2i(mm, "brush_dir", Vector2i(1, 0))
	if brush_dir == Vector2i.ZERO:
		brush_dir = Vector2i(1, 0)
	var obs_length: int = maxi(1, _mm_int(mm, "obs_length", 3))
	var selected_obs_id: String = _mm_str(mm, "selected_obs_id", "")
	var selected_mon_id: String = _mm_str(mm, "selected_mon_id", "")
	var selected_kind: String = _mm_str(mm, "selected_entity_kind", "")
	var selected_tile: Vector2i = _mm_vec2i(mm, "selected_tile", Vector2i(-1, -1))
	var pending_link_mode: String = _mm_str(mm, "pending_link_mode", "")
	var pending_link_origin: Vector2i = _mm_vec2i(mm, "pending_link_origin", Vector2i(-1, -1))
	var pending_flume_pts: Array = _mm_arr(mm, "pending_flume_pts")
	var tool_mode: String = _mm_str(mm, "tool_mode", "BRUSH")
	var drag_start: Vector2i = _mm_vec2i(mm, "drag_start_tile", Vector2i(-1, -1))
	var marquee_rect: Rect2i = _mm_rect2i(mm, "marquee_rect", Rect2i())
	var active_stamp: Dictionary = _mm_dict(mm, "active_stamp")
	var stamp_preview: Dictionary = _mm_dict(mm, "transformed_stamp_preview")
	var stamp_rot: int = _mm_int(mm, "stamp_rot", 0)
	var stamp_flip_x: bool = _mm_bool(mm, "stamp_flip_x", false)

	var show_grid: bool = _mm_bool(mm, "show_grid", true)
	var show_links: bool = _mm_bool(mm, "show_links", true)
	var show_rulers: bool = _mm_bool(mm, "show_rulers", true)
	var show_vision: bool = _mm_bool(mm, "show_vision", false)
	var show_routes: bool = _mm_bool(mm, "show_routes", false)
	var show_synergy: bool = _mm_bool(mm, "show_synergy", false)
	var show_dead_sectors: bool = _mm_bool(mm, "show_dead_sectors", false)
	var show_occlusion: bool = _mm_bool(mm, "show_occlusion", false)
	var show_ghost_trail: bool = _mm_bool(mm, "show_ghost_trail", false)
	var show_minimap: bool = _mm_bool(mm, "show_minimap", true)

	var timeline_t: float = maxf(0.0, _mm_float(mm, "timeline_t", 0.0))
	var timeline_playing: bool = _mm_bool(mm, "timeline_playing", false)
	var timeline_active: bool = timeline_playing or timeline_t > 0.001

	var map_score: Dictionary = _mm_dict(mm, "map_score")
	var spatial_raw: Variant = map_score.get("spatial", {})
	var spatial: Dictionary = (spatial_raw as Dictionary) if spatial_raw is Dictionary else {}
	var validation_issues: Array = _mm_arr(mm, "validation_issues")

	# Layer 6 (floor): Dead-Sector & Chasm-Gap Lens
	if show_dead_sectors and not spatial.is_empty():
		_draw_dead_sectors_and_gaps(ctrl, cam3d, doc, spatial, f_disp, vp_size)

	# Layer 7 (floor): South-Wall Occlusion Lens (39.5 deg gameplay sightline)
	if show_occlusion:
		_draw_occlusion_lens(ctrl, cam3d, doc, vp_size)

	# Layer 1a (floor): Local Tile Grid around hover tile (rad 6)
	if show_grid and hover_tile.x >= 0 and hover_tile.y >= 0:
		var rad_g: int = 6
		for gy in range(maxi(1, hover_tile.y - rad_g), mini(mh - 1, hover_tile.y + rad_g + 1)):
			for gx in range(maxi(1, hover_tile.x - rad_g), mini(mw - 1, hover_tile.x + rad_g + 1)):
				var dist_g: float = Vector2(float(gx - hover_tile.x), float(gy - hover_tile.y)).length()
				if dist_g > float(rad_g) + 0.3:
					continue
				var fade: float = clampf(1.0 - dist_g / (float(rad_g) + 0.5), 0.0, 1.0)
				_draw_tile_quad_3d(ctrl, cam3d, doc, Vector2i(gx, gy), Color(0.0, 0.0, 0.0, 0.0), Color(0.82, 0.88, 1.0, 0.22 * fade), 1.0, 0.05)

	# Layer 1b: Core Authoring Overlays (room_meta, flumes, spawn/exit, links, obstacles, patrols)
	if show_links:
		_draw_room_meta(ctrl, cam3d, doc, f_ui, vp_size)
		_draw_waterfall_flumes(ctrl, cam3d, doc, pending_flume_pts, f_disp, vp_size)
		_draw_core_links(ctrl, cam3d, doc, diff, selected_obs_id, selected_mon_id, selected_kind, selected_tile, f_ui, f_disp)
	elif not pending_flume_pts.is_empty():
		_draw_pending_flume(ctrl, cam3d, doc, pending_flume_pts)

	# Layer 3: Bypass & Route Lens
	if show_routes and not spatial.is_empty():
		_draw_routes_lens(ctrl, cam3d, doc, spatial, now_s, f_disp)

	# Layer 4: LOS-Clipped Guard Vision Lens
	if show_vision:
		_draw_vision_lens(ctrl, cam3d, doc, diff, timeline_t, now_s, f_disp, vp_size)

	# Layer 8: Animated Timing Scrubber + Phase Harmony
	if timeline_active:
		_draw_timing_scrubber(ctrl, cam3d, doc, diff, timeline_t, now_s, f_ui, f_disp)
	if show_links or timeline_active:
		_draw_phase_harmony(ctrl, cam3d, doc, diff, hover_tile, selected_obs_id, f_ui)

	# Layer 5: Rube Goldberg Synergy & Runoff Lens
	if show_synergy:
		_draw_synergy_lens(ctrl, cam3d, doc, diff, spatial, hover_tile, selected_tile, selected_obs_id, active_brush, brush_dir, now_s, f_ui, f_disp)

	# Layer 9: Playtest Ghost Breadcrumb Trail
	if show_ghost_trail:
		var g_trail: Array = _mm_arr_fallback(mm, "ghost_trail", "_ghost_trail")
		var g_deaths: Array = _mm_arr_fallback(mm, "ghost_deaths", "_ghost_deaths")
		var g_kills: Array = _mm_arr_fallback(mm, "ghost_kills", "_ghost_kills")
		_draw_ghost_trail(ctrl, cam3d, doc, g_trail, g_deaths, g_kills, f_ui)

	# Layer 2: Tier-0 Drag / Shape / Marquee / Stamp Ghost Previews
	var pending_stroke: Variant = _mm_get_fallback(mm, "pending_stroke_tiles", "_pending_stroke_tiles")
	var has_stamp_preview: bool = (not active_stamp.is_empty() or not stamp_preview.is_empty()) and (tool_mode == "STAMP" or not active_stamp.is_empty())
	_draw_tier0_previews(ctrl, cam3d, doc, hover_tile, active_brush, brush_size, tool_mode, drag_start, pending_stroke, marquee_rect, active_stamp, stamp_preview, stamp_rot, stamp_flip_x, now_s, f_disp)

	# Layer 1c: Hovered Brush Footprint + Pending Link + Direction Arrow + Physics Rulers
	if _in_bounds(hover_tile, mw, mh):
		var show_fp: bool = not (tool_mode == "STAMP" and has_stamp_preview)
		if show_fp:
			var fp_tiles: Array[Vector2i] = _footprint_tiles(doc, hover_tile, active_brush, brush_size)
			for ft in fp_tiles:
				_draw_tile_quad_3d(ctrl, cam3d, doc, ft, Color(0.38, 0.85, 1.0, 0.22), Color("#7dd3fc"), 2.2, 0.14)

		if pending_link_mode != "" and pending_link_origin.x >= 0:
			var a_sc: Vector2 = _proj_tile(cam3d, doc, pending_link_origin, 0.28)
			var b_sc: Vector2 = _proj_tile(cam3d, doc, hover_tile, 0.28)
			if a_sc.x > -900.0 and b_sc.x > -900.0:
				_draw_dashed_line(ctrl, a_sc, b_sc, Color("#fde047"), 2.4, 8.0, 5.0)
				_draw_pill(ctrl, f_ui, (a_sc + b_sc) * 0.5, pending_link_mode, 9, Color(0.10, 0.09, 0.04, 0.86), Color("#fde047"), Color("#fef08a"))

		if DIR_BRUSHES.has(active_brush) and tool_mode != "STAMP":
			var p0: Vector2 = _proj_tile(cam3d, doc, hover_tile, 0.24)
			var end_l: int = obs_length if active_brush.begins_with("O_") else 1
			var p1: Vector2 = _proj_tile(cam3d, doc, hover_tile + brush_dir * end_l, 0.24)
			if p0.x > -900.0 and p1.x > -900.0:
				_draw_arrow(ctrl, p0, p1, Color("#fde047"), 2.8, 9.0)

		if show_rulers:
			_draw_ground_ring_3d(ctrl, cam3d, doc, hover_tile, 1.4, Color(0.22, 0.78, 0.98, 0.44), 1.4)
			_draw_ground_ring_3d(ctrl, cam3d, doc, hover_tile, 2.0, Color(0.98, 0.82, 0.24, 0.48), 1.5)
			_draw_ground_ring_3d(ctrl, cam3d, doc, hover_tile, 4.5, Color(0.98, 0.50, 0.18, 0.24), 1.2)
			var r1_s: Vector2 = _proj_tile_f(cam3d, Vector2(float(hover_tile.x) + 0.5 + 1.4, float(hover_tile.y) + 0.5), _tile_elev(doc, hover_tile), 0.12)
			var r2_s: Vector2 = _proj_tile_f(cam3d, Vector2(float(hover_tile.x) + 0.5 + 2.0, float(hover_tile.y) + 0.5), _tile_elev(doc, hover_tile), 0.12)
			var r3_s: Vector2 = _proj_tile_f(cam3d, Vector2(float(hover_tile.x) + 0.5 + 4.5, float(hover_tile.y) + 0.5), _tile_elev(doc, hover_tile), 0.12)
			if f_ui != null:
				if r1_s.x > -900.0:
					ctrl.draw_string(f_ui, r1_s + Vector2(3.0, 3.0), "1.4t", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.49, 0.83, 0.99, 0.78))
				if r2_s.x > -900.0:
					ctrl.draw_string(f_ui, r2_s + Vector2(3.0, 3.0), "2.0t", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.99, 0.88, 0.40, 0.82))
				if r3_s.x > -900.0:
					ctrl.draw_string(f_ui, r3_s + Vector2(3.0, 3.0), "4.5t", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.98, 0.60, 0.30, 0.64))

		var h_sc: Vector2 = _proj_tile(cam3d, doc, hover_tile, 0.24)
		if h_sc.x > -900.0 and f_ui != null:
			var hel: int = _tile_elev(doc, hover_tile)
			ctrl.draw_string(f_ui, h_sc + Vector2(14.0, -10.0), "(%d,%d) z=%d" % [hover_tile.x, hover_tile.y, hel], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#e2e8f0"))

	# Layer 1d: Validator Warning/Error Pins + Adversarial Exploit Red Pins
	_draw_validator_and_penalty_pins(ctrl, cam3d, doc, validation_issues, map_score, f_disp)

	# Layer 10 (screen-space, topmost): Clickable 2D Blueprint Minimap
	if show_minimap:
		_draw_minimap(ctrl, cam3d, mm, doc, diff, hover_tile, vp_size, f_ui)

# ==============================================================================
# Layer 1: Core Authoring Overlays, room_meta, waterfall_flumes
# ==============================================================================

func _draw_room_meta(ctrl: Control, cam3d: Camera3D, doc: Dictionary, f_ui: Font, vp_size: Vector2) -> void:
	var rmeta: Array = doc.get("room_meta", []) as Array
	if rmeta.is_empty():
		return
	var line_col := Color(0.76, 0.84, 0.96, 0.46)
	var fill_col := Color(0.56, 0.72, 0.94, 0.04)
	for rm_raw in rmeta:
		if not (rm_raw is Dictionary):
			continue
		var rm: Dictionary = rm_raw as Dictionary
		var rr: Rect2i = _to_rect2i(rm.get("rect", Rect2i()))
		if rr.size.x <= 0 or rr.size.y <= 0:
			continue
		var cx_i: int = rr.position.x + int(rr.size.x / 2)
		var cy_i: int = rr.position.y + int(rr.size.y / 2)
		var el: int = _tile_elev(doc, Vector2i(cx_i, cy_i))
		var y: float = Builder.elev_to_y(el) + 0.07
		var x0: float = float(rr.position.x) * TILE_3D
		var z0: float = float(rr.position.y) * TILE_3D
		var x1: float = float(rr.position.x + rr.size.x) * TILE_3D
		var z1: float = float(rr.position.y + rr.size.y) * TILE_3D
		var c3: Array[Vector3] = [
			Vector3(x0, y, z0),
			Vector3(x1, y, z0),
			Vector3(x1, y, z1),
			Vector3(x0, y, z1),
		]
		var pts := PackedVector2Array()
		var ok: bool = true
		for v3 in c3:
			if cam3d.is_position_behind(v3):
				ok = false
				break
			pts.append(cam3d.unproject_position(v3))
		if not ok:
			continue
		ctrl.draw_colored_polygon(pts, fill_col)
		for ei in range(4):
			_draw_dashed_line(ctrl, pts[ei], pts[(ei + 1) % 4], line_col, 1.5, 9.0, 6.0)
		var rname: String = str(rm.get("name", ""))
		if rname != "":
			var lbl_pt: Vector2 = pts[0] + Vector2(6.0, -8.0)
			if _pt_near_vp(lbl_pt, vp_size, 220.0):
				var disp: String = rname if rname.length() <= 34 else (rname.substr(0, 32) + "…")
				_draw_pill(ctrl, f_ui, lbl_pt + Vector2(float(disp.length()) * 2.8, 0.0), disp, 9, Color(0.06, 0.09, 0.15, 0.68), Color(0.58, 0.72, 0.92, 0.45), Color(0.84, 0.90, 0.99, 0.88))

func _draw_waterfall_flumes(ctrl: Control, cam3d: Camera3D, doc: Dictionary, pending_pts: Array, f_disp: Font, vp_size: Vector2) -> void:
	var flumes: Array = doc.get("waterfall_flumes", []) as Array
	for fl_raw in flumes:
		if not (fl_raw is Dictionary):
			continue
		var fl: Dictionary = fl_raw as Dictionary
		var src_h: Vector2i = _to_vec2i(fl.get("source_hazard", Vector2i(-1, -1)))
		var entries: Array = fl.get("entry_tiles", []) as Array
		var wps: Array = fl.get("waypoints", []) as Array
		var landing: Vector2i = _to_vec2i(fl.get("landing_tile", Vector2i(-1, -1)))

		# Highlight entry tiles
		for et_raw in entries:
			var et: Vector2i = _to_vec2i(et_raw)
			_draw_tile_quad_3d(ctrl, cam3d, doc, et, Color(0.13, 0.83, 0.93, 0.24), Color("#22d3ee"), 1.6, 0.13)

		# Build continuous spline tile chain
		var chain: Array[Vector2i] = []
		if src_h.x >= 0 and src_h.y >= 0:
			chain.append(src_h)
		elif not entries.is_empty():
			chain.append(_to_vec2i(entries[0]))
		for wp_raw in wps:
			var wp: Vector2i = _to_vec2i(wp_raw)
			if chain.is_empty() or chain[chain.size() - 1] != wp:
				chain.append(wp)
		if landing.x >= 0 and landing.y >= 0 and (chain.is_empty() or chain[chain.size() - 1] != landing):
			chain.append(landing)

		var sc_pts := PackedVector2Array()
		for cp in chain:
			var sp: Vector2 = _proj_tile(cam3d, doc, cp, 0.34)
			if sp.x > -900.0:
				sc_pts.append(sp)
		if sc_pts.size() >= 2:
			ctrl.draw_polyline(sc_pts, Color(0.08, 0.72, 0.86, 0.34), 6.0, true)
			ctrl.draw_polyline(sc_pts, Color("#22d3ee"), 2.4, true)
			for si in range(sc_pts.size() - 1):
				var mid_s: Vector2 = sc_pts[si].lerp(sc_pts[si + 1], 0.55)
				var seg_d: Vector2 = sc_pts[si + 1] - sc_pts[si]
				if seg_d.length() > 14.0 and _pt_near_vp(mid_s, vp_size, 120.0):
					_draw_arrow(ctrl, mid_s - seg_d.normalized() * 7.0, mid_s + seg_d.normalized() * 7.0, Color("#a5f3fc"), 2.0, 7.0)

		if landing.x >= 0 and landing.y >= 0:
			_draw_tile_quad_3d(ctrl, cam3d, doc, landing, Color(0.06, 0.72, 0.83, 0.28), Color("#67e8f9"), 2.2, 0.14)
			var l_sc: Vector2 = _proj_tile(cam3d, doc, landing, 0.42)
			if l_sc.x > -900.0:
				_draw_pill(ctrl, f_disp, l_sc + Vector2(0.0, -10.0), "FLUME LAND", 9, Color(0.04, 0.14, 0.20, 0.86), Color("#22d3ee"), Color("#a5f3fc"))

		# Golden secret-window [E] bracket on spline + secret landing branch
		var swu: Array = fl.get("secret_window_u", []) as Array
		if swu.size() >= 2 and sc_pts.size() >= 2:
			var u0: float = clampf(float(swu[0]), 0.0, 1.0)
			var u1: float = clampf(float(swu[1]), 0.0, 1.0)
			if u1 > u0:
				var bu0: Vector2 = _sample_polyline_2d(sc_pts, u0)
				var bu1: Vector2 = _sample_polyline_2d(sc_pts, u1)
				var bmid: Vector2 = _sample_polyline_2d(sc_pts, (u0 + u1) * 0.5)
				ctrl.draw_line(bu0, bu1, Color("#facc15"), 3.6, true)
				var perp: Vector2 = (bu1 - bu0).normalized().orthogonal() * 7.0
				ctrl.draw_line(bu0 - perp, bu0 + perp, Color("#fef08a"), 2.4, true)
				ctrl.draw_line(bu1 - perp, bu1 + perp, Color("#fef08a"), 2.4, true)
				_draw_pill(ctrl, f_disp, bmid + perp * 2.2, "[E] JUMP", 9, Color(0.16, 0.12, 0.02, 0.88), Color("#facc15"), Color("#fef08a"))

		var sec_land: Vector2i = _to_vec2i(fl.get("secret_landing_tile", Vector2i(-1, -1)))
		var sec_wps: Array = fl.get("secret_waypoints", []) as Array
		if sec_land.x >= 0 and sec_land.y >= 0:
			var s_chain: Array[Vector2i] = []
			if swu.size() >= 2 and chain.size() >= 2:
				var mid_idx: int = clampi(int(round(clampf((float(swu[0]) + float(swu[1])) * 0.5, 0.0, 1.0) * float(chain.size() - 1))), 0, chain.size() - 1)
				s_chain.append(chain[mid_idx])
			for swp_raw in sec_wps:
				s_chain.append(_to_vec2i(swp_raw))
			if s_chain.is_empty() or s_chain[s_chain.size() - 1] != sec_land:
				s_chain.append(sec_land)
			for si in range(s_chain.size() - 1):
				var pa: Vector2 = _proj_tile(cam3d, doc, s_chain[si], 0.36)
				var pb: Vector2 = _proj_tile(cam3d, doc, s_chain[si + 1], 0.36)
				if pa.x > -900.0 and pb.x > -900.0:
					_draw_dashed_line(ctrl, pa, pb, Color("#facc15"), 2.2, 7.0, 4.0)
			_draw_tile_quad_3d(ctrl, cam3d, doc, sec_land, Color(0.98, 0.80, 0.08, 0.28), Color("#facc15"), 2.2, 0.16)
			var sl_sc: Vector2 = _proj_tile(cam3d, doc, sec_land, 0.45)
			if sl_sc.x > -900.0:
				_draw_pill(ctrl, f_disp, sl_sc + Vector2(0.0, -12.0), "[E] SECRET", 9, Color(0.18, 0.13, 0.02, 0.90), Color("#facc15"), Color("#fef08a"))

	if not pending_pts.is_empty():
		_draw_pending_flume(ctrl, cam3d, doc, pending_pts)

func _draw_pending_flume(ctrl: Control, cam3d: Camera3D, doc: Dictionary, pending_pts: Array) -> void:
	var prev_sc: Vector2 = BEHIND_PT
	for i in range(pending_pts.size()):
		var pt: Vector2i = _to_vec2i(pending_pts[i])
		var col: Color = Color("#22d3ee") if i < 2 else Color("#facc15")
		_draw_tile_quad_3d(ctrl, cam3d, doc, pt, Color(col.r, col.g, col.b, 0.25), col, 2.0, 0.16)
		var sc: Vector2 = _proj_tile(cam3d, doc, pt, 0.32)
		if sc.x > -900.0:
			ctrl.draw_circle(sc, 5.0, col)
			if prev_sc.x > -900.0:
				_draw_dashed_line(ctrl, prev_sc, sc, col, 2.2, 7.0, 4.0)
			prev_sc = sc

func _draw_core_links(
	ctrl: Control,
	cam3d: Camera3D,
	doc: Dictionary,
	diff: int,
	selected_obs_id: String,
	selected_mon_id: String,
	selected_kind: String,
	selected_tile: Vector2i,
	f_ui: Font,
	f_disp: Font
) -> void:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var spawn_p: Vector2i = _to_vec2i(doc.get("player_pos", Vector2i(4, 4)))
	var exit_p: Vector2i = _to_vec2i(doc.get("stairs_pos", Vector2i(10, 4)))

	# Spawn & Exit
	var sp_s: Vector2 = _proj_tile(cam3d, doc, spawn_p, 0.35)
	if sp_s.x > -900.0:
		_draw_tile_quad_3d(ctrl, cam3d, doc, spawn_p, Color(0.28, 0.86, 0.50, 0.22), Color("#4ade80"), 2.2, 0.08)
		if f_disp != null:
			ctrl.draw_string(f_disp, sp_s + Vector2(-24.0, -8.0), "SPAWN", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#86efac"))
	var ex_s: Vector2 = _proj_tile(cam3d, doc, exit_p, 0.35)
	if ex_s.x > -900.0:
		_draw_tile_quad_3d(ctrl, cam3d, doc, exit_p, Color(0.98, 0.84, 0.24, 0.22), Color("#fde047"), 2.2, 0.08)
		if f_disp != null:
			ctrl.draw_string(f_disp, ex_s + Vector2(-16.0, -8.0), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#fef08a"))

	# Selected generic entity highlight (prop/door/trap/scenic/flume)
	if selected_kind != "" and _in_bounds(selected_tile, mw, mh):
		_draw_tile_quad_3d(ctrl, cam3d, doc, selected_tile, Color(1.0, 1.0, 1.0, 0.14), Color("#ffffff"), 2.8, 0.16)

	# Chandeliers <-> Winches
	for ch_raw in doc.get("chandeliers", []):
		if not (ch_raw is Dictionary):
			continue
		var ch0: Dictionary = ch_raw as Dictionary
		var cp: Vector2i = _to_vec2i(ch0.get("pos", Vector2i(-1, -1)))
		var wp: Vector2i = _to_vec2i(ch0.get("winch_pos", Vector2i(-1, -1)))
		var c_sc: Vector2 = _proj_tile(cam3d, doc, cp, 0.45)
		var w_sc: Vector2 = _proj_tile(cam3d, doc, wp, 0.25)
		if c_sc.x > -900.0 and w_sc.x > -900.0:
			ctrl.draw_line(w_sc, c_sc, Color(0.98, 0.78, 0.28, 0.82), 2.0, true)
			ctrl.draw_circle(w_sc, 5.0, Color("#f59e0b"))
			if f_ui != null:
				ctrl.draw_string(f_ui, w_sc + Vector2(-18.0, -8.0), "WINCH", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#fde047"))
				ctrl.draw_string(f_ui, c_sc + Vector2(-18.0, -10.0), "CHAN", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#fef08a"))

	# Pressure Plates <-> Wall Nozzles (with FLAME / GALE tag!)
	for tr_raw in doc.get("traps", []):
		if not (tr_raw is Dictionary):
			continue
		var tr0: Dictionary = tr_raw as Dictionary
		if str(tr0.get("kind", "")) == "PRESSURE_PLATE" and tr0.has("nozzle_pos"):
			var pp_i: Vector2i = _to_vec2i(tr0.get("pos", Vector2i(-1, -1)))
			var np_i: Vector2i = _to_vec2i(tr0.get("nozzle_pos", Vector2i(-1, -1)))
			var jkind: String = str(tr0.get("jet_kind", "WALL_FLAME_JET"))
			var is_gale: bool = (jkind == "WALL_GALE_VENT")
			var jcol: Color = Color("#38bdf8") if is_gale else Color("#fb923c")
			var pp_t: Vector2 = _proj_tile(cam3d, doc, pp_i, 0.20)
			var np_t: Vector2 = _proj_tile(cam3d, doc, np_i, 0.40)
			if pp_t.x > -900.0 and np_t.x > -900.0:
				ctrl.draw_line(pp_t, np_t, Color(jcol.r, jcol.g, jcol.b, 0.85), 2.0, true)
				if f_ui != null:
					ctrl.draw_string(f_ui, pp_t + Vector2(-16.0, -8.0), "PLATE", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, jcol)
				_draw_pill(ctrl, f_disp, np_t + Vector2(0.0, -10.0), "GALE" if is_gale else "FLAME", 9, Color(0.08, 0.09, 0.13, 0.86), jcol, jcol)
			var jdir: Vector2i = _to_vec2i(tr0.get("jet_dir", Vector2i(0, 1)))
			if jdir != Vector2i.ZERO and np_t.x > -900.0:
				var jt_t: Vector2 = _proj_tile(cam3d, doc, np_i + jdir, 0.34)
				if jt_t.x > -900.0:
					_draw_arrow(ctrl, np_t, jt_t, jcol, 2.0, 6.0)

	# Clockwork Obstacles + Lanes + Switch/Pulley Wires + SEAL_LOCK -> EXIT
	for ob_raw in doc.get("obstacles", []):
		if not (ob_raw is Dictionary):
			continue
		var ob0: Dictionary = ob_raw as Dictionary
		var ok: String = str(ob0.get("kind", "FLAME_VENT"))
		var odef: Dictionary = Schema.get_obstacle_def(ok)
		var ocol: Color = odef["color"] as Color
		var active_now: bool = Schema._passes_diff(ob0, diff)
		var alpha_m: float = 0.88 if active_now else 0.26
		var op: Vector2i = _to_vec2i(ob0.get("pos", Vector2i(-1, -1)))
		var odir: Vector2i = _to_vec2i(ob0.get("dir", Vector2i(1, 0)))
		if odir == Vector2i.ZERO:
			odir = Vector2i(1, 0)
		var olen: int = maxi(1, int(ob0.get("length", 1)))
		var oid: String = str(ob0.get("id", ""))
		var is_sel: bool = (selected_obs_id != "" and oid == selected_obs_id)

		if LANE_OBSTACLES.has(ok):
			for li in range(olen):
				var ltp: Vector2i = op + odir * li
				if not _in_bounds(ltp, mw, mh):
					break
				_draw_tile_quad_3d(ctrl, cam3d, doc, ltp, Color(ocol.r, ocol.g, ocol.b, 0.16 * alpha_m), Color(1.0, 1.0, 1.0, 0.95) if (is_sel and li == 0) else Color(ocol.r, ocol.g, ocol.b, 0.78 * alpha_m), 2.4 if is_sel else 1.4, 0.11)
		else:
			_draw_tile_quad_3d(ctrl, cam3d, doc, op, Color(ocol.r, ocol.g, ocol.b, 0.22 * alpha_m), Color(1.0, 1.0, 1.0, 0.95) if is_sel else Color(ocol.r, ocol.g, ocol.b, 0.85 * alpha_m), 2.6 if is_sel else 1.8, 0.11)

		var o_sc: Vector2 = _proj_tile(cam3d, doc, op, 0.38)
		if o_sc.x > -900.0:
			var d_tag: String = ""
			var lo_d: int = int(ob0.get("min_diff", 1))
			if lo_d == 2:
				d_tag = " [H+]"
			elif lo_d == 3:
				d_tag = " [A]"
			var tag_s: String = "%s%s" % [str(odef["short"]), d_tag]
			if f_disp != null:
				ctrl.draw_string(f_disp, o_sc + Vector2(-22.0, -10.0), tag_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(ocol.r, ocol.g, ocol.b, alpha_m))
			if PERIODIC_OBSTACLES.has(ok) and f_ui != null:
				var sub_s: String = "%.1fs φ%.1f" % [float(ob0.get("period", 3.2)), float(ob0.get("phase", 0.0))]
				ctrl.draw_string(f_ui, o_sc + Vector2(-22.0, 2.0), sub_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.86, 0.90, 0.96, 0.85 * alpha_m))

		var swp: Vector2i = _to_vec2i(ob0.get("linked_switch_pos", Vector2i(-1, -1)))
		if swp != Vector2i(-1, -1) and swp.x >= 0 and swp.y >= 0:
			var sw_sc: Vector2 = _proj_tile(cam3d, doc, swp, 0.22)
			if sw_sc.x > -900.0 and o_sc.x > -900.0:
				if ok == "SABOTEUR_PULLEY":
					_draw_tile_quad_3d(ctrl, cam3d, doc, swp, Color(0.22, 0.74, 0.97, 0.22 * alpha_m), Color(0.49, 0.83, 0.99, 0.92 * alpha_m), 1.8, 0.12)
					_draw_arrow(ctrl, o_sc, sw_sc, Color(0.22, 0.74, 0.97, 0.88 * alpha_m), 2.2, 8.0)
					if f_ui != null:
						ctrl.draw_string(f_ui, sw_sc + Vector2(-18.0, -8.0), "PULLEY", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#bae6fd"))
				else:
					_draw_tile_quad_3d(ctrl, cam3d, doc, swp, Color(0.75, 0.52, 0.98, 0.20 * alpha_m), Color(0.78, 0.56, 1.0, 0.90 * alpha_m), 1.8, 0.12)
					ctrl.draw_line(sw_sc, o_sc, Color(0.78, 0.56, 1.0, 0.86 * alpha_m), 2.0, true)
					if f_ui != null:
						ctrl.draw_string(f_ui, sw_sc + Vector2(-18.0, -8.0), "SWITCH", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#e9d5ff"))
		elif ok == "SEAL_LOCK":
			var exit_sc: Vector2 = _proj_tile(cam3d, doc, exit_p, 0.28)
			if exit_sc.x > -900.0 and o_sc.x > -900.0:
				_draw_dashed_line(ctrl, o_sc, exit_sc, Color(0.18, 0.84, 0.75, 0.72 * alpha_m), 2.0, 8.0, 4.0)

	# Guards + Patrol Splines + Overseer Crowns + Difficulty / Caster Elem tags
	for mon_raw in doc.get("monsters", []):
		if not (mon_raw is Dictionary):
			continue
		var mon0: Dictionary = mon_raw as Dictionary
		var active_m: bool = Schema._passes_diff(mon0, diff)
		var a_m: float = 0.92 if active_m else 0.25
		var mid: String = str(mon0.get("id", ""))
		var is_sel_m: bool = (selected_mon_id != "" and mid == selected_mon_id)
		var mp: Vector2i = _to_vec2i(mon0.get("pos", Vector2i(-1, -1)))
		if is_sel_m and _in_bounds(mp, mw, mh):
			_draw_tile_quad_3d(ctrl, cam3d, doc, mp, Color(0.98, 0.80, 0.18, 0.18), Color("#ffffff"), 2.6, 0.14)
		var m_sc: Vector2 = _proj_tile(cam3d, doc, mp, 0.32)
		var pts: Array = mon0.get("patrol_pts", []) as Array
		if pts.size() >= 2:
			var line_pts := PackedVector2Array()
			for wi in range(pts.size()):
				var wp_i: Vector2i = _to_vec2i(pts[wi])
				var wp_sc: Vector2 = _proj_tile(cam3d, doc, wp_i, 0.16)
				if wp_sc.x > -900.0:
					line_pts.append(wp_sc)
					ctrl.draw_circle(wp_sc, 5.5 if is_sel_m else 4.0, Color(0.98, 0.78, 0.22, a_m))
					if f_ui != null:
						ctrl.draw_string(f_ui, wp_sc + Vector2(-3.0, 4.0), str(wi + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.05, 0.05, 0.08, a_m))
			if line_pts.size() >= 2:
				line_pts.append(line_pts[0])
				ctrl.draw_polyline(line_pts, Color(0.98, 0.78, 0.22, 0.72 * a_m), 2.2 if is_sel_m else 1.5, true)
		if m_sc.x > -900.0 and f_disp != null:
			var lo_md: int = int(mon0.get("min_diff", 1))
			var hi_md: int = int(mon0.get("max_diff", 3))
			var dm_tag: String = ""
			if lo_md == 1 and hi_md == 1:
				dm_tag = " [S]"
			elif lo_md == 2 and hi_md == 3:
				dm_tag = " [H+]"
			elif lo_md == 3:
				dm_tag = " [A]"
			var celem: String = str(mon0.get("caster_elem", ""))
			var ce_tag: String = ""
			if celem == "FIRE":
				ce_tag = " [F]"
			elif celem == "LIGHTNING":
				ce_tag = " [L]"
			var vip_s: String = "VIP " if bool(mon0.get("is_overseer", false)) else ""
			var mcol: Color = Color("#fde047") if bool(mon0.get("is_overseer", false)) else Color("#fca5a5")
			ctrl.draw_string(f_disp, m_sc + Vector2(-28.0, -26.0), "%s%s%s%s" % [vip_s, str(mon0.get("archetype", "FOE")).substr(0, 6), ce_tag, dm_tag], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(mcol.r, mcol.g, mcol.b, a_m))

func _draw_validator_and_penalty_pins(ctrl: Control, cam3d: Camera3D, doc: Dictionary, validation_issues: Array, map_score: Dictionary, f_disp: Font) -> void:
	for iss_raw in validation_issues:
		if not (iss_raw is Dictionary):
			continue
		var iss: Dictionary = iss_raw as Dictionary
		var sev: String = str(iss.get("sev", "OK"))
		if sev == "OK" or sev == "INFO":
			continue
		var ip: Vector2i = _to_vec2i(iss.get("pos", Vector2i(-1, -1)))
		if ip.x < 0 or ip.y < 0:
			continue
		var i_sc: Vector2 = _proj_tile(cam3d, doc, ip, 0.55)
		if i_sc.x > -900.0:
			var ic: Color = Color("#ef4444") if sev == "ERROR" else Color("#f59e0b")
			ctrl.draw_circle(i_sc, 8.0, Color(ic.r, ic.g, ic.b, 0.88))
			if f_disp != null:
				ctrl.draw_string(f_disp, i_sc + Vector2(-3.0, 4.0), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#0f172a"))
	for pen_raw in map_score.get("penalties", []):
		if not (pen_raw is Dictionary):
			continue
		var pen: Dictionary = pen_raw as Dictionary
		var pp_e: Vector2i = _to_vec2i(pen.get("pos", Vector2i(-1, -1)))
		if pp_e.x < 0 or pp_e.y < 0:
			continue
		_draw_tile_quad_3d(ctrl, cam3d, doc, pp_e, Color(0.95, 0.22, 0.34, 0.26), Color("#f43f5e"), 2.4, 0.16)
		var p_sc: Vector2 = _proj_tile(cam3d, doc, pp_e, 0.65)
		if p_sc.x > -900.0 and f_disp != null:
			ctrl.draw_string(f_disp, p_sc + Vector2(-18.0, -8.0), "-%d" % int(pen.get("pts", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#fda4af"))

# ==============================================================================
# Layer 2: Tier-0 Drag / Shape / Marquee / Stamp Ghost Previews
# ==============================================================================

func _draw_tier0_previews(
	ctrl: Control,
	cam3d: Camera3D,
	doc: Dictionary,
	hover_tile: Vector2i,
	active_brush: String,
	brush_size: int,
	tool_mode: String,
	drag_start: Vector2i,
	pending_stroke: Variant,
	marquee_rect: Rect2i,
	active_stamp: Dictionary,
	stamp_preview: Dictionary,
	stamp_rot: int,
	stamp_flip_x: bool,
	now_s: float,
	f_disp: Font
) -> void:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var bcol: Color = _brush_preview_color(active_brush)
	var bfill := Color(bcol.r, bcol.g, bcol.b, 0.30)
	var bborder := Color(bcol.r, bcol.g, bcol.b, 0.88)

	# Pending stroke tiles (Array or Dictionary of Vector2i)
	var drew_stroke: int = 0
	if pending_stroke is Array:
		for pt_raw in (pending_stroke as Array):
			var pt: Vector2i = _to_vec2i(pt_raw)
			if _in_bounds(pt, mw, mh):
				_draw_tile_quad_3d(ctrl, cam3d, doc, pt, bfill, bborder, 1.5, 0.13)
				drew_stroke += 1
	elif pending_stroke is Dictionary:
		for pt_k in (pending_stroke as Dictionary).keys():
			var pt: Vector2i = _to_vec2i(pt_k)
			if _in_bounds(pt, mw, mh):
				_draw_tile_quad_3d(ctrl, cam3d, doc, pt, bfill, bborder, 1.5, 0.13)
				drew_stroke += 1

	# Active LINE / RECT drag preview & dimensions label
	if (tool_mode == "LINE" or tool_mode == "RECT") and drag_start.x >= 0 and hover_tile.x >= 0 and _in_bounds(hover_tile, mw, mh):
		var dx: int = absi(hover_tile.x - drag_start.x) + 1
		var dy: int = absi(hover_tile.y - drag_start.y) + 1
		if drew_stroke == 0:
			var shape_tiles: Array[Vector2i] = []
			if tool_mode == "LINE":
				shape_tiles = _bresenham_line(drag_start, hover_tile)
			else:
				var x0: int = mini(drag_start.x, hover_tile.x)
				var x1: int = maxi(drag_start.x, hover_tile.x)
				var y0: int = mini(drag_start.y, hover_tile.y)
				var y1: int = maxi(drag_start.y, hover_tile.y)
				for ry in range(y0, y1 + 1):
					for rx in range(x0, x1 + 1):
						shape_tiles.append(Vector2i(rx, ry))
			var cap_draw: int = 0
			for st in shape_tiles:
				if cap_draw >= 900:
					break
				if _in_bounds(st, mw, mh):
					if brush_size > 1 and tool_mode == "LINE":
						for ft in _footprint_tiles(doc, st, active_brush, brush_size):
							_draw_tile_quad_3d(ctrl, cam3d, doc, ft, bfill, bborder, 1.3, 0.13)
					else:
						_draw_tile_quad_3d(ctrl, cam3d, doc, st, bfill, bborder, 1.4, 0.13)
					cap_draw += 1

		var dim_txt: String = ("%d×%d" % [dx, dy]) if tool_mode == "RECT" else ("LINE %dt" % maxi(dx, dy))
		var mid_t := Vector2(float(drag_start.x + hover_tile.x) * 0.5 + 0.5, float(drag_start.y + hover_tile.y) * 0.5 + 0.5)
		var mid_sc: Vector2 = _proj_tile_f(cam3d, mid_t, _tile_elev(doc, hover_tile), 0.42)
		if mid_sc.x > -900.0:
			_draw_pill(ctrl, f_disp, mid_sc + Vector2(0.0, -14.0), dim_txt, 10, Color(0.06, 0.09, 0.15, 0.90), bborder, Color("#f8fafc"))

	# Marquee selection rectangle
	if marquee_rect.size.x > 0 and marquee_rect.size.y > 0:
		var pulse: float = 0.72 + 0.25 * sin(now_s * 5.0)
		var mc := Color(0.22, 0.85, 1.0, pulse)
		var m_el: int = _tile_elev(doc, marquee_rect.position + marquee_rect.size / 2)
		var my: float = Builder.elev_to_y(m_el) + 0.18
		var x0: float = float(marquee_rect.position.x) * TILE_3D
		var z0: float = float(marquee_rect.position.y) * TILE_3D
		var x1: float = float(marquee_rect.position.x + marquee_rect.size.x) * TILE_3D
		var z1: float = float(marquee_rect.position.y + marquee_rect.size.y) * TILE_3D
		var corners: Array[Vector3] = [Vector3(x0, my, z0), Vector3(x1, my, z0), Vector3(x1, my, z1), Vector3(x0, my, z1)]
		var pts := PackedVector2Array()
		var ok: bool = true
		for c3 in corners:
			if cam3d.is_position_behind(c3):
				ok = false
				break
			pts.append(cam3d.unproject_position(c3))
		if ok:
			ctrl.draw_colored_polygon(pts, Color(0.22, 0.85, 1.0, 0.12))
			for ei in range(4):
				_draw_dashed_line(ctrl, pts[ei], pts[(ei + 1) % 4], mc, 2.4, 8.0, 4.0)
			_draw_pill(ctrl, f_disp, pts[0] + Vector2(28.0, -12.0), "SEL %d×%d" % [marquee_rect.size.x, marquee_rect.size.y], 10, Color(0.04, 0.11, 0.18, 0.90), Color("#38bdf8"), Color("#e0f2fe"))

	# Active stamp footprint preview (uses pre-transformed preview if supplied, else active_stamp directly)
	if tool_mode == "STAMP" and _in_bounds(hover_tile, mw, mh):
		var use_transformed: bool = not stamp_preview.is_empty()
		var stamp_d: Dictionary = stamp_preview if use_transformed else active_stamp
		if not stamp_d.is_empty():
			var sw: int = maxi(1, int(stamp_d.get("w", 1)))
			var sh: int = maxi(1, int(stamp_d.get("h", 1)))
			var apply_xform: bool = (not use_transformed) and ((stamp_rot % 4) != 0 or stamp_flip_x)
			var out_w: int = sh if (apply_xform and (absi(stamp_rot) % 2) == 1) else sw
			var out_h: int = sw if (apply_xform and (absi(stamp_rot) % 2) == 1) else sh
			var origin: Vector2i = hover_tile - Vector2i(int(out_w / 2), int(out_h / 2))
			_draw_stamp_ghost(ctrl, cam3d, doc, stamp_d, origin, sw, sh, out_w, out_h, apply_xform, stamp_rot, stamp_flip_x, f_disp)

func _draw_stamp_ghost(
	ctrl: Control,
	cam3d: Camera3D,
	doc: Dictionary,
	stamp_d: Dictionary,
	origin: Vector2i,
	sw: int,
	sh: int,
	out_w: int,
	out_h: int,
	apply_xform: bool,
	rot_cw: int,
	flip_x: bool,
	f_disp: Font
) -> void:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	# Tiles
	for td_raw in stamp_d.get("tiles", []):
		if not (td_raw is Dictionary):
			continue
		var td: Dictionary = td_raw as Dictionary
		var lp: Vector2i = _to_vec2i(td.get("pos", Vector2i.ZERO))
		if apply_xform:
			lp = _xform_local_pt(lp, sw, sh, rot_cw, flip_x)
		var wp: Vector2i = origin + lp
		if not _in_bounds(wp, mw, mh):
			continue
		var tc := Color(0.45, 0.78, 0.96, 0.30)
		var tb := Color(0.58, 0.86, 1.0, 0.72)
		if td.has("wall") and str(td.get("wall", "")) != "":
			tc = Color(0.39, 0.46, 0.55, 0.52)
			tb = Color(0.78, 0.84, 0.92, 0.90)
		elif bool(td.get("chasm", false)):
			tc = Color(0.06, 0.10, 0.22, 0.58)
			tb = Color(0.22, 0.62, 0.92, 0.82)
		elif bool(td.get("bridge", false)):
			tc = Color(0.71, 0.33, 0.04, 0.45)
			tb = Color(0.96, 0.62, 0.18, 0.85)
		elif td.has("surface") and str(td.get("surface", "")) != "":
			var sf: String = str(td.get("surface", ""))
			if sf == "OIL":
				tc = Color(0.58, 0.20, 0.92, 0.42); tb = Color("#c084fc")
			elif sf == "ACID":
				tc = Color(0.52, 0.80, 0.09, 0.42); tb = Color("#a3e635")
			else:
				tc = Color(0.14, 0.68, 0.92, 0.42); tb = Color("#67e8f9")
		_draw_tile_quad_3d(ctrl, cam3d, doc, wp, tc, tb, 1.3, 0.15)

	# Obstacles & switch links (orange / yellow)
	for ob_raw in stamp_d.get("obstacles", []):
		if not (ob_raw is Dictionary):
			continue
		var ob: Dictionary = ob_raw as Dictionary
		var lp: Vector2i = _to_vec2i(ob.get("pos", Vector2i.ZERO))
		var od: Vector2i = _to_vec2i(ob.get("dir", Vector2i(1, 0)))
		if apply_xform:
			lp = _xform_local_pt(lp, sw, sh, rot_cw, flip_x)
			od = _xform_local_dir(od, rot_cw, flip_x)
		var wp: Vector2i = origin + lp
		var olen: int = maxi(1, int(ob.get("length", 1)))
		var ok: String = str(ob.get("kind", ""))
		if LANE_OBSTACLES.has(ok):
			for li in range(olen):
				var ltp: Vector2i = wp + od * li
				if _in_bounds(ltp, mw, mh):
					_draw_tile_quad_3d(ctrl, cam3d, doc, ltp, Color(0.98, 0.50, 0.14, 0.34), Color("#fb923c"), 1.8, 0.18)
		elif _in_bounds(wp, mw, mh):
			_draw_tile_quad_3d(ctrl, cam3d, doc, wp, Color(0.98, 0.50, 0.14, 0.44), Color("#fb923c"), 2.0, 0.18)
		if ob.has("linked_switch_pos"):
			var swp: Vector2i = _to_vec2i(ob.get("linked_switch_pos", Vector2i(-1, -1)))
			if swp.x >= 0 and swp.y >= 0:
				if apply_xform:
					swp = _xform_local_pt(swp, sw, sh, rot_cw, flip_x)
				var a_sc: Vector2 = _proj_tile(cam3d, doc, wp, 0.28)
				var b_sc: Vector2 = _proj_tile(cam3d, doc, origin + swp, 0.28)
				if a_sc.x > -900.0 and b_sc.x > -900.0:
					_draw_dashed_line(ctrl, a_sc, b_sc, Color("#fde047"), 1.8, 6.0, 3.0)

	# Traps & plate->nozzle wires
	for tr_raw in stamp_d.get("traps", []):
		if not (tr_raw is Dictionary):
			continue
		var tr: Dictionary = tr_raw as Dictionary
		var lp: Vector2i = _to_vec2i(tr.get("pos", Vector2i.ZERO))
		if apply_xform:
			lp = _xform_local_pt(lp, sw, sh, rot_cw, flip_x)
		var wp: Vector2i = origin + lp
		if _in_bounds(wp, mw, mh):
			_draw_tile_quad_3d(ctrl, cam3d, doc, wp, Color(0.96, 0.62, 0.04, 0.36), Color("#f59e0b"), 1.6, 0.17)
		if tr.has("nozzle_pos"):
			var np: Vector2i = _to_vec2i(tr.get("nozzle_pos", Vector2i(-1, -1)))
			if np.x >= 0 and np.y >= 0:
				if apply_xform:
					np = _xform_local_pt(np, sw, sh, rot_cw, flip_x)
				var a_sc: Vector2 = _proj_tile(cam3d, doc, wp, 0.25)
				var b_sc: Vector2 = _proj_tile(cam3d, doc, origin + np, 0.35)
				if a_sc.x > -900.0 and b_sc.x > -900.0:
					_draw_dashed_line(ctrl, a_sc, b_sc, Color("#fde047"), 1.8, 6.0, 3.0)

	# Chandeliers (yellow)
	for ch_raw in stamp_d.get("chandeliers", []):
		if not (ch_raw is Dictionary):
			continue
		var ch: Dictionary = ch_raw as Dictionary
		var cp: Vector2i = _to_vec2i(ch.get("pos", Vector2i.ZERO))
		var wp_c: Vector2i = _to_vec2i(ch.get("winch_pos", cp))
		if apply_xform:
			cp = _xform_local_pt(cp, sw, sh, rot_cw, flip_x)
			wp_c = _xform_local_pt(wp_c, sw, sh, rot_cw, flip_x)
		var a_sc: Vector2 = _proj_tile(cam3d, doc, origin + cp, 0.38)
		var b_sc: Vector2 = _proj_tile(cam3d, doc, origin + wp_c, 0.25)
		if a_sc.x > -900.0 and b_sc.x > -900.0:
			_draw_dashed_line(ctrl, a_sc, b_sc, Color("#fde047"), 2.0, 6.0, 3.0)

	# Guards (red)
	for mon_raw in stamp_d.get("monsters", []):
		if not (mon_raw is Dictionary):
			continue
		var mon: Dictionary = mon_raw as Dictionary
		var lp: Vector2i = _to_vec2i(mon.get("pos", Vector2i.ZERO))
		if apply_xform:
			lp = _xform_local_pt(lp, sw, sh, rot_cw, flip_x)
		var wp: Vector2i = origin + lp
		if _in_bounds(wp, mw, mh):
			_draw_tile_quad_3d(ctrl, cam3d, doc, wp, Color(0.95, 0.25, 0.36, 0.45), Color("#f43f5e"), 2.2, 0.19)

	# Props (sky/violet)
	for pr_raw in stamp_d.get("props", []):
		if not (pr_raw is Dictionary):
			continue
		var pr: Dictionary = pr_raw as Dictionary
		var lp: Vector2i = _to_vec2i(pr.get("pos", Vector2i.ZERO))
		if apply_xform:
			lp = _xform_local_pt(lp, sw, sh, rot_cw, flip_x)
		var wp: Vector2i = origin + lp
		if _in_bounds(wp, mw, mh):
			_draw_tile_quad_3d(ctrl, cam3d, doc, wp, Color(0.65, 0.55, 0.98, 0.38), Color("#c4b5fd"), 1.6, 0.18)

	# Stamp bounding outline + label
	var el_c: int = _tile_elev(doc, origin + Vector2i(int(out_w / 2), int(out_h / 2)))
	var by: float = Builder.elev_to_y(el_c) + 0.20
	var x0: float = float(origin.x) * TILE_3D
	var z0: float = float(origin.y) * TILE_3D
	var x1: float = float(origin.x + out_w) * TILE_3D
	var z1: float = float(origin.y + out_h) * TILE_3D
	var c3: Array[Vector3] = [Vector3(x0, by, z0), Vector3(x1, by, z0), Vector3(x1, by, z1), Vector3(x0, by, z1)]
	var pts := PackedVector2Array()
	var ok_b: bool = true
	for v3 in c3:
		if cam3d.is_position_behind(v3):
			ok_b = false
			break
		pts.append(cam3d.unproject_position(v3))
	if ok_b:
		for ei in range(4):
			_draw_dashed_line(ctrl, pts[ei], pts[(ei + 1) % 4], Color("#fde047"), 2.2, 8.0, 4.0)
		var lbl: String = "%s (%d×%d)" % [str(stamp_d.get("label", "STAMP")), out_w, out_h]
		_draw_pill(ctrl, f_disp, pts[0] + Vector2(float(lbl.length()) * 2.8, -14.0), lbl, 10, Color(0.10, 0.08, 0.03, 0.90), Color("#fde047"), Color("#fef08a"))

# ==============================================================================
# Layer 3: Bypass & Route Lens
# ==============================================================================

func _draw_routes_lens(ctrl: Control, cam3d: Camera3D, doc: Dictionary, spatial: Dictionary, now_s: float, f_disp: Font) -> void:
	var dpaths: Array = spatial.get("distinct_paths", []) as Array
	for pi in range(mini(dpaths.size(), 4)):
		var path_raw: Variant = dpaths[pi]
		if not (path_raw is Array):
			continue
		var path_arr: Array = path_raw as Array
		if path_arr.size() < 2:
			continue
		var sc := PackedVector2Array()
		for pt_raw in path_arr:
			var sp: Vector2 = _proj_tile(cam3d, doc, _to_vec2i(pt_raw), 0.14 + float(pi) * 0.02)
			if sp.x > -900.0:
				sc.append(sp)
		if sc.size() >= 2:
			ctrl.draw_polyline(sc, ROUTE_COLORS[pi % ROUTE_COLORS.size()], 5.0, true)

	var bp_raw: Variant = spatial.get("bypass_path", [])
	var bp_cost: int = int(spatial.get("bypass_cost", -1))
	if bp_raw is Array and (bp_raw as Array).size() >= 2 and bp_cost >= 0:
		var bp_arr: Array = bp_raw as Array
		var bsc := PackedVector2Array()
		for pt_raw in bp_arr:
			var sp: Vector2 = _proj_tile(cam3d, doc, _to_vec2i(pt_raw), 0.24)
			if sp.x > -900.0:
				bsc.append(sp)
		if bsc.size() >= 2:
			var mid_s: Vector2 = bsc[int(bsc.size() / 2)]
			if bp_cost == 0:
				var pulse: float = 0.70 + 0.28 * sin(now_s * 6.0)
				ctrl.draw_polyline(bsc, Color(0.96, 0.18, 0.30, 0.30 * pulse), 9.0, true)
				ctrl.draw_polyline(bsc, Color(1.0, 0.28, 0.40, pulse), 3.8, true)
				_draw_pill(ctrl, f_disp, mid_s + Vector2(0.0, -14.0), "BYPASS 0 (CHEESE)", 10, Color(0.24, 0.03, 0.06, 0.92), Color("#fb7185"), Color("#ffe4e6"))
			else:
				var amb := Color(0.98, 0.68, 0.12, 0.88)
				for si in range(bsc.size() - 1):
					_draw_dashed_line(ctrl, bsc[si], bsc[si + 1], amb, 3.0, 8.0, 5.0)
				_draw_pill(ctrl, f_disp, mid_s + Vector2(0.0, -14.0), "ROUTE COST %d" % bp_cost, 10, Color(0.18, 0.11, 0.02, 0.90), Color("#f59e0b"), Color("#fef3c7"))

# ==============================================================================
# Layer 4: LOS-Clipped Guard Vision Lens
# ==============================================================================

func _draw_vision_lens(ctrl: Control, cam3d: Camera3D, doc: Dictionary, diff: int, timeline_t: float, now_s: float, f_disp: Font, vp_size: Vector2) -> void:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {}) as Dictionary
	var doors: Dictionary = doc.get("doors", {}) as Dictionary
	var diff_cfg: Dictionary = Schema.get_difficulty_cfg(diff)
	var vis_mult: float = float(diff_cfg.get("enemy_vision_mult", 1.0))
	var lit_r: float = VISION_LIT_TILES * vis_mult
	var dark_r: float = VISION_DARK_TILES * vis_mult

	var spawn_p: Vector2i = _to_vec2i(doc.get("player_pos", Vector2i(-99, -99)))
	var winches: Array[Vector2i] = []
	for ch_raw in doc.get("chandeliers", []):
		if ch_raw is Dictionary:
			var wp: Vector2i = _to_vec2i((ch_raw as Dictionary).get("winch_pos", Vector2i(-99, -99)))
			if wp.x >= 0 and wp.y >= 0:
				winches.append(wp)

	var spawn_warned: bool = false
	var warned_winches: Dictionary = {}
	var flash: float = 0.55 + 0.45 * sin(now_s * 9.0)

	for mon_raw in doc.get("monsters", []):
		if not (mon_raw is Dictionary):
			continue
		var mon0: Dictionary = mon_raw as Dictionary
		if not Schema._passes_diff(mon0, diff):
			continue

		var pose: Dictionary = _sample_guard_pose(mon0, timeline_t)
		var g_pos_f: Vector2 = pose["pos_f"] as Vector2
		var facing: Vector2 = pose["facing"] as Vector2
		var g_tile := Vector2i(int(floor(g_pos_f.x)), int(floor(g_pos_f.y)))
		var g_elev: int = _tile_elev(doc, g_tile)
		var orig_sc: Vector2 = _proj_tile_f(cam3d, g_pos_f, g_elev, 0.12)
		if orig_sc.x <= -900.0 or not _pt_near_vp(orig_sc, vp_size, 520.0):
			continue

		var base_ang: float = atan2(facing.y, facing.x)
		var lit_pts := PackedVector2Array()
		var dark_pts := PackedVector2Array()
		var all_ok: bool = true

		for ri in range(VISION_RAYS):
			var frac: float = float(ri) / float(VISION_RAYS - 1)
			var ang: float = base_ang + lerpf(-VISION_HALF_ANGLE, VISION_HALF_ANGLE, frac)
			var rdir := Vector2(cos(ang), sin(ang))
			var hit_d: float = _raycast_vision(g_pos_f, rdir, lit_r, walls, doors, mw, mh)
			var lp_sc: Vector2 = _proj_tile_f(cam3d, g_pos_f + rdir * hit_d, g_elev, 0.12)
			var dp_sc: Vector2 = _proj_tile_f(cam3d, g_pos_f + rdir * minf(hit_d, dark_r), g_elev, 0.13)
			if lp_sc.x <= -900.0 or dp_sc.x <= -900.0:
				all_ok = false
				break
			lit_pts.append(lp_sc)
			dark_pts.append(dp_sc)

		# Check Spawn & Chandelier winch detection alerts
		var hit_alert: bool = false
		if spawn_p.x >= 0 and _is_tile_in_vision(doc, g_pos_f, g_tile, facing, lit_r, spawn_p):
			hit_alert = true
			spawn_warned = true
		for wp in winches:
			if _is_tile_in_vision(doc, g_pos_f, g_tile, facing, lit_r, wp):
				hit_alert = true
				warned_winches[wp] = true

		if all_ok and lit_pts.size() == VISION_RAYS:
			var fill_c: Color = Color(0.98, 0.16, 0.28, 0.18 + 0.14 * flash) if hit_alert else Color(0.96, 0.28, 0.36, 0.14)
			var rim_c: Color = Color(1.0, 0.24, 0.38, 0.65 + 0.35 * flash) if hit_alert else Color(0.98, 0.44, 0.48, 0.56)
			# Draw as individual fan triangles so concave wall-clipped cones always triangulate cleanly
			for ri in range(VISION_RAYS - 1):
				var p1: Vector2 = lit_pts[ri]
				var p2: Vector2 = lit_pts[ri + 1]
				if absf((p1 - orig_sc).cross(p2 - orig_sc)) > 0.25:
					ctrl.draw_colored_polygon(PackedVector2Array([orig_sc, p1, p2]), fill_c)
			ctrl.draw_line(orig_sc, lit_pts[0], rim_c, 1.5, true)
			ctrl.draw_line(orig_sc, lit_pts[VISION_RAYS - 1], rim_c, 1.5, true)
			ctrl.draw_polyline(lit_pts, rim_c, 1.7, true)
			# Dashed inner dark/smoke range arc (3.0t * mult)
			var dark_c := Color(0.99, 0.74, 0.36, 0.58)
			for ri in range(VISION_RAYS - 1):
				_draw_dashed_line(ctrl, dark_pts[ri], dark_pts[ri + 1], dark_c, 1.3, 5.0, 4.0)

		# 1.25t 360-deg proximity bump ring
		_draw_ground_ring_f_3d(ctrl, cam3d, g_pos_f, g_elev, VISION_PROX_TILES, Color(0.98, 0.44, 0.44, 0.46), 1.3)

		# Moving patrol ghost marker when scrubbing timeline
		if timeline_t > 0.001 and (mon0.get("patrol_pts", []) as Array).size() >= 2:
			ctrl.draw_circle(orig_sc, 6.5, Color(0.98, 0.28, 0.38, 0.85))
			ctrl.draw_arc(orig_sc, 8.5, 0.0, TAU, 16, Color("#fef08a"), 1.6, true)

	if spawn_warned:
		var s_sc: Vector2 = _proj_tile(cam3d, doc, spawn_p, 0.58)
		if s_sc.x > -900.0:
			ctrl.draw_arc(s_sc, 16.0 + 3.0 * flash, 0.0, TAU, 24, Color(1.0, 0.18, 0.30, 0.65 + 0.35 * flash), 2.8, true)
			_draw_pill(ctrl, f_disp, s_sc + Vector2(0.0, -24.0), "SPAWN SEEN!", 10, Color(0.32, 0.02, 0.06, 0.94), Color("#fb7185"), Color("#ffe4e6"))
	for wp_k in warned_winches.keys():
		var wp_v: Vector2i = wp_k as Vector2i
		var w_sc: Vector2 = _proj_tile(cam3d, doc, wp_v, 0.48)
		if w_sc.x > -900.0:
			ctrl.draw_arc(w_sc, 13.0 + 2.5 * flash, 0.0, TAU, 20, Color(1.0, 0.18, 0.30, 0.65 + 0.35 * flash), 2.4, true)
			_draw_pill(ctrl, f_disp, w_sc + Vector2(0.0, -20.0), "WINCH SEEN!", 9, Color(0.32, 0.02, 0.06, 0.92), Color("#fb7185"), Color("#ffe4e6"))

func _sample_guard_pose(mon0: Dictionary, timeline_t: float) -> Dictionary:
	var mp: Vector2i = _to_vec2i(mon0.get("pos", Vector2i(0, 0)))
	var pos_f := Vector2(float(mp.x) + 0.5, float(mp.y) + 0.5)
	var facing := Vector2(-1.0, 0.0)
	if mon0.has("facing_dir") and mon0["facing_dir"] is Vector2:
		var fd: Vector2 = mon0["facing_dir"] as Vector2
		if fd.length_squared() > 0.01:
			facing = fd.normalized()

	var pts: Array = mon0.get("patrol_pts", []) as Array
	if pts.size() >= 2:
		var p0: Vector2 = Vector2(_to_vec2i(pts[0])) + Vector2(0.5, 0.5)
		var p1: Vector2 = Vector2(_to_vec2i(pts[1])) + Vector2(0.5, 0.5)
		if p1.distance_squared_to(p0) > 0.01:
			facing = (p1 - p0).normalized()
		if timeline_t > 0.001:
			var n: int = pts.size()
			var seg_durs: Array[float] = []
			var total_t: float = 0.0
			for i in range(n):
				var a: Vector2 = Vector2(_to_vec2i(pts[i])) + Vector2(0.5, 0.5)
				var b: Vector2 = Vector2(_to_vec2i(pts[(i + 1) % n])) + Vector2(0.5, 0.5)
				var d: float = a.distance_to(b)
				var move_t: float = d / PATROL_PREVIEW_SPEED
				seg_durs.append(move_t)
				total_t += move_t + PATROL_PREVIEW_WAIT
			if total_t > 0.01:
				var rem: float = fposmod(timeline_t, total_t)
				for i in range(n):
					var a: Vector2 = Vector2(_to_vec2i(pts[i])) + Vector2(0.5, 0.5)
					var b: Vector2 = Vector2(_to_vec2i(pts[(i + 1) % n])) + Vector2(0.5, 0.5)
					var mt: float = seg_durs[i]
					if rem < mt:
						var u: float = clampf(rem / maxf(0.001, mt), 0.0, 1.0)
						pos_f = a.lerp(b, u)
						if b.distance_squared_to(a) > 0.01:
							facing = (b - a).normalized()
						break
					rem -= mt
					if rem < PATROL_PREVIEW_WAIT:
						pos_f = b
						var c: Vector2 = Vector2(_to_vec2i(pts[(i + 2) % n])) + Vector2(0.5, 0.5)
						if c.distance_squared_to(b) > 0.01:
							facing = (c - b).normalized()
						break
					rem -= PATROL_PREVIEW_WAIT
	return {"pos_f": pos_f, "facing": facing}

func _raycast_vision(origin: Vector2, rdir: Vector2, max_r: float, walls: Dictionary, doors: Dictionary, mw: int, mh: int) -> float:
	var step: float = 0.16
	var d: float = step
	var start_t := Vector2i(int(floor(origin.x)), int(floor(origin.y)))
	while d <= max_r:
		var p: Vector2 = origin + rdir * d
		var tp := Vector2i(int(floor(p.x)), int(floor(p.y)))
		if not _in_bounds(tp, mw, mh):
			return maxf(0.0, d - step)
		if tp != start_t:
			if walls.has(tp):
				return maxf(0.0, d - step * 0.5)
			if doors.has(tp) and not bool((doors[tp] as Dictionary).get("open", false)):
				return maxf(0.0, d - step * 0.5)
		d += step
	return max_r

func _is_tile_in_vision(doc: Dictionary, g_pos_f: Vector2, g_tile: Vector2i, facing: Vector2, lit_r: float, target: Vector2i) -> bool:
	var tf := Vector2(float(target.x) + 0.5, float(target.y) + 0.5)
	var diff_v: Vector2 = tf - g_pos_f
	var dist: float = diff_v.length()
	if dist <= VISION_PROX_TILES:
		return _has_clear_los_doc(doc, g_tile, target)
	if dist > lit_r or dist <= 0.01:
		return false
	if diff_v.normalized().dot(facing) < VISION_HALF_COS:
		return false
	return _has_clear_los_doc(doc, g_tile, target)

func _has_clear_los_doc(doc: Dictionary, from_p: Vector2i, to_p: Vector2i) -> bool:
	var walls: Dictionary = doc.get("walls", {}) as Dictionary
	var doors: Dictionary = doc.get("doors", {}) as Dictionary
	var dx: int = absi(to_p.x - from_p.x)
	var dy: int = absi(to_p.y - from_p.y)
	var sx: int = 1 if from_p.x < to_p.x else -1
	var sy: int = 1 if from_p.y < to_p.y else -1
	var err: int = dx - dy
	var cx: int = from_p.x
	var cy: int = from_p.y
	var safety: int = 0
	while (cx != to_p.x or cy != to_p.y) and safety < 32:
		safety += 1
		var e2: int = err * 2
		if e2 > -dy:
			err -= dy
			cx += sx
		if e2 < dx:
			err += dx
			cy += sy
		if cx == to_p.x and cy == to_p.y:
			break
		var cur := Vector2i(cx, cy)
		if walls.has(cur) or (doors.has(cur) and not bool((doors[cur] as Dictionary).get("open", false))):
			return false
	return true

# ==============================================================================
# Layer 5: Rube Goldberg Synergy & Runoff Lens
# ==============================================================================

func _draw_synergy_lens(
	ctrl: Control,
	cam3d: Camera3D,
	doc: Dictionary,
	diff: int,
	spatial: Dictionary,
	hover_tile: Vector2i,
	selected_tile: Vector2i,
	selected_obs_id: String,
	active_brush: String,
	brush_dir: Vector2i,
	now_s: float,
	f_ui: Font,
	f_disp: Font
) -> void:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))

	# 5a. Subtle cached spatial synergy_edges across the floor
	for edge_raw in spatial.get("synergy_edges", []):
		if not (edge_raw is Dictionary):
			continue
		var edge: Dictionary = edge_raw as Dictionary
		var ap: Vector2i = _to_vec2i(edge.get("a", Vector2i(-1, -1)))
		var bp: Vector2i = _to_vec2i(edge.get("b", Vector2i(-1, -1)))
		var kind_s: String = str(edge.get("kind", "")).to_lower()
		var a_sc: Vector2 = _proj_tile(cam3d, doc, ap, 0.16)
		var b_sc: Vector2 = _proj_tile(cam3d, doc, bp, 0.16)
		if a_sc.x <= -900.0 or b_sc.x <= -900.0:
			continue
		var ecol: Color = _synergy_edge_color(kind_s)
		_draw_dashed_line(ctrl, a_sc, b_sc, ecol, 1.5, 6.0, 5.0)
		ctrl.draw_circle((a_sc + b_sc) * 0.5, 2.8, Color(ecol.r, ecol.g, ecol.b, 0.72))

	# 5b. Gather focal tiles (hover + selected)
	var focals: Array[Vector2i] = []
	if _in_bounds(hover_tile, mw, mh):
		focals.append(hover_tile)
	if _in_bounds(selected_tile, mw, mh) and not focals.has(selected_tile):
		focals.append(selected_tile)
	if selected_obs_id != "":
		for ob_raw in doc.get("obstacles", []):
			if ob_raw is Dictionary and str((ob_raw as Dictionary).get("id", "")) == selected_obs_id:
				var op: Vector2i = _to_vec2i((ob_raw as Dictionary).get("pos", Vector2i(-1, -1)))
				if _in_bounds(op, mw, mh) and not focals.has(op):
					focals.append(op)
				break

	var wall_hazards: Dictionary = doc.get("wall_hazards", {}) as Dictionary
	var drawn_keys: Dictionary = {}

	for fp in focals:
		# PRISM prop (or hovering with P_PRISM brush)
		var pr_d: Dictionary = _find_prop_at(doc, fp)
		if not pr_d.is_empty():
			var pk: String = str(pr_d.get("prop_kind", ""))
			if pk == "PRISM" and not drawn_keys.has("prism:" + str(fp)):
				drawn_keys["prism:" + str(fp)] = true
				var ori: String = str(pr_d.get("orientation", "NE"))
				_draw_prism_preview(ctrl, cam3d, doc, fp, ori, f_ui, f_disp)
			elif (pk == "BOULDER" or pk == "OIL_CASK" or pk == "FORGE_ANVIL") and not drawn_keys.has("kick:" + str(fp)):
				drawn_keys["kick:" + str(fp)] = true
				_draw_kick_preview(ctrl, cam3d, doc, fp, pk, f_disp)
		elif fp == hover_tile:
			if active_brush == "P_PRISM" and not drawn_keys.has("prism:" + str(fp)):
				drawn_keys["prism:" + str(fp)] = true
				_draw_prism_preview(ctrl, cam3d, doc, fp, _dir_to_prism_ori(brush_dir), f_ui, f_disp)
			elif active_brush == "P_BOULDER":
				_draw_kick_preview(ctrl, cam3d, doc, fp, "BOULDER", f_disp)
			elif active_brush == "P_OIL_CASK":
				_draw_kick_preview(ctrl, cam3d, doc, fp, "OIL_CASK", f_disp)
			elif active_brush == "P_ANVIL":
				_draw_kick_preview(ctrl, cam3d, doc, fp, "FORGE_ANVIL", f_disp)

		# PRESSURE_PLATE / wall nozzle jet lane
		for tr_raw in doc.get("traps", []):
			if not (tr_raw is Dictionary):
				continue
			var tr0: Dictionary = tr_raw as Dictionary
			if str(tr0.get("kind", "")) != "PRESSURE_PLATE" or not tr0.has("nozzle_pos"):
				continue
			var tp_i: Vector2i = _to_vec2i(tr0.get("pos", Vector2i(-1, -1)))
			var np_i: Vector2i = _to_vec2i(tr0.get("nozzle_pos", Vector2i(-1, -1)))
			if tp_i == fp or np_i == fp:
				var tk: String = "jet:" + str(tp_i) + ":" + str(np_i)
				if not drawn_keys.has(tk):
					drawn_keys[tk] = true
					_draw_plate_jet_preview(ctrl, cam3d, doc, tr0, f_disp)

		# WATER_GRATE / OIL_PIPE downhill runoff
		if wall_hazards.has(fp) and not drawn_keys.has("runoff:" + str(fp)):
			var wh: Dictionary = wall_hazards[fp] as Dictionary
			var wk: String = str(wh.get("kind", ""))
			if wk == "WATER_GRATE" or wk == "OIL_PIPE":
				drawn_keys["runoff:" + str(fp)] = true
				var fdir: Vector2i = _to_vec2i(wh.get("flow_dir", Vector2i(0, 1)))
				_draw_runoff_preview(ctrl, cam3d, doc, fp, fdir, wk == "OIL_PIPE", now_s, f_disp)
		elif fp == hover_tile and (active_brush == "T_WATER_GRATE" or active_brush == "T_OIL_PIPE"):
			_draw_runoff_preview(ctrl, cam3d, doc, fp, brush_dir, active_brush == "T_OIL_PIPE", now_s, f_disp)

		# BELLOWS_DAMPER / SLAG_SLUICE foundry synergy preview
		var ob_d: Dictionary = _find_obstacle_at(doc, fp)
		if not ob_d.is_empty():
			var ok: String = str(ob_d.get("kind", ""))
			if (ok == "BELLOWS_DAMPER" or ok == "SLAG_SLUICE") and not drawn_keys.has("foundry:" + str(ob_d.get("pos", fp))):
				drawn_keys["foundry:" + str(ob_d.get("pos", fp))] = true
				_draw_foundry_synergy_preview(ctrl, cam3d, doc, diff, ob_d, now_s, f_disp)

func _draw_prism_preview(ctrl: Control, cam3d: Camera3D, doc: Dictionary, origin: Vector2i, ori: String, f_ui: Font, f_disp: Font) -> void:
	var cache_k: String = "%d,%d:%s" % [origin.x, origin.y, ori]
	var rays: Array[Dictionary]
	if _prism_cache.has(cache_k):
		rays = _prism_cache[cache_k] as Array[Dictionary]
	else:
		rays = _trace_prism_rays_with_ori(doc, origin, ori, 6)
		if _prism_cache.size() > 16:
			_prism_cache.clear()
		_prism_cache[cache_k] = rays

	# Mirror plate orientation cue on the prism tile
	var arms: Array[Vector2i] = _prism_arms(ori)
	var mid_n: Vector2 = (Vector2(arms[0]) + Vector2(arms[1])).normalized()
	var tang: Vector2 = mid_n.orthogonal() * 0.42
	var center_f := Vector2(float(origin.x) + 0.5, float(origin.y) + 0.5)
	var el_o: int = _tile_elev(doc, origin)
	var m_a: Vector2 = _proj_tile_f(cam3d, center_f - tang, el_o, 0.36)
	var m_b: Vector2 = _proj_tile_f(cam3d, center_f + tang, el_o, 0.36)
	if m_a.x > -900.0 and m_b.x > -900.0:
		ctrl.draw_line(m_a, m_b, Color("#ffffff"), 3.6, true)
	var o_sc: Vector2 = _proj_tile(cam3d, doc, origin, 0.48)
	if o_sc.x > -900.0 and f_ui != null:
		_draw_pill(ctrl, f_ui, o_sc + Vector2(0.0, -14.0), "PRISM %s" % ori.to_upper(), 9, Color(0.04, 0.14, 0.24, 0.90), Color("#38bdf8"), Color("#bae6fd"))

	for ray in rays:
		var pts: Array = ray.get("pts", []) as Array
		var sc := PackedVector2Array()
		for pt_raw in pts:
			var sp: Vector2 = _proj_tile(cam3d, doc, _to_vec2i(pt_raw), 0.34)
			if sp.x > -900.0:
				sc.append(sp)
		if sc.size() >= 2:
			ctrl.draw_polyline(sc, Color(0.22, 0.74, 0.97, 0.34), 6.0, true)
			ctrl.draw_polyline(sc, Color(0.88, 0.96, 1.0, 0.94), 2.2, true)
		for hit_raw in ray.get("hits", []):
			if not (hit_raw is Dictionary):
				continue
			var hit: Dictionary = hit_raw as Dictionary
			var hp: Vector2i = _to_vec2i(hit.get("pos", Vector2i(-1, -1)))
			var hk: String = str(hit.get("kind", ""))
			var h_sc: Vector2 = _proj_tile(cam3d, doc, hp, 0.38)
			if h_sc.x <= -900.0:
				continue
			if hk == "WALL" or hk == "DOOR":
				ctrl.draw_circle(h_sc, 4.0, Color(0.80, 0.86, 0.94, 0.82))
			elif hk == "PRISM":
				_draw_starburst(ctrl, h_sc, 9.0, 4.0, 4, Color("#e0f2fe"))
			elif hk == "GUARD":
				_draw_starburst(ctrl, h_sc, 11.0, 5.0, 6, Color("#f43f5e"))
				_draw_pill(ctrl, f_disp, h_sc + Vector2(0.0, -14.0), str(hit.get("label", "GUARD")), 9, Color(0.26, 0.03, 0.08, 0.90), Color("#fb7185"), Color("#ffe4e6"))
			elif hk == "OIL_CASK" or hk == "BRAZIER" or hk == "GAS":
				_draw_starburst(ctrl, h_sc, 10.0, 4.5, 6, Color("#fb923c"))
				_draw_pill(ctrl, f_disp, h_sc + Vector2(0.0, -13.0), str(hit.get("label", hk)), 9, Color(0.24, 0.09, 0.02, 0.90), Color("#fb923c"), Color("#ffedd5"))
			else:
				_draw_starburst(ctrl, h_sc, 9.5, 4.5, 5, Color("#38bdf8"))
				_draw_pill(ctrl, f_disp, h_sc + Vector2(0.0, -13.0), str(hit.get("label", hk)), 9, Color(0.04, 0.14, 0.22, 0.88), Color("#38bdf8"), Color("#e0f2fe"))

func _draw_plate_jet_preview(ctrl: Control, cam3d: Camera3D, doc: Dictionary, tr0: Dictionary, f_disp: Font) -> void:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {}) as Dictionary
	var doors: Dictionary = doc.get("doors", {}) as Dictionary
	var surfaces: Dictionary = doc.get("surfaces", {}) as Dictionary
	var gases: Dictionary = doc.get("air_gases_init", {}) as Dictionary
	var bridges: Dictionary = doc.get("wooden_bridges", {}) as Dictionary

	var np: Vector2i = _to_vec2i(tr0.get("nozzle_pos", Vector2i(-1, -1)))
	var jdir: Vector2i = _to_vec2i(tr0.get("jet_dir", Vector2i(0, 1)))
	if jdir == Vector2i.ZERO:
		jdir = Vector2i(0, 1)
	var is_gale: bool = (str(tr0.get("jet_kind", "WALL_FLAME_JET")) == "WALL_GALE_VENT")
	var col: Color = Color("#38bdf8") if is_gale else Color("#f97316")

	var last_p: Vector2i = np
	for step_i in range(1, 7):
		var tp: Vector2i = np + jdir * step_i
		if not _in_bounds(tp, mw, mh):
			break
		if walls.has(tp) or (doors.has(tp) and not bool((doors[tp] as Dictionary).get("open", false))):
			break
		last_p = tp
		var fade: float = 1.0 - float(step_i - 1) * 0.08
		_draw_tile_quad_3d(ctrl, cam3d, doc, tp, Color(col.r, col.g, col.b, 0.28 * fade), col, 1.8, 0.16)
		var sf: String = str(surfaces.get(tp, ""))
		var tag: String = ""
		if not is_gale and (sf == "OIL" or gases.has(tp)):
			tag = "IGNITE!"
		elif not is_gale and bridges.has(tp):
			tag = "BURN!"
		elif _has_guard_or_patrol_at(doc, tp):
			tag = "SHOVE!" if is_gale else "SCORCH!"
		if tag != "":
			var t_sc: Vector2 = _proj_tile(cam3d, doc, tp, 0.44)
			if t_sc.x > -900.0:
				_draw_pill(ctrl, f_disp, t_sc + Vector2(0.0, -10.0), tag, 9, Color(0.20, 0.08, 0.02, 0.90), col, Color("#fff7ed"))

	if last_p != np:
		var a_sc: Vector2 = _proj_tile(cam3d, doc, np, 0.32)
		var b_sc: Vector2 = _proj_tile(cam3d, doc, last_p, 0.32)
		if a_sc.x > -900.0 and b_sc.x > -900.0:
			_draw_arrow(ctrl, a_sc, b_sc, col, 2.8, 9.0)

func _cached_runoff(doc: Dictionary, origin: Vector2i, fdir: Vector2i, max_tiles: int = 48) -> Dictionary:
	var cache_k: String = "%d,%d:%d,%d:%d" % [origin.x, origin.y, fdir.x, fdir.y, max_tiles]
	if _runoff_cache.has(cache_k):
		return _runoff_cache[cache_k] as Dictionary
	var res: Dictionary = predict_fluid_runoff(doc, origin, fdir, max_tiles)
	if _runoff_cache.size() > 16:
		_runoff_cache.clear()
	_runoff_cache[cache_k] = res
	return res

func _draw_runoff_preview(ctrl: Control, cam3d: Camera3D, doc: Dictionary, origin: Vector2i, fdir: Vector2i, is_oil: bool, now_s: float, f_disp: Font) -> void:
	var res: Dictionary = _cached_runoff(doc, origin, fdir, 48)

	var tiles: Array = res.get("tiles", []) as Array
	var basins: Array = res.get("basin_tiles", []) as Array
	var drops: Array = res.get("chasm_drops", []) as Array
	var base_c: Color = Color("#a855f7") if is_oil else Color("#38bdf8")
	var basin_c: Color = Color("#7e22ce") if is_oil else Color("#0284c7")
	var pulse: float = 0.78 + 0.20 * sin(now_s * 4.5)

	var basin_set: Dictionary = {}
	for bp_raw in basins:
		basin_set[_to_vec2i(bp_raw)] = true

	var n_t: int = maxi(1, tiles.size())
	for i in range(tiles.size()):
		var tp: Vector2i = _to_vec2i(tiles[i])
		var fade: float = lerpf(0.36, 0.14, float(i) / float(n_t))
		if basin_set.has(tp):
			_draw_tile_quad_3d(ctrl, cam3d, doc, tp, Color(basin_c.r, basin_c.g, basin_c.b, 0.40 * pulse), base_c, 1.8, 0.14)
		else:
			_draw_tile_quad_3d(ctrl, cam3d, doc, tp, Color(base_c.r, base_c.g, base_c.b, fade), Color(base_c.r, base_c.g, base_c.b, fade + 0.30), 1.2, 0.13)

	if not basins.is_empty():
		var b_sum := Vector2.ZERO
		for bp_raw in basins:
			b_sum += Vector2(_to_vec2i(bp_raw))
		var b_cent := Vector2i(int(round(b_sum.x / float(basins.size()))), int(round(b_sum.y / float(basins.size()))))
		var b_sc: Vector2 = _proj_tile(cam3d, doc, b_cent, 0.36)
		if b_sc.x > -900.0:
			_draw_pill(ctrl, f_disp, b_sc, "%s BASIN (%d)" % ["OIL" if is_oil else "WATER", basins.size()], 9, Color(0.06, 0.08, 0.16, 0.90), base_c, Color("#f8fafc"))

	for dp_raw in drops:
		var dp: Vector2i = _to_vec2i(dp_raw)
		_draw_tile_quad_3d(ctrl, cam3d, doc, dp, Color(base_c.r, base_c.g, base_c.b, 0.30), Color("#fde047"), 2.0, 0.15)
		var d_sc: Vector2 = _proj_tile(cam3d, doc, dp, 0.32)
		if d_sc.x > -900.0:
			_draw_pill(ctrl, f_disp, d_sc, "DROP", 8, Color(0.08, 0.08, 0.16, 0.90), base_c, Color("#fef08a"))

	var o_sc: Vector2 = _proj_tile(cam3d, doc, origin, 0.42)
	if o_sc.x > -900.0:
		_draw_pill(ctrl, f_disp, o_sc + Vector2(0.0, -14.0), "%s %dt" % ["OIL" if is_oil else "H2O", tiles.size()], 9, Color(0.06, 0.08, 0.16, 0.90), base_c, Color("#f8fafc"))

func _draw_kick_preview(ctrl: Control, cam3d: Camera3D, doc: Dictionary, origin: Vector2i, prop_kind: String, f_disp: Font) -> void:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {}) as Dictionary
	var doors: Dictionary = doc.get("doors", {}) as Dictionary
	var chasms: Dictionary = doc.get("chasms", {}) as Dictionary
	var bridges: Dictionary = doc.get("wooden_bridges", {}) as Dictionary
	var surfaces: Dictionary = doc.get("surfaces", {}) as Dictionary
	var elev: Dictionary = doc.get("elevation", {}) as Dictionary
	var ramps: Dictionary = doc.get("ramps", {}) as Dictionary

	var base_range: int = 4
	var col := Color("#fbbf24")
	if prop_kind == "OIL_CASK":
		base_range = 5
		col = Color("#c084fc")
	elif prop_kind == "FORGE_ANVIL":
		base_range = 3
		col = Color("#f59e0b")

	for d in CARDINALS:
		var cur: Vector2i = origin
		var rem: int = base_range
		var total_steps: int = 0
		var on_ice_ever: bool = false
		var cur_e: int = int(elev.get(origin, 1))
		while rem > 0 and total_steps < 12:
			var np: Vector2i = cur + d
			if not _in_bounds(np, mw, mh):
				break
			if walls.has(np) or (doors.has(np) and not bool((doors[np] as Dictionary).get("open", false))):
				var w_sc: Vector2 = _proj_tile(cam3d, doc, np, 0.28)
				if w_sc.x > -900.0:
					ctrl.draw_circle(w_sc, 3.8, Color(0.92, 0.94, 0.98, 0.80))
				break
			var ne: int = int(elev.get(np, 1))
			if ne > cur_e and not (ramps.has(np) and _to_vec2i(ramps[np]) == -d):
				break

			var dropped: bool = (ne < cur_e)
			if dropped:
				rem += 1
			cur_e = ne
			cur = np
			rem -= 1
			total_steps += 1

			var is_ice: bool = (str(surfaces.get(cur, "")) == "ICE")
			if is_ice:
				rem = mini(rem + 2, 12 - total_steps)
				on_ice_ever = true
			var seg_c: Color = Color("#67e8f9") if is_ice else col
			var a_sc: Vector2 = _proj_tile(cam3d, doc, cur - d, 0.22)
			var b_sc: Vector2 = _proj_tile(cam3d, doc, cur, 0.22)
			if a_sc.x > -900.0 and b_sc.x > -900.0:
				ctrl.draw_line(a_sc, b_sc, Color(seg_c.r, seg_c.g, seg_c.b, 0.86), 2.4, true)
			_draw_tile_quad_3d(ctrl, cam3d, doc, cur, Color(seg_c.r, seg_c.g, seg_c.b, 0.16), Color(seg_c.r, seg_c.g, seg_c.b, 0.62), 1.1, 0.14)

			if chasms.has(cur) and not bridges.has(cur):
				var ab_sc: Vector2 = _proj_tile(cam3d, doc, cur, 0.30)
				if ab_sc.x > -900.0:
					_draw_pill(ctrl, f_disp, ab_sc, "ABYSS", 8, Color(0.05, 0.08, 0.16, 0.90), Color("#f43f5e"), Color("#fda4af"))
				break

			var hit_lbl: String = ""
			var hit_col: Color = Color("#fde047")
			var hit_ob: Dictionary = _find_obstacle_at(doc, cur)
			if not hit_ob.is_empty() and str(hit_ob.get("kind", "")) == "FORGE_PISTON" and (prop_kind == "BOULDER" or prop_kind == "FORGE_ANVIL"):
				hit_lbl = "JAM!"
				hit_col = Color("#4ade80")
			var hit_pr: Dictionary = _find_prop_at(doc, cur)
			if hit_lbl == "" and not hit_pr.is_empty():
				var hpk: String = str(hit_pr.get("prop_kind", ""))
				if prop_kind == "OIL_CASK" and hpk == "BRAZIER":
					hit_lbl = "BLAST!"
					hit_col = Color("#f97316")
				elif hpk == "CRUMBLING_PILLAR":
					hit_lbl = "DOMINO!"
				elif hpk == "FORGE_ANVIL":
					hit_lbl = "CRUSH!"
					hit_col = Color("#f43f5e")
				elif hpk == "PRISM":
					hit_lbl = "90°"
					hit_col = Color("#38bdf8")
			if hit_lbl == "" and _has_guard_or_patrol_at(doc, cur):
				hit_lbl = "SLAM!"
				hit_col = Color("#f43f5e")
			if hit_lbl != "":
				var h_sc: Vector2 = _proj_tile(cam3d, doc, cur, 0.44)
				if h_sc.x > -900.0:
					_draw_pill(ctrl, f_disp, h_sc + Vector2(0.0, -10.0), hit_lbl, 9, Color(0.18, 0.06, 0.04, 0.90), hit_col, hit_col)
				if prop_kind != "BOULDER":
					break
			elif dropped and b_sc.x > -900.0:
				ctrl.draw_circle(b_sc, 4.0, Color("#fde047"))

		if total_steps > 0:
			var end_sc: Vector2 = _proj_tile(cam3d, doc, cur, 0.24)
			if end_sc.x > -900.0:
				ctrl.draw_circle(end_sc, 3.6, Color("#67e8f9") if on_ice_ever else col)

func _draw_foundry_synergy_preview(ctrl: Control, cam3d: Camera3D, doc: Dictionary, diff: int, ob0: Dictionary, now_s: float, f_disp: Font) -> void:
	var ok: String = str(ob0.get("kind", ""))
	var op: Vector2i = _to_vec2i(ob0.get("pos", Vector2i(-1, -1)))
	var o_sc: Vector2 = _proj_tile(cam3d, doc, op, 0.36)
	var lane: Array[Vector2i] = _trace_obs_lane_doc(doc, ob0)
	var pulse: float = 0.72 + 0.26 * sin(now_s * 5.0)
	var lane_set: Dictionary = {}
	for ltp in lane:
		lane_set[ltp] = true
		_draw_tile_quad_3d(ctrl, cam3d, doc, ltp, Color(0.98, 0.38, 0.12, 0.30 * pulse), Color("#fb923c"), 2.0, 0.18)

	var surfaces: Dictionary = doc.get("surfaces", {}) as Dictionary
	var wall_hazards: Dictionary = doc.get("wall_hazards", {}) as Dictionary

	if ok == "BELLOWS_DAMPER":
		for other_raw in doc.get("obstacles", []):
			if not (other_raw is Dictionary):
				continue
			var other: Dictionary = other_raw as Dictionary
			if not Schema._passes_diff(other, diff):
				continue
			var otk: String = str(other.get("kind", ""))
			var otp: Vector2i = _to_vec2i(other.get("pos", Vector2i(-1, -1)))
			if otk == "SLAG_SEALED_GATE":
				var g_sc: Vector2 = _proj_tile(cam3d, doc, otp, 0.36)
				if o_sc.x > -900.0 and g_sc.x > -900.0:
					_draw_dashed_line(ctrl, o_sc, g_sc, Color(0.96, 0.25, 0.28, 0.88), 2.4, 8.0, 4.0)
					_draw_pill(ctrl, f_disp, g_sc + Vector2(0.0, -14.0), "MELTS", 9, Color(0.28, 0.04, 0.04, 0.92), Color("#f87171"), Color("#fee2e2"))
			elif otk == "SLAG_SLUICE" and maxi(absi(otp.x - op.x), absi(otp.y - op.y)) <= 16:
				var s_sc: Vector2 = _proj_tile(cam3d, doc, otp, 0.36)
				if o_sc.x > -900.0 and s_sc.x > -900.0:
					_draw_dashed_line(ctrl, o_sc, s_sc, Color(0.98, 0.56, 0.14, 0.84), 2.0, 7.0, 4.0)
					_draw_pill(ctrl, f_disp, (o_sc + s_sc) * 0.5, "BLOWOUT", 8, Color(0.24, 0.10, 0.02, 0.90), Color("#fb923c"), Color("#ffedd5"))

		for sc_raw in doc.get("scenic_landmarks", []):
			if not (sc_raw is Dictionary):
				continue
			var scd: Dictionary = sc_raw as Dictionary
			if str(scd.get("kind", "")) == "CASTING_BED":
				var cbp: Vector2i = _to_vec2i(scd.get("pos", Vector2i(-1, -1)))
				if maxi(absi(cbp.x - op.x), absi(cbp.y - op.y)) <= 8:
					_draw_tile_quad_3d(ctrl, cam3d, doc, cbp, Color(0.98, 0.45, 0.09, 0.32), Color("#fb923c"), 2.0, 0.17)
					var cb_sc: Vector2 = _proj_tile(cam3d, doc, cbp, 0.36)
					if o_sc.x > -900.0 and cb_sc.x > -900.0:
						_draw_dashed_line(ctrl, o_sc, cb_sc, Color(0.98, 0.62, 0.16, 0.72), 1.6, 5.0, 4.0)
						_draw_pill(ctrl, f_disp, cb_sc + Vector2(0.0, -12.0), "RE-MELT", 8, Color(0.24, 0.10, 0.02, 0.90), Color("#fb923c"), Color("#ffedd5"))

		for wh_k in wall_hazards.keys():
			var wh_d: Dictionary = wall_hazards[wh_k] as Dictionary
			if str(wh_d.get("kind", "")) == "WATER_GRATE":
				var whp: Vector2i = _to_vec2i(wh_k)
				var w_sc: Vector2 = _proj_tile(cam3d, doc, whp, 0.38)
				if o_sc.x > -900.0 and w_sc.x > -900.0:
					_draw_dashed_line(ctrl, o_sc, w_sc, Color(0.22, 0.85, 0.98, 0.85), 2.2, 8.0, 5.0)
					_draw_pill(ctrl, f_disp, (o_sc + w_sc) * 0.5, "THERMAL SHOCK", 9, Color(0.05, 0.14, 0.24, 0.92), Color("#38bdf8"), Color("#fde047"))
	else:
		# SLAG_SLUICE
		for ltp in lane:
			var sf: String = str(surfaces.get(ltp, ""))
			if sf == "WET":
				var t_sc: Vector2 = _proj_tile(cam3d, doc, ltp, 0.40)
				if t_sc.x > -900.0:
					_draw_pill(ctrl, f_disp, t_sc, "STEAM!", 9, Color(0.06, 0.15, 0.22, 0.90), Color("#38bdf8"), Color("#e0f2fe"))
			elif sf == "OIL":
				var t_sc: Vector2 = _proj_tile(cam3d, doc, ltp, 0.40)
				if t_sc.x > -900.0:
					_draw_pill(ctrl, f_disp, t_sc, "FLASH!", 9, Color(0.26, 0.08, 0.02, 0.90), Color("#fb923c"), Color("#ffedd5"))
		for sc_raw in doc.get("scenic_landmarks", []):
			if not (sc_raw is Dictionary):
				continue
			var scd: Dictionary = sc_raw as Dictionary
			var sck: String = str(scd.get("kind", ""))
			if sck == "CASTING_BED" or sck == "SLAG_CHANNEL":
				var cbp: Vector2i = _to_vec2i(scd.get("pos", Vector2i(-1, -1)))
				if lane_set.has(cbp) or maxi(absi(cbp.x - op.x), absi(cbp.y - op.y)) <= 2:
					_draw_tile_quad_3d(ctrl, cam3d, doc, cbp, Color(0.98, 0.42, 0.10, 0.34), Color("#fde047"), 2.0, 0.18)
		# Highlight any WATER_GRATE whose cached runoff overlaps the sluice lane
		for wh_k in wall_hazards.keys():
			var wh_d: Dictionary = wall_hazards[wh_k] as Dictionary
			if str(wh_d.get("kind", "")) != "WATER_GRATE":
				continue
			var whp: Vector2i = _to_vec2i(wh_k)
			var wfdir: Vector2i = _to_vec2i(wh_d.get("flow_dir", Vector2i(0, 1)))
			var rres: Dictionary = _cached_runoff(doc, whp, wfdir, 48)
			var overlap := Vector2i(-1, -1)
			for rt_raw in rres.get("tiles", []):
				var rt: Vector2i = _to_vec2i(rt_raw)
				if lane_set.has(rt):
					overlap = rt
					break
			if overlap.x >= 0:
				_draw_tile_quad_3d(ctrl, cam3d, doc, overlap, Color(0.22, 0.85, 0.98, 0.38), Color("#fde047"), 2.4, 0.20)
				var ov_sc: Vector2 = _proj_tile(cam3d, doc, overlap, 0.48)
				if ov_sc.x > -900.0:
					_draw_pill(ctrl, f_disp, ov_sc + Vector2(0.0, -12.0), "THERMAL SHOCK", 9, Color(0.05, 0.14, 0.24, 0.92), Color("#38bdf8"), Color("#fde047"))
		for other_raw in doc.get("obstacles", []):
			if other_raw is Dictionary and str((other_raw as Dictionary).get("kind", "")) == "BELLOWS_DAMPER":
				var bp: Vector2i = _to_vec2i((other_raw as Dictionary).get("pos", Vector2i(-1, -1)))
				if maxi(absi(bp.x - op.x), absi(bp.y - op.y)) <= 16:
					var b_sc: Vector2 = _proj_tile(cam3d, doc, bp, 0.36)
					if o_sc.x > -900.0 and b_sc.x > -900.0:
						_draw_dashed_line(ctrl, b_sc, o_sc, Color(0.98, 0.56, 0.14, 0.65), 1.8, 6.0, 4.0)

# ==============================================================================
# Layer 6: Dead-Sector & Chasm-Gap Lens
# ==============================================================================

func _draw_dead_sectors_and_gaps(ctrl: Control, cam3d: Camera3D, doc: Dictionary, spatial: Dictionary, f_disp: Font, vp_size: Vector2) -> void:
	for sec_raw in spatial.get("dead_sectors", []):
		var rr: Rect2i = _to_rect2i(sec_raw)
		if rr.size.x <= 0 or rr.size.y <= 0:
			continue
		var el: int = _tile_elev(doc, rr.position + rr.size / 2)
		var y: float = Builder.elev_to_y(el) + 0.06
		var x0: float = float(rr.position.x) * TILE_3D
		var z0: float = float(rr.position.y) * TILE_3D
		var x1: float = float(rr.position.x + rr.size.x) * TILE_3D
		var z1: float = float(rr.position.y + rr.size.y) * TILE_3D
		var c3: Array[Vector3] = [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]
		var pts := PackedVector2Array()
		var ok: bool = true
		for v3 in c3:
			if cam3d.is_position_behind(v3):
				ok = false
				break
			pts.append(cam3d.unproject_position(v3))
		if not ok:
			continue
		ctrl.draw_colored_polygon(pts, Color(0.96, 0.25, 0.37, 0.16))
		pts.append(pts[0])
		ctrl.draw_polyline(pts, Color(0.98, 0.44, 0.52, 0.68), 1.8, true)
		var mid: Vector2 = (pts[0] + pts[2]) * 0.5
		if _pt_near_vp(mid, vp_size, 120.0):
			_draw_pill(ctrl, f_disp, mid, "EMPTY", 10, Color(0.24, 0.04, 0.08, 0.86), Color("#fb7185"), Color("#fecdd3"))

	var gaps_raw: Variant = spatial.get("chasm_gaps", {})
	if gaps_raw is Dictionary:
		var walls: Dictionary = doc.get("walls", {}) as Dictionary
		var chasms: Dictionary = doc.get("chasms", {}) as Dictionary
		var gaps: Dictionary = gaps_raw as Dictionary
		for gp_k in gaps.keys():
			var gp: Vector2i = _to_vec2i(gp_k)
			var is_rim: bool = false
			for d in CARDINALS:
				var np: Vector2i = gp + d
				if not chasms.has(np) and not walls.has(np):
					is_rim = true
					break
			if not is_rim:
				continue
			var g_sc: Vector2 = _proj_tile(cam3d, doc, gp, 0.14)
			if g_sc.x <= -900.0 or not _pt_near_vp(g_sc, vp_size, 80.0):
				continue
			var span: int = int(gaps[gp_k])
			var dot_c: Color = Color("#22d3ee") if span <= 1 else (Color("#fbbf24") if span == 2 else Color("#f43f5e"))
			ctrl.draw_circle(g_sc, 4.4, dot_c)
			ctrl.draw_arc(g_sc, 4.4, 0.0, TAU, 10, Color(0.05, 0.07, 0.12, 0.85), 1.1, true)

# ==============================================================================
# Layer 7: South-Wall Occlusion Lens (39.5 deg gameplay angle)
# ==============================================================================

func _draw_occlusion_lens(ctrl: Control, cam3d: Camera3D, doc: Dictionary, vp_size: Vector2) -> void:
	if _occlusion_cache_sig != _last_geom_sig:
		_rebuild_occlusion_cache(doc)
		_occlusion_cache_sig = _last_geom_sig

	_draw_occlusion_set(ctrl, cam3d, doc, _occlusion_soft, Color(0.96, 0.62, 0.08, 0.12), Color(0.98, 0.72, 0.18, 0.42), vp_size)
	_draw_occlusion_set(ctrl, cam3d, doc, _occlusion_strong, Color(0.96, 0.56, 0.06, 0.22), Color(0.99, 0.68, 0.14, 0.68), vp_size)

func _rebuild_occlusion_cache(doc: Dictionary) -> void:
	_occlusion_strong.clear()
	_occlusion_soft.clear()
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {}) as Dictionary
	var chasms: Dictionary = doc.get("chasms", {}) as Dictionary
	var bridges: Dictionary = doc.get("wooden_bridges", {}) as Dictionary
	var elev: Dictionary = doc.get("elevation", {}) as Dictionary

	for y in range(1, mh - 1):
		for x in range(1, mw - 1):
			var p := Vector2i(x, y)
			if walls.has(p):
				continue
			if chasms.has(p) and not bridges.has(p):
				continue
			var e0: int = int(elev.get(p, 1))
			var strong: bool = false
			var soft: bool = false

			# Immediately south (dy = 1): at 39.5 deg, sightline clears +0.97m at south edge of p
			var p1 := Vector2i(x, y + 1)
			if p1.y < mh:
				if walls.has(p1) and str(walls[p1]) != "PORTCULLIS":
					strong = true
				elif not chasms.has(p1):
					var e1: int = int(elev.get(p1, 1))
					if e1 >= e0 + 2:
						strong = true
					elif e1 == e0 + 1:
						soft = true

			# Two tiles south (dy = 2): only taller walls or >= 2-tier cliffs
			if not strong and y + 2 < mh:
				var p2 := Vector2i(x, y + 2)
				if walls.has(p2) and str(walls[p2]) != "PORTCULLIS":
					var e2w: int = int(elev.get(p2, 1))
					if e2w >= e0 + 1:
						strong = true
				elif not chasms.has(p2):
					var e2: int = int(elev.get(p2, 1))
					if e2 >= e0 + 3:
						strong = true
					elif e2 == e0 + 2:
						soft = true

			if strong:
				_occlusion_strong.append(p)
			elif soft:
				_occlusion_soft.append(p)

func _draw_occlusion_set(ctrl: Control, cam3d: Camera3D, doc: Dictionary, tiles: Array[Vector2i], fill_c: Color, stripe_c: Color, vp_size: Vector2) -> void:
	for p in tiles:
		var y: float = Builder.elev_to_y(_tile_elev(doc, p)) + 0.09
		var x0: float = float(p.x) * TILE_3D
		var z0: float = float(p.y) * TILE_3D
		var c0 := Vector3(x0, y, z0)
		var c1 := Vector3(x0 + TILE_3D, y, z0)
		var c2 := Vector3(x0 + TILE_3D, y, z0 + TILE_3D)
		var c3 := Vector3(x0, y, z0 + TILE_3D)
		if cam3d.is_position_behind(c0) or cam3d.is_position_behind(c1) or cam3d.is_position_behind(c2) or cam3d.is_position_behind(c3):
			continue
		var s0: Vector2 = cam3d.unproject_position(c0)
		if not _pt_near_vp(s0, vp_size, 140.0):
			continue
		var s1: Vector2 = cam3d.unproject_position(c1)
		var s2: Vector2 = cam3d.unproject_position(c2)
		var s3: Vector2 = cam3d.unproject_position(c3)
		ctrl.draw_colored_polygon(PackedVector2Array([s0, s1, s2, s3]), fill_c)
		# Three crisp diagonal amber stripes across the tile quad
		ctrl.draw_line(s0.lerp(s1, 0.5), s0.lerp(s3, 0.5), stripe_c, 1.3, true)
		ctrl.draw_line(s1, s3, stripe_c, 1.3, true)
		ctrl.draw_line(s1.lerp(s2, 0.5), s3.lerp(s2, 0.5), stripe_c, 1.3, true)

# ==============================================================================
# Layer 8: Animated Timing Scrubber & Phase Harmony
# ==============================================================================

func _draw_timing_scrubber(ctrl: Control, cam3d: Camera3D, doc: Dictionary, diff: int, timeline_t: float, now_s: float, f_ui: Font, f_disp: Font) -> void:
	var pulse: float = 0.72 + 0.28 * sin(now_s * 8.0)
	for ob_raw in doc.get("obstacles", []):
		if not (ob_raw is Dictionary):
			continue
		var ob0: Dictionary = ob_raw as Dictionary
		if not Schema._passes_diff(ob0, diff):
			continue
		var ok: String = str(ob0.get("kind", ""))
		var op: Vector2i = _to_vec2i(ob0.get("pos", Vector2i(-1, -1)))
		var cyc: Dictionary = _eval_obstacle_cycle(ob0, timeline_t, diff)
		var is_act: bool = bool(cyc.get("active", false))
		var is_tele: bool = bool(cyc.get("telegraph", false))
		var u: float = clampf(float(cyc.get("u", 0.0)), 0.0, 1.0)
		var docked: int = int(cyc.get("docked", -1))

		if ok == "FLAME_VENT" or ok == "SHOCK_COIL":
			var lane: Array[Vector2i] = _trace_obs_lane_doc(doc, ob0)
			if is_act:
				var ac: Color = Color("#f97316") if ok == "FLAME_VENT" else Color("#38bdf8")
				for ltp in lane:
					_draw_tile_quad_3d(ctrl, cam3d, doc, ltp, Color(ac.r, ac.g, ac.b, 0.48), Color("#ffffff"), 1.6, 0.18)
			elif is_tele:
				for ltp in lane:
					_draw_tile_quad_3d(ctrl, cam3d, doc, ltp, Color(0.98, 0.75, 0.14, 0.28 * pulse), Color("#fbbf24"), 1.8, 0.17)
		elif ok == "FORGE_PISTON":
			if is_act:
				_draw_tile_quad_3d(ctrl, cam3d, doc, op, Color(0.96, 0.24, 0.24, 0.56), Color("#fde047"), 2.4, 0.20)
				var p_sc: Vector2 = _proj_tile(cam3d, doc, op, 0.48)
				if p_sc.x > -900.0:
					_draw_pill(ctrl, f_disp, p_sc + Vector2(0.0, -18.0), "SLAM", 9, Color(0.32, 0.04, 0.04, 0.92), Color("#fde047"), Color("#fef08a"))
			elif is_tele:
				_draw_ground_ring_3d(ctrl, cam3d, doc, op, 0.52 + 0.10 * pulse, Color(0.99, 0.76, 0.16, 0.88), 2.2)
		elif ok == "SAW_TRACK" or ok == "RAIL_SHUTTLE":
			var lane: Array[Vector2i] = _trace_obs_lane_doc(doc, ob0)
			var p_start: Vector2i = lane[0] if not lane.is_empty() else op
			var p_end: Vector2i = lane[lane.size() - 1] if not lane.is_empty() else op
			var base_e: int = _compute_lane_base_elev_doc(doc, lane)
			var c_f: Vector2 = (Vector2(p_start) + Vector2(0.5, 0.5)).lerp(Vector2(p_end) + Vector2(0.5, 0.5), u)
			var c_sc: Vector2 = _proj_tile_f(cam3d, c_f, base_e, 0.30)
			if c_sc.x > -900.0:
				if ok == "SAW_TRACK":
					ctrl.draw_circle(c_sc, 8.5, Color("#ef4444"))
					ctrl.draw_arc(c_sc, 9.0, 0.0, TAU, 16, Color("#ffffff"), 2.0, true)
				else:
					var sh_c: Color = Color("#4ade80") if docked >= 0 else Color("#f59e0b")
					ctrl.draw_rect(Rect2(c_sc - Vector2(9.0, 7.0), Vector2(18.0, 14.0)), Color(0.96, 0.62, 0.04, 0.92), true)
					ctrl.draw_rect(Rect2(c_sc - Vector2(9.0, 7.0), Vector2(18.0, 14.0)), sh_c, false, 2.2)
					if docked >= 0 and f_ui != null:
						ctrl.draw_string(f_ui, c_sc + Vector2(-12.0, -10.0), "DOCK", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#86efac"))
		elif ok == "FORGE_HOIST":
			var eb: Vector2i = _compute_hoist_bounds_doc(doc, ob0)
			var y_lo: float = Builder.elev_to_y(eb.x)
			var y_hi: float = Builder.elev_to_y(eb.y)
			var y_cur: float = lerpf(y_lo, y_hi, u)
			var cx: float = (float(op.x) + 0.5) * TILE_3D
			var cz: float = (float(op.y) + 0.5) * TILE_3D
			var lo3 := Vector3(cx, y_lo + 0.1, cz)
			var hi3 := Vector3(cx, y_hi + 0.1, cz)
			var cur3 := Vector3(cx, y_cur + 0.18, cz)
			if not cam3d.is_position_behind(lo3) and not cam3d.is_position_behind(hi3) and not cam3d.is_position_behind(cur3):
				ctrl.draw_line(cam3d.unproject_position(lo3), cam3d.unproject_position(hi3), Color(0.49, 0.83, 0.99, 0.72), 2.0, true)
				var h_sc: Vector2 = cam3d.unproject_position(cur3)
				var hc: Color = Color("#4ade80") if docked >= 0 else Color("#38bdf8")
				ctrl.draw_rect(Rect2(h_sc - Vector2(10.0, 5.0), Vector2(20.0, 10.0)), Color(hc.r, hc.g, hc.b, 0.88), true)
				var z_now: float = lerpf(float(eb.x), float(eb.y), u)
				_draw_pill(ctrl, f_ui, h_sc + Vector2(0.0, -14.0), "z=%d→%d (%.1f)" % [eb.x, eb.y, z_now], 9, Color(0.04, 0.12, 0.20, 0.90), hc, Color("#e0f2fe"))
		elif ok == "DRAWBRIDGE" or ok == "WINCH_GATE":
			var swp: Vector2i = _to_vec2i(ob0.get("linked_switch_pos", Vector2i(-1, -1)))
			var is_open: bool = bool(ob0.get("start_open", false)) if (swp.x >= 0 and swp.y >= 0) else (is_act or str(cyc.get("state", "")) == "OPEN")
			var g_sc: Vector2 = _proj_tile(cam3d, doc, op, 0.42)
			if is_open:
				_draw_tile_quad_3d(ctrl, cam3d, doc, op, Color(0.28, 0.86, 0.50, 0.34), Color("#4ade80"), 2.2, 0.18)
				if g_sc.x > -900.0:
					_draw_pill(ctrl, f_ui, g_sc + Vector2(0.0, -16.0), "OPEN", 8, Color(0.04, 0.18, 0.08, 0.90), Color("#4ade80"), Color("#bbf7d0"))
			else:
				_draw_tile_quad_3d(ctrl, cam3d, doc, op, Color(0.95, 0.25, 0.36, 0.30), Color("#f43f5e"), 2.2, 0.18)
				if g_sc.x > -900.0:
					ctrl.draw_line(g_sc + Vector2(-7.0, -7.0), g_sc + Vector2(7.0, 7.0), Color("#f43f5e"), 2.2, true)
					ctrl.draw_line(g_sc + Vector2(7.0, -7.0), g_sc + Vector2(-7.0, 7.0), Color("#f43f5e"), 2.2, true)
					_draw_pill(ctrl, f_ui, g_sc + Vector2(0.0, -16.0), "GAP" if ok == "DRAWBRIDGE" else "SHUT", 8, Color(0.24, 0.04, 0.06, 0.90), Color("#f43f5e"), Color("#fecdd3"))

func _draw_phase_harmony(ctrl: Control, cam3d: Camera3D, doc: Dictionary, diff: int, hover_tile: Vector2i, selected_obs_id: String, f_ui: Font) -> void:
	var ref_ob: Dictionary = _find_obstacle_at(doc, hover_tile)
	if ref_ob.is_empty() and selected_obs_id != "":
		for ob_raw in doc.get("obstacles", []):
			if ob_raw is Dictionary and str((ob_raw as Dictionary).get("id", "")) == selected_obs_id:
				ref_ob = ob_raw as Dictionary
				break
	if ref_ob.is_empty():
		return
	var r_kind: String = str(ref_ob.get("kind", ""))
	if not PERIODIC_OBSTACLES.has(r_kind):
		return
	var r_pos: Vector2i = _to_vec2i(ref_ob.get("pos", Vector2i(-1, -1)))
	var r_per: float = maxf(0.5, float(ref_ob.get("period", 3.2)))
	var r_ph: float = float(ref_ob.get("phase", 0.0))

	for ob_raw in doc.get("obstacles", []):
		if not (ob_raw is Dictionary):
			continue
		var ob0: Dictionary = ob_raw as Dictionary
		if str(ob0.get("kind", "")) != r_kind or not Schema._passes_diff(ob0, diff):
			continue
		var op: Vector2i = _to_vec2i(ob0.get("pos", Vector2i(-1, -1)))
		if op == r_pos or Vector2(op - r_pos).length() > 12.0:
			continue
		var per: float = maxf(0.5, float(ob0.get("period", 3.2)))
		if absf(per - r_per) > 0.15:
			continue
		var ph: float = float(ob0.get("phase", 0.0))
		var frac: float = fposmod(ph - r_ph, r_per) / r_per
		var badge: String = ""
		if frac < 0.04 or frac > 0.96:
			badge = "0"
		elif absf(frac - 0.3333) < 0.04:
			badge = "T/3"
		elif absf(frac - 0.6667) < 0.04:
			badge = "2T/3"
		elif absf(frac - 0.5) < 0.04:
			badge = "T/2"
		if badge != "":
			var o_sc: Vector2 = _proj_tile(cam3d, doc, op, 0.56)
			if o_sc.x > -900.0:
				_draw_pill(ctrl, f_ui, o_sc + Vector2(0.0, -24.0), badge, 8, Color(0.06, 0.14, 0.16, 0.88), Color("#2dd4bf"), Color("#99f6e4"))

func _eval_obstacle_cycle(ob: Dictionary, t: float, diff: int) -> Dictionary:
	var sc: Script = Schema
	if _schema_has_eval_cycle == -1:
		_schema_has_eval_cycle = 0
		for md in sc.get_script_method_list():
			if str((md as Dictionary).get("name", "")) == "evaluate_obstacle_cycle":
				_schema_has_eval_cycle = 1
				break
	if _schema_has_eval_cycle == 1:
		var res_v: Variant = sc.call("evaluate_obstacle_cycle", ob, t, diff)
		if res_v is Dictionary:
			return res_v as Dictionary

	# Standalone fallback matching ObstacleSystem.gd + contract Section 1
	var ok: String = str(ob.get("kind", "FLAME_VENT"))
	var odef: Dictionary = Schema.get_obstacle_def(ok)
	var dcfg: Dictionary = Schema.get_difficulty_cfg(diff)
	var spd_mult: float = float(dcfg.get("obstacle_speed_mult", 1.0))
	var crm_mult: float = float(dcfg.get("crumble_time_mult", 1.0))
	var base_p: float = maxf(0.8, float(ob.get("period", odef.get("default_period", 3.4))))
	var base_a: float = maxf(0.25, float(ob.get("active_dur", odef.get("default_active", 1.0))))
	var p_eff: float = maxf(0.75, base_p / spd_mult)
	var a_eff: float = maxf(0.22, (base_a * crm_mult) if ok == "CRUMBLING_SLAB" else (base_a / spd_mult))
	var ph: float = fposmod(float(ob.get("phase", 0.0)), p_eff)
	var clk: float = fposmod(ph + t, p_eff)

	if ok == "RAIL_SHUTTLE" or ok == "FORGE_HOIST":
		var d_eff: float = clampf(a_eff, 0.15, p_eff * 0.42)
		var travel: float = maxf(0.16, (p_eff - 2.0 * d_eff) * 0.5)
		if clk < d_eff:
			return {"active": false, "telegraph": false, "u": 0.0, "docked": 0, "period": p_eff, "active_dur": a_eff, "cycle_t": clk, "state": "IDLE"}
		elif clk < d_eff + travel:
			var u1: float = clampf((clk - d_eff) / travel, 0.0, 1.0)
			return {"active": true, "telegraph": false, "u": 0.5 - 0.5 * cos(u1 * PI), "docked": -1, "period": p_eff, "active_dur": a_eff, "cycle_t": clk, "state": "ACTIVE"}
		elif clk < 2.0 * d_eff + travel:
			return {"active": false, "telegraph": false, "u": 1.0, "docked": 1, "period": p_eff, "active_dur": a_eff, "cycle_t": clk, "state": "IDLE"}
		else:
			var u2: float = clampf((clk - (2.0 * d_eff + travel)) / travel, 0.0, 1.0)
			return {"active": true, "telegraph": false, "u": 0.5 + 0.5 * cos(u2 * PI), "docked": -1, "period": p_eff, "active_dur": a_eff, "cycle_t": clk, "state": "ACTIVE"}
	elif ok == "SAW_TRACK":
		var saw_u0: float = fposmod(ph / maxf(0.5, p_eff), 1.0)
		var saw_c: float = fposmod(saw_u0 + (2.0 / maxf(1.0, p_eff)) * t, 2.0)
		var u_s: float = saw_c if saw_c <= 1.0 else (2.0 - saw_c)
		return {"active": true, "telegraph": false, "u": u_s, "docked": -1, "period": p_eff, "active_dur": a_eff, "cycle_t": clk, "state": "ACTIVE"}
	elif ok == "DRAWBRIDGE" or ok == "WINCH_GATE":
		var is_o: bool = clk < a_eff
		return {"active": is_o, "telegraph": false, "u": 1.0 if is_o else 0.0, "docked": -1, "period": p_eff, "active_dur": a_eff, "cycle_t": clk, "state": "OPEN" if is_o else "CLOSED"}
	else:
		var tele_cap: float = 0.70 if ok == "SHOCK_COIL" else 0.65
		var tele_win: float = minf(tele_cap, maxf(0.0, (p_eff - a_eff) * 0.55))
		var act: bool = clk < a_eff
		var tele: bool = (not act) and (clk >= p_eff - tele_win)
		var st_s: String = "ACTIVE" if act else ("TELEGRAPH" if tele else "IDLE")
		return {"active": act, "telegraph": tele, "u": clk / p_eff, "docked": -1, "period": p_eff, "active_dur": a_eff, "cycle_t": clk, "state": st_s}

# ==============================================================================
# Layer 9: Playtest Ghost Breadcrumb Trail
# ==============================================================================

func _draw_ghost_trail(ctrl: Control, cam3d: Camera3D, doc: Dictionary, trail: Array, deaths: Array, kills: Array, f_ui: Font) -> void:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var n_tr: int = trail.size()
	var prev_sc: Vector2 = BEHIND_PT

	for i in range(n_tr):
		var sample: Variant = trail[i]
		var pos_f: Vector2 = _ghost_sample_to_tile_f(sample, mw, mh)
		var airborne: bool = false
		var el: int = _tile_elev(doc, Vector2i(int(floor(pos_f.x)), int(floor(pos_f.y))))
		if sample is Dictionary:
			var sd: Dictionary = sample as Dictionary
			airborne = bool(sd.get("air", sd.get("airborne", false)))
			if sd.has("elev"):
				el = int(sd.get("elev", el))
		var sc: Vector2 = _proj_tile_f(cam3d, pos_f, el, 0.48 if airborne else 0.16)
		if sc.x <= -900.0:
			prev_sc = BEHIND_PT
			continue
		var age_a: float = lerpf(0.24, 0.92, float(i + 1) / float(maxi(1, n_tr)))
		var col: Color = Color(0.99, 0.88, 0.30, age_a) if airborne else Color(0.14, 0.83, 0.93, age_a)
		if prev_sc.x > -900.0 and prev_sc.distance_to(sc) < 260.0:
			_draw_dashed_line(ctrl, prev_sc, sc, col, 2.2 if airborne else 1.8, 4.0, 4.0)
		if (i % 2) == 0 or i == n_tr - 1:
			ctrl.draw_circle(sc, 2.8 if airborne else 2.2, col)
		prev_sc = sc

	for d_raw in deaths:
		var dp_f: Vector2 = _ghost_sample_to_tile_f(d_raw, mw, mh)
		var d_el: int = _tile_elev(doc, Vector2i(int(floor(dp_f.x)), int(floor(dp_f.y))))
		var d_sc: Vector2 = _proj_tile_f(cam3d, dp_f, d_el, 0.34)
		if d_sc.x <= -900.0:
			continue
		ctrl.draw_circle(d_sc, 8.5, Color(0.24, 0.03, 0.06, 0.90))
		ctrl.draw_line(d_sc + Vector2(-5.5, -5.5), d_sc + Vector2(5.5, 5.5), Color("#f43f5e"), 2.6, true)
		ctrl.draw_line(d_sc + Vector2(5.5, -5.5), d_sc + Vector2(-5.5, 5.5), Color("#f43f5e"), 2.6, true)
		if d_raw is Dictionary and f_ui != null:
			var rsn: String = str((d_raw as Dictionary).get("reason", ""))
			if rsn != "":
				ctrl.draw_string(f_ui, d_sc + Vector2(10.0, 3.0), rsn.to_upper().substr(0, 10), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#fda4af"))

	for k_raw in kills:
		var kp_f: Vector2 = _ghost_sample_to_tile_f(k_raw, mw, mh)
		var k_el: int = _tile_elev(doc, Vector2i(int(floor(kp_f.x)), int(floor(kp_f.y))))
		var k_sc: Vector2 = _proj_tile_f(cam3d, kp_f, k_el, 0.36)
		if k_sc.x <= -900.0:
			continue
		_draw_starburst(ctrl, k_sc, 8.5, 3.8, 6, Color("#facc15"))

func _ghost_sample_to_tile_f(sample: Variant, mw: int, mh: int) -> Vector2:
	if sample is Vector2i:
		return Vector2(sample as Vector2i) + Vector2(0.5, 0.5)
	if sample is Vector2:
		var v: Vector2 = sample as Vector2
		if v.x > float(mw) + 2.0 or v.y > float(mh) + 2.0:
			return v / TILE_SIZE
		return v
	if sample is Dictionary:
		var d: Dictionary = sample as Dictionary
		if d.has("wpos") and d["wpos"] is Vector2:
			return (d["wpos"] as Vector2) / TILE_SIZE
		var pv: Variant = d.get("pos", d.get("tile", Vector2.ZERO))
		if pv is Vector2i:
			return Vector2(pv as Vector2i) + Vector2(0.5, 0.5)
		if pv is Vector2:
			var vv: Vector2 = pv as Vector2
			if vv.x > float(mw) + 2.0 or vv.y > float(mh) + 2.0:
				return vv / TILE_SIZE
			return vv
	return Vector2.ZERO

# ==============================================================================
# Layer 10: Clickable 2D Blueprint Minimap
# ==============================================================================

func _draw_minimap(ctrl: Control, cam3d: Camera3D, mm, doc: Dictionary, diff: int, hover_tile: Vector2i, vp_size: Vector2, f_ui: Font) -> void:
	var mw: int = maxi(1, int(doc.get("map_w", 36)))
	var mh: int = maxi(1, int(doc.get("map_h", 24)))
	var doc_id: String = str(doc.get("id", ""))

	if _minimap_dirty or _minimap_tex == null or _minimap_w != mw or _minimap_h != mh or _minimap_diff != diff or _minimap_doc_id != doc_id:
		_rebuild_minimap_texture(doc, mw, mh, diff)
		_minimap_w = mw
		_minimap_h = mh
		_minimap_diff = diff
		_minimap_doc_id = doc_id
		_minimap_dirty = false

	var outer: Rect2 = get_minimap_rect(vp_size)
	var inner: Rect2 = _get_minimap_inner_rect(outer, mw, mh)

	ctrl.draw_rect(outer, Color(0.04, 0.06, 0.10, 0.88), true)
	if _minimap_tex != null:
		ctrl.draw_texture_rect(_minimap_tex, inner, false)
	ctrl.draw_rect(outer, Color(0.78, 0.68, 0.42, 0.76), false, 1.5)

	# Crisp Spawn & Exit markers on top of texture
	var sp_p: Vector2i = _to_vec2i(doc.get("player_pos", Vector2i(-1, -1)))
	if _in_bounds(sp_p, mw, mh):
		var sp_m: Vector2 = _tile_to_minimap_pt(Vector2(sp_p) + Vector2(0.5, 0.5), mw, mh, inner)
		ctrl.draw_circle(sp_m, 3.0, Color("#4ade80"))
	var ex_p: Vector2i = _to_vec2i(doc.get("stairs_pos", Vector2i(-1, -1)))
	if _in_bounds(ex_p, mw, mh):
		var ex_m: Vector2 = _tile_to_minimap_pt(Vector2(ex_p) + Vector2(0.5, 0.5), mw, mh, inner)
		ctrl.draw_circle(ex_m, 3.2, Color("#fde047"))

	# Hover tile dot
	if _in_bounds(hover_tile, mw, mh):
		var hv_m: Vector2 = _tile_to_minimap_pt(Vector2(hover_tile) + Vector2(0.5, 0.5), mw, mh, inner)
		ctrl.draw_circle(hv_m, 1.8, Color(1.0, 1.0, 1.0, 0.85))

	# Golden camera focus box
	_draw_minimap_camera_box(ctrl, cam3d, mm, mw, mh, inner, outer, vp_size)

	# Subtle corner dimension tag
	if f_ui != null:
		ctrl.draw_string(f_ui, outer.position + Vector2(5.0, 11.0), "%d×%d" % [mw, mh], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.86, 0.88, 0.94, 0.72))

func _rebuild_minimap_texture(doc: Dictionary, mw: int, mh: int, diff: int) -> void:
	var scale_px: int = clampi(int(floor(minf((MINIMAP_MAX_W - MINIMAP_PAD * 2.0) / float(mw), (MINIMAP_MAX_H - MINIMAP_PAD * 2.0) / float(mh)))), 1, 6)
	var iw: int = maxi(1, mw * scale_px)
	var ih: int = maxi(1, mh * scale_px)
	var img: Image = Image.create(iw, ih, false, Image.FORMAT_RGBA8)

	var elev: Dictionary = doc.get("elevation", {}) as Dictionary
	var walls: Dictionary = doc.get("walls", {}) as Dictionary
	var chasms: Dictionary = doc.get("chasms", {}) as Dictionary
	var bridges: Dictionary = doc.get("wooden_bridges", {}) as Dictionary
	var doors: Dictionary = doc.get("doors", {}) as Dictionary
	var ramps: Dictionary = doc.get("ramps", {}) as Dictionary
	var surfaces: Dictionary = doc.get("surfaces", {}) as Dictionary
	var wall_hazards: Dictionary = doc.get("wall_hazards", {}) as Dictionary

	var z_cols: Array[Color] = [
		Color("#2b3440"),
		Color("#475569"),
		Color("#64748b"),
		Color("#94a3b8"),
		Color("#cbd5e1"),
	]
	var chasm_col := Color("#050811")
	var ag_hex: String = str(doc.get("abyss_glow", ""))
	if ag_hex != "":
		chasm_col = chasm_col.lerp(Color.from_string(ag_hex, chasm_col), 0.24)

	for y in range(mh):
		for x in range(mw):
			var p := Vector2i(x, y)
			var c: Color
			if walls.has(p):
				var wk: String = str(walls[p])
				if wk == "CRACKED_WALL":
					c = Color("#b45309")
				elif wk == "PORTCULLIS":
					c = Color("#334155")
				else:
					c = Color("#0f172a")
			elif chasms.has(p) and not bridges.has(p):
				c = chasm_col
			else:
				var ev: int = clampi(int(elev.get(p, 1)), 0, 4)
				c = z_cols[ev]
				if ramps.has(p):
					c = c.lightened(0.14)
				if bridges.has(p):
					c = Color("#92400e")
				if doors.has(p):
					var dmat: String = str((doors[p] as Dictionary).get("material", "WOOD"))
					c = Color("#e2e8f0") if dmat == "IRON" else Color("#d97706")
				var sf: String = str(surfaces.get(p, ""))
				if sf == "WET":
					c = Color("#0284c7")
				elif sf == "OIL":
					c = Color("#7e22ce")
				elif sf == "ACID":
					c = Color("#65a30d")
				elif sf == "ICE":
					c = Color("#67e8f9")
				elif sf == "FIRE":
					c = Color("#ea580c")
			if wall_hazards.has(p):
				var whk: String = str((wall_hazards[p] as Dictionary).get("kind", ""))
				if whk == "WATER_GRATE":
					c = Color("#38bdf8")
				elif whk == "OIL_PIPE":
					c = Color("#c084fc")
			img.fill_rect(Rect2i(x * scale_px, y * scale_px, scale_px, scale_px), c)

	# Obstacles
	for ob_raw in doc.get("obstacles", []):
		if not (ob_raw is Dictionary):
			continue
		var ob0: Dictionary = ob_raw as Dictionary
		if not Schema._passes_diff(ob0, diff):
			continue
		var ok: String = str(ob0.get("kind", ""))
		var op: Vector2i = _to_vec2i(ob0.get("pos", Vector2i(-1, -1)))
		if not _in_bounds(op, mw, mh):
			continue
		var oc := Color("#fb923c")
		if ok == "SEAL_LOCK":
			oc = Color("#2dd4bf")
		elif ok == "RAIL_SHUTTLE" or ok == "SAW_TRACK" or ok == "FORGE_HOIST":
			oc = Color("#f59e0b")
		elif ok == "WINCH_GATE" or ok == "DRAWBRIDGE":
			oc = Color("#c084fc")
		elif ok == "SLAG_SEALED_GATE":
			oc = Color("#dc2626")
		img.fill_rect(Rect2i(op.x * scale_px, op.y * scale_px, scale_px, scale_px), oc)

	# Guards
	for mon_raw in doc.get("monsters", []):
		if not (mon_raw is Dictionary):
			continue
		var mon0: Dictionary = mon_raw as Dictionary
		if not Schema._passes_diff(mon0, diff):
			continue
		var mp: Vector2i = _to_vec2i(mon0.get("pos", Vector2i(-1, -1)))
		if not _in_bounds(mp, mw, mh):
			continue
		var mc: Color = Color("#facc15") if bool(mon0.get("is_overseer", false)) else Color("#f43f5e")
		img.fill_rect(Rect2i(mp.x * scale_px, mp.y * scale_px, scale_px, scale_px), mc)

	if _minimap_tex == null or _minimap_tex.get_width() != iw or _minimap_tex.get_height() != ih:
		_minimap_tex = ImageTexture.create_from_image(img)
	else:
		_minimap_tex.update(img)

func _draw_minimap_camera_box(ctrl: Control, cam3d: Camera3D, mm, mw: int, mh: int, inner: Rect2, outer: Rect2, vp_size: Vector2) -> void:
	var plane_y: float = Builder.elev_to_y(1)
	var vp_corners: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(vp_size.x, 0.0),
		Vector2(vp_size.x, vp_size.y),
		Vector2(0.0, vp_size.y),
	]
	var quad := PackedVector2Array()
	var valid: bool = (vp_size.x > 10.0 and vp_size.y > 10.0)
	if valid:
		for vc in vp_corners:
			var ro: Vector3 = cam3d.project_ray_origin(vc)
			var rd: Vector3 = cam3d.project_ray_normal(vc)
			if absf(rd.y) < 0.08:
				valid = false
				break
			var t_hit: float = (plane_y - ro.y) / rd.y
			if t_hit <= 0.1 or t_hit > 350.0:
				valid = false
				break
			var hp: Vector3 = ro + rd * t_hit
			var tf := Vector2(hp.x / TILE_3D, hp.z / TILE_3D)
			var mp: Vector2 = _tile_to_minimap_pt(tf, mw, mh, inner)
			mp.x = clampf(mp.x, outer.position.x + 1.0, outer.position.x + outer.size.x - 1.0)
			mp.y = clampf(mp.y, outer.position.y + 1.0, outer.position.y + outer.size.y - 1.0)
			quad.append(mp)

	if valid and quad.size() == 4:
		quad.append(quad[0])
		ctrl.draw_polyline(quad, Color(0.99, 0.84, 0.28, 0.92), 1.6, true)
		var c_ro: Vector3 = cam3d.project_ray_origin(vp_size * 0.5)
		var c_rd: Vector3 = cam3d.project_ray_normal(vp_size * 0.5)
		if absf(c_rd.y) >= 0.08:
			var ct: float = (plane_y - c_ro.y) / c_rd.y
			if ct > 0.1 and ct < 350.0:
				var chp: Vector3 = c_ro + c_rd * ct
				var cm: Vector2 = _tile_to_minimap_pt(Vector2(chp.x / TILE_3D, chp.z / TILE_3D), mw, mh, inner)
				if outer.has_point(cm):
					ctrl.draw_circle(cm, 2.0, Color("#fde047"))
		return

	# Fallback using mm.edit_cam_pos / edit_cam_zoom
	var cam_v: Variant = _mm_raw(mm, "edit_cam_pos")
	if cam_v is Vector2:
		var ct_f: Vector2 = (cam_v as Vector2) / TILE_SIZE
		var zoom: float = maxf(0.25, _mm_float(mm, "edit_cam_zoom", 0.72))
		var half_t := Vector2(10.0 / zoom, 6.5 / zoom)
		var p0: Vector2 = _tile_to_minimap_pt(ct_f - half_t, mw, mh, inner)
		var p1: Vector2 = _tile_to_minimap_pt(ct_f + half_t, mw, mh, inner)
		var r: Rect2 = Rect2(p0, p1 - p0).intersection(outer)
		if r.size.x > 1.0 and r.size.y > 1.0:
			ctrl.draw_rect(r, Color(0.99, 0.84, 0.28, 0.90), false, 1.5)

func _get_minimap_inner_rect(outer: Rect2, mw: int, mh: int) -> Rect2:
	var avail_w: float = maxf(8.0, outer.size.x - MINIMAP_PAD * 2.0)
	var avail_h: float = maxf(8.0, outer.size.y - MINIMAP_PAD * 2.0)
	var map_aspect: float = float(mw) / float(maxi(1, mh))
	var box_aspect: float = avail_w / avail_h
	var draw_w: float = avail_w
	var draw_h: float = avail_h
	if map_aspect > box_aspect:
		draw_h = avail_w / map_aspect
	else:
		draw_w = avail_h * map_aspect
	var ox: float = outer.position.x + (outer.size.x - draw_w) * 0.5
	var oy: float = outer.position.y + (outer.size.y - draw_h) * 0.5
	return Rect2(ox, oy, draw_w, draw_h)

func _tile_to_minimap_pt(tile_f: Vector2, mw: int, mh: int, inner: Rect2) -> Vector2:
	return Vector2(
		inner.position.x + (tile_f.x / float(maxi(1, mw))) * inner.size.x,
		inner.position.y + (tile_f.y / float(maxi(1, mh))) * inner.size.y
	)

# ==============================================================================
# Prism Ray Tracer & Fluid Helpers
# ==============================================================================

func _trace_prism_rays_with_ori(doc: Dictionary, start_pos: Vector2i, start_ori: String, max_bounces: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if doc.is_empty():
		return out
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {}) as Dictionary
	var doors: Dictionary = doc.get("doors", {}) as Dictionary
	var wall_hazards: Dictionary = doc.get("wall_hazards", {}) as Dictionary
	var surfaces: Dictionary = doc.get("surfaces", {}) as Dictionary
	var gases: Dictionary = doc.get("air_gases_init", {}) as Dictionary

	var prism_map: Dictionary = {}
	var prop_map: Dictionary = {}
	for pr_raw in doc.get("props", []):
		if not (pr_raw is Dictionary):
			continue
		var pr: Dictionary = pr_raw as Dictionary
		var pp: Vector2i = _to_vec2i(pr.get("pos", Vector2i(-99, -99)))
		if str(pr.get("prop_kind", "")) == "PRISM":
			prism_map[pp] = str(pr.get("orientation", "NE"))
		else:
			prop_map[pp] = pr

	var guard_map: Dictionary = {}
	for mon_raw in doc.get("monsters", []):
		if not (mon_raw is Dictionary):
			continue
		var mon: Dictionary = mon_raw as Dictionary
		var mp: Vector2i = _to_vec2i(mon.get("pos", Vector2i(-99, -99)))
		guard_map[mp] = mon
		if str(mon.get("archetype", "")) == "BOSS":
			guard_map[mp + Vector2i(1, 0)] = mon
			guard_map[mp + Vector2i(0, 1)] = mon
			guard_map[mp + Vector2i(1, 1)] = mon

	var obs_map: Dictionary = {}
	for ob_raw in doc.get("obstacles", []):
		if ob_raw is Dictionary:
			var ob: Dictionary = ob_raw as Dictionary
			var ok: String = str(ob.get("kind", ""))
			if ok == "SHOCK_COIL" or ok == "FLAME_VENT" or ok == "FORGE_PISTON":
				obs_map[_to_vec2i(ob.get("pos", Vector2i(-99, -99)))] = ok

	var chan_map: Dictionary = {}
	for ch_raw in doc.get("chandeliers", []):
		if ch_raw is Dictionary:
			var ch: Dictionary = ch_raw as Dictionary
			chan_map[_to_vec2i(ch.get("pos", Vector2i(-99, -99)))] = "CHAN"
			chan_map[_to_vec2i(ch.get("winch_pos", Vector2i(-99, -99)))] = "WINCH"

	var arms: Array[Vector2i] = _prism_arms(start_ori)
	var bounce_cap: int = maxi(0, max_bounces)

	for arm_dir in arms:
		var pts: Array[Vector2i] = [start_pos]
		var hits: Array[Dictionary] = []
		var seen_states: Dictionary = {}
		var cur: Vector2i = start_pos
		var cur_dir: Vector2i = arm_dir
		var bounces: int = 0
		var max_steps: int = 48 * maxi(1, bounce_cap + 1)
		max_steps = mini(max_steps, 192)
		var last_valid: Vector2i = start_pos
		var closed_end: bool = false

		for _si in range(max_steps):
			var state_k: String = "%d,%d:%d,%d" % [cur.x, cur.y, cur_dir.x, cur_dir.y]
			if seen_states.has(state_k):
				break
			seen_states[state_k] = true

			var np: Vector2i = cur + cur_dir
			if not _in_bounds(np, mw, mh):
				break
			cur = np
			last_valid = cur

			if walls.has(cur):
				pts.append(cur)
				if wall_hazards.has(cur):
					hits.append({"pos": cur, "kind": "WALL_HAZARD", "label": str((wall_hazards[cur] as Dictionary).get("kind", "PIPE"))})
				else:
					hits.append({"pos": cur, "kind": "WALL", "label": "WALL"})
				closed_end = true
				break

			if doors.has(cur) and not bool((doors[cur] as Dictionary).get("open", false)):
				pts.append(cur)
				hits.append({"pos": cur, "kind": "DOOR", "label": "DOOR"})
				closed_end = true
				break

			# Non-blocking conductive/pass-through hits
			if chan_map.has(cur):
				hits.append({"pos": cur, "kind": "CHANDELIER", "label": str(chan_map[cur])})
			var sf: String = str(surfaces.get(cur, ""))
			if sf == "WET" or sf == "OIL" or sf == "ACID" or sf == "ICE":
				hits.append({"pos": cur, "kind": "POOL", "label": sf})
			if gases.has(cur):
				hits.append({"pos": cur, "kind": "GAS", "label": "GAS"})
			if obs_map.has(cur):
				var ok_h: String = str(obs_map[cur])
				hits.append({"pos": cur, "kind": ok_h, "label": "PYLON" if ok_h == "SHOCK_COIL" else ok_h})

			# Bounce off another prism
			if prism_map.has(cur):
				var ori2: String = str(prism_map[cur])
				pts.append(cur)
				hits.append({"pos": cur, "kind": "PRISM", "label": "PRISM %s" % ori2})
				if bounces >= bounce_cap:
					closed_end = true
					break
				cur_dir = _reflect_prism_arms(cur_dir, ori2)
				bounces += 1
				continue

			# Blocking guard hit
			if guard_map.has(cur):
				var gm: Dictionary = guard_map[cur] as Dictionary
				pts.append(cur)
				hits.append({"pos": cur, "kind": "GUARD", "label": str(gm.get("archetype", "GUARD")).substr(0, 8)})
				closed_end = true
				break

			# Blocking prop hit
			if prop_map.has(cur):
				var pm: Dictionary = prop_map[cur] as Dictionary
				var pk: String = str(pm.get("prop_kind", "PROP"))
				var plbl: String = pk
				if pk == "OIL_CASK":
					plbl = "CASK"
				elif pk == "FORGE_ANVIL":
					plbl = "ANVIL"
				elif pk == "ARC_PYLON":
					plbl = "PYLON"
				elif pk == "CRUMBLING_PILLAR":
					plbl = "PILLAR"
				pts.append(cur)
				hits.append({"pos": cur, "kind": pk, "label": plbl})
				closed_end = true
				break

		if not closed_end and (pts.is_empty() or pts[pts.size() - 1] != last_valid):
			pts.append(last_valid)
		out.append({"pts": pts, "hits": hits})

	return out

static func _prism_arms(ori: String) -> Array[Vector2i]:
	match ori.to_upper():
		"NE":
			return [Vector2i(0, -1), Vector2i(1, 0)]
		"SE":
			return [Vector2i(0, 1), Vector2i(1, 0)]
		"SW":
			return [Vector2i(0, 1), Vector2i(-1, 0)]
		"NW":
			return [Vector2i(0, -1), Vector2i(-1, 0)]
		_:
			return [Vector2i(0, -1), Vector2i(1, 0)]

static func _reflect_prism_arms(in_dir: Vector2i, ori: String) -> Vector2i:
	var arms: Array[Vector2i] = _prism_arms(ori)
	if -in_dir == arms[0]:
		return arms[1]
	if -in_dir == arms[1]:
		return arms[0]
	if in_dir == arms[0]:
		return -arms[1]
	return -arms[0]

static func _dir_to_prism_ori(d: Vector2i) -> String:
	if d == Vector2i(1, 0):
		return "SE"
	if d == Vector2i(0, 1):
		return "SW"
	if d == Vector2i(-1, 0):
		return "NW"
	return "NE"

static func _is_fluid_blocked(p: Vector2i, walls: Dictionary, doors: Dictionary, mw: int, mh: int) -> bool:
	if p.x < 0 or p.y < 0 or p.x >= mw or p.y >= mh:
		return true
	if walls.has(p):
		return true
	if doors.has(p) and not bool((doors[p] as Dictionary).get("open", false)):
		return true
	return false

static func _is_uphill_ramp_from_tier(p: Vector2i, tier_e: int, elevation: Dictionary, ramps: Dictionary) -> bool:
	if not ramps.has(p):
		return false
	if int(elevation.get(p, 1)) != tier_e:
		return false
	var rd: Vector2i = _to_vec2i(ramps[p])
	return int(elevation.get(p + rd, 1)) == tier_e and int(elevation.get(p - rd, 1)) > tier_e

# ==============================================================================
# 3D Projection & 2D Drawing Primitives
# ==============================================================================

func _proj_tile(cam3d: Camera3D, doc: Dictionary, p: Vector2i, y_off: float = 0.08) -> Vector2:
	var el: int = _tile_elev(doc, p)
	var p3 := Vector3((float(p.x) + 0.5) * TILE_3D, Builder.elev_to_y(el) + y_off, (float(p.y) + 0.5) * TILE_3D)
	if cam3d.is_position_behind(p3):
		return BEHIND_PT
	return cam3d.unproject_position(p3)

func _proj_tile_f(cam3d: Camera3D, pf: Vector2, elev: int, y_off: float = 0.08) -> Vector2:
	var p3 := Vector3(pf.x * TILE_3D, Builder.elev_to_y(elev) + y_off, pf.y * TILE_3D)
	if cam3d.is_position_behind(p3):
		return BEHIND_PT
	return cam3d.unproject_position(p3)

func _draw_tile_quad_3d(ctrl: Control, cam3d: Camera3D, doc: Dictionary, p: Vector2i, fill_col: Color, border_col: Color, border_w: float = 1.5, y_off: float = 0.08) -> void:
	var y: float = Builder.elev_to_y(_tile_elev(doc, p)) + y_off
	var x0: float = float(p.x) * TILE_3D
	var z0: float = float(p.y) * TILE_3D
	var corners3: Array[Vector3] = [
		Vector3(x0, y, z0),
		Vector3(x0 + TILE_3D, y, z0),
		Vector3(x0 + TILE_3D, y, z0 + TILE_3D),
		Vector3(x0, y, z0 + TILE_3D),
	]
	var pts := PackedVector2Array()
	for c3 in corners3:
		if cam3d.is_position_behind(c3):
			return
		pts.append(cam3d.unproject_position(c3))
	if fill_col.a > 0.005:
		ctrl.draw_colored_polygon(pts, fill_col)
	if border_col.a > 0.005:
		pts.append(pts[0])
		ctrl.draw_polyline(pts, border_col, border_w, true)

func _draw_ground_ring_3d(ctrl: Control, cam3d: Camera3D, doc: Dictionary, center: Vector2i, radius_tiles: float, col: Color, width: float = 1.6) -> void:
	_draw_ground_ring_f_3d(ctrl, cam3d, Vector2(float(center.x) + 0.5, float(center.y) + 0.5), _tile_elev(doc, center), radius_tiles, col, width)

func _draw_ground_ring_f_3d(ctrl: Control, cam3d: Camera3D, center_f: Vector2, elev: int, radius_tiles: float, col: Color, width: float = 1.6) -> void:
	var y: float = Builder.elev_to_y(elev) + 0.10
	var cx: float = center_f.x * TILE_3D
	var cz: float = center_f.y * TILE_3D
	var r3: float = radius_tiles * TILE_3D
	var pts := PackedVector2Array()
	var segs: int = 32
	for i in range(segs + 1):
		var a: float = (float(i) / float(segs)) * TAU
		var p3 := Vector3(cx + cos(a) * r3, y, cz + sin(a) * r3)
		if cam3d.is_position_behind(p3):
			return
		pts.append(cam3d.unproject_position(p3))
	ctrl.draw_polyline(pts, col, width, true)

func _draw_dashed_line(ctrl: Control, a: Vector2, b: Vector2, col: Color, width: float, dash_len: float = 8.0, gap_len: float = 5.0) -> void:
	var delta: Vector2 = b - a
	var total: float = delta.length()
	if total < 0.5:
		return
	var step_v: Vector2 = delta / total
	var stride: float = maxf(2.0, dash_len + gap_len)
	var pos: float = 0.0
	while pos < total:
		var end_p: float = minf(total, pos + dash_len)
		ctrl.draw_line(a + step_v * pos, a + step_v * end_p, col, width, true)
		pos += stride

func _draw_arrow(ctrl: Control, a: Vector2, b: Vector2, col: Color, width: float, head_len: float = 8.0) -> void:
	ctrl.draw_line(a, b, col, width, true)
	var d: Vector2 = b - a
	if d.length_squared() < 4.0:
		return
	var dir: Vector2 = d.normalized()
	var perp: Vector2 = dir.orthogonal()
	ctrl.draw_line(b, b - dir * head_len + perp * (head_len * 0.48), col, width, true)
	ctrl.draw_line(b, b - dir * head_len - perp * (head_len * 0.48), col, width, true)

func _draw_starburst(ctrl: Control, center: Vector2, r_outer: float, r_inner: float, spikes: int, col: Color) -> void:
	var n: int = maxi(3, spikes)
	var pts := PackedVector2Array()
	for i in range(n * 2):
		var ang: float = (float(i) / float(n * 2)) * TAU - PI * 0.5
		var r: float = r_outer if (i % 2) == 0 else r_inner
		pts.append(center + Vector2(cos(ang), sin(ang)) * r)
	for i in range(n * 2):
		var tri := PackedVector2Array([center, pts[i], pts[(i + 1) % (n * 2)]])
		ctrl.draw_colored_polygon(tri, col)

func _draw_pill(ctrl: Control, fnt: Font, center: Vector2, text: String, font_size: int, bg_col: Color, border_col: Color, text_col: Color) -> void:
	if fnt == null or text == "":
		return
	var sz: Vector2 = fnt.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pad_x: float = 5.0
	var pad_y: float = 2.0
	var rect := Rect2(center.x - sz.x * 0.5 - pad_x, center.y - sz.y * 0.5 - pad_y, sz.x + pad_x * 2.0, sz.y + pad_y * 2.0)
	ctrl.draw_rect(rect, bg_col, true)
	ctrl.draw_rect(rect, border_col, false, 1.2)
	ctrl.draw_string(fnt, Vector2(rect.position.x + pad_x, rect.position.y + pad_y + sz.y * 0.78), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_col)

# ==============================================================================
# Doc Query, Geometry & Cache Helpers
# ==============================================================================

func _sync_doc_caches(doc: Dictionary) -> void:
	var sig: String = "%s:%d:%d:%d:%d:%d:%d:%d:%d:%d:%d:%d:%d" % [
		str(doc.get("id", "")),
		int(doc.get("map_w", 0)),
		int(doc.get("map_h", 0)),
		(doc.get("walls", {}) as Dictionary).size(),
		(doc.get("chasms", {}) as Dictionary).size(),
		(doc.get("wooden_bridges", {}) as Dictionary).size(),
		(doc.get("doors", {}) as Dictionary).size(),
		(doc.get("elevation", {}) as Dictionary).size(),
		(doc.get("surfaces", {}) as Dictionary).size(),
		(doc.get("wall_hazards", {}) as Dictionary).size(),
		(doc.get("props", []) as Array).size(),
		(doc.get("obstacles", []) as Array).size(),
		(doc.get("monsters", []) as Array).size(),
	]
	if sig != _last_geom_sig:
		_last_geom_sig = sig
		_runoff_cache.clear()
		_prism_cache.clear()
		_occlusion_cache_sig = ""

func _tile_elev(doc: Dictionary, p: Vector2i) -> int:
	if doc.is_empty():
		return 1
	return int((doc.get("elevation", {}) as Dictionary).get(p, 1))

static func _in_bounds(p: Vector2i, mw: int, mh: int) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < mw and p.y < mh

static func _pt_near_vp(pt: Vector2, vp_size: Vector2, margin: float) -> bool:
	return pt.x >= -margin and pt.y >= -margin and pt.x <= vp_size.x + margin and pt.y <= vp_size.y + margin

func _footprint_tiles(doc: Dictionary, center: Vector2i, active_brush: String, brush_size: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var use_sz: int = brush_size if DRAG_BRUSHES.has(active_brush) else 1
	var half: int = int(use_sz / 2)
	var allow_rim: bool = active_brush in ["T_WALL", "T_PORTCULLIS", "T_WATER_GRATE", "T_OIL_PIPE"]
	for dy in range(-half, use_sz - half):
		for dx in range(-half, use_sz - half):
			var tp := Vector2i(center.x + dx, center.y + dy)
			var in_play: bool = tp.x >= 2 and tp.y >= 2 and tp.x < mw - 2 and tp.y < mh - 2
			var in_inner: bool = tp.x >= 1 and tp.y >= 1 and tp.x < mw - 1 and tp.y < mh - 1
			if in_play or (allow_rim and in_inner):
				out.append(tp)
	return out

func _trace_obs_lane_doc(doc: Dictionary, ob0: Dictionary) -> Array[Vector2i]:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {}) as Dictionary
	var ok: String = str(ob0.get("kind", ""))
	var op: Vector2i = _to_vec2i(ob0.get("pos", Vector2i.ZERO))
	var out: Array[Vector2i] = []
	if not LANE_OBSTACLES.has(ok):
		out.append(op)
		return out
	var odir: Vector2i = _to_vec2i(ob0.get("dir", Vector2i(1, 0)))
	if odir == Vector2i.ZERO:
		odir = Vector2i(1, 0)
	var olen: int = clampi(int(ob0.get("length", 3)), 1, 14)
	for i in range(olen):
		var tp: Vector2i = op + odir * i
		if tp.x <= 0 or tp.y <= 0 or tp.x >= mw - 1 or tp.y >= mh - 1:
			break
		if i > 0 and walls.has(tp):
			break
		out.append(tp)
	if out.is_empty():
		out.append(op)
	return out

func _compute_lane_base_elev_doc(doc: Dictionary, lane: Array[Vector2i]) -> int:
	var walls: Dictionary = doc.get("walls", {}) as Dictionary
	var chasms: Dictionary = doc.get("chasms", {}) as Dictionary
	var elev: Dictionary = doc.get("elevation", {}) as Dictionary
	for tp in lane:
		if not walls.has(tp) and not chasms.has(tp):
			return int(elev.get(tp, 1))
	return 1

func _compute_hoist_bounds_doc(doc: Dictionary, ob0: Dictionary) -> Vector2i:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {}) as Dictionary
	var chasms: Dictionary = doc.get("chasms", {}) as Dictionary
	var elev: Dictionary = doc.get("elevation", {}) as Dictionary
	var op: Vector2i = _to_vec2i(ob0.get("pos", Vector2i.ZERO))
	var span_len: int = maxi(1, int(ob0.get("length", 2)))
	var min_e: int = 99
	var max_e: int = -1
	for d4 in CARDINALS:
		var np: Vector2i = op + d4
		if not _in_bounds(np, mw, mh) or walls.has(np) or chasms.has(np):
			continue
		var ev: int = int(elev.get(np, 1))
		min_e = mini(min_e, ev)
		max_e = maxi(max_e, ev)
	if min_e > max_e:
		var se: int = clampi(int(elev.get(op, 1)), 0, 3)
		return Vector2i(se, clampi(se + span_len, se + 1, 4))
	if max_e > min_e:
		return Vector2i(min_e, max_e)
	if min_e >= 4:
		return Vector2i(clampi(4 - span_len, 0, 3), 4)
	return Vector2i(min_e, clampi(min_e + span_len, min_e + 1, 4))

func _find_prop_at(doc: Dictionary, gp: Vector2i) -> Dictionary:
	for pr_raw in doc.get("props", []):
		if pr_raw is Dictionary and _to_vec2i((pr_raw as Dictionary).get("pos", Vector2i(-99, -99))) == gp:
			return pr_raw as Dictionary
	return {}

func _find_obstacle_at(doc: Dictionary, gp: Vector2i) -> Dictionary:
	for ob_raw in doc.get("obstacles", []):
		if ob_raw is Dictionary and _to_vec2i((ob_raw as Dictionary).get("pos", Vector2i(-99, -99))) == gp:
			return ob_raw as Dictionary
	return {}

func _has_guard_or_patrol_at(doc: Dictionary, gp: Vector2i) -> bool:
	for mon_raw in doc.get("monsters", []):
		if not (mon_raw is Dictionary):
			continue
		var mon: Dictionary = mon_raw as Dictionary
		if _to_vec2i(mon.get("pos", Vector2i(-99, -99))) == gp:
			return true
		for wp_raw in mon.get("patrol_pts", []):
			if _to_vec2i(wp_raw) == gp:
				return true
	return false

static func _bresenham_line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dx: int = absi(b.x - a.x)
	var dy: int = absi(b.y - a.y)
	var sx: int = 1 if a.x < b.x else -1
	var sy: int = 1 if a.y < b.y else -1
	var err: int = dx - dy
	var cx: int = a.x
	var cy: int = a.y
	var safety: int = 0
	while safety < 512:
		safety += 1
		out.append(Vector2i(cx, cy))
		if cx == b.x and cy == b.y:
			break
		var e2: int = err * 2
		if e2 > -dy:
			err -= dy
			cx += sx
		if e2 < dx:
			err += dx
			cy += sy
	return out

static func _sample_polyline_2d(pts: PackedVector2Array, u: float) -> Vector2:
	if pts.is_empty():
		return Vector2.ZERO
	if pts.size() == 1:
		return pts[0]
	var total: float = 0.0
	for i in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	if total <= 0.001:
		return pts[0]
	var target: float = clampf(u, 0.0, 1.0) * total
	var acc: float = 0.0
	for i in range(pts.size() - 1):
		var seg: float = pts[i].distance_to(pts[i + 1])
		if acc + seg >= target and seg > 0.001:
			return pts[i].lerp(pts[i + 1], (target - acc) / seg)
		acc += seg
	return pts[pts.size() - 1]

static func _xform_local_pt(p: Vector2i, w: int, h: int, rot_cw: int, flip_x: bool) -> Vector2i:
	var x: int = (w - 1 - p.x) if flip_x else p.x
	var y: int = p.y
	var r: int = posmod(rot_cw, 4)
	match r:
		1:
			return Vector2i(h - 1 - y, x)
		2:
			return Vector2i(w - 1 - x, h - 1 - y)
		3:
			return Vector2i(y, w - 1 - x)
		_:
			return Vector2i(x, y)

static func _xform_local_dir(d: Vector2i, rot_cw: int, flip_x: bool) -> Vector2i:
	var x: int = -d.x if flip_x else d.x
	var y: int = d.y
	var r: int = posmod(rot_cw, 4)
	match r:
		1:
			return Vector2i(-y, x)
		2:
			return Vector2i(-x, -y)
		3:
			return Vector2i(y, -x)
		_:
			return Vector2i(x, y)

static func _brush_preview_color(bid: String) -> Color:
	if bid == "T_WALL" or bid == "T_PORTCULLIS":
		return Color("#94a3b8")
	if bid == "T_CRACKED" or bid == "T_BRIDGE":
		return Color("#f59e0b")
	if bid == "T_CHASM":
		return Color("#38bdf8")
	if bid == "S_WET" or bid == "S_ICE" or bid == "T_WATER_GRATE":
		return Color("#22d3ee")
	if bid == "S_OIL" or bid == "T_OIL_PIPE":
		return Color("#c084fc")
	if bid == "S_ACID" or bid == "S_GAS":
		return Color("#a3e635")
	if bid == "T_CARPET":
		return Color("#f87171")
	if bid == "S_CLEAR":
		return Color("#f8fafc")
	return Color("#7dd3fc")

static func _synergy_edge_color(kind_lower: String) -> Color:
	if kind_lower.contains("oil") or kind_lower.contains("pyro") or kind_lower.contains("fire"):
		return Color(0.98, 0.54, 0.16, 0.42)
	if kind_lower.contains("water") or kind_lower.contains("hydro") or kind_lower.contains("shock"):
		return Color(0.22, 0.78, 0.98, 0.42)
	if kind_lower.contains("prism") or kind_lower.contains("optic"):
		return Color(0.58, 0.72, 1.0, 0.46)
	if kind_lower.contains("acid") or kind_lower.contains("vitriol"):
		return Color(0.64, 0.90, 0.21, 0.40)
	if kind_lower.contains("thermal") or kind_lower.contains("slag"):
		return Color(0.96, 0.28, 0.34, 0.46)
	return Color(0.98, 0.82, 0.30, 0.36)

# ==============================================================================
# Safe `mm` Property Accessors (Object or Dictionary, never throws on missing)
# ==============================================================================

static func _mm_raw(mm, key: String) -> Variant:
	if mm is Dictionary:
		return (mm as Dictionary).get(key, null)
	if mm is Object:
		return (mm as Object).get(key)
	return null

static func _mm_get_fallback(mm, key: String, alt: String) -> Variant:
	var v: Variant = _mm_raw(mm, key)
	if v != null:
		return v
	return _mm_raw(mm, alt)

static func _mm_bool(mm, key: String, def: bool) -> bool:
	var v: Variant = _mm_raw(mm, key)
	return def if v == null else bool(v)

static func _mm_int(mm, key: String, def: int) -> int:
	var v: Variant = _mm_raw(mm, key)
	return def if v == null else int(v)

static func _mm_float(mm, key: String, def: float) -> float:
	var v: Variant = _mm_raw(mm, key)
	return def if v == null else float(v)

static func _mm_str(mm, key: String, def: String) -> String:
	var v: Variant = _mm_raw(mm, key)
	return def if v == null else str(v)

static func _mm_vec2i(mm, key: String, def: Vector2i) -> Vector2i:
	var v: Variant = _mm_raw(mm, key)
	return def if v == null else _to_vec2i(v, def)

static func _mm_rect2i(mm, key: String, def: Rect2i) -> Rect2i:
	var v: Variant = _mm_raw(mm, key)
	return def if v == null else _to_rect2i(v, def)

static func _mm_arr(mm, key: String) -> Array:
	var v: Variant = _mm_raw(mm, key)
	return (v as Array) if v is Array else []

static func _mm_arr_fallback(mm, key: String, alt: String) -> Array:
	var v: Variant = _mm_raw(mm, key)
	if v is Array:
		return v as Array
	var v2: Variant = _mm_raw(mm, alt)
	return (v2 as Array) if v2 is Array else []

static func _mm_dict(mm, key: String) -> Dictionary:
	var v: Variant = _mm_raw(mm, key)
	return (v as Dictionary) if v is Dictionary else {}

static func _to_vec2i(v: Variant, def: Vector2i = Vector2i.ZERO) -> Vector2i:
	if v is Vector2i:
		return v as Vector2i
	if v is Vector2:
		var vv: Vector2 = v as Vector2
		return Vector2i(int(round(vv.x)), int(round(vv.y)))
	if v is Array and (v as Array).size() >= 2:
		var a: Array = v as Array
		return Vector2i(int(a[0]), int(a[1]))
	return def

static func _to_rect2i(v: Variant, def: Rect2i = Rect2i()) -> Rect2i:
	if v is Rect2i:
		return v as Rect2i
	if v is Array and (v as Array).size() >= 4:
		var a: Array = v as Array
		return Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))
	return def
