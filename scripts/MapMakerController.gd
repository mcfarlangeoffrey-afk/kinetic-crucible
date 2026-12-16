extends RefCounted
class_name MapMakerController

## Kinetic Crucible — Live 3D Curated Map Maker Controller
## Supports:
##   - Variable map sizes (Compact 28x20, Gauntlet 36x24, Compound 44x28, Grand 56x36)
##   - Live 3D sculpting (Terrain, Elevation, Ramps, Doors, Chasms, Wall Pipes, 7 Clockwork Obstacles,
##     Props, Elemental Surfaces, Guards, Patrol Splines, Chandeliers, Pressure-Plate Jets)
##   - Difficulty Layer authoring & preview (Standard / Hard / Apex) on a single map blueprint
##   - 40-step Undo/Redo stack, 1-click Built-in Diorama importer, JSON Save/Load (`res://data/maps/`)
##   - Instant [P] Edit <-> Playtest toggle with full 60 FPS gameplay, AI Freeze & God Mode
##   - Real-time 3D-projected overlays: Grid, Wire Links, Patrol Splines, Jump/Kick Physics Rulers & Validator!

const Schema = preload("res://scripts/MapSchema.gd")
const DioramaLib = preload("res://scripts/DioramaLibrary.gd")
const Builder = preload("res://scripts/Diorama3DBuilder.gd")

const TILE_SIZE := 48.0
const TILE_3D := 2.0
const SCALE_2D_TO_3D := TILE_3D / TILE_SIZE
const MAX_UNDO := 40

const TERRAIN_TOOLS: Array[Dictionary] = [
	{"id": "T_SUNKEN", "label": "Sunken (z=0)", "col": Color("#64748b"), "hint": "Lowest drainage pit / quench basin (0m)."},
	{"id": "T_FLOOR", "label": "Floor (z=1)", "col": Color("#94a3b8"), "hint": "Main lower flagstone floor (1.15m)."},
	{"id": "T_HIGH", "label": "Mezzanine (z=2)", "col": Color("#cbd5e1"), "hint": "Elevated mezzanine floor (2.30m; sheer cliff over z=0)."},
	{"id": "T_TIER3", "label": "Catwalk (z=3)", "col": Color("#e2e8f0"), "hint": "High gallery / stair landing (3.45m; sheer cliff over z=1)."},
	{"id": "T_TIER4", "label": "Summit (z=4)", "col": Color("#f8fafc"), "hint": "Uppermost fortress floor (4.60m; sheer cliff over z=2)."},
	{"id": "T_WALL", "label": "Stone Wall", "col": Color("#475569"), "hint": "Destructible solid masonry (#)."},
	{"id": "T_CRACKED", "label": "Cracked Wall", "col": Color("#d97706"), "hint": "Fragile breachable masonry (C)."},
	{"id": "T_PORTCULLIS", "label": "Portcullis Vista", "col": Color("#60a5fa"), "hint": "Outer barred fortress vista (G)."},
	{"id": "T_CHASM", "label": "Abyssal Chasm", "col": Color("#0f172a"), "hint": "Deep pit (1-2t jumpable!)."},
	{"id": "T_BRIDGE", "label": "Wood Bridge", "col": Color("#b45309"), "hint": "Burnable / collapsible bridge (B)."},
	{"id": "T_RAMP", "label": "Stone Ramp [R]", "col": Color("#cbd5e1"), "hint": "Connects elevations; [R] rotates downhill dir."},
	{"id": "T_WEAK_LEDGE", "label": "Weak Ledge", "col": Color("#fbbf24"), "hint": "Collapsible z=2 cliff lip (W)."},
	{"id": "T_DOOR_WOOD", "label": "Wood Door", "col": Color("#a16207"), "hint": "Quiet [E] open; flammable & bashable."},
	{"id": "T_DOOR_IRON", "label": "Iron Door", "col": Color("#94a3b8"), "hint": "Fireproof heavy door (Acid melts!)."},
	{"id": "T_CARPET", "label": "Runner Carpet", "col": Color("#dc2626"), "hint": "Flammable crimson runner carpet."},
	{"id": "T_GRATE", "label": "Floor Grate", "col": Color("#475569"), "hint": "Iron steam drain grate (~)."},
	{"id": "T_WATER_GRATE", "label": "Water Pipe [R]", "col": Color("#38bdf8"), "hint": "Rupturable flood wall sluice; [R] sets flow dir."},
	{"id": "T_OIL_PIPE", "label": "Oil Pipe [R]", "col": Color("#a855f7"), "hint": "Rupturable oil wall conduit; [R] sets flow dir."},
	{"id": "T_SPAWN", "label": "Player Spawn", "col": Color("#4ade80"), "hint": "Sets Hero starting tile & Entry Gatehouse."},
	{"id": "T_EXIT", "label": "Exit Stairs", "col": Color("#fde047"), "hint": "Sets Golden Descending Exit Stairs."},
]

const OBSTACLE_TOOLS: Array[Dictionary] = [
	{"id": "O_FLAME_VENT", "kind": "FLAME_VENT", "label": "Flame Vent [R]", "col": Color("#fb923c")},
	{"id": "O_SHOCK_COIL", "kind": "SHOCK_COIL", "label": "Shock Coil [R]", "col": Color("#38bdf8")},
	{"id": "O_FORGE_PISTON", "kind": "FORGE_PISTON", "label": "Forge Piston", "col": Color("#eab308")},
	{"id": "O_CRUMBLING_SLAB", "kind": "CRUMBLING_SLAB", "label": "Crumbling Slab", "col": Color("#a8a29e")},
	{"id": "O_SAW_TRACK", "kind": "SAW_TRACK", "label": "Foundry Saw [R]", "col": Color("#ef4444")},
	{"id": "O_DRAWBRIDGE", "kind": "DRAWBRIDGE", "label": "Iron Drawbridge", "col": Color("#c084fc")},
	{"id": "O_WINCH_GATE", "kind": "WINCH_GATE", "label": "Winch Portcullis", "col": Color("#94a3b8")},
	{"id": "O_SEAL_LOCK", "kind": "SEAL_LOCK", "label": "Seal Lock Valve", "col": Color("#2dd4bf")},
	{"id": "O_RAIL_SHUTTLE", "kind": "RAIL_SHUTTLE", "label": "Ore Shuttle [R]", "col": Color("#f59e0b")},
	{"id": "O_FORGE_HOIST", "kind": "FORGE_HOIST", "label": "Forge Hoist", "col": Color("#38bdf8")},
	{"id": "O_BELLOWS_DAMPER", "kind": "BELLOWS_DAMPER", "label": "Furnace Throttle [R]", "col": Color("#f97316")},
	{"id": "O_SLAG_SLUICE", "kind": "SLAG_SLUICE", "label": "Slag Sluice [R]", "col": Color("#ef4444")},
	{"id": "O_SLAG_GATE", "kind": "SLAG_SEALED_GATE", "label": "Slag Bulkhead", "col": Color("#dc2626")},
	{"id": "O_SABOTEUR_PULLEY", "kind": "SABOTEUR_PULLEY", "label": "Escape Pulley", "col": Color("#38bdf8")},
	{"id": "O_LINK_SWITCH", "kind": "", "label": "Link Floor Switch", "col": Color("#f59e0b")},
	{"id": "O_CHANDELIER", "kind": "", "label": "Chandelier+Winch", "col": Color("#fde047")},
	{"id": "O_PLATE_JET", "kind": "", "label": "Plate -> Wall Jet", "col": Color("#f97316")},
	{"id": "O_CALTROPS", "kind": "", "label": "Caltrops Trap", "col": Color("#cbd5e1")},
	{"id": "O_SELECT", "kind": "", "label": "Inspect / Tune", "col": Color("#38bdf8")},
]

const PROP_TOOLS: Array[Dictionary] = [
	{"id": "P_OIL_CASK", "kind": "OIL_CASK", "label": "Oil Cask", "col": Color("#a855f7")},
	{"id": "P_BOULDER", "kind": "BOULDER", "label": "Siege Boulder", "col": Color("#a8a29e")},
	{"id": "P_BRAZIER", "kind": "BRAZIER", "label": "Lit Brazier", "col": Color("#fb923c")},
	{"id": "P_PRISM", "kind": "PRISM", "label": "90° Prism", "col": Color("#38bdf8")},
	{"id": "P_PILLAR", "kind": "CRUMBLING_PILLAR", "label": "Domino Pillar", "col": Color("#cbd5e1")},
	{"id": "P_ANVIL", "kind": "FORGE_ANVIL", "label": "Forge Anvil", "col": Color("#f59e0b")},
	{"id": "P_SHRINE", "kind": "SHRINE", "label": "Leyline Shrine", "col": Color("#c084fc")},
	{"id": "S_WET", "kind": "WET", "label": "Water Pool", "col": Color("#38bdf8")},
	{"id": "S_OIL", "kind": "OIL", "label": "Oil Slick", "col": Color("#9333ea")},
	{"id": "S_ACID", "kind": "ACID", "label": "Vitriol Acid", "col": Color("#84cc16")},
	{"id": "S_ICE", "kind": "ICE", "label": "Ice Patch", "col": Color("#67e8f9")},
	{"id": "S_GAS", "kind": "GAS", "label": "Methane Gas", "col": Color("#bef264")},
	{"id": "S_CLEAR", "kind": "CLEAR", "label": "Clear Surface", "col": Color("#e2e8f0")},
	{"id": "FX_CLERESTORY", "kind": "CLERESTORY", "label": "Light Shaft", "col": Color("#fef08a")},
]

const SCENIC_TOOLS: Array[Dictionary] = [
	{"id": "SC_BLAST_FURNACE", "kind": "BLAST_FURNACE", "color_kind": "GOLD", "label": "Blast Furnace", "col": Color("#ea580c")},
	{"id": "SC_BELLOWS", "kind": "BELLOWS_RIG", "color_kind": "GOLD", "label": "Forge Bellows [R]", "col": Color("#d97706")},
	{"id": "SC_CASTING_BED", "kind": "CASTING_BED", "color_kind": "GOLD", "label": "Casting Bed [R]", "col": Color("#f97316")},
	{"id": "SC_GANTRY_CRANE", "kind": "GANTRY_CRANE", "color_kind": "GOLD", "label": "Gantry Crane [R]", "col": Color("#94a3b8")},
	{"id": "SC_ORE_RAIL", "kind": "ORE_RAIL", "color_kind": "GOLD", "label": "Ore Rail [R]", "col": Color("#64748b")},
	{"id": "SC_INGOT_STACK", "kind": "INGOT_STACK", "color_kind": "GOLD", "label": "Ingot Stack [R]", "col": Color("#78716c")},
	{"id": "SC_SLAG_CHANNEL", "kind": "SLAG_CHANNEL", "color_kind": "GOLD", "label": "Slag Channel [R]", "col": Color("#fb923c")},
	{"id": "SC_SPILLWAY_GUTTER", "kind": "SPILLWAY_GUTTER", "color_kind": "SAPPHIRE", "label": "Spillway Gutter [R]", "col": Color("#38bdf8")},
	{"id": "SC_DERAILED_CART", "kind": "DERAILED_CART", "color_kind": "GOLD", "label": "Derailed Cart [R]", "col": Color("#d97706")},
	{"id": "SC_COLOSSUS_MOLD", "kind": "COLOSSUS_MOLD", "color_kind": "GOLD", "label": "Colossus Mold [R]", "col": Color("#f97316")},
	{"id": "SC_SABOTEUR_BENCH", "kind": "SABOTEUR_WORKBENCH", "color_kind": "SAPPHIRE", "label": "Saboteur Bench [R]", "col": Color("#38bdf8")},
	{"id": "SC_WARPLATE_STAGING", "kind": "WARPLATE_STAGING", "color_kind": "GOLD", "label": "Warplate Rack [R]", "col": Color("#94a3b8")},
	{"id": "SC_MOLTEN_CASCADE", "kind": "MOLTEN_CASCADE", "color_kind": "GOLD", "label": "Molten Pour [R]", "col": Color("#fb923c")},
	{"id": "SC_WATERFALL", "kind": "SCENIC_WATERFALL", "color_kind": "SAPPHIRE", "label": "Chasm Waterfall [R]", "col": Color("#67e8f9")},
	{"id": "SC_WHEEL", "kind": "FOUNDRY_WHEEL", "color_kind": "GOLD", "label": "Foundry Wheel [R]", "col": Color("#f59e0b")},
	{"id": "SC_CAULDRON", "kind": "CRUCIBLE_CAULDRON", "color_kind": "GOLD", "label": "Molten Cauldron", "col": Color("#f97316")},
	{"id": "SC_ROSE_GOLD", "kind": "ROSE_WINDOW", "color_kind": "GOLD", "label": "Rose Window (Gold)", "col": Color("#fbbf24")},
	{"id": "SC_ROSE_SAPPHIRE", "kind": "ROSE_WINDOW", "color_kind": "SAPPHIRE", "label": "Rose Window (Blue)", "col": Color("#38bdf8")},
	{"id": "SC_ROSE_CRIMSON", "kind": "ROSE_WINDOW", "color_kind": "CRIMSON", "label": "Rose Window (Ruby)", "col": Color("#f43f5e")},
	{"id": "SC_STATUE", "kind": "WARRIOR_STATUE", "color_kind": "GOLD", "label": "Gothic Statue [R]", "col": Color("#cbd5e1")},
	{"id": "SC_ERASE", "kind": "ERASE", "color_kind": "", "label": "Erase Scenic", "col": Color("#94a3b8")},
]

const FOE_TOOLS: Array[Dictionary] = [
	{"id": "F_GOBLIN", "arch": "GOBLIN", "label": "Skirmisher", "col": Color("#4ade80")},
	{"id": "F_POWDER", "arch": "POWDER_BEARER", "label": "Powder-Bearer", "col": Color("#fb923c")},
	{"id": "F_WARDEN", "arch": "SHIELD_WARDEN", "label": "Shield Warden", "col": Color("#fbbf24")},
	{"id": "F_MARKSMAN", "arch": "MARKSMAN", "label": "Marksman", "col": Color("#f87171")},
	{"id": "F_BRUTE", "arch": "FOUNDRY_BRUTE", "label": "Foundry Brute", "col": Color("#f97316")},
	{"id": "F_ZEALOT", "arch": "ARC_ZEALOT", "label": "Arc Zealot", "col": Color("#38bdf8")},
	{"id": "F_BOSS", "arch": "BOSS", "label": "Warden Boss 2x2", "col": Color("#ef4444")},
	{"id": "F_PATROL", "arch": "", "label": "Edit Patrol Path", "col": Color("#fde047")},
	{"id": "F_TOGGLE_VIP", "arch": "", "label": "Toggle Overseer", "col": Color("#f59e0b")},
	{"id": "F_ERASE", "arch": "", "label": "Remove Guard", "col": Color("#94a3b8")},
]

var m: Node2D = null
var doc: Dictionary = {}
var is_editing: bool = true
var active_difficulty: int = 1
var ai_frozen: bool = false
var god_mode: bool = false

var active_brush_id: String = "T_WALL"
var brush_size: int = 1
var brush_dir: Vector2i = Vector2i(1, 0)
var brush_min_diff: int = 1
var brush_max_diff: int = 3
var place_overseer: bool = false

# Default obstacle authoring params (synced to selected obstacle when inspecting!)
var obs_length: int = 3
var obs_period: float = 3.4
var obs_active_dur: float = 1.0
var obs_phase: float = 0.0
var obs_damage: int = 6

var selected_obs_id: String = ""
var selected_mon_id: String = ""
var pending_link_mode: String = "" # "" | "CHANDELIER_WINCH" | "PLATE_NOZZLE" | "OBS_SWITCH"
var pending_link_origin: Vector2i = Vector2i(-1, -1)

# Authoring Overlays
var show_grid: bool = true
var show_links: bool = true
var show_rulers: bool = true
var show_vision: bool = true

# Editor Camera & Input Drag State
var edit_cam_pos: Vector2 = Vector2(864.0, 576.0)
var edit_cam_zoom: float = 0.72
var hover_tile: Vector2i = Vector2i(-1, -1)
var _lmb_painting: bool = false
var _rmb_erasing: bool = false
var _mmb_panning: bool = false
var _mmb_last_vp: Vector2 = Vector2.ZERO
var _stroke_painted: Dictionary = {}
var _stroke_dirty: bool = false
var _uid_counter: int = 1

var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []
var validation_issues: Array[Dictionary] = []
var map_score: Dictionary = {}
var status_toast: String = ""
var status_toast_t: float = 0.0

func _init(host: Node2D) -> void:
	m = host

func cleanup() -> void:
	_undo_stack.clear()
	_redo_stack.clear()
	validation_issues.clear()
	_stroke_painted.clear()

func open_session(load_slug: String = "") -> void:
	_undo_stack.clear()
	_redo_stack.clear()
	selected_obs_id = ""
	selected_mon_id = ""
	pending_link_mode = ""
	pending_link_origin = Vector2i(-1, -1)
	is_editing = true
	active_difficulty = 1
	ai_frozen = false
	god_mode = false

	if load_slug != "":
		var loaded: Dictionary = Schema.load_map_json(load_slug)
		if not loaded.is_empty():
			doc = loaded
		else:
			doc = Schema.build_showcase_gauntlet_doc()
	elif doc.is_empty():
		var saved_grand: Dictionary = Schema.load_map_json("crucible_foundry_grand_01")
		if not saved_grand.is_empty():
			doc = saved_grand
		else:
			doc = Schema.build_grand_foundry_doc()
			Schema.save_map_json(doc, "crucible_foundry_grand_01")
		if Schema.load_map_json("foundry_gauntlet_01").is_empty():
			Schema.save_map_json(Schema.build_showcase_gauntlet_doc(), "foundry_gauntlet_01")

	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	edit_cam_pos = Vector2(float(mw) * TILE_SIZE * 0.5, float(mh) * TILE_SIZE * 0.5)
	edit_cam_zoom = 0.52 if mw >= 52 else (0.68 if mw >= 42 else 0.80)
	rebuild_live_preview(false)
	set_toast("Map Maker Ready — LMB Paint · RMB Erase · WASD/MMB Pan · [R] Rotate · [P] Playtest!")

func set_toast(msg: String, dur: float = 3.2) -> void:
	status_toast = msg
	status_toast_t = dur
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_status()

func get_active_floor_gen() -> Dictionary:
	if doc.is_empty():
		doc = Schema.create_blank_map(36, 24, "Untitled Crucible", 1)
	return Schema.compile_to_floor_gen(doc, active_difficulty, null)

func get_active_biome_depth() -> int:
	return clampi(int(doc.get("biome_depth", 1)), 1, 18)

func push_undo() -> void:
	if doc.is_empty():
		return
	_undo_stack.append(doc.duplicate(true))
	if _undo_stack.size() > MAX_UNDO:
		_undo_stack.pop_front()
	_redo_stack.clear()

func undo() -> void:
	if _undo_stack.is_empty():
		set_toast("Nothing to undo.")
		return
	_redo_stack.append(doc.duplicate(true))
	doc = _undo_stack.pop_back()
	rebuild_live_preview(true)
	set_toast("Undo (%d remaining)" % _undo_stack.size())

func redo() -> void:
	if _redo_stack.is_empty():
		set_toast("Nothing to redo.")
		return
	_undo_stack.append(doc.duplicate(true))
	doc = _redo_stack.pop_back()
	rebuild_live_preview(true)
	set_toast("Redo (%d remaining)" % _redo_stack.size())

func rotate_brush_dir() -> void:
	if brush_dir == Vector2i(1, 0): brush_dir = Vector2i(0, 1)
	elif brush_dir == Vector2i(0, 1): brush_dir = Vector2i(-1, 0)
	elif brush_dir == Vector2i(-1, 0): brush_dir = Vector2i(0, -1)
	else: brush_dir = Vector2i(1, 0)
	# Also rotate currently selected obstacle if one is selected!
	if selected_obs_id != "":
		var ob: Dictionary = _find_doc_obstacle(selected_obs_id)
		if not ob.is_empty():
			push_undo()
			ob["dir"] = brush_dir
			rebuild_live_preview(true)
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0, 1.12)
	set_toast("Direction: %s" % _dir_name(brush_dir), 1.6)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func _dir_name(d: Vector2i) -> String:
	if d == Vector2i(1, 0): return "EAST (→)"
	if d == Vector2i(-1, 0): return "WEST (←)"
	if d == Vector2i(0, 1): return "SOUTH (↓)"
	if d == Vector2i(0, -1): return "NORTH (↑)"
	return "EAST (→)"

func select_brush(bid: String) -> void:
	active_brush_id = bid
	pending_link_mode = ""
	pending_link_origin = Vector2i(-1, -1)
	# Load sensible defaults when picking an obstacle brush!
	for ot in OBSTACLE_TOOLS:
		if str(ot["id"]) == bid and str(ot.get("kind", "")) != "":
			var odef: Dictionary = Schema.get_obstacle_def(str(ot["kind"]))
			obs_length = int(odef["default_length"])
			obs_period = float(odef["default_period"])
			obs_active_dur = float(odef["default_active"])
			obs_damage = int(odef["default_damage"])
			break
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func set_difficulty(level: int) -> void:
	active_difficulty = clampi(level, 1, 3)
	rebuild_live_preview(is_editing)
	var cfg: Dictionary = Schema.get_difficulty_cfg(active_difficulty)
	set_toast("Difficulty Layer: %s (%s · Obstacles %.2fx)" % [str(cfg["name"]), str(cfg["subtitle"]), float(cfg["obstacle_speed_mult"])])

func set_biome_depth(b_depth: int) -> void:
	push_undo()
	doc["biome_depth"] = clampi(b_depth, 1, 18)
	rebuild_live_preview(true)

func set_industrial_purpose(purpose_txt: String) -> void:
	var trimmed: String = purpose_txt.strip_edges()
	if str(doc.get("industrial_purpose", "")) == trimmed:
		return
	push_undo()
	doc["industrial_purpose"] = trimmed
	map_score = Schema.score_map(doc)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()
	set_toast("Updated Industrial Purpose!", 2.0)

func set_difficulty_condition(diff_lvl: int, cond_id: String) -> void:
	push_undo()
	var dmap: Dictionary = doc.get("difficulty_conditions", {"1": "CLEAR", "2": "CLEAR", "3": "OIL_SEEP"})
	dmap[str(clampi(diff_lvl, 1, 3))] = cond_id
	doc["difficulty_conditions"] = dmap
	rebuild_live_preview(true)

func new_blank_map(w: int, h: int, title: String = "New Crucible") -> void:
	push_undo()
	doc = Schema.create_blank_map(w, h, title, int(doc.get("biome_depth", 1)))
	selected_obs_id = ""
	selected_mon_id = ""
	edit_cam_pos = Vector2(float(w) * TILE_SIZE * 0.5, float(h) * TILE_SIZE * 0.5)
	edit_cam_zoom = 0.52 if w >= 52 else (0.66 if w >= 42 else 0.80)
	rebuild_live_preview(false)
	set_toast("Created blank %dx%d map!" % [w, h])

func resize_current_map(new_w: int, new_h: int) -> void:
	push_undo()
	doc = Schema.resize_map(doc, new_w, new_h)
	edit_cam_pos = Vector2(float(new_w) * TILE_SIZE * 0.5, float(new_h) * TILE_SIZE * 0.5)
	rebuild_live_preview(false)
	set_toast("Resized map to %dx%d (existing interior preserved)." % [new_w, new_h])

func import_builtin_diorama(idx: int) -> void:
	push_undo()
	var tmp_rng := RandomNumberGenerator.new()
	tmp_rng.seed = 4200 + idx
	var raw: Dictionary
	var slug: String = "imported_diorama_%d" % idx
	if idx == -1:
		doc = Schema.build_grand_foundry_doc()
	elif idx == 0:
		doc = Schema.build_showcase_gauntlet_doc()
	else:
		match idx:
			1:
				raw = DioramaLib._build_cistern_overlook(1, tmp_rng)
				slug = "cistern_overlook_edit"
			2:
				raw = DioramaLib._build_smelting_gallery(2, tmp_rng)
				slug = "smelting_gallery_edit"
			_:
				raw = DioramaLib._build_crucible_spillway(3, tmp_rng)
				slug = "crucible_spillway_edit"
		doc = Schema.from_diorama_dict(raw, slug, idx)
	selected_obs_id = ""
	selected_mon_id = ""
	var mw: int = int(doc.get("map_w", 44))
	var mh: int = int(doc.get("map_h", 28))
	edit_cam_pos = Vector2(float(mw) * TILE_SIZE * 0.5, float(mh) * TILE_SIZE * 0.5)
	edit_cam_zoom = 0.52 if mw >= 52 else (0.64 if mw >= 42 else 0.78)
	rebuild_live_preview(false)
	set_toast("Imported: %s" % str(doc.get("title", slug)))

func save_current_map(title_override: String = "", slug_override: String = "", purpose_override: String = "") -> Dictionary:
	if title_override.strip_edges() != "":
		doc["title"] = title_override.strip_edges()
	if purpose_override.strip_edges() != "":
		doc["industrial_purpose"] = purpose_override.strip_edges()
	var slug_use: String = slug_override.strip_edges()
	if slug_use == "":
		slug_use = Schema.sanitize_slug(str(doc.get("title", doc.get("id", "custom_map"))))
	var res: Dictionary = Schema.save_map_json(doc, slug_use)
	if bool(res.get("ok", false)):
		if m != null and m.sfx != null:
			m.sfx.play("challenge_complete", -11.0, 1.15)
		set_toast("Saved JSON -> %s" % str(res.get("res_path", slug_use)), 3.8)
	else:
		if m != null and m.sfx != null:
			m.sfx.play("ui_error", -10.0)
		set_toast("Save FAILED: %s" % str(res.get("error", "unknown")), 4.0)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()
	return res

func load_saved_map(slug_or_path: String) -> bool:
	var loaded: Dictionary = Schema.load_map_json(slug_or_path)
	if loaded.is_empty():
		set_toast("Could not load map: %s" % slug_or_path)
		return false
	push_undo()
	doc = loaded
	selected_obs_id = ""
	selected_mon_id = ""
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	edit_cam_pos = Vector2(float(mw) * TILE_SIZE * 0.5, float(mh) * TILE_SIZE * 0.5)
	edit_cam_zoom = 0.52 if mw >= 52 else (0.66 if mw >= 42 else 0.80)
	rebuild_live_preview(false)
	set_toast("Loaded '%s' (%dx%d)" % [str(doc.get("title", slug_or_path)), mw, mh])
	return true

func focus_camera_on_tile(gp: Vector2i) -> void:
	edit_cam_pos = _tile_center(gp)
	if m != null and m.cam != null and is_editing:
		m.cam.position = edit_cam_pos

# ------------------------------------------------------------------------------
# Live Preview Rebuild & Instant [P] Edit <-> Playtest Loop
# ------------------------------------------------------------------------------

func rebuild_live_preview(preserve_cam: bool = true) -> void:
	if m == null:
		return
	var saved_cam_p: Vector2 = m.cam.position if (preserve_cam and m.cam != null) else edit_cam_pos
	var saved_zoom: float = m.target_zoom if preserve_cam else edit_cam_zoom
	m.depth = get_active_biome_depth()
	m.active_difficulty = active_difficulty
	m._generate_and_build_floor()
	if is_editing:
		_reveal_entire_map()
		edit_cam_pos = saved_cam_p
		edit_cam_zoom = clampf(saved_zoom, 0.42, 1.85)
		m.target_zoom = edit_cam_zoom
		if m.cam != null:
			m.cam.position = edit_cam_pos
			m._apply_camera_zoom()
		# Freeze Hero safely at spawn in Edit Mode
		if m.realtime != null:
			m.realtime.reset_floor_state()
	else:
		# Playtest starts with full Hero HP, Focus, Cooldowns, and Blueprint FOV (normal stealth rules!)
		var max_hp: int = int(m.player_ent.get("max_hp", 34))
		m.player_ent["hp"] = max_hp
		m.player_ent["ward"] = 0
		m.refill_belt_for_floor(true)
		m.target_zoom = 1.42
		if m.cam != null:
			m.cam.position = m._get_hero_camera_home()
			m._apply_camera_zoom()
		if m.realtime != null:
			m.realtime.reset_floor_state()
	validation_issues = Schema.validate_map(doc, active_difficulty)
	map_score = Schema.score_map(doc)
	if m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func toggle_playtest() -> void:
	if m == null:
		return
	_lmb_painting = false
	_rmb_erasing = false
	_mmb_panning = false
	pending_link_mode = ""
	if is_editing:
		if m.cam != null:
			edit_cam_pos = m.cam.position
			edit_cam_zoom = m.target_zoom
		is_editing = false
		rebuild_live_preview(false)
		if m.sfx != null:
			m.sfx.play("fanfare", -12.0, 1.15)
		set_toast("PLAYTEST [%s] — Full Controls! Press [P] to return to Editor!" % str(Schema.get_difficulty_cfg(active_difficulty)["name"]), 3.6)
	else:
		is_editing = true
		rebuild_live_preview(false)
		if m.sfx != null:
			m.sfx.play("ui_arm", -11.0, 0.95)
		set_toast("Returned to Map Maker Editor (Blueprint intact!).", 2.4)
	if m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()
	m._refresh_hud()

func reset_playtest() -> void:
	if is_editing:
		rebuild_live_preview(true)
		return
	rebuild_live_preview(false)
	if m != null and m.sfx != null:
		m.sfx.play("ui_arm", -11.0)
	set_toast("Playtest Reset [%s]!" % str(Schema.get_difficulty_cfg(active_difficulty)["name"]), 2.0)

func switch_hero(hero_idx: int) -> void:
	if m == null or DataDB.all_heroes.is_empty():
		return
	var hi: int = clampi(hero_idx, 0, DataDB.all_heroes.size() - 1)
	m.selected_hero_idx = hi
	m.hero_data = DataDB.all_heroes[hi]
	var hid: String = str(m.hero_data.get("id", "crag_forge"))
	m.hero_profile = AbilitySystem.get_hero_combat_profile(hid)
	m.shared_abilities = AbilitySystem.get_shared_abilities()
	m.hero_abilities = AbilitySystem.get_hero_abilities(hid)
	m.hero_passive = AbilitySystem.get_hero_passive(hid)
	m.active_spell_bar = AbilitySystem.get_starting_spell_bar(hid)
	m.belt_items = AbilitySystem.get_hero_starter_belt(hid)
	var stats_sw: Dictionary = m.hero_data.get("stats", {})
	var base_hp: int = int(m.hero_profile.get("max_hp", 34))
	m.player_ent["name"] = str(m.hero_data.get("heroName", "Hero"))
	m.player_ent["max_hp"] = base_hp
	m.player_ent["hp"] = base_hp
	m.player_ent["armor"] = int(m.hero_profile.get("armor", 2))
	m.player_ent["str_bonus"] = int(stats_sw.get("str", int(m.hero_profile.get("base_str", 3))))
	m.player_ent["dex"] = int(stats_sw.get("dex", 3))
	m.player_ent["con"] = int(stats_sw.get("con", 3))
	m.player_ent["arc"] = int(stats_sw.get("arc", 3))
	if m.realtime != null:
		m.realtime.rmb_ability = {}
		m.realtime.rmb_is_belt = false
		if not m.active_spell_bar.is_empty():
			m.realtime.bind_rmb_ability(m.active_spell_bar[0], false, true)
	rebuild_live_preview(is_editing)
	m._refresh_hud()
	set_toast("Hero: %s" % str(m.hero_data.get("heroName", "Hero")), 2.0)

func _reveal_entire_map() -> void:
	if m == null:
		return
	m.visible_tiles.clear()
	m.explored_tiles.clear()
	m.blueprint_tiles.clear()
	for y in range(m.map_h):
		for x in range(m.map_w):
			var p := Vector2i(x, y)
			m.visible_tiles[p] = true
			m.explored_tiles[p] = true
	if m.diorama_3d != null:
		m.diorama_3d.sync_fov_texture()

# ------------------------------------------------------------------------------
# Frame Update (Free Editor Camera Pan, Live Hover Tile, Continuous Paint Drag)
# ------------------------------------------------------------------------------

func step(delta: float) -> void:
	if status_toast_t > 0.0:
		status_toast_t = maxf(0.0, status_toast_t - delta)
		if status_toast_t <= 0.0 and m != null and m.map_maker_ui != null:
			m.map_maker_ui.refresh_status()

	if not is_editing or m == null or (m.modal_overlay != null and m.modal_overlay.visible):
		return

	# Smooth WASD / Arrow camera panning (speed adapts cleanly to zoom!)
	var pan := Vector2.ZERO
	if not _is_text_input_focused():
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): pan.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): pan.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): pan.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): pan.y += 1.0
	if pan.length_squared() > 0.01:
		var pan_spd: float = (620.0 / clampf(m.target_zoom, 0.42, 1.6)) * (1.65 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		edit_cam_pos += pan.normalized() * pan_spd * delta
		_clamp_edit_cam()
	if m.cam != null:
		m.cam.position = m.cam.position.lerp(edit_cam_pos, minf(1.0, delta * 18.0))
		m.cam.offset = Vector2.ZERO
		m.cam.zoom = m.cam.zoom.lerp(Vector2(m.target_zoom, m.target_zoom), minf(1.0, delta * 14.0))

	# Update hovered tile from exact 3D editor raycast!
	if m.is_inside_tree() and m.get_viewport() != null:
		var vp_ms: Vector2 = m.get_viewport().get_mouse_position()
		if _mmb_panning:
			var d_vp: Vector2 = vp_ms - _mmb_last_vp
			_mmb_last_vp = vp_ms
			var drag_scale: float = 1.45 / maxf(0.42, m.target_zoom)
			edit_cam_pos -= d_vp * drag_scale
			_clamp_edit_cam()
		if not _is_mouse_over_ui(vp_ms):
			if m.diorama_3d != null and m.diorama_3d.active:
				hover_tile = m.diorama_3d.screen_to_editor_tile(vp_ms)
			else:
				var w2: Vector2 = m.get_global_mouse_position()
				hover_tile = Vector2i(int(floor(w2.x / TILE_SIZE)), int(floor(w2.y / TILE_SIZE)))
			# Drag-paint support for continuous terrain/surface sculpting
			if _lmb_painting and _is_drag_brush(active_brush_id) and _in_inner_bounds(hover_tile):
				if not _stroke_painted.has(hover_tile):
					_stroke_painted[hover_tile] = true
					if _apply_brush_single(hover_tile, false):
						_stroke_dirty = true
						rebuild_live_preview(true)
			elif _rmb_erasing and _in_inner_bounds(hover_tile):
				if not _stroke_painted.has(hover_tile):
					_stroke_painted[hover_tile] = true
					if _erase_at_tile(hover_tile, false):
						_stroke_dirty = true
						rebuild_live_preview(true)
		else:
			hover_tile = Vector2i(-1, -1)

func _clamp_edit_cam() -> void:
	var mw: float = float(doc.get("map_w", 36)) * TILE_SIZE
	var mh: float = float(doc.get("map_h", 24)) * TILE_SIZE
	edit_cam_pos.x = clampf(edit_cam_pos.x, 0.0, mw)
	edit_cam_pos.y = clampf(edit_cam_pos.y, 0.0, mh)

func _is_text_input_focused() -> bool:
	if m == null or not m.is_inside_tree() or m.get_viewport() == null:
		return false
	var fo: Control = m.get_viewport().gui_get_focus_owner()
	return fo is LineEdit or fo is TextEdit

func _is_mouse_over_ui(vp_ms: Vector2) -> bool:
	if m == null or m.map_maker_ui == null:
		return false
	return m.map_maker_ui.is_point_over_panel(vp_ms)

func _is_drag_brush(bid: String) -> bool:
	return bid in [
		"T_SUNKEN", "T_FLOOR", "T_HIGH", "T_TIER3", "T_TIER4", "T_WALL", "T_CRACKED", "T_PORTCULLIS",
		"T_CHASM", "T_BRIDGE", "T_WEAK_LEDGE", "T_CARPET", "T_GRATE",
		"S_WET", "S_OIL", "S_ACID", "S_ICE", "S_GAS", "S_CLEAR",
	]

# ------------------------------------------------------------------------------
# Mouse & Keyboard Input Routing
# ------------------------------------------------------------------------------

func handle_key_event(key_ev: InputEventKey) -> bool:
	if _is_text_input_focused():
		return false
	if key_ev.ctrl_pressed:
		match key_ev.keycode:
			KEY_Z:
				if is_editing:
					if key_ev.shift_pressed: redo()
					else: undo()
				return true
			KEY_Y:
				if is_editing:
					redo()
				return true
			KEY_S:
				save_current_map()
				return true
	match key_ev.keycode:
		KEY_P, KEY_F5:
			toggle_playtest()
			return true
		KEY_TAB:
			if m != null and m.map_maker_ui != null:
				m.map_maker_ui.toggle_drawer()
			return true
		KEY_R:
			if is_editing:
				rotate_brush_dir()
				return true
		KEY_G:
			if is_editing:
				show_grid = not show_grid
				set_toast("Grid Overlay: %s" % ("ON" if show_grid else "OFF"), 1.5)
				return true
		KEY_ESCAPE:
			if pending_link_mode != "":
				pending_link_mode = ""
				pending_link_origin = Vector2i(-1, -1)
				set_toast("Cancelled link placement.", 1.5)
				return true
			if not is_editing:
				toggle_playtest()
				return true
			if m != null and m.ui != null:
				m.ui.show_pause_menu_modal()
			return true
		KEY_BRACKETLEFT:
			if is_editing:
				brush_size = maxi(1, brush_size - 1)
				set_toast("Brush Size: %dx%d" % [brush_size, brush_size], 1.4)
				if m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return true
		KEY_BRACKETRIGHT:
			if is_editing:
				brush_size = mini(3, brush_size + 1)
				set_toast("Brush Size: %dx%d" % [brush_size, brush_size], 1.4)
				if m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return true
	if is_editing:
		match key_ev.keycode:
			KEY_1:
				set_difficulty(1)
				return true
			KEY_2:
				set_difficulty(2)
				return true
			KEY_3:
				set_difficulty(3)
				return true
			KEY_F9:
				m.toggle_diorama_3d()
				return true
	return is_editing # In edit mode, swallow gameplay hotkeys (Space/Q/E/F) cleanly!

func handle_mouse_button(mb: InputEventMouseButton) -> bool:
	if not is_editing:
		return false
	if mb.button_index == MOUSE_BUTTON_MIDDLE:
		_mmb_panning = mb.pressed
		_mmb_last_vp = mb.position
		return true
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
		if _is_mouse_over_ui(mb.position):
			return false
		m.target_zoom = clampf(m.target_zoom + 0.10, 0.34, 1.85)
		edit_cam_zoom = m.target_zoom
		m._apply_camera_zoom()
		return true
	if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
		if _is_mouse_over_ui(mb.position):
			return false
		m.target_zoom = clampf(m.target_zoom - 0.10, 0.34, 1.85)
		edit_cam_zoom = m.target_zoom
		m._apply_camera_zoom()
		return true

	if not mb.pressed:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_lmb_painting = false
			_stroke_painted.clear()
			_stroke_dirty = false
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_erasing = false
			_stroke_painted.clear()
			_stroke_dirty = false
		return true

	if _is_mouse_over_ui(mb.position):
		return false

	# Re-sample exact tile on click
	var gp: Vector2i = hover_tile
	if m.diorama_3d != null and m.diorama_3d.active:
		gp = m.diorama_3d.screen_to_editor_tile(mb.position)
	else:
		var w2: Vector2 = m.get_global_mouse_position()
		gp = Vector2i(int(floor(w2.x / TILE_SIZE)), int(floor(w2.y / TILE_SIZE)))
	hover_tile = gp
	if not _in_inner_bounds(gp):
		return true

	if mb.button_index == MOUSE_BUTTON_LEFT:
		_lmb_painting = true
		_stroke_painted.clear()
		_stroke_painted[gp] = true
		if _apply_brush_single(gp, true):
			rebuild_live_preview(true)
			if m.sfx != null:
				m.sfx.play("ui_click", -16.0, 1.08)
		return true
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		if pending_link_mode != "":
			pending_link_mode = ""
			pending_link_origin = Vector2i(-1, -1)
			set_toast("Cancelled link.", 1.4)
			return true
		if active_brush_id == "F_PATROL" and selected_mon_id != "":
			var mon_p: Dictionary = _find_doc_monster(selected_mon_id)
			if not mon_p.is_empty():
				var pts: Array = mon_p.get("patrol_pts", [])
				if not pts.is_empty():
					push_undo()
					pts.pop_back()
					mon_p["patrol_pts"] = pts
					set_toast("Removed last patrol waypoint (%d left)." % pts.size(), 1.6)
					return true
		_rmb_erasing = true
		_stroke_painted.clear()
		_stroke_painted[gp] = true
		if _erase_at_tile(gp, true):
			rebuild_live_preview(true)
			if m.sfx != null:
				m.sfx.play("ui_click", -16.0, 0.84)
		return true
	return true

# ------------------------------------------------------------------------------
# Sculpting, Placement, Linking & Erasing Engine
# ------------------------------------------------------------------------------

func _in_inner_bounds(p: Vector2i) -> bool:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	return p.x >= 1 and p.y >= 1 and p.x < mw - 1 and p.y < mh - 1

func _is_playable_interior(p: Vector2i) -> bool:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	return p.x >= 2 and p.y >= 2 and p.x < mw - 2 and p.y < mh - 2

func _footprint_tiles(center: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var use_sz: int = brush_size if _is_drag_brush(active_brush_id) else 1
	var half: int = int(use_sz / 2)
	for dy in range(-half, use_sz - half):
		for dx in range(-half, use_sz - half):
			var tp := Vector2i(center.x + dx, center.y + dy)
			if _is_playable_interior(tp) or (active_brush_id in ["T_WALL", "T_PORTCULLIS", "T_WATER_GRATE", "T_OIL_PIPE"] and _in_inner_bounds(tp)):
				out.append(tp)
	return out

func _clear_tile_terrain_extras(p: Vector2i) -> void:
	(doc["walls"] as Dictionary).erase(p)
	(doc["chasms"] as Dictionary).erase(p)
	(doc["wooden_bridges"] as Dictionary).erase(p)
	(doc["doors"] as Dictionary).erase(p)
	(doc["ramps"] as Dictionary).erase(p)
	(doc["weak_ledges"] as Dictionary).erase(p)
	(doc["wall_hazards"] as Dictionary).erase(p)
	(doc["carpets"] as Dictionary).erase(p)
	(doc["floor_grates"] as Dictionary).erase(p)

func _apply_brush_single(gp: Vector2i, record_undo: bool) -> bool:
	# Handle active 2-step Link modes first!
	if pending_link_mode == "CHANDELIER_WINCH":
		if record_undo: push_undo()
		_uid_counter += 1
		(doc["chandeliers"] as Array).append({
			"id": "mm_chan_%d" % _uid_counter,
			"pos": pending_link_origin,
			"winch_pos": gp,
			"min_diff": brush_min_diff,
			"max_diff": brush_max_diff,
		})
		pending_link_mode = ""
		pending_link_origin = Vector2i(-1, -1)
		set_toast("Placed Chandelier + Linked Winch!")
		return true
	elif pending_link_mode == "PLATE_NOZZLE":
		if record_undo: push_undo()
		var dv: Vector2i = pending_link_origin - gp
		var jdir := Vector2i(signi(dv.x), 0) if absi(dv.x) >= absi(dv.y) else Vector2i(0, signi(dv.y))
		if jdir == Vector2i.ZERO:
			jdir = brush_dir
		(doc["traps"] as Array).append({
			"pos": pending_link_origin,
			"kind": "PRESSURE_PLATE",
			"nozzle_pos": gp,
			"jet_dir": jdir,
			"jet_kind": "WALL_FLAME_JET",
			"revealed": true,
			"min_diff": brush_min_diff,
			"max_diff": brush_max_diff,
		})
		pending_link_mode = ""
		pending_link_origin = Vector2i(-1, -1)
		set_toast("Linked Pressure Plate -> Wall Flame Jet!")
		return true
	elif pending_link_mode == "OBS_SWITCH":
		var ob_l: Dictionary = _find_doc_obstacle(selected_obs_id)
		if not ob_l.is_empty():
			if record_undo: push_undo()
			ob_l["linked_switch_pos"] = gp
			set_toast("Linked Floor Switch at %s to %s!" % [str(gp), str(ob_l["kind"])])
		pending_link_mode = ""
		pending_link_origin = Vector2i(-1, -1)
		return true

	# Terrain brushes
	if active_brush_id.begins_with("T_"):
		if active_brush_id == "T_SPAWN":
			if not _is_playable_interior(gp): return false
			if record_undo: push_undo()
			_clear_tile_terrain_extras(gp)
			doc["player_pos"] = gp
			var ep_cand := Vector2i(maxi(2, gp.x - 1), maxi(2, gp.y - 1))
			if not (doc["walls"] as Dictionary).has(ep_cand):
				doc["entry_pos"] = ep_cand
			set_toast("Moved Player Spawn to %s" % str(gp))
			return true
		if active_brush_id == "T_EXIT":
			if not _is_playable_interior(gp): return false
			if record_undo: push_undo()
			_clear_tile_terrain_extras(gp)
			doc["stairs_pos"] = gp
			set_toast("Moved Exit Stairs to %s" % str(gp))
			return true

		var tiles: Array[Vector2i] = _footprint_tiles(gp)
		if tiles.is_empty():
			return false
		if record_undo: push_undo()
		for tp in tiles:
			match active_brush_id:
				"T_SUNKEN":
					_clear_tile_terrain_extras(tp)
					doc["elevation"][tp] = 0
				"T_FLOOR":
					_clear_tile_terrain_extras(tp)
					doc["elevation"][tp] = 1
				"T_HIGH":
					_clear_tile_terrain_extras(tp)
					doc["elevation"][tp] = 2
				"T_TIER3":
					_clear_tile_terrain_extras(tp)
					doc["elevation"][tp] = 3
				"T_TIER4":
					_clear_tile_terrain_extras(tp)
					doc["elevation"][tp] = 4
				"T_WALL":
					_clear_tile_terrain_extras(tp)
					doc["walls"][tp] = "SOLID_STONE"
				"T_CRACKED":
					_clear_tile_terrain_extras(tp)
					doc["walls"][tp] = "CRACKED_WALL"
				"T_PORTCULLIS":
					_clear_tile_terrain_extras(tp)
					doc["walls"][tp] = "PORTCULLIS_GATE"
				"T_CHASM":
					_clear_tile_terrain_extras(tp)
					doc["chasms"][tp] = true
					doc["elevation"][tp] = 0
				"T_BRIDGE":
					_clear_tile_terrain_extras(tp)
					doc["wooden_bridges"][tp] = true
					doc["elevation"][tp] = 1
				"T_RAMP":
					_clear_tile_terrain_extras(tp)
					doc["ramps"][tp] = brush_dir
					var elev_d: Dictionary = doc["elevation"]
					var hi_e: int = int(elev_d.get(tp - brush_dir, int(elev_d.get(tp, 1))))
					var lo_e: int = int(elev_d.get(tp + brush_dir, int(elev_d.get(tp, 1))))
					if hi_e - lo_e >= 2:
						elev_d[tp] = clampi(int((hi_e + lo_e) / 2), 0, 4)
					elif hi_e > lo_e:
						elev_d[tp] = clampi(lo_e, 0, 4)
					else:
						elev_d[tp] = clampi(int(elev_d.get(tp, 1)), 0, 4)
				"T_WEAK_LEDGE":
					_clear_tile_terrain_extras(tp)
					doc["elevation"][tp] = clampi(maxi(2, int((doc["elevation"] as Dictionary).get(tp, 2))), 2, 4)
					doc["weak_ledges"][tp] = true
				"T_DOOR_WOOD":
					_clear_tile_terrain_extras(tp)
					doc["doors"][tp] = {"material": "WOOD", "open": false, "barred": false, "min_diff": brush_min_diff, "max_diff": brush_max_diff}
				"T_DOOR_IRON":
					_clear_tile_terrain_extras(tp)
					doc["doors"][tp] = {"material": "IRON", "open": false, "barred": false, "min_diff": brush_min_diff, "max_diff": brush_max_diff}
				"T_CARPET":
					(doc["walls"] as Dictionary).erase(tp)
					(doc["chasms"] as Dictionary).erase(tp)
					doc["carpets"][tp] = true
				"T_GRATE":
					(doc["walls"] as Dictionary).erase(tp)
					(doc["chasms"] as Dictionary).erase(tp)
					doc["floor_grates"][tp] = {"steam": true}
				"T_WATER_GRATE":
					_clear_tile_terrain_extras(tp)
					doc["walls"][tp] = "WATER_GRATE"
					doc["wall_hazards"][tp] = {"kind": "WATER_GRATE", "flow_dir": brush_dir}
				"T_OIL_PIPE":
					_clear_tile_terrain_extras(tp)
					doc["walls"][tp] = "OIL_PIPE"
					doc["wall_hazards"][tp] = {"kind": "OIL_PIPE", "flow_dir": brush_dir}
		return true

	# Obstacle tools
	if active_brush_id.begins_with("O_"):
		if active_brush_id == "O_SELECT":
			var found_o: Dictionary = _find_doc_obstacle_at(gp)
			if not found_o.is_empty():
				selected_obs_id = str(found_o["id"])
				obs_length = int(found_o.get("length", 3))
				obs_period = float(found_o.get("period", 3.4))
				obs_active_dur = float(found_o.get("active_dur", 1.0))
				obs_phase = float(found_o.get("phase", 0.0))
				obs_damage = int(found_o.get("damage", 6))
				brush_dir = found_o.get("dir", Vector2i(1, 0))
				brush_min_diff = int(found_o.get("min_diff", 1))
				brush_max_diff = int(found_o.get("max_diff", 3))
				set_toast("Selected %s at %s — adjust parameters in drawer!" % [str(found_o["kind"]), str(gp)])
				if m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return false
			var found_m: Dictionary = _find_doc_monster_at(gp)
			if not found_m.is_empty():
				selected_mon_id = str(found_m["id"])
				set_toast("Selected Guard '%s' (%s)." % [str(found_m["name"]), str(found_m["archetype"])])
				if m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return false
			set_toast("No obstacle or guard on %s." % str(gp), 1.6)
			return false
		if active_brush_id == "O_LINK_SWITCH":
			var fo_sw: Dictionary = _find_doc_obstacle_at(gp)
			if not fo_sw.is_empty():
				selected_obs_id = str(fo_sw["id"])
				pending_link_mode = "OBS_SWITCH"
				pending_link_origin = gp
				set_toast("Now LMB click the Floor Switch plate tile to link to %s!" % str(fo_sw["kind"]), 4.0)
			elif selected_obs_id != "":
				var ob_cur: Dictionary = _find_doc_obstacle(selected_obs_id)
				if not ob_cur.is_empty():
					if record_undo: push_undo()
					ob_cur["linked_switch_pos"] = gp
					set_toast("Linked Floor Switch at %s to %s!" % [str(gp), str(ob_cur["kind"])])
					return true
			else:
				set_toast("Click an obstacle first (Drawbridge, Gate, Shuttle, Hoist, Vent, Coil, or Piston) to link a Floor Switch!", 3.2)
			return false
		if active_brush_id == "O_CHANDELIER":
			pending_link_mode = "CHANDELIER_WINCH"
			pending_link_origin = gp
			set_toast("Chandelier anchor set at %s — now LMB click its Winch tile!" % str(gp), 4.0)
			return false
		if active_brush_id == "O_PLATE_JET":
			pending_link_mode = "PLATE_NOZZLE"
			pending_link_origin = gp
			set_toast("Pressure Plate set at %s — now LMB click the Wall Nozzle tile!" % str(gp), 4.0)
			return false
		if active_brush_id == "O_CALTROPS":
			if record_undo: push_undo()
			(doc["traps"] as Array).append({"pos": gp, "kind": "CALTROPS", "revealed": true, "min_diff": brush_min_diff, "max_diff": brush_max_diff})
			set_toast("Placed Caltrops at %s" % str(gp))
			return true

		# Place Clockwork Foundry Obstacle
		var okind: String = ""
		for ot in OBSTACLE_TOOLS:
			if str(ot["id"]) == active_brush_id:
				okind = str(ot.get("kind", ""))
				break
		if okind == "":
			return false
		if record_undo: push_undo()
		# Replace any existing obstacle on the exact same tile cleanly
		_remove_obstacle_at(gp)
		if okind == "CRUMBLING_SLAB" or okind == "DRAWBRIDGE":
			(doc["walls"] as Dictionary).erase(gp)
			(doc["chasms"] as Dictionary).erase(gp)
			doc["elevation"][gp] = 1
		elif okind == "FORGE_HOIST":
			(doc["walls"] as Dictionary).erase(gp)
			(doc["chasms"] as Dictionary).erase(gp)
		else:
			# SAW_TRACK & RAIL_SHUTTLE place cleanly on solid rim tiles and extend over adjacent chasms intact!
			(doc["walls"] as Dictionary).erase(gp)
		_uid_counter += 1
		var new_id: String = "mm_obs_%d" % _uid_counter
		(doc["obstacles"] as Array).append({
			"id": new_id,
			"kind": okind,
			"pos": gp,
			"dir": brush_dir,
			"length": obs_length,
			"period": obs_period,
			"active_dur": obs_active_dur,
			"phase": obs_phase,
			"damage": obs_damage,
			"linked_switch_pos": Vector2i(-1, -1),
			"start_open": false,
			"min_diff": brush_min_diff,
			"max_diff": brush_max_diff,
		})
		selected_obs_id = new_id
		set_toast("Placed %s at %s (Dir %s, Diff %d-%d)" % [okind, str(gp), _dir_name(brush_dir), brush_min_diff, brush_max_diff])
		return true

	# Props & Surfaces
	if active_brush_id.begins_with("P_"):
		var pkind: String = ""
		for pt in PROP_TOOLS:
			if str(pt["id"]) == active_brush_id:
				pkind = str(pt.get("kind", ""))
				break
		if pkind == "":
			return false
		if record_undo: push_undo()
		(doc["walls"] as Dictionary).erase(gp)
		_remove_prop_at(gp)
		_uid_counter += 1
		(doc["props"] as Array).append({
			"id": "mm_prop_%d" % _uid_counter,
			"prop_kind": pkind,
			"name": "",
			"pos": gp,
			"orientation": "NE",
			"min_diff": brush_min_diff,
			"max_diff": brush_max_diff,
		})
		return true

	if active_brush_id.begins_with("S_"):
		var tiles_s: Array[Vector2i] = _footprint_tiles(gp)
		if tiles_s.is_empty(): return false
		if record_undo: push_undo()
		for tp in tiles_s:
			if (doc["walls"] as Dictionary).has(tp): continue
			match active_brush_id:
				"S_WET":
					doc["surfaces"][tp] = "WET"
					doc["liquid_volume"][tp] = 3
				"S_OIL":
					doc["surfaces"][tp] = "OIL"
					doc["liquid_volume"][tp] = 3
				"S_ACID":
					doc["surfaces"][tp] = "ACID"
					doc["liquid_volume"][tp] = 2
				"S_ICE":
					doc["surfaces"][tp] = "ICE"
				"S_GAS":
					doc["air_gases_init"][tp] = 8
				"S_CLEAR":
					(doc["surfaces"] as Dictionary).erase(tp)
					(doc["liquid_volume"] as Dictionary).erase(tp)
					(doc["air_gases_init"] as Dictionary).erase(tp)
		return true

	if active_brush_id == "FX_CLERESTORY":
		if record_undo: push_undo()
		(doc["clerestory_spots"] as Array).append({"pos": gp, "color": Color(0.88, 0.92, 1.0, 0.26)})
		set_toast("Added Clerestory Light Shaft at %s" % str(gp))
		return true

	# Breathtaking Scenic Cathedral Landmarks (Rose Windows, Molten/Water Cascades, Chasm Wheels, Cauldrons & Statues!)
	if active_brush_id.begins_with("SC_"):
		if not doc.has("scenic_landmarks"):
			doc["scenic_landmarks"] = []
		var sl_arr: Array = doc["scenic_landmarks"]
		if active_brush_id == "SC_ERASE":
			var removed_sc: bool = false
			for si in range(sl_arr.size() - 1, -1, -1):
				if (sl_arr[si] as Dictionary).get("pos", Vector2i(-99, -99)) == gp:
					if record_undo and not removed_sc: push_undo()
					sl_arr.remove_at(si)
					removed_sc = true
			if removed_sc:
				set_toast("Removed Scenic Landmark at %s" % str(gp))
			return removed_sc
		var sc_def: Dictionary = {}
		for st_i in SCENIC_TOOLS:
			if str(st_i["id"]) == active_brush_id:
				sc_def = st_i
				break
		if sc_def.is_empty():
			return false
		if record_undo: push_undo()
		for si2 in range(sl_arr.size() - 1, -1, -1):
			if (sl_arr[si2] as Dictionary).get("pos", Vector2i(-99, -99)) == gp:
				sl_arr.remove_at(si2)
		var sc_kind: String = str(sc_def.get("kind", "ROSE_WINDOW"))
		var sc_axis: String = "X" if absi(brush_dir.x) > 0 else "Z"
		var sc_uses_dir: bool = sc_kind in ["MOLTEN_CASCADE", "SCENIC_WATERFALL", "WARRIOR_STATUE", "BELLOWS_RIG", "CASTING_BED", "ORE_RAIL", "INGOT_STACK", "SLAG_CHANNEL", "SPILLWAY_GUTTER", "DERAILED_CART", "COLOSSUS_MOLD", "SABOTEUR_WORKBENCH", "WARPLATE_STAGING"]
		var sc_entry: Dictionary = {
			"kind": sc_kind,
			"pos": gp,
			"dir": brush_dir if sc_uses_dir else Vector2i(0, 1),
			"color_kind": str(sc_def.get("color_kind", "GOLD")),
			"axis": sc_axis,
			"scale": 1.0,
		}
		if sc_kind in ["SLAG_CHANNEL", "SPILLWAY_GUTTER"]:
			sc_entry["length"] = maxi(1, brush_size)
		sl_arr.append(sc_entry)
		set_toast("Placed %s at %s" % [str(sc_def.get("label", sc_kind)), str(gp)])
		return true

	# Foes & Patrol Editor
	if active_brush_id.begins_with("F_"):
		if active_brush_id == "F_PATROL":
			var hit_m: Dictionary = _find_doc_monster_at(gp)
			if not hit_m.is_empty():
				selected_mon_id = str(hit_m["id"])
				set_toast("Editing Patrol for '%s' — LMB click tiles to append waypoints, RMB pops last!" % str(hit_m["name"]), 3.5)
				if m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return false
			if selected_mon_id != "":
				var sel_m: Dictionary = _find_doc_monster(selected_mon_id)
				if not sel_m.is_empty():
					if record_undo: push_undo()
					var pts: Array = sel_m.get("patrol_pts", [])
					if pts.is_empty():
						pts.append(sel_m["pos"])
					pts.append(gp)
					sel_m["patrol_pts"] = pts
					set_toast("Added Patrol WP #%d for '%s' at %s" % [pts.size(), str(sel_m["name"]), str(gp)], 2.2)
					return true
			set_toast("First LMB click a Guard to select them, then click tiles to plot their patrol loop!", 3.2)
			return false
		if active_brush_id == "F_TOGGLE_VIP":
			var hm2: Dictionary = _find_doc_monster_at(gp)
			if not hm2.is_empty():
				if record_undo: push_undo()
				hm2["is_overseer"] = not bool(hm2.get("is_overseer", false))
				set_toast("'%s' Overseer VIP: %s" % [str(hm2["name"]), "YES" if bool(hm2["is_overseer"]) else "NO"])
				return true
			return false
		if active_brush_id == "F_ERASE":
			if _find_doc_monster_at(gp).is_empty():
				return false
			if record_undo: push_undo()
			_remove_monster_at(gp)
			return true

		var arch_s: String = ""
		for ft in FOE_TOOLS:
			if str(ft["id"]) == active_brush_id:
				arch_s = str(ft.get("arch", ""))
				break
		if arch_s == "":
			return false
		if record_undo: push_undo()
		(doc["walls"] as Dictionary).erase(gp)
		(doc["chasms"] as Dictionary).erase(gp)
		_remove_monster_at(gp)
		_uid_counter += 1
		var defs: Dictionary = Schema._default_monster_stats(arch_s)
		var mid: String = "mm_mon_%d" % _uid_counter
		(doc["monsters"] as Array).append({
			"id": mid,
			"name": str(defs["name"]),
			"archetype": arch_s,
			"pos": gp,
			"hp": int(defs["hp"]),
			"atk": int(defs["atk"]),
			"armor": int(defs["armor"]),
			"is_overseer": place_overseer or (arch_s == "BOSS"),
			"patrol_pts": [gp],
			"min_diff": brush_min_diff,
			"max_diff": brush_max_diff,
		})
		selected_mon_id = mid
		set_toast("Placed %s at %s (Diff %d-%d)" % [str(defs["name"]), str(gp), brush_min_diff, brush_max_diff])
		return true

	return false

func _erase_at_tile(gp: Vector2i, record_undo: bool) -> bool:
	# Priority erase: Monster -> Obstacle -> Prop -> Trap/Chandelier -> Surface -> Terrain reset to z=1 Floor!
	var changed: bool = false
	if not _find_doc_monster_at(gp).is_empty():
		if record_undo: push_undo()
		_remove_monster_at(gp)
		return true
	if not _find_doc_obstacle_at(gp).is_empty():
		if record_undo: push_undo()
		_remove_obstacle_at(gp)
		return true
	if not _find_doc_prop_at(gp).is_empty():
		if record_undo: push_undo()
		_remove_prop_at(gp)
		return true
	if _remove_trap_or_chandelier_at(gp, record_undo):
		return true
	var sl_er: Array = doc.get("scenic_landmarks", [])
	for sl_i in range(sl_er.size() - 1, -1, -1):
		if (sl_er[sl_i] as Dictionary).get("pos", Vector2i(-99, -99)) == gp:
			if record_undo: push_undo()
			sl_er.remove_at(sl_i)
			return true
	if (doc["surfaces"] as Dictionary).has(gp) or (doc["air_gases_init"] as Dictionary).has(gp):
		if record_undo: push_undo()
		(doc["surfaces"] as Dictionary).erase(gp)
		(doc["liquid_volume"] as Dictionary).erase(gp)
		(doc["air_gases_init"] as Dictionary).erase(gp)
		return true
	if _is_playable_interior(gp):
		if (doc["walls"] as Dictionary).has(gp) or (doc["chasms"] as Dictionary).has(gp) or (doc["doors"] as Dictionary).has(gp) or (doc["wooden_bridges"] as Dictionary).has(gp) or (doc["ramps"] as Dictionary).has(gp) or (doc["carpets"] as Dictionary).has(gp) or (doc["floor_grates"] as Dictionary).has(gp) or int(doc["elevation"].get(gp, 1)) != 1:
			if record_undo: push_undo()
			_clear_tile_terrain_extras(gp)
			doc["elevation"][gp] = 1
			changed = true
	return changed

func update_selected_obstacle_params() -> void:
	if selected_obs_id == "":
		return
	var ob: Dictionary = _find_doc_obstacle(selected_obs_id)
	if ob.is_empty():
		return
	push_undo()
	ob["length"] = clampi(obs_length, 1, 8)
	ob["period"] = clampf(obs_period, 0.9, 10.0)
	ob["active_dur"] = clampf(obs_active_dur, 0.25, obs_period * 0.85)
	ob["phase"] = clampf(obs_phase, 0.0, obs_period)
	ob["damage"] = clampi(obs_damage, 0, 30)
	ob["dir"] = brush_dir
	ob["min_diff"] = brush_min_diff
	ob["max_diff"] = brush_max_diff
	rebuild_live_preview(true)

func clear_selected_obstacle_switch() -> void:
	var ob: Dictionary = _find_doc_obstacle(selected_obs_id)
	if ob.is_empty():
		return
	push_undo()
	ob["linked_switch_pos"] = Vector2i(-1, -1)
	rebuild_live_preview(true)
	set_toast("Unlinked switch -> obstacle now runs on rhythmic timer.")

func _find_doc_obstacle(oid: String) -> Dictionary:
	for ob in doc.get("obstacles", []):
		if str(ob.get("id", "")) == oid:
			return ob
	return {}

func _find_doc_obstacle_at(gp: Vector2i) -> Dictionary:
	for ob in doc.get("obstacles", []):
		if (ob.get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			return ob
	return {}

func _remove_obstacle_at(gp: Vector2i) -> void:
	var arr: Array = doc.get("obstacles", [])
	for i in range(arr.size() - 1, -1, -1):
		if (arr[i].get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			if str(arr[i].get("id", "")) == selected_obs_id:
				selected_obs_id = ""
			arr.remove_at(i)

func _find_doc_prop_at(gp: Vector2i) -> Dictionary:
	for pr in doc.get("props", []):
		if (pr.get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			return pr
	return {}

func _remove_prop_at(gp: Vector2i) -> void:
	var arr: Array = doc.get("props", [])
	for i in range(arr.size() - 1, -1, -1):
		if (arr[i].get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			arr.remove_at(i)

func _find_doc_monster(mid: String) -> Dictionary:
	for mon in doc.get("monsters", []):
		if str(mon.get("id", "")) == mid:
			return mon
	return {}

func _find_doc_monster_at(gp: Vector2i) -> Dictionary:
	for mon in doc.get("monsters", []):
		if (mon.get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			return mon
	return {}

func _remove_monster_at(gp: Vector2i) -> void:
	var arr: Array = doc.get("monsters", [])
	for i in range(arr.size() - 1, -1, -1):
		if (arr[i].get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			if str(arr[i].get("id", "")) == selected_mon_id:
				selected_mon_id = ""
			arr.remove_at(i)

func _remove_trap_or_chandelier_at(gp: Vector2i, record_undo: bool) -> bool:
	var trs: Array = doc.get("traps", [])
	for i in range(trs.size() - 1, -1, -1):
		if (trs[i].get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			if record_undo: push_undo()
			trs.remove_at(i)
			return true
	var chs: Array = doc.get("chandeliers", [])
	for j in range(chs.size() - 1, -1, -1):
		if (chs[j].get("pos", Vector2i(-99, -99)) as Vector2i) == gp or (chs[j].get("winch_pos", Vector2i(-99, -99)) as Vector2i) == gp:
			if record_undo: push_undo()
			chs.remove_at(j)
			return true
	return false

# ------------------------------------------------------------------------------
# Live 3D-Projected Authoring Overlays (Grid, Links, Patrols, Jump/Kick Rulers!)
# ------------------------------------------------------------------------------

func _proj_tile(cam3d: Camera3D, p: Vector2i, y_off: float = 0.08) -> Vector2:
	var el: int = int(doc.get("elevation", {}).get(p, 1)) if not doc.is_empty() else 1
	var p3 := Vector3((float(p.x) + 0.5) * TILE_3D, Builder.elev_to_y(el) + y_off, (float(p.y) + 0.5) * TILE_3D)
	if cam3d.is_position_behind(p3):
		return Vector2(-9999.0, -9999.0)
	return cam3d.unproject_position(p3)

func _draw_tile_quad_3d(ctrl: Control, cam3d: Camera3D, p: Vector2i, fill_col: Color, border_col: Color, border_w: float = 1.5, y_off: float = 0.08) -> void:
	var el: int = int(doc.get("elevation", {}).get(p, 1)) if not doc.is_empty() else 1
	var y: float = Builder.elev_to_y(el) + y_off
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

func _draw_ground_ring_3d(ctrl: Control, cam3d: Camera3D, center: Vector2i, radius_tiles: float, col: Color, width: float = 1.6) -> void:
	var el: int = int(doc.get("elevation", {}).get(center, 1))
	var y: float = Builder.elev_to_y(el) + 0.10
	var cx: float = (float(center.x) + 0.5) * TILE_3D
	var cz: float = (float(center.y) + 0.5) * TILE_3D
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

func draw_3d_overlay(ctrl: Control, cam3d: Camera3D, font: Font, disp_font: Font) -> void:
	if not is_editing or doc.is_empty() or cam3d == null:
		return
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))

	# 1. Local Tile Grid around hover tile (crisp, zero visual noise!)
	if show_grid and hover_tile.x >= 0 and hover_tile.y >= 0:
		var rad_g: int = 6
		for gy in range(maxi(1, hover_tile.y - rad_g), mini(mh - 1, hover_tile.y + rad_g + 1)):
			for gx in range(maxi(1, hover_tile.x - rad_g), mini(mw - 1, hover_tile.x + rad_g + 1)):
				var dist_g: float = Vector2(gx - hover_tile.x, gy - hover_tile.y).length()
				if dist_g > float(rad_g) + 0.3:
					continue
				var fade: float = clampf(1.0 - dist_g / (float(rad_g) + 0.5), 0.0, 1.0)
				_draw_tile_quad_3d(ctrl, cam3d, Vector2i(gx, gy), Color(0, 0, 0, 0), Color(0.82, 0.88, 1.0, 0.22 * fade), 1.0, 0.05)

	# 2. Wire Links, Obstacle Lanes, Patrol Splines & Difficulty Badges
	if show_links:
		# Spawn & Exit tags
		var sp_s: Vector2 = _proj_tile(cam3d, doc.get("player_pos", Vector2i(4, 4)), 0.35)
		if sp_s.x > -900.0:
			_draw_tile_quad_3d(ctrl, cam3d, doc["player_pos"], Color(0.28, 0.86, 0.50, 0.22), Color("#4ade80"), 2.2)
			ctrl.draw_string(disp_font, sp_s + Vector2(-24, -8), "SPAWN", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#86efac"))
		var ex_s: Vector2 = _proj_tile(cam3d, doc.get("stairs_pos", Vector2i(10, 4)), 0.35)
		if ex_s.x > -900.0:
			_draw_tile_quad_3d(ctrl, cam3d, doc["stairs_pos"], Color(0.98, 0.84, 0.24, 0.22), Color("#fde047"), 2.2)
			ctrl.draw_string(disp_font, ex_s + Vector2(-16, -8), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#fef08a"))

		# Chandeliers <-> Winches
		for ch0 in doc.get("chandeliers", []):
			var cp: Vector2i = ch0["pos"]
			var wp: Vector2i = ch0["winch_pos"]
			var c_sc: Vector2 = _proj_tile(cam3d, cp, 0.45)
			var w_sc: Vector2 = _proj_tile(cam3d, wp, 0.25)
			if c_sc.x > -900.0 and w_sc.x > -900.0:
				ctrl.draw_line(w_sc, c_sc, Color(0.98, 0.78, 0.28, 0.82), 2.0, true)
				ctrl.draw_circle(w_sc, 5.0, Color("#f59e0b"))
				ctrl.draw_string(font, w_sc + Vector2(-18, -8), "WINCH", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#fde047"))
				ctrl.draw_string(font, c_sc + Vector2(-18, -10), "CHAN", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#fef08a"))

		# Pressure Plates <-> Wall Nozzles
		for tr0 in doc.get("traps", []):
			if str(tr0.get("kind", "")) == "PRESSURE_PLATE" and tr0.has("nozzle_pos"):
				var pp_t: Vector2 = _proj_tile(cam3d, tr0["pos"], 0.20)
				var np_t: Vector2 = _proj_tile(cam3d, tr0["nozzle_pos"], 0.40)
				if pp_t.x > -900.0 and np_t.x > -900.0:
					ctrl.draw_line(pp_t, np_t, Color(0.98, 0.45, 0.14, 0.85), 2.0, true)
					ctrl.draw_string(font, pp_t + Vector2(-16, -8), "PLATE", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#fb923c"))

		# Clockwork Obstacles + Lanes + Switch Wires + Difficulty tags
		for ob0 in doc.get("obstacles", []):
			var ok: String = str(ob0.get("kind", "FLAME_VENT"))
			var odef: Dictionary = Schema.get_obstacle_def(ok)
			var ocol: Color = odef["color"]
			var active_now: bool = Schema._passes_diff(ob0, active_difficulty)
			var alpha_m: float = 0.88 if active_now else 0.26
			var op: Vector2i = ob0["pos"]
			var odir: Vector2i = ob0.get("dir", Vector2i(1, 0))
			var olen: int = maxi(1, int(ob0.get("length", 1)))
			var is_sel: bool = (str(ob0.get("id", "")) == selected_obs_id)

			if ok in ["FLAME_VENT", "SHOCK_COIL", "SAW_TRACK", "RAIL_SHUTTLE", "BELLOWS_DAMPER", "SLAG_SLUICE"]:
				for li in range(olen):
					var ltp: Vector2i = op + odir * li
					if ltp.x < 0 or ltp.y < 0 or ltp.x >= mw or ltp.y >= mh:
						break
					_draw_tile_quad_3d(ctrl, cam3d, ltp, Color(ocol.r, ocol.g, ocol.b, 0.16 * alpha_m), Color(ocol.r, ocol.g, ocol.b, 0.78 * alpha_m), 2.2 if is_sel else 1.4, 0.11)
			else:
				_draw_tile_quad_3d(ctrl, cam3d, op, Color(ocol.r, ocol.g, ocol.b, 0.22 * alpha_m), Color(1.0, 1.0, 1.0, 0.95) if is_sel else Color(ocol.r, ocol.g, ocol.b, 0.85 * alpha_m), 2.6 if is_sel else 1.8, 0.11)

			var o_sc: Vector2 = _proj_tile(cam3d, op, 0.38)
			if o_sc.x > -900.0:
				var d_tag: String = ""
				var lo_d: int = int(ob0.get("min_diff", 1))
				if lo_d == 2: d_tag = " [H+]"
				elif lo_d == 3: d_tag = " [A]"
				var tag_s: String = "%s%s" % [str(odef["short"]), d_tag]
				ctrl.draw_string(disp_font, o_sc + Vector2(-22, -10), tag_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(ocol.r, ocol.g, ocol.b, alpha_m))
				if ok in ["FLAME_VENT", "SHOCK_COIL", "FORGE_PISTON", "SAW_TRACK", "RAIL_SHUTTLE", "FORGE_HOIST", "BELLOWS_DAMPER", "SLAG_SLUICE"]:
					var sub_s: String = "%.1fs φ%.1f" % [float(ob0.get("period", 3.2)), float(ob0.get("phase", 0.0))]
					ctrl.draw_string(font, o_sc + Vector2(-22, 2), sub_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.86, 0.90, 0.96, 0.85 * alpha_m))

			var swp: Vector2i = ob0.get("linked_switch_pos", Vector2i(-1, -1))
			if swp != Vector2i(-1, -1):
				var sw_sc: Vector2 = _proj_tile(cam3d, swp, 0.22)
				if sw_sc.x > -900.0 and o_sc.x > -900.0:
					_draw_tile_quad_3d(ctrl, cam3d, swp, Color(0.75, 0.52, 0.98, 0.20 * alpha_m), Color(0.78, 0.56, 1.0, 0.90 * alpha_m), 1.8, 0.12)
					ctrl.draw_line(sw_sc, o_sc, Color(0.78, 0.56, 1.0, 0.86 * alpha_m), 2.0, true)
					ctrl.draw_string(font, sw_sc + Vector2(-18, -8), "SWITCH", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#e9d5ff"))
			elif ok == "SEAL_LOCK":
				var exit_sc: Vector2 = _proj_tile(cam3d, doc.get("stairs_pos", Vector2i(-1, -1)), 0.28)
				if exit_sc.x > -900.0 and o_sc.x > -900.0:
					ctrl.draw_line(o_sc, exit_sc, Color(0.18, 0.84, 0.75, 0.68 * alpha_m), 2.0, true)

		# Guards + Patrol Splines + Overseer Crowns + Difficulty tags
		for mon0 in doc.get("monsters", []):
			var active_m: bool = Schema._passes_diff(mon0, active_difficulty)
			var a_m: float = 0.92 if active_m else 0.25
			var is_sel_m: bool = (str(mon0.get("id", "")) == selected_mon_id)
			var mp: Vector2i = mon0["pos"]
			var m_sc: Vector2 = _proj_tile(cam3d, mp, 0.32)
			var pts: Array = mon0.get("patrol_pts", [])
			if pts.size() >= 2:
				var line_pts := PackedVector2Array()
				for wi in range(pts.size()):
					var wp_sc: Vector2 = _proj_tile(cam3d, pts[wi], 0.16)
					if wp_sc.x > -900.0:
						line_pts.append(wp_sc)
						ctrl.draw_circle(wp_sc, 5.5 if is_sel_m else 4.0, Color(0.98, 0.78, 0.22, a_m))
						ctrl.draw_string(font, wp_sc + Vector2(-3, 4), str(wi + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.05, 0.05, 0.08, a_m))
				if line_pts.size() >= 2:
					line_pts.append(line_pts[0])
					ctrl.draw_polyline(line_pts, Color(0.98, 0.78, 0.22, 0.72 * a_m), 2.2 if is_sel_m else 1.5, true)
			if m_sc.x > -900.0:
				var lo_md: int = int(mon0.get("min_diff", 1))
				var hi_md: int = int(mon0.get("max_diff", 3))
				var dm_tag: String = ""
				if lo_md == 1 and hi_md == 1: dm_tag = " [S]"
				elif lo_md == 2 and hi_md == 3: dm_tag = " [H+]"
				elif lo_md == 3: dm_tag = " [A]"
				var vip_s: String = "VIP " if bool(mon0.get("is_overseer", false)) else ""
				var mcol: Color = Color("#fde047") if bool(mon0.get("is_overseer", false)) else Color("#fca5a5")
				ctrl.draw_string(disp_font, m_sc + Vector2(-28, -26), "%s%s%s" % [vip_s, str(mon0.get("archetype", "FOE")).substr(0, 6), dm_tag], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(mcol.r, mcol.g, mcol.b, a_m))

	# 3. Hovered Tile Brush Footprint + Direction Arrow + Jump/Kick Physics Rulers!
	if hover_tile.x >= 0 and hover_tile.y >= 0 and hover_tile.x < mw and hover_tile.y < mh:
		var fp_tiles: Array[Vector2i] = _footprint_tiles(hover_tile)
		for ft in fp_tiles:
			_draw_tile_quad_3d(ctrl, cam3d, ft, Color(0.38, 0.85, 1.0, 0.22), Color("#7dd3fc"), 2.2, 0.14)

		# Pending link preview rubber-band line
		if pending_link_mode != "" and pending_link_origin.x >= 0:
			var a_sc: Vector2 = _proj_tile(cam3d, pending_link_origin, 0.28)
			var b_sc: Vector2 = _proj_tile(cam3d, hover_tile, 0.28)
			if a_sc.x > -900.0 and b_sc.x > -900.0:
				ctrl.draw_line(a_sc, b_sc, Color("#fde047"), 2.4, true)

		# Direction preview arrow for directional brushes
		if active_brush_id in ["T_RAMP", "T_WATER_GRATE", "T_OIL_PIPE", "O_FLAME_VENT", "O_SHOCK_COIL", "O_SAW_TRACK", "O_RAIL_SHUTTLE", "O_BELLOWS_DAMPER", "O_SLAG_SLUICE", "SC_BELLOWS", "SC_CASTING_BED", "SC_GANTRY_CRANE", "SC_ORE_RAIL", "SC_INGOT_STACK", "SC_SLAG_CHANNEL", "SC_SPILLWAY_GUTTER", "SC_MOLTEN_CASCADE", "SC_WATERFALL"]:
			var p0: Vector2 = _proj_tile(cam3d, hover_tile, 0.24)
			var end_l: int = obs_length if active_brush_id.begins_with("O_") else 1
			var p1: Vector2 = _proj_tile(cam3d, hover_tile + brush_dir * end_l, 0.24)
			if p0.x > -900.0 and p1.x > -900.0:
				ctrl.draw_line(p0, p1, Color("#fde047"), 2.8, true)
				ctrl.draw_circle(p1, 5.0, Color("#fde047"))

		# Physics Rulers: 1.4t Neutral Jump (cyan), 2.0t Gear-3 Sprint Jump (gold), 4.5t Punish/Volley Kick (amber)
		if show_rulers:
			_draw_ground_ring_3d(ctrl, cam3d, hover_tile, 1.4, Color(0.22, 0.78, 0.98, 0.42), 1.4)
			_draw_ground_ring_3d(ctrl, cam3d, hover_tile, 2.0, Color(0.98, 0.82, 0.24, 0.46), 1.5)
			_draw_ground_ring_3d(ctrl, cam3d, hover_tile, 4.5, Color(0.98, 0.50, 0.18, 0.22), 1.2)

		var h_sc: Vector2 = _proj_tile(cam3d, hover_tile, 0.24)
		if h_sc.x > -900.0:
			var hel: int = int(doc.get("elevation", {}).get(hover_tile, 1))
			ctrl.draw_string(font, h_sc + Vector2(14, -10), "(%d,%d) z=%d" % [hover_tile.x, hover_tile.y, hel], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#e2e8f0"))

	# 4. Validator Warning/Error Pins + Adversarial Exploit Red Pins
	for iss in validation_issues:
		var sev: String = str(iss.get("sev", "OK"))
		if sev == "OK" or sev == "INFO":
			continue
		var ip: Vector2i = iss.get("pos", Vector2i(-1, -1))
		if ip.x < 0 or ip.y < 0:
			continue
		var i_sc: Vector2 = _proj_tile(cam3d, ip, 0.55)
		if i_sc.x > -900.0:
			var ic: Color = Color("#ef4444") if sev == "ERROR" else Color("#f59e0b")
			ctrl.draw_circle(i_sc, 8.0, Color(ic.r, ic.g, ic.b, 0.88))
			ctrl.draw_string(disp_font, i_sc + Vector2(-3, 4), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#0f172a"))
	for pen in map_score.get("penalties", []):
		var pp_e: Vector2i = pen.get("pos", Vector2i(-1, -1))
		if pp_e.x < 0 or pp_e.y < 0:
			continue
		_draw_tile_quad_3d(ctrl, cam3d, pp_e, Color(0.95, 0.22, 0.34, 0.26), Color("#f43f5e"), 2.4, 0.16)
		var p_sc: Vector2 = _proj_tile(cam3d, pp_e, 0.65)
		if p_sc.x > -900.0:
			ctrl.draw_string(disp_font, p_sc + Vector2(-18, -8), "-%d" % int(pen.get("pts", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#fda4af"))

func _tile_center(p: Vector2i) -> Vector2:
	return Vector2((float(p.x) + 0.5) * TILE_SIZE, (float(p.y) + 0.5) * TILE_SIZE)
