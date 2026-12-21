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
const Overlays = preload("res://scripts/MapMakerOverlays.gd")
const Stamps = preload("res://scripts/MapMakerStamps.gd")
const AutoTools = preload("res://scripts/MapMakerAutoTools.gd")
const Generator = preload("res://scripts/MapMakerGenerator.gd")

enum RebuildTier { GHOST = 0, DELTA_WALL = 1, DELTA_SURFACE = 2, FULL = 3 }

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

const DECOR_TOOLS: Array[Dictionary] = [
	{"id": "D_CRATE", "kind": "CRATE_STACK", "cat": "DECOR", "label": "Crate Stack", "col": Color("#a16207"), "hint": "Cosmetic supply crates (zero draw-call clutter)."},
	{"id": "D_BARRELS", "kind": "SUPPLY_BARRELS", "cat": "DECOR", "label": "Supply Barrels", "col": Color("#92400e"), "hint": "Cosmetic timber & iron barrel cluster."},
	{"id": "D_WEAPON_RACK", "kind": "WEAPON_RACK", "cat": "DECOR", "label": "Weapon Rack", "col": Color("#64748b"), "hint": "Cosmetic wall-side arms rack."},
	{"id": "D_ORE_CART", "kind": "ORE_CART", "cat": "DECOR", "label": "Ore Cart", "col": Color("#78716c"), "hint": "Cosmetic minecart prop."},
	{"id": "FS_SCORCH", "kind": "SCORCH", "cat": "SCAR", "label": "Scorch Scar", "col": Color("#334155"), "hint": "Blast/fire floor decal hinting at past hazards."},
	{"id": "FS_RUBBLE", "kind": "RUBBLE", "cat": "SCAR", "label": "Rubble Scar", "col": Color("#78716c"), "hint": "Cracked masonry debris decal."},
	{"id": "FS_BONES", "kind": "BONES", "cat": "SCAR", "label": "Bones Scar", "col": Color("#e2e8f0"), "hint": "Environmental warning beside lethal drops/traps."},
	{"id": "WF_FLUME", "kind": "WATERFALL_FLUME", "cat": "FLUME", "label": "Waterfall Flume", "col": Color("#22d3ee"), "hint": "3-step: entry -> landing -> optional secret (Esc/RMB skips)."},
	{"id": "RM_ZONE", "kind": "ROOM_META", "cat": "ZONE", "label": "Named Wing Zone", "col": Color("#a78bfa"), "hint": "Click 2 opposite corners to label a room wing."},
]

const CLERESTORY_TINTS: Array[Dictionary] = [
	{"id": "COOL", "label": "Cool Azure", "color": Color(0.72, 0.86, 1.0, 0.26)},
	{"id": "WARM", "label": "Warm Amber", "color": Color(1.0, 0.83, 0.54, 0.28)},
	{"id": "CRIMSON", "label": "Crimson", "color": Color(1.0, 0.42, 0.26, 0.28)},
	{"id": "EMERALD", "label": "Emerald", "color": Color(0.45, 0.94, 0.68, 0.26)},
]

const ABYSS_GLOW_SWATCHES: Array[Dictionary] = [
	{"id": "DEFAULT", "label": "Biome", "hex": "", "color": Color("#334155")},
	{"id": "MOLTEN", "label": "Molten", "hex": "#f97316", "color": Color("#f97316")},
	{"id": "QUENCH", "label": "Quench", "hex": "#0ea5e9", "color": Color("#0ea5e9")},
	{"id": "VITRIOL", "label": "Vitriol", "hex": "#84cc16", "color": Color("#84cc16")},
	{"id": "ASTRAL", "label": "Astral", "hex": "#a855f7", "color": Color("#a855f7")},
	{"id": "EMBER", "label": "Ember", "hex": "#dc2626", "color": Color("#dc2626")},
]

const PENTATONIC_CHIMES: Array[String] = ["chime_d5", "chime_f5", "chime_g5", "chime_a5", "chime_c6", "chime_d6"]
const PRISM_ORIENTS: Array[String] = ["NE", "SE", "SW", "NW"]

var m: Node2D = null
var doc: Dictionary = {}
var is_editing: bool = true
var play_only: bool = false
var active_difficulty: int = 1
var ai_frozen: bool = false
var god_mode: bool = false

var active_brush_id: String = "T_WALL"
var tool_mode: String = "BRUSH" # "BRUSH" | "LINE" | "RECT" | "FILL" | "MARQUEE" | "STAMP"
var brush_size: int = 1
var brush_dir: Vector2i = Vector2i(1, 0)
var brush_min_diff: int = 1
var brush_max_diff: int = 3
var place_overseer: bool = false
var clerestory_tint: String = "COOL" # "COOL" | "WARM" | "CRIMSON" | "EMERALD"

# Default obstacle authoring params (synced to selected obstacle when inspecting!)
var obs_length: int = 3
var obs_period: float = 3.4
var obs_active_dur: float = 1.0
var obs_phase: float = 0.0
var obs_damage: int = 6

var selected_obs_id: String = ""
var selected_mon_id: String = ""
var selected_entity_kind: String = "" # "" | "OBSTACLE" | "MONSTER" | "PROP" | "DOOR" | "TRAP" | "SCENIC" | "FLUME"
var selected_entity_id: String = ""
var selected_tile: Vector2i = Vector2i(-1, -1)
var pending_link_mode: String = "" # "" | "CHANDELIER_WINCH" | "PLATE_NOZZLE" | "OBS_SWITCH"
var pending_link_origin: Vector2i = Vector2i(-1, -1)
var pending_flume_pts: Array[Vector2i] = []

# Shape, Marquee & Stamp State
var drag_start_tile: Vector2i = Vector2i(-1, -1)
var pending_stroke_tiles: Dictionary = {} # Vector2i -> true
var marquee_rect: Rect2i = Rect2i()
var active_stamp: Dictionary = {}
var stamp_rot: int = 0
var stamp_flip_x: bool = false
var transformed_stamp_preview: Dictionary = {}
var drag_lock_elev: int = -1

# Authoring Overlays & X-Ray Lenses
var overlays: MapMakerOverlays = null
var show_grid: bool = true
var show_links: bool = true
var show_rulers: bool = true
var show_vision: bool = false
var show_routes: bool = false
var show_synergy: bool = false
var show_dead_sectors: bool = false
var show_occlusion: bool = false
var show_ghost_trail: bool = true
var show_minimap: bool = true

# Timing Scrubber & Playtest Ghost Trail
var timeline_playing: bool = false
var timeline_t: float = 0.0
var timeline_bpm_sync: bool = false
var ghost_trail: Array[Dictionary] = []
var ghost_deaths: Array[Vector2i] = []
var ghost_kills: Array[Vector2i] = []
var score_dirty: bool = false

# Editor Camera & Input Drag State
var edit_cam_pos: Vector2 = Vector2(864.0, 576.0)
var edit_cam_zoom: float = 0.72
var hover_tile: Vector2i = Vector2i(-1, -1)
var _lmb_painting: bool = false
var _rmb_erasing: bool = false
var _mmb_panning: bool = false
var _minimap_panning: bool = false
var _mmb_last_vp: Vector2 = Vector2.ZERO
var _stroke_painted: Dictionary = {}
var _stroke_dirty: bool = false
var _stroke_tier: int = RebuildTier.GHOST
var _stroke_undo_pushed: bool = false
var _stroke_is_shape: bool = false
var _stroke_shape_mode: String = ""
var _stroke_is_marquee: bool = false
var _stroke_is_span: bool = false
var _stroke_is_ramp: bool = false
var _stroke_count: int = 0
var _saved_tool_mode_before_shift: String = ""
var _score_dirty_t: float = 0.0
var _last_brush_sfx_ms: int = 0
var _last_stepper_undo_ms: int = 0
var _last_stepper_key: String = ""
var _playtest_from_cursor: bool = false
var _playtest_spawn_override: Vector2i = Vector2i(-1, -1)
var _ghost_sample_accum: float = 0.0
var _ghost_last_tile: Vector2 = Vector2(-999.0, -999.0)
var _ghost_last_air: bool = false
var _ghost_death_recorded: bool = false
var _tracked_mon_hp: Dictionary = {}
var _pending_zone_corner: Vector2i = Vector2i(-1, -1)
var _pre_open_m_diff: int = 1
var _cam_mode_cache: String = "SCULPT"
var _cam_yaw_cache: float = 0.0
var _uid_counter: int = 1

var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []
var validation_issues: Array[Dictionary] = []
var map_score: Dictionary = {}
var status_toast: String = ""
var status_toast_t: float = 0.0

func _init(host: Node2D) -> void:
	m = host
	overlays = Overlays.new()

func cleanup() -> void:
	_undo_stack.clear()
	_redo_stack.clear()
	validation_issues.clear()
	_stroke_painted.clear()
	pending_stroke_tiles.clear()
	pending_flume_pts.clear()
	ghost_trail.clear()
	ghost_deaths.clear()
	ghost_kills.clear()
	_tracked_mon_hp.clear()
	overlays = null

func _mark_minimap_dirty() -> void:
	if overlays != null:
		overlays.mark_minimap_dirty()

func _reset_drag_state() -> void:
	_lmb_painting = false
	_rmb_erasing = false
	_mmb_panning = false
	_minimap_panning = false
	_stroke_painted.clear()
	pending_stroke_tiles.clear()
	_stroke_dirty = false
	_stroke_tier = RebuildTier.GHOST
	_stroke_undo_pushed = false
	_stroke_is_shape = false
	_stroke_shape_mode = ""
	_stroke_is_marquee = false
	_stroke_is_span = false
	_stroke_is_ramp = false
	_stroke_count = 0
	drag_start_tile = Vector2i(-1, -1)
	drag_lock_elev = -1
	if _saved_tool_mode_before_shift != "":
		tool_mode = _saved_tool_mode_before_shift
		_saved_tool_mode_before_shift = ""

func _reset_selection_fields() -> void:
	selected_obs_id = ""
	selected_mon_id = ""
	selected_entity_kind = ""
	selected_entity_id = ""
	selected_tile = Vector2i(-1, -1)

func configure_launch_mode(start_in_playtest: bool, is_play_only: bool) -> void:
	play_only = is_play_only
	if is_play_only and _pre_open_m_diff != active_difficulty:
		active_difficulty = clampi(_pre_open_m_diff, 1, 3)
	if start_in_playtest and is_editing:
		toggle_playtest(false)
	elif not start_in_playtest and not is_editing:
		toggle_playtest(false)
	elif m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func open_session(load_slug: String = "", start_in_playtest: bool = false, is_play_only: bool = false) -> void:
	if overlays == null:
		overlays = Overlays.new()
	_pre_open_m_diff = clampi(int(m.active_difficulty), 1, 3) if (m != null and "active_difficulty" in m) else 1
	_undo_stack.clear()
	_redo_stack.clear()
	_reset_selection_fields()
	_reset_drag_state()
	pending_link_mode = ""
	pending_link_origin = Vector2i(-1, -1)
	pending_flume_pts.clear()
	_pending_zone_corner = Vector2i(-1, -1)
	marquee_rect = Rect2i()
	tool_mode = "BRUSH"
	play_only = is_play_only
	is_editing = not start_in_playtest
	active_difficulty = _pre_open_m_diff if is_play_only else 1
	ai_frozen = false
	god_mode = false
	score_dirty = false
	_score_dirty_t = 0.0
	timeline_playing = false
	timeline_t = 0.0
	_playtest_from_cursor = false
	_playtest_spawn_override = Vector2i(-1, -1)
	clear_ghost_trail()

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
	_mark_minimap_dirty()
	rebuild_live_preview(false)
	if start_in_playtest:
		_reset_ghost_tracking_for_run(true)
	else:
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
	_last_stepper_key = ""
	_last_stepper_undo_ms = 0
	_mark_minimap_dirty()

func _push_undo_coalesced(key: String) -> void:
	var now_ms: int = Time.get_ticks_msec()
	if _last_stepper_key != key or (now_ms - _last_stepper_undo_ms) > 800:
		push_undo()
		_last_stepper_key = key
	_last_stepper_undo_ms = now_ms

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
	if tool_mode == "STAMP" and not active_stamp.is_empty():
		rotate_stamp()
		return
	if selected_entity_kind == "PROP":
		var sel_p: Dictionary = get_selected_entity()
		if str(sel_p.get("prop_kind", "")) == "PRISM":
			mutate_selected_prop_prism_rotate()
			return
	if brush_dir == Vector2i(1, 0): brush_dir = Vector2i(0, 1)
	elif brush_dir == Vector2i(0, 1): brush_dir = Vector2i(-1, 0)
	elif brush_dir == Vector2i(-1, 0): brush_dir = Vector2i(0, -1)
	else: brush_dir = Vector2i(1, 0)
	# Also rotate currently selected obstacle or scenic if one is selected!
	if selected_obs_id != "":
		var ob: Dictionary = _find_doc_obstacle(selected_obs_id)
		if not ob.is_empty():
			push_undo()
			ob["dir"] = brush_dir
			_mark_minimap_dirty()
			rebuild_live_preview(true, true)
	elif selected_entity_kind == "SCENIC":
		var sc_e: Dictionary = get_selected_entity()
		if not sc_e.is_empty():
			push_undo()
			sc_e["dir"] = brush_dir
			sc_e["axis"] = "X" if absi(brush_dir.x) > 0 else "Z"
			_mark_minimap_dirty()
			rebuild_live_preview(true, true)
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
	pending_flume_pts.clear()
	_pending_zone_corner = Vector2i(-1, -1)
	if tool_mode in ["MARQUEE", "STAMP", "PICK", "EYEDROPPER"]:
		tool_mode = "BRUSH"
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
	map_score = Schema.score_map(doc, true)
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
	_reset_selection_fields()
	marquee_rect = Rect2i()
	clear_ghost_trail()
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
	_reset_selection_fields()
	marquee_rect = Rect2i()
	clear_ghost_trail()
	var mw: int = int(doc.get("map_w", 44))
	var mh: int = int(doc.get("map_h", 28))
	edit_cam_pos = Vector2(float(mw) * TILE_SIZE * 0.5, float(mh) * TILE_SIZE * 0.5)
	edit_cam_zoom = 0.52 if mw >= 52 else (0.64 if mw >= 42 else 0.78)
	rebuild_live_preview(false)
	set_toast("Imported: %s" % str(doc.get("title", slug)))

func save_current_map(title_override: String = "", slug_override: String = "", purpose_override: String = "", scope: String = "auto") -> Dictionary:
	if score_dirty:
		flush_deferred_score()
	if title_override.strip_edges() != "":
		doc["title"] = title_override.strip_edges()
	if purpose_override.strip_edges() != "":
		doc["industrial_purpose"] = purpose_override.strip_edges()
	var slug_use: String = slug_override.strip_edges()
	if slug_use == "":
		slug_use = Schema.sanitize_slug(str(doc.get("title", doc.get("id", "custom_map"))))
	var res: Dictionary = Schema.save_map_json(doc, slug_use, scope)
	if bool(res.get("ok", false)):
		doc["id"] = str(res.get("slug", slug_use))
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
	_reset_selection_fields()
	marquee_rect = Rect2i()
	clear_ghost_trail()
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

func _mark_score_dirty() -> void:
	score_dirty = true
	_score_dirty_t = 0.35
	if m != null and m.map_maker_ui != null:
		if m.map_maker_ui.has_method("refresh_score_badge"):
			m.map_maker_ui.call("refresh_score_badge")
		else:
			m.map_maker_ui.refresh_status()

func flush_deferred_score() -> void:
	score_dirty = false
	_score_dirty_t = 0.0
	if doc.is_empty():
		return
	validation_issues = Schema.validate_map(doc, active_difficulty)
	map_score = Schema.score_map(doc, true)
	_mark_minimap_dirty()
	if m != null and m.map_maker_ui != null:
		if m.map_maker_ui.has_method("refresh_score_badge"):
			m.map_maker_ui.call("refresh_score_badge")
		else:
			m.map_maker_ui.refresh_status()

func _sync_live_walls_delta(dirty_tiles: Array[Vector2i]) -> void:
	if m == null:
		return
	var dwalls: Dictionary = doc.get("walls", {})
	var delev: Dictionary = doc.get("elevation", {})
	for p in dirty_tiles:
		if dwalls.has(p):
			m.walls[p] = dwalls[p]
		else:
			m.walls.erase(p)
		m.elevation[p] = int(delev.get(p, 1))
		m.visible_tiles[p] = true
		m.explored_tiles[p] = true

func _sync_live_surfaces_delta(dirty_tiles: Array[Vector2i]) -> void:
	if m == null:
		return
	var dsurf: Dictionary = doc.get("surfaces", {})
	var dvol: Dictionary = doc.get("liquid_volume", {})
	var dgas: Dictionary = doc.get("air_gases_init", {})
	var has_elem: bool = (m.get("elemental") != null)
	var has_dormant: bool = ("dormant_preplaced_fluids" in m)
	for p in dirty_tiles:
		if dsurf.has(p):
			var sk: String = str(dsurf[p])
			m.surfaces[p] = sk
			if sk == "WET" or sk == "OIL" or sk == "ACID":
				m.liquid_volume[p] = int(dvol.get(p, 3 if sk != "ACID" else 2))
			else:
				m.liquid_volume.erase(p)
			if has_elem and m.has_method("_set_surface"):
				m._set_surface(p, sk)
			if has_dormant and (sk == "WET" or sk == "OIL"):
				(m.get("dormant_preplaced_fluids") as Dictionary)[p] = true
		else:
			m.surfaces.erase(p)
			m.liquid_volume.erase(p)
			if has_elem and m.has_method("_clear_surface_at"):
				m._clear_surface_at(p)
		if dgas.has(p):
			var turns: int = int(dgas[p])
			m.air_gases[p] = {"kind": "EXPLOSIVE_GAS", "turns": turns}
			if has_elem and m.has_method("_set_air_gas"):
				m._set_air_gas(p, "EXPLOSIVE_GAS", turns)
		else:
			m.air_gases.erase(p)
			if has_elem and m.has_method("_clear_air_gas"):
				m._clear_air_gas(p)

func _apply_rebuild_tier(tier: int, dirty_tiles: Array[Vector2i], defer_score: bool = true) -> void:
	_mark_minimap_dirty()
	if m == null:
		if defer_score:
			_mark_score_dirty()
		else:
			flush_deferred_score()
		return
	var has_3d: bool = (m.diorama_3d != null and bool(m.diorama_3d.active))
	if tier == RebuildTier.DELTA_WALL and has_3d and not dirty_tiles.is_empty():
		_sync_live_walls_delta(dirty_tiles)
		var raw_dirty: Array = []
		for dp in dirty_tiles:
			raw_dirty.append(dp)
		m.diorama_3d.rebuild_static_architecture_3d(raw_dirty)
		if defer_score:
			_mark_score_dirty()
		else:
			flush_deferred_score()
		return
	if tier == RebuildTier.DELTA_SURFACE and has_3d and not dirty_tiles.is_empty():
		_sync_live_surfaces_delta(dirty_tiles)
		m.diorama_3d.invalidate_surface_cache()
		if defer_score:
			_mark_score_dirty()
		else:
			flush_deferred_score()
		return
	rebuild_live_preview(true, defer_score)

func rebuild_live_preview(preserve_cam: bool = true, defer_score: bool = false) -> void:
	if m == null:
		if not doc.is_empty() and not defer_score:
			validation_issues = Schema.validate_map(doc, active_difficulty)
			map_score = Schema.score_map(doc, true)
			score_dirty = false
			_score_dirty_t = 0.0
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
		m.target_zoom = m.GAMEPLAY_ZOOM_DEFAULT
		if m.cam != null:
			m.cam.position = m._get_hero_camera_home()
			m._apply_camera_zoom()
		if m.realtime != null:
			m.realtime.reset_floor_state()
	_mark_minimap_dirty()
	if defer_score:
		_mark_score_dirty()
	else:
		score_dirty = false
		_score_dirty_t = 0.0
		validation_issues = Schema.validate_map(doc, active_difficulty)
		map_score = Schema.score_map(doc, true)
		if m.map_maker_ui != null:
			m.map_maker_ui.refresh_all()

func _is_walkable_spawn_tile(p: Vector2i) -> bool:
	if not _is_playable_interior(p):
		return false
	if (doc.get("walls", {}) as Dictionary).has(p):
		return false
	if (doc.get("chasms", {}) as Dictionary).has(p):
		return false
	return true

func _apply_playtest_spawn_override(tp: Vector2i) -> void:
	if m == null or tp.x < 0 or tp.y < 0:
		return
	m.player_ent["pos"] = tp
	m.player_ent["wpos"] = _tile_center(tp)
	if m.realtime != null:
		m.realtime.reset_floor_state()
		m.player_ent["pos"] = tp
		m.player_ent["wpos"] = _tile_center(tp)
	if m.cam != null and m.has_method("_get_hero_camera_home"):
		m.cam.position = m._get_hero_camera_home()

func _reset_ghost_tracking_for_run(clear_trail_pts: bool) -> void:
	if clear_trail_pts:
		ghost_trail.clear()
	_ghost_sample_accum = 0.0
	_ghost_last_tile = Vector2(-999.0, -999.0)
	_ghost_last_air = false
	_ghost_death_recorded = false
	_tracked_mon_hp.clear()
	if m != null and "entities" in m:
		for ent in m.entities:
			if ent is Dictionary and str((ent as Dictionary).get("kind", "")) == "MONSTER":
				var eid: String = str((ent as Dictionary).get("id", ""))
				if eid != "":
					_tracked_mon_hp[eid] = int((ent as Dictionary).get("hp", 0))

func clear_ghost_trail() -> void:
	ghost_trail.clear()
	ghost_deaths.clear()
	ghost_kills.clear()
	_ghost_last_tile = Vector2(-999.0, -999.0)
	_ghost_last_air = false

func on_playtest_death(pos: Vector2i, _reason: String = "") -> void:
	_ghost_death_recorded = true
	if pos.x >= 0 and pos.y >= 0:
		ghost_deaths.append(pos)
		if ghost_deaths.size() > 32:
			ghost_deaths.pop_front()

func on_playtest_cleared() -> void:
	if doc.is_empty():
		return
	if god_mode or ai_frozen or _playtest_from_cursor:
		var why: Array[String] = []
		if god_mode: why.append("God Mode")
		if ai_frozen: why.append("AI Frozen")
		if _playtest_from_cursor: why.append("Play-From-Cursor")
		set_toast("Cleared (unverified: %s active)." % ", ".join(why), 3.6)
		return
	var bp_hash: String = Schema.compute_blueprint_hash(doc)
	var prev_hash: String = str(doc.get("verified_hash", ""))
	var vdiffs: Array[int] = []
	if prev_hash == bp_hash:
		var raw_vd: Variant = doc.get("verified_diffs", [])
		if raw_vd is Array:
			for vd in (raw_vd as Array):
				var iv: int = int(vd)
				if iv >= 1 and iv <= 3 and not vdiffs.has(iv):
					vdiffs.append(iv)
	var cur_d: int = clampi(active_difficulty, 1, 3)
	if not vdiffs.has(cur_d):
		vdiffs.append(cur_d)
	vdiffs.sort()
	doc["verified_hash"] = bp_hash
	doc["verified_diffs"] = vdiffs
	var save_slug: String = str(doc.get("id", ""))
	Schema.save_map_json(doc, save_slug, "auto")
	if m != null and m.sfx != null:
		m.sfx.play("challenge_complete", -10.0, 1.18)
	var d_name: String = str(Schema.get_difficulty_cfg(cur_d)["name"])
	set_toast("CLEAR-CHECK VERIFIED [★%d %s] — Blueprint hash locked & saved!" % [cur_d, d_name], 4.5)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func toggle_playtest(from_cursor: bool = false) -> void:
	if m == null:
		return
	if _stroke_dirty:
		_commit_stroke()
	else:
		_reset_drag_state()
	pending_link_mode = ""
	pending_link_origin = Vector2i(-1, -1)
	pending_flume_pts.clear()
	_pending_zone_corner = Vector2i(-1, -1)
	if is_editing:
		if m.cam != null:
			edit_cam_pos = m.cam.position
			edit_cam_zoom = m.target_zoom
		var use_cursor: bool = from_cursor and _is_walkable_spawn_tile(hover_tile)
		if from_cursor and not use_cursor:
			set_toast("Cursor tile is blocked — spawning at Map Spawn.", 2.6)
		_playtest_from_cursor = use_cursor
		_playtest_spawn_override = hover_tile if use_cursor else Vector2i(-1, -1)
		is_editing = false
		rebuild_live_preview(false)
		if use_cursor:
			_apply_playtest_spawn_override(_playtest_spawn_override)
		_reset_ghost_tracking_for_run(true)
		if m.sfx != null:
			m.sfx.play("fanfare", -12.0, 1.15)
		var d_nm: String = str(Schema.get_difficulty_cfg(active_difficulty)["name"])
		if use_cursor:
			set_toast("PLAYTEST [%s · FROM CURSOR] — Press [P] to return to Editor!" % d_nm, 3.6)
		else:
			set_toast("PLAYTEST [%s] — Full Controls! Press [P] to return to Editor!" % d_nm, 3.6)
	else:
		is_editing = true
		_playtest_from_cursor = false
		_playtest_spawn_override = Vector2i(-1, -1)
		rebuild_live_preview(false)
		if m.sfx != null:
			m.sfx.play("ui_arm", -11.0, 0.95)
		set_toast("Returned to Map Maker Editor (Blueprint intact!).", 2.4)
	if m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()
	m._refresh_hud()

func exit_play_only_to_studio() -> void:
	play_only = false
	if not is_editing:
		toggle_playtest(false)
	if m != null and m.map_maker_ui != null:
		if "drawer_open" in m.map_maker_ui:
			m.map_maker_ui.drawer_open = true
		m.map_maker_ui.refresh_all()
	set_toast("Opened map in Map Studio.", 2.6)

func return_to_title_screen() -> void:
	_reset_drag_state()
	play_only = false
	is_editing = true
	timeline_playing = false
	_playtest_from_cursor = false
	_playtest_spawn_override = Vector2i(-1, -1)
	pending_link_mode = ""
	pending_flume_pts.clear()
	_pending_zone_corner = Vector2i(-1, -1)
	if m != null:
		m.is_map_maker_mode = false
		if "active_difficulty" in m:
			m.active_difficulty = 1
		if m.map_maker_ui != null:
			m.map_maker_ui.set_visible_all(false)
		if m.ui != null and m.ui.has_method("show_title_screen"):
			m.ui.show_title_screen()

func reset_playtest() -> void:
	if is_editing:
		rebuild_live_preview(true)
		return
	_playtest_from_cursor = false
	_playtest_spawn_override = Vector2i(-1, -1)
	rebuild_live_preview(false)
	_reset_ghost_tracking_for_run(true)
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

func _get_viewport_size_safe() -> Vector2:
	if m != null and m.is_inside_tree() and m.get_viewport() != null:
		var sz: Vector2 = m.get_viewport().get_visible_rect().size
		if sz.x > 1.0 and sz.y > 1.0:
			return sz
	return Vector2(1280.0, 720.0)

func is_point_over_minimap(vp_pt: Vector2) -> bool:
	if not is_editing or not show_minimap or overlays == null or doc.is_empty():
		return false
	return overlays.is_point_over_minimap(vp_pt, _get_viewport_size_safe())

func _pan_camera_to_minimap_pt(vp_pt: Vector2) -> void:
	if overlays == null or doc.is_empty():
		return
	var tp: Vector2i = overlays.minimap_point_to_tile(vp_pt, _get_viewport_size_safe(), doc)
	if tp.x >= 0 and tp.y >= 0:
		edit_cam_pos = _tile_center(tp)
		_clamp_edit_cam()
		if m != null and m.cam != null and is_editing:
			m.cam.position = edit_cam_pos

func _step_playtest_ghost(delta: float) -> void:
	if m == null:
		return
	var pe_raw: Variant = m.get("player_ent")
	if pe_raw is Dictionary:
		var pe: Dictionary = pe_raw as Dictionary
		if not _ghost_death_recorded and int(pe.get("hp", 1)) <= 0:
			on_playtest_death(pe.get("pos", Vector2i(-1, -1)) as Vector2i, "hp_zero")
		_ghost_sample_accum += delta
		if _ghost_sample_accum >= 0.12:
			_ghost_sample_accum = 0.0
			var wp_raw: Variant = pe.get("wpos", null)
			var pt_f: Vector2 = Vector2(-1.0, -1.0)
			if wp_raw is Vector2:
				pt_f = (wp_raw as Vector2) / TILE_SIZE
			else:
				var gp_p: Vector2i = pe.get("pos", Vector2i(-1, -1)) as Vector2i
				pt_f = Vector2(float(gp_p.x) + 0.5, float(gp_p.y) + 0.5)
			var air_now: bool = (m.realtime != null and m.realtime.has_method("is_player_airborne") and bool(m.realtime.call("is_player_airborne")))
			if pt_f.x >= 0.0 and pt_f.y >= 0.0 and (ghost_trail.is_empty() or pt_f.distance_squared_to(_ghost_last_tile) > 0.008 or air_now != _ghost_last_air):
				_ghost_last_tile = pt_f
				_ghost_last_air = air_now
				ghost_trail.append({"pos": pt_f, "air": air_now})
				if ghost_trail.size() > 600:
					ghost_trail.pop_front()
	if "entities" in m:
		for ent_raw in m.entities:
			if not (ent_raw is Dictionary):
				continue
			var ent: Dictionary = ent_raw as Dictionary
			if str(ent.get("kind", "")) != "MONSTER":
				continue
			var eid: String = str(ent.get("id", ""))
			if eid == "":
				continue
			var hp_now: int = int(ent.get("hp", 0))
			if _tracked_mon_hp.has(eid):
				var hp_prev: int = int(_tracked_mon_hp[eid])
				if hp_prev > 0 and hp_now <= 0:
					var kp: Vector2i = ent.get("pos", Vector2i(-1, -1)) as Vector2i
					if kp.x >= 0 and kp.y >= 0:
						ghost_kills.append(kp)
						if ghost_kills.size() > 64:
							ghost_kills.pop_front()
			_tracked_mon_hp[eid] = hp_now

func step(delta: float) -> void:
	if status_toast_t > 0.0:
		status_toast_t = maxf(0.0, status_toast_t - delta)
		if status_toast_t <= 0.0 and m != null and m.map_maker_ui != null:
			m.map_maker_ui.refresh_status()

	if score_dirty:
		_score_dirty_t -= delta
		if _score_dirty_t <= 0.0:
			flush_deferred_score()

	if m == null:
		if is_editing and timeline_playing:
			timeline_t = fposmod(timeline_t + delta, 10.0)
		return

	if not is_editing:
		if m.modal_overlay == null or not m.modal_overlay.visible:
			_step_playtest_ghost(delta)
		return

	if timeline_playing:
		var tl_rate: float = 1.0
		if timeline_bpm_sync and m.sfx != null:
			var md: Variant = m.sfx.get("music_director")
			if md != null and is_instance_valid(md) and md.has_method("get_bpm"):
				var bpm: float = float(md.call("get_bpm"))
				if bpm > 10.0:
					tl_rate = clampf(bpm / 120.0, 0.4, 2.5)
		timeline_t = fposmod(timeline_t + delta * tl_rate, 10.0)

	if m.modal_overlay != null and m.modal_overlay.visible:
		return

	# Smooth WASD / Arrow camera panning (speed adapts cleanly to zoom & editor yaw!)
	var pan := Vector2.ZERO
	if not _is_text_input_focused():
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): pan.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): pan.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): pan.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): pan.y += 1.0
	var yaw_deg: float = get_camera_yaw()
	if pan.length_squared() > 0.01:
		var pan_dir: Vector2 = pan.normalized()
		if absf(yaw_deg) > 0.05:
			pan_dir = pan_dir.rotated(-deg_to_rad(yaw_deg))
		var pan_spd: float = (620.0 / clampf(m.target_zoom, 0.42, 1.6)) * (1.65 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		edit_cam_pos += pan_dir * pan_spd * delta
		_clamp_edit_cam()
	if m.cam != null:
		m.cam.position = m.cam.position.lerp(edit_cam_pos, minf(1.0, delta * 18.0))
		m.cam.offset = Vector2.ZERO
		m.cam.zoom = m.cam.zoom.lerp(Vector2(m.target_zoom, m.target_zoom), minf(1.0, delta * 14.0))

	# Update hovered tile from exact 3D editor raycast (with elevation plane-lock while dragging!)
	if m.is_inside_tree() and m.get_viewport() != null:
		var vp_ms: Vector2 = m.get_viewport().get_mouse_position()
		if _minimap_panning:
			_pan_camera_to_minimap_pt(vp_ms)
			hover_tile = Vector2i(-1, -1)
			return
		if _mmb_panning:
			var d_vp: Vector2 = vp_ms - _mmb_last_vp
			_mmb_last_vp = vp_ms
			if absf(yaw_deg) > 0.05:
				d_vp = d_vp.rotated(-deg_to_rad(yaw_deg))
			var drag_scale: float = 1.45 / maxf(0.42, m.target_zoom)
			edit_cam_pos -= d_vp * drag_scale
			_clamp_edit_cam()
		if not _is_mouse_over_ui(vp_ms):
			if m.diorama_3d != null and m.diorama_3d.active:
				hover_tile = m.diorama_3d.screen_to_editor_tile(vp_ms, drag_lock_elev)
			else:
				var w2: Vector2 = m.get_global_mouse_position()
				hover_tile = Vector2i(int(floor(w2.x / TILE_SIZE)), int(floor(w2.y / TILE_SIZE)))
			if _stroke_is_marquee and drag_start_tile.x >= 0 and _in_inner_bounds(hover_tile):
				marquee_rect = _rect_from_corners(drag_start_tile, hover_tile)
			elif _stroke_is_span and drag_start_tile.x >= 0 and _in_inner_bounds(hover_tile):
				_update_span_preview(drag_start_tile, hover_tile)
			elif _stroke_is_ramp and drag_start_tile.x >= 0 and _in_inner_bounds(hover_tile):
				_update_ramp_preview(drag_start_tile, hover_tile)
			elif _stroke_is_shape:
				pass # MapMakerOverlays renders live LINE/RECT ghost from drag_start_tile -> hover_tile
			elif _lmb_painting and _is_drag_brush(active_brush_id) and _in_inner_bounds(hover_tile):
				if not _stroke_painted.has(hover_tile):
					_stroke_painted[hover_tile] = true
					_stroke_paint_tile(hover_tile, false)
			elif _rmb_erasing and _in_inner_bounds(hover_tile):
				if not _stroke_painted.has(hover_tile):
					_stroke_painted[hover_tile] = true
					_stroke_paint_tile(hover_tile, true)
		elif not (_lmb_painting or _rmb_erasing):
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
	if is_point_over_minimap(vp_ms):
		return true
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
	# Let Main.gd:759 toggle 3D diorama on F8 and AudioAuditionUI handle F9 without conflict!
	if key_ev.keycode == KEY_F8 or key_ev.keycode == KEY_F9:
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
			KEY_C:
				if is_editing:
					copy_marquee_to_stamp()
					return true
			KEY_V:
				if is_editing:
					if not active_stamp.is_empty():
						set_tool_mode("STAMP")
					else:
						set_toast("No stamp copied — drag Marquee + [Ctrl+C] first.", 2.4)
					return true
	match key_ev.keycode:
		KEY_P, KEY_F5:
			if play_only and not is_editing:
				return true
			toggle_playtest(is_editing and key_ev.shift_pressed)
			return true
		KEY_TAB:
			if not play_only and m != null and m.map_maker_ui != null:
				m.map_maker_ui.toggle_drawer()
			return not play_only
		KEY_R:
			if is_editing:
				rotate_brush_dir()
				return true
		KEY_G:
			if is_editing:
				toggle_lens("grid")
				return true
		KEY_ESCAPE:
			if pending_flume_pts.size() >= 2:
				_commit_pending_flume(Vector2i(-1, -1), true)
				rebuild_live_preview(true, true)
				return true
			if pending_flume_pts.size() == 1:
				pending_flume_pts.clear()
				set_toast("Cancelled flume placement.", 1.5)
				return true
			if _pending_zone_corner != Vector2i(-1, -1):
				_pending_zone_corner = Vector2i(-1, -1)
				set_toast("Cancelled wing zone placement.", 1.5)
				return true
			if pending_link_mode != "":
				pending_link_mode = ""
				pending_link_origin = Vector2i(-1, -1)
				set_toast("Cancelled link placement.", 1.5)
				return true
			if is_editing and tool_mode != "BRUSH":
				marquee_rect = Rect2i()
				set_tool_mode("BRUSH")
				return true
			if not is_editing:
				if play_only:
					if m != null and m.ui != null:
						m.ui.show_pause_menu_modal()
					return true
				toggle_playtest()
				return true
			if m != null and m.ui != null:
				m.ui.show_pause_menu_modal()
			return true
		KEY_BRACKETLEFT:
			if is_editing:
				brush_size = maxi(1, brush_size - 1)
				set_toast("Brush Size: %dx%d" % [brush_size, brush_size], 1.4)
				if m != null and m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return true
		KEY_BRACKETRIGHT:
			if is_editing:
				brush_size = mini(3, brush_size + 1)
				set_toast("Brush Size: %dx%d" % [brush_size, brush_size], 1.4)
				if m != null and m.map_maker_ui != null: m.map_maker_ui.refresh_all()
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
			KEY_V:
				cycle_camera_mode()
				return true
			KEY_Q:
				nudge_camera_yaw(-15.0)
				return true
			KEY_E:
				nudge_camera_yaw(15.0)
				return true
			KEY_0, KEY_KP_0:
				reset_camera_yaw()
				return true
			KEY_SPACE:
				toggle_timeline()
				return true
			KEY_F:
				set_tool_mode("FILL")
				return true
			KEY_I:
				if _in_inner_bounds(hover_tile):
					_eyedropper_at(hover_tile)
				else:
					set_tool_mode("PICK")
				return true
			KEY_X:
				if not active_stamp.is_empty():
					flip_stamp_x()
				else:
					set_toast("No active stamp to flip.", 1.6)
				return true
	return is_editing # In edit mode, swallow gameplay hotkeys cleanly!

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
		if m != null:
			m.target_zoom = clampf(m.target_zoom + 0.10, 0.34, 1.85)
			edit_cam_zoom = m.target_zoom
			m._apply_camera_zoom()
		return true
	if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
		if _is_mouse_over_ui(mb.position):
			return false
		if m != null:
			m.target_zoom = clampf(m.target_zoom - 0.10, 0.34, 1.85)
			edit_cam_zoom = m.target_zoom
			m._apply_camera_zoom()
		return true

	if not mb.pressed:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if _minimap_panning:
				_minimap_panning = false
				return true
			if _stroke_is_marquee:
				_stroke_is_marquee = false
				_lmb_painting = false
				drag_start_tile = Vector2i(-1, -1)
				drag_lock_elev = -1
				if marquee_rect.size.x > 0 and marquee_rect.size.y > 0:
					set_toast("Selected %dx%d ([Ctrl+C] copy)." % [marquee_rect.size.x, marquee_rect.size.y], 2.2)
				return true
			if _stroke_is_shape:
				_commit_shape_stroke()
				return true
			if _stroke_is_span:
				_commit_span_stroke()
				return true
			if _stroke_is_ramp:
				_commit_ramp_stroke()
				return true
			_commit_stroke()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_commit_stroke()
		return true

	# Minimap click-to-pan MUST run before _is_mouse_over_ui (since MapMakerUI includes minimap rect in is_point_over_panel)!
	if mb.button_index == MOUSE_BUTTON_LEFT and is_point_over_minimap(mb.position):
		_minimap_panning = true
		_pan_camera_to_minimap_pt(mb.position)
		return true
	if mb.button_index == MOUSE_BUTTON_RIGHT and is_point_over_minimap(mb.position):
		return true

	if _is_mouse_over_ui(mb.position):
		return false

	# Re-sample exact tile on click
	var gp: Vector2i = hover_tile
	if m != null:
		if m.diorama_3d != null and m.diorama_3d.active:
			gp = m.diorama_3d.screen_to_editor_tile(mb.position, -1)
		else:
			var w2: Vector2 = m.get_global_mouse_position()
			gp = Vector2i(int(floor(w2.x / TILE_SIZE)), int(floor(w2.y / TILE_SIZE)))
	hover_tile = gp
	if not _in_inner_bounds(gp):
		return true

	if mb.button_index == MOUSE_BUTTON_LEFT:
		# Alt-LMB or PICK tool_mode -> Eyedropper
		if mb.alt_pressed or tool_mode in ["PICK", "EYEDROPPER"]:
			_eyedropper_at(gp)
			return true
		if tool_mode == "MARQUEE":
			drag_start_tile = gp
			marquee_rect = Rect2i(gp, Vector2i(1, 1))
			_stroke_is_marquee = true
			_lmb_painting = true
			drag_lock_elev = int((doc.get("elevation", {}) as Dictionary).get(gp, 1))
			return true
		if tool_mode == "STAMP":
			_place_active_stamp_at(gp)
			return true
		if tool_mode == "FILL" and _is_drag_brush(active_brush_id) and pending_link_mode == "":
			_flood_fill_at(gp)
			return true
		var eff_shape: String = "LINE" if (mb.shift_pressed and tool_mode == "BRUSH" and _is_drag_brush(active_brush_id) and pending_link_mode == "") else tool_mode
		if eff_shape in ["LINE", "RECT"] and _is_drag_brush(active_brush_id) and pending_link_mode == "":
			_stroke_is_shape = true
			_stroke_shape_mode = eff_shape
			if mb.shift_pressed and tool_mode == "BRUSH":
				_saved_tool_mode_before_shift = tool_mode
				tool_mode = "LINE"
			drag_start_tile = gp
			drag_lock_elev = int((doc.get("elevation", {}) as Dictionary).get(gp, 1))
			pending_stroke_tiles.clear()
			_lmb_painting = true
			return true
		if active_brush_id == "T_RAMP" and tool_mode == "BRUSH" and pending_link_mode == "":
			_stroke_is_ramp = true
			drag_start_tile = gp
			drag_lock_elev = -1
			pending_stroke_tiles.clear()
			pending_stroke_tiles[gp] = true
			_lmb_painting = true
			return true
		if active_brush_id in ["O_SAW_TRACK", "O_RAIL_SHUTTLE"] and tool_mode == "BRUSH" and pending_link_mode == "":
			_stroke_is_span = true
			drag_start_tile = gp
			drag_lock_elev = int((doc.get("elevation", {}) as Dictionary).get(gp, 1))
			pending_stroke_tiles.clear()
			pending_stroke_tiles[gp] = true
			_lmb_painting = true
			return true
		if _is_drag_brush(active_brush_id) and pending_link_mode == "" and pending_flume_pts.is_empty() and _pending_zone_corner == Vector2i(-1, -1):
			_lmb_painting = true
			_stroke_painted.clear()
			pending_stroke_tiles.clear()
			_stroke_dirty = false
			_stroke_tier = RebuildTier.GHOST
			_stroke_undo_pushed = false
			_stroke_count = 0
			drag_start_tile = gp
			drag_lock_elev = int((doc.get("elevation", {}) as Dictionary).get(gp, 1))
			_stroke_painted[gp] = true
			_stroke_paint_tile(gp, false)
			return true
		# Non-drag single-click brush (obstacles, props, foes, doors, scenic, decor, links, flumes, zones)
		if _apply_brush_single(gp, true):
			_mark_minimap_dirty()
			_play_brush_sfx(active_brush_id, 0)
			rebuild_live_preview(true, true)
			if m != null and m.map_maker_ui != null:
				m.map_maker_ui.refresh_all()
		return true
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		if pending_flume_pts.size() >= 2:
			_commit_pending_flume(Vector2i(-1, -1), true)
			rebuild_live_preview(true, true)
			return true
		if pending_flume_pts.size() == 1:
			pending_flume_pts.clear()
			set_toast("Cancelled flume placement.", 1.4)
			return true
		if _pending_zone_corner != Vector2i(-1, -1):
			_pending_zone_corner = Vector2i(-1, -1)
			set_toast("Cancelled wing zone.", 1.4)
			return true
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
		pending_stroke_tiles.clear()
		_stroke_dirty = false
		_stroke_tier = RebuildTier.GHOST
		_stroke_undo_pushed = false
		_stroke_count = 0
		drag_start_tile = gp
		drag_lock_elev = int((doc.get("elevation", {}) as Dictionary).get(gp, 1))
		_stroke_painted[gp] = true
		_stroke_paint_tile(gp, true)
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
					_warn_if_unframed(tp, "Wood Door")
				"T_DOOR_IRON":
					_clear_tile_terrain_extras(tp)
					doc["doors"][tp] = {"material": "IRON", "open": false, "barred": false, "min_diff": brush_min_diff, "max_diff": brush_max_diff}
					_warn_if_unframed(tp, "Iron Door")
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
		_mark_minimap_dirty()
		return true

	# Obstacle tools
	if active_brush_id.begins_with("O_"):
		if active_brush_id == "O_SELECT":
			var found_o: Dictionary = _find_doc_obstacle_or_lane_at(gp)
			if not found_o.is_empty():
				_select_obstacle_dict(found_o)
				set_toast("Selected %s at %s — adjust parameters in drawer!" % [str(found_o["kind"]), str(found_o.get("pos", gp))])
				if m != null and m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return false
			var found_m: Dictionary = _find_doc_monster_at(gp)
			if not found_m.is_empty():
				_reset_selection_fields()
				selected_mon_id = str(found_m["id"])
				selected_entity_kind = "MONSTER"
				selected_entity_id = selected_mon_id
				selected_tile = found_m.get("pos", gp) as Vector2i
				set_toast("Selected Guard '%s' (%s)." % [str(found_m["name"]), str(found_m["archetype"])])
				if m != null and m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return false
			var found_p: Dictionary = _find_doc_prop_at(gp)
			if not found_p.is_empty():
				_reset_selection_fields()
				selected_entity_kind = "PROP"
				selected_entity_id = str(found_p.get("id", ""))
				selected_tile = found_p.get("pos", gp) as Vector2i
				var pk_s: String = str(found_p.get("prop_kind", "PROP"))
				var extra_p: String = (" [%s — R to rotate]" % str(found_p.get("orientation", "NE"))) if pk_s == "PRISM" else ""
				set_toast("Selected %s at %s%s." % [pk_s, str(gp), extra_p])
				if m != null and m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return false
			var doors_d: Dictionary = doc.get("doors", {})
			if doors_d.has(gp):
				_reset_selection_fields()
				selected_entity_kind = "DOOR"
				selected_entity_id = "%d,%d" % [gp.x, gp.y]
				selected_tile = gp
				var dd: Dictionary = doors_d[gp] as Dictionary
				set_toast("Selected %s Door at %s (barred=%s, open=%s)." % [str(dd.get("material", "WOOD")), str(gp), str(bool(dd.get("barred", false))), str(bool(dd.get("open", false)))])
				if m != null and m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return false
			var found_t: Dictionary = _find_doc_trap_at(gp)
			if not found_t.is_empty():
				_reset_selection_fields()
				var tp_pos: Vector2i = found_t.get("pos", gp) as Vector2i
				selected_entity_kind = "TRAP"
				selected_entity_id = "%d,%d" % [tp_pos.x, tp_pos.y]
				selected_tile = tp_pos
				set_toast("Selected %s at %s." % [str(found_t.get("kind", "TRAP")), str(tp_pos)])
				if m != null and m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return false
			var sl_idx: int = _find_doc_scenic_idx_at(gp)
			if sl_idx >= 0:
				_reset_selection_fields()
				var sl_d: Dictionary = (doc["scenic_landmarks"] as Array)[sl_idx] as Dictionary
				selected_entity_kind = "SCENIC"
				selected_entity_id = str(sl_idx)
				selected_tile = sl_d.get("pos", gp) as Vector2i
				set_toast("Selected %s at %s." % [str(sl_d.get("kind", "SCENIC")), str(gp)])
				if m != null and m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return false
			var found_fl: Dictionary = _find_doc_flume_at(gp)
			if not found_fl.is_empty():
				_reset_selection_fields()
				selected_entity_kind = "FLUME"
				selected_entity_id = str(found_fl.get("id", ""))
				selected_tile = gp
				set_toast("Selected Waterfall Flume '%s'." % selected_entity_id)
				if m != null and m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return false
			clear_selection()
			set_toast("Nothing selectable on %s." % str(gp), 1.6)
			return false
		if active_brush_id == "O_LINK_SWITCH":
			var fo_sw: Dictionary = _find_doc_obstacle_or_lane_at(gp)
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
		var new_ob: Dictionary = {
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
		}
		(doc["obstacles"] as Array).append(new_ob)
		_select_obstacle_dict(new_ob)
		_mark_minimap_dirty()
		if okind == "WINCH_GATE":
			if not _warn_if_unframed(gp, "Winch Portcullis"):
				set_toast("Placed %s at %s (Dir %s, Diff %d-%d)" % [okind, str(gp), _dir_name(brush_dir), brush_min_diff, brush_max_diff])
		else:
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
		var pid: String = "mm_prop_%d" % _uid_counter
		(doc["props"] as Array).append({
			"id": pid,
			"prop_kind": pkind,
			"name": "",
			"pos": gp,
			"orientation": "NE",
			"min_diff": brush_min_diff,
			"max_diff": brush_max_diff,
		})
		_reset_selection_fields()
		selected_entity_kind = "PROP"
		selected_entity_id = pid
		selected_tile = gp
		_mark_minimap_dirty()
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
		_mark_minimap_dirty()
		return true

	if active_brush_id == "FX_CLERESTORY":
		if record_undo: push_undo()
		var ct_col: Color = _get_clerestory_tint_color(clerestory_tint)
		if not doc.has("clerestory_spots"):
			doc["clerestory_spots"] = []
		(doc["clerestory_spots"] as Array).append({"pos": gp, "color": ct_col})
		_mark_minimap_dirty()
		set_toast("Added %s Light Shaft at %s" % [clerestory_tint, str(gp)])
		return true

	# Decor Props, Floor Scars, Waterfall Flumes (3-step) & Named Wing Zones (2-corner)
	if active_brush_id.begins_with("D_") or active_brush_id.begins_with("FS_") or active_brush_id == "WF_FLUME" or active_brush_id == "RM_ZONE":
		if active_brush_id == "WF_FLUME":
			if pending_flume_pts.is_empty():
				pending_flume_pts.append(gp)
				set_toast("Flume entry set at %s — click landing tile." % str(gp), 4.0)
				return false
			elif pending_flume_pts.size() == 1:
				pending_flume_pts.append(gp)
				set_toast("Flume landing set at %s — click optional secret landing, or Esc/RMB to skip." % str(gp), 4.5)
				return false
			else:
				_commit_pending_flume(gp, record_undo)
				return true
		if active_brush_id == "RM_ZONE":
			if _pending_zone_corner == Vector2i(-1, -1):
				_pending_zone_corner = gp
				set_toast("Wing zone corner 1 at %s — click opposite corner." % str(gp), 4.0)
				return false
			if record_undo: push_undo()
			var rr_z: Rect2i = _rect_from_corners(_pending_zone_corner, gp)
			_pending_zone_corner = Vector2i(-1, -1)
			if not doc.has("room_meta"):
				doc["room_meta"] = []
			var rm_arr: Array = doc["room_meta"] as Array
			var wname: String = "Wing %d" % (rm_arr.size() + 1)
			rm_arr.append({"name": wname, "rect": rr_z})
			_mark_minimap_dirty()
			set_toast("Added Named Wing '%s' (%dx%d)." % [wname, rr_z.size.x, rr_z.size.y], 3.0)
			return true
		var dt_def: Dictionary = {}
		for dti in DECOR_TOOLS:
			if str(dti["id"]) == active_brush_id:
				dt_def = dti
				break
		if dt_def.is_empty():
			return false
		if record_undo: push_undo()
		if active_brush_id.begins_with("D_"):
			if not doc.has("decor_props"):
				doc["decor_props"] = []
			var dp_arr: Array = doc["decor_props"] as Array
			for di in range(dp_arr.size() - 1, -1, -1):
				if ((dp_arr[di] as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
					dp_arr.remove_at(di)
			dp_arr.append({"pos": gp, "kind": str(dt_def["kind"]), "offset": Vector2.ZERO})
			set_toast("Placed %s at %s" % [str(dt_def["label"]), str(gp)], 2.0)
		else:
			if not doc.has("floor_scars"):
				doc["floor_scars"] = []
			var fs_arr: Array = doc["floor_scars"] as Array
			for fi in range(fs_arr.size() - 1, -1, -1):
				if ((fs_arr[fi] as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
					fs_arr.remove_at(fi)
			fs_arr.append({"pos": gp, "kind": str(dt_def["kind"])})
			set_toast("Stamped %s at %s" % [str(dt_def["label"]), str(gp)], 2.0)
		_mark_minimap_dirty()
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
				if m != null and m.map_maker_ui != null: m.map_maker_ui.refresh_all()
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
		_reset_selection_fields()
		selected_mon_id = mid
		selected_entity_kind = "MONSTER"
		selected_entity_id = mid
		selected_tile = gp
		_mark_minimap_dirty()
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
			_mark_minimap_dirty()
			return true
	var dp_er: Array = doc.get("decor_props", [])
	for dp_i in range(dp_er.size() - 1, -1, -1):
		if ((dp_er[dp_i] as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			if record_undo: push_undo()
			dp_er.remove_at(dp_i)
			return true
	var fs_er: Array = doc.get("floor_scars", [])
	for fs_i in range(fs_er.size() - 1, -1, -1):
		if ((fs_er[fs_i] as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			if record_undo: push_undo()
			fs_er.remove_at(fs_i)
			return true
	var fl_er: Array = doc.get("waterfall_flumes", [])
	for fl_i in range(fl_er.size() - 1, -1, -1):
		if _flume_hits_tile(fl_er[fl_i] as Dictionary, gp):
			if record_undo: push_undo()
			fl_er.remove_at(fl_i)
			_mark_minimap_dirty()
			return true
	if (doc["surfaces"] as Dictionary).has(gp) or (doc["air_gases_init"] as Dictionary).has(gp):
		if record_undo: push_undo()
		(doc["surfaces"] as Dictionary).erase(gp)
		(doc["liquid_volume"] as Dictionary).erase(gp)
		(doc["air_gases_init"] as Dictionary).erase(gp)
		_mark_minimap_dirty()
		return true
	if _is_playable_interior(gp):
		if (doc["walls"] as Dictionary).has(gp) or (doc["chasms"] as Dictionary).has(gp) or (doc["doors"] as Dictionary).has(gp) or (doc["wooden_bridges"] as Dictionary).has(gp) or (doc["ramps"] as Dictionary).has(gp) or (doc["carpets"] as Dictionary).has(gp) or (doc["floor_grates"] as Dictionary).has(gp) or int(doc["elevation"].get(gp, 1)) != 1:
			if record_undo: push_undo()
			_clear_tile_terrain_extras(gp)
			doc["elevation"][gp] = 1
			_mark_minimap_dirty()
			changed = true
	return changed

func update_selected_obstacle_params() -> void:
	if selected_obs_id == "":
		return
	var ob: Dictionary = _find_doc_obstacle(selected_obs_id)
	if ob.is_empty():
		return
	_push_undo_coalesced("obs:" + selected_obs_id)
	ob["length"] = clampi(obs_length, 1, 14)
	ob["period"] = clampf(obs_period, 0.9, 10.0)
	ob["active_dur"] = clampf(obs_active_dur, 0.25, obs_period * 0.85)
	ob["phase"] = clampf(obs_phase, 0.0, obs_period)
	ob["damage"] = clampi(obs_damage, 0, 30)
	ob["dir"] = brush_dir
	ob["min_diff"] = brush_min_diff
	ob["max_diff"] = brush_max_diff
	_mark_minimap_dirty()
	rebuild_live_preview(true, true)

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
				_reset_selection_fields()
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
		var mp: Vector2i = mon.get("pos", Vector2i(-99, -99)) as Vector2i
		if mp == gp:
			return mon
		if str(mon.get("archetype", "")) == "BOSS":
			if gp.x >= mp.x and gp.x <= mp.x + 1 and gp.y >= mp.y and gp.y <= mp.y + 1:
				return mon
	return {}

func _remove_monster_at(gp: Vector2i) -> void:
	var arr: Array = doc.get("monsters", [])
	for i in range(arr.size() - 1, -1, -1):
		if (arr[i].get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			if str(arr[i].get("id", "")) == selected_mon_id:
				_reset_selection_fields()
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
# 3-Tier Fast Stroke, Shape, Smart Brush & Eyedropper Helpers
# ------------------------------------------------------------------------------

func _tile_has_non_wall_extras(p: Vector2i) -> bool:
	for k in ["chasms", "wooden_bridges", "doors", "ramps", "weak_ledges", "wall_hazards", "carpets", "floor_grates"]:
		if (doc.get(k, {}) as Dictionary).has(p):
			return true
	return false

func _classify_paint_tier_for_tiles(bid: String, tiles: Array[Vector2i]) -> int:
	if bid in ["T_WALL", "T_CRACKED", "T_PORTCULLIS"]:
		for tp in tiles:
			if _tile_has_non_wall_extras(tp):
				return RebuildTier.FULL
		return RebuildTier.DELTA_WALL
	if bid in ["S_WET", "S_OIL", "S_ACID", "S_ICE", "S_GAS", "S_CLEAR"]:
		return RebuildTier.DELTA_SURFACE
	return RebuildTier.FULL

func _classify_erase_tier_for_tile(gp: Vector2i) -> int:
	if not _find_doc_monster_at(gp).is_empty(): return RebuildTier.FULL
	if not _find_doc_obstacle_at(gp).is_empty(): return RebuildTier.FULL
	if not _find_doc_prop_at(gp).is_empty(): return RebuildTier.FULL
	for tr in doc.get("traps", []):
		if ((tr as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			return RebuildTier.FULL
	for ch in doc.get("chandeliers", []):
		var cd: Dictionary = ch as Dictionary
		if (cd.get("pos", Vector2i(-99, -99)) as Vector2i) == gp or (cd.get("winch_pos", Vector2i(-99, -99)) as Vector2i) == gp:
			return RebuildTier.FULL
	for sl in doc.get("scenic_landmarks", []):
		if ((sl as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			return RebuildTier.FULL
	for dp in doc.get("decor_props", []):
		if ((dp as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			return RebuildTier.FULL
	for fs in doc.get("floor_scars", []):
		if ((fs as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			return RebuildTier.FULL
	for fl in doc.get("waterfall_flumes", []):
		if _flume_hits_tile(fl as Dictionary, gp):
			return RebuildTier.FULL
	if (doc.get("surfaces", {}) as Dictionary).has(gp) or (doc.get("air_gases_init", {}) as Dictionary).has(gp):
		return RebuildTier.DELTA_SURFACE
	if _is_playable_interior(gp):
		if (doc.get("walls", {}) as Dictionary).has(gp) and not _tile_has_non_wall_extras(gp) and int((doc.get("elevation", {}) as Dictionary).get(gp, 1)) == 1:
			return RebuildTier.DELTA_WALL
	return RebuildTier.FULL

func _stroke_paint_tile(gp: Vector2i, is_erase: bool) -> bool:
	if not _stroke_undo_pushed:
		push_undo()
		_stroke_undo_pushed = true
	var tile_tier: int = _classify_erase_tier_for_tile(gp) if is_erase else _classify_paint_tier_for_tiles(active_brush_id, _footprint_tiles(gp))
	var ok: bool = _erase_at_tile(gp, false) if is_erase else _apply_brush_single(gp, false)
	if not ok:
		return false
	_stroke_dirty = true
	_stroke_tier = maxi(_stroke_tier, tile_tier)
	if is_erase:
		pending_stroke_tiles[gp] = true
	else:
		for tp in _footprint_tiles(gp):
			pending_stroke_tiles[tp] = true
	_mark_minimap_dirty()
	_play_brush_sfx("ERASE" if is_erase else active_brush_id, _stroke_count)
	_stroke_count += 1
	return true

func _commit_stroke() -> void:
	var dirty_arr: Array[Vector2i] = []
	for k in pending_stroke_tiles.keys():
		if k is Vector2i:
			dirty_arr.append(k as Vector2i)
	var was_dirty: bool = _stroke_dirty
	var tier_use: int = _stroke_tier
	var undo_pushed: bool = _stroke_undo_pushed
	_reset_drag_state()
	if not was_dirty:
		if undo_pushed and not _undo_stack.is_empty():
			_undo_stack.pop_back()
		return
	_apply_rebuild_tier(tier_use, dirty_arr, true)

func _bresenham_line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var x0: int = a.x
	var y0: int = a.y
	var x1: int = b.x
	var y1: int = b.y
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	while true:
		out.append(Vector2i(x0, y0))
		if x0 == x1 and y0 == y1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
	return out

func _rect_from_corners(a: Vector2i, b: Vector2i) -> Rect2i:
	var x0: int = mini(a.x, b.x)
	var y0: int = mini(a.y, b.y)
	var x1: int = maxi(a.x, b.x)
	var y1: int = maxi(a.y, b.y)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)

func _rect_tiles(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r: Rect2i = _rect_from_corners(a, b)
	for ry in range(r.position.y, r.position.y + r.size.y):
		for rx in range(r.position.x, r.position.x + r.size.x):
			out.append(Vector2i(rx, ry))
	return out

func _commit_shape_stroke() -> void:
	var start_p: Vector2i = drag_start_tile
	var end_p: Vector2i = hover_tile if _in_inner_bounds(hover_tile) else start_p
	var mode_s: String = _stroke_shape_mode
	_reset_drag_state()
	if start_p.x < 0 or end_p.x < 0:
		return
	var raw_pts: Array[Vector2i] = _bresenham_line(start_p, end_p) if mode_s == "LINE" else _rect_tiles(start_p, end_p)
	var target_set: Dictionary = {}
	var allow_rim: bool = active_brush_id in ["T_WALL", "T_PORTCULLIS", "T_WATER_GRATE", "T_OIL_PIPE"]
	for pt in raw_pts:
		if mode_s == "LINE" and brush_size > 1:
			for ft in _footprint_tiles(pt):
				target_set[ft] = true
		elif _is_playable_interior(pt) or (allow_rim and _in_inner_bounds(pt)):
			target_set[pt] = true
	if target_set.is_empty():
		return
	var targets: Array[Vector2i] = []
	for k in target_set.keys():
		targets.append(k as Vector2i)
	var tier_use: int = _classify_paint_tier_for_tiles(active_brush_id, targets)
	push_undo()
	var saved_sz: int = brush_size
	brush_size = 1
	for tp in targets:
		_apply_brush_single(tp, false)
	brush_size = saved_sz
	_play_brush_sfx(active_brush_id, mini(targets.size(), 6))
	_apply_rebuild_tier(tier_use, targets, true)

func _flood_fill_at(gp: Vector2i) -> void:
	if not _is_playable_interior(gp):
		return
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var max_tiles: int = maxi(1, mw * mh)
	var walls_d: Dictionary = doc.get("walls", {})
	var elev_d: Dictionary = doc.get("elevation", {})
	var chasms_d: Dictionary = doc.get("chasms", {})
	var doors_d: Dictionary = doc.get("doors", {})
	var surf_d: Dictionary = doc.get("surfaces", {})
	var is_surface_brush: bool = active_brush_id.begins_with("S_")
	var s_wall: String = str(walls_d.get(gp, ""))
	var s_elev: int = int(elev_d.get(gp, 1))
	var s_chasm: bool = chasms_d.has(gp)
	var s_surf: String = str(surf_d.get(gp, ""))
	if is_surface_brush and (s_wall != "" or s_chasm):
		return
	var visited: Dictionary = {gp: true}
	var queue: Array[Vector2i] = [gp]
	var head: int = 0
	var filled: Array[Vector2i] = []
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size() and filled.size() < max_tiles:
		var cur: Vector2i = queue[head]
		head += 1
		filled.append(cur)
		for d in dirs:
			var nb: Vector2i = cur + d
			if visited.has(nb) or not _is_playable_interior(nb):
				continue
			if doors_d.has(nb):
				var dd: Dictionary = doors_d[nb] as Dictionary
				if not bool(dd.get("open", false)):
					continue
			if str(walls_d.get(nb, "")) != s_wall:
				continue
			if int(elev_d.get(nb, 1)) != s_elev:
				continue
			if chasms_d.has(nb) != s_chasm:
				continue
			if is_surface_brush and str(surf_d.get(nb, "")) != s_surf:
				continue
			visited[nb] = true
			queue.append(nb)
	if filled.is_empty():
		return
	var tier_use: int = _classify_paint_tier_for_tiles(active_brush_id, filled)
	push_undo()
	var saved_sz: int = brush_size
	brush_size = 1
	for tp in filled:
		_apply_brush_single(tp, false)
	brush_size = saved_sz
	_play_brush_sfx(active_brush_id, 2)
	_apply_rebuild_tier(tier_use, filled, true)
	set_toast("Flood filled %d tiles." % filled.size(), 2.2)

func _compute_span_dir_and_len(start_p: Vector2i, end_p: Vector2i) -> Dictionary:
	if end_p == start_p:
		return {"dir": brush_dir, "length": obs_length}
	var dv: Vector2i = end_p - start_p
	var cdir: Vector2i = Vector2i(signi(dv.x), 0) if absi(dv.x) >= absi(dv.y) else Vector2i(0, signi(dv.y))
	if cdir == Vector2i.ZERO:
		cdir = brush_dir
	var span: int = clampi(maxi(absi(dv.x), absi(dv.y)) + 1, 2, 14)
	var chasms_d: Dictionary = doc.get("chasms", {})
	var walls_d: Dictionary = doc.get("walls", {})
	var tip: Vector2i = start_p + cdir * (span - 1)
	if chasms_d.has(tip):
		while span < 14:
			var nxt: Vector2i = start_p + cdir * span
			if not _is_playable_interior(nxt) or walls_d.has(nxt):
				break
			span += 1
			if not chasms_d.has(nxt):
				break
	return {"dir": cdir, "length": clampi(span, 2, 14)}

func _update_span_preview(start_p: Vector2i, end_p: Vector2i) -> void:
	pending_stroke_tiles.clear()
	var info: Dictionary = _compute_span_dir_and_len(start_p, end_p)
	var cdir: Vector2i = info["dir"] as Vector2i
	var slen: int = int(info["length"])
	for i in range(slen):
		var tp: Vector2i = start_p + cdir * i
		if _in_inner_bounds(tp):
			pending_stroke_tiles[tp] = true

func _commit_span_stroke() -> void:
	var start_p: Vector2i = drag_start_tile
	var end_p: Vector2i = hover_tile if _in_inner_bounds(hover_tile) else start_p
	_reset_drag_state()
	if start_p.x < 0:
		return
	if end_p != start_p:
		var info: Dictionary = _compute_span_dir_and_len(start_p, end_p)
		brush_dir = info["dir"] as Vector2i
		obs_length = int(info["length"])
		if active_brush_id == "O_SAW_TRACK":
			obs_period = maxf(2.9, obs_period)
		elif active_brush_id == "O_RAIL_SHUTTLE":
			obs_active_dur = maxf(0.90, obs_active_dur)
	if _apply_brush_single(start_p, true):
		_play_brush_sfx(active_brush_id, 0)
		rebuild_live_preview(true, true)
		if m != null and m.map_maker_ui != null:
			m.map_maker_ui.refresh_all()

func _update_ramp_preview(start_p: Vector2i, end_p: Vector2i) -> void:
	pending_stroke_tiles.clear()
	pending_stroke_tiles[start_p] = true
	if end_p == start_p:
		return
	var elev_d: Dictionary = doc.get("elevation", {})
	var e0: int = int(elev_d.get(start_p, 1))
	var e1: int = int(elev_d.get(end_p, 1))
	var dv: Vector2i = end_p - start_p
	var cdir: Vector2i = Vector2i(signi(dv.x), 0) if absi(dv.x) >= absi(dv.y) else Vector2i(0, signi(dv.y))
	if cdir == Vector2i.ZERO:
		return
	if e0 > e1:
		brush_dir = cdir
	elif e1 > e0:
		brush_dir = -cdir
	else:
		brush_dir = cdir

func _commit_ramp_stroke() -> void:
	var start_p: Vector2i = drag_start_tile
	var end_p: Vector2i = hover_tile if _in_inner_bounds(hover_tile) else start_p
	_update_ramp_preview(start_p, end_p)
	_reset_drag_state()
	if start_p.x < 0:
		return
	if _apply_brush_single(start_p, true):
		_play_brush_sfx("T_RAMP", 0)
		rebuild_live_preview(true, true)

func _eyedropper_at(gp: Vector2i) -> bool:
	if not _in_inner_bounds(gp) or doc.is_empty():
		return false
	var picked: String = ""
	var mon: Dictionary = _find_doc_monster_at(gp)
	if not mon.is_empty():
		var arch: String = str(mon.get("archetype", ""))
		for ft in FOE_TOOLS:
			if str(ft.get("arch", "")) == arch and arch != "":
				picked = str(ft["id"])
				break
		if picked != "":
			brush_min_diff = int(mon.get("min_diff", 1))
			brush_max_diff = int(mon.get("max_diff", 3))
	if picked == "":
		var ob: Dictionary = _find_doc_obstacle_or_lane_at(gp)
		if not ob.is_empty():
			var ok: String = str(ob.get("kind", ""))
			for ot in OBSTACLE_TOOLS:
				if str(ot.get("kind", "")) == ok and ok != "":
					picked = str(ot["id"])
					break
			if picked != "":
				tool_mode = "BRUSH"
				active_brush_id = picked
				brush_dir = ob.get("dir", Vector2i(1, 0)) as Vector2i
				obs_length = int(ob.get("length", 3))
				obs_period = float(ob.get("period", 3.4))
				obs_active_dur = float(ob.get("active_dur", 1.0))
				obs_phase = float(ob.get("phase", 0.0))
				obs_damage = int(ob.get("damage", 6))
				brush_min_diff = int(ob.get("min_diff", 1))
				brush_max_diff = int(ob.get("max_diff", 3))
				set_toast("Picked %s (z=%d)" % [ok, int((doc.get("elevation", {}) as Dictionary).get(gp, 1))], 2.0)
				if m != null and m.map_maker_ui != null: m.map_maker_ui.refresh_all()
				return true
	if picked == "":
		var pr: Dictionary = _find_doc_prop_at(gp)
		if not pr.is_empty():
			var pk: String = str(pr.get("prop_kind", ""))
			for pt in PROP_TOOLS:
				if str(pt.get("kind", "")) == pk and pk != "":
					picked = str(pt["id"])
					break
	if picked == "":
		var sl_i: int = _find_doc_scenic_idx_at(gp)
		if sl_i >= 0:
			var sl_d: Dictionary = (doc["scenic_landmarks"] as Array)[sl_i] as Dictionary
			var sk: String = str(sl_d.get("kind", ""))
			var sck: String = str(sl_d.get("color_kind", ""))
			for st in SCENIC_TOOLS:
				if str(st.get("kind", "")) == sk and (sk != "ROSE_WINDOW" or str(st.get("color_kind", "")) == sck):
					picked = str(st["id"])
					brush_dir = sl_d.get("dir", Vector2i(0, 1)) as Vector2i
					break
	if picked == "":
		var tr: Dictionary = _find_doc_trap_at(gp)
		if not tr.is_empty():
			picked = "O_CALTROPS" if str(tr.get("kind", "")) == "CALTROPS" else "O_PLATE_JET"
	if picked == "":
		for dp in doc.get("decor_props", []):
			var dpd: Dictionary = dp as Dictionary
			if (dpd.get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
				for dt in DECOR_TOOLS:
					if str(dt.get("kind", "")) == str(dpd.get("kind", "")):
						picked = str(dt["id"])
						break
				break
	if picked == "":
		for fs in doc.get("floor_scars", []):
			var fsd: Dictionary = fs as Dictionary
			if (fsd.get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
				for dt in DECOR_TOOLS:
					if str(dt.get("kind", "")) == str(fsd.get("kind", "")):
						picked = str(dt["id"])
						break
				break
	if picked == "":
		var surf_d: Dictionary = doc.get("surfaces", {})
		if surf_d.has(gp):
			match str(surf_d[gp]):
				"WET": picked = "S_WET"
				"OIL": picked = "S_OIL"
				"ACID": picked = "S_ACID"
				"ICE": picked = "S_ICE"
		elif (doc.get("air_gases_init", {}) as Dictionary).has(gp):
			picked = "S_GAS"
	if picked == "":
		var wh_d: Dictionary = doc.get("wall_hazards", {})
		if wh_d.has(gp):
			var wh: Dictionary = wh_d[gp] as Dictionary
			picked = "T_WATER_GRATE" if str(wh.get("kind", "")) == "WATER_GRATE" else "T_OIL_PIPE"
			brush_dir = wh.get("flow_dir", Vector2i(0, 1)) as Vector2i
		elif (doc.get("doors", {}) as Dictionary).has(gp):
			var dd: Dictionary = (doc["doors"] as Dictionary)[gp] as Dictionary
			picked = "T_DOOR_IRON" if str(dd.get("material", "WOOD")) == "IRON" else "T_DOOR_WOOD"
		elif (doc.get("walls", {}) as Dictionary).has(gp):
			var wk: String = str((doc["walls"] as Dictionary)[gp])
			if wk == "CRACKED_WALL": picked = "T_CRACKED"
			elif wk == "PORTCULLIS_GATE": picked = "T_PORTCULLIS"
			else: picked = "T_WALL"
		elif (doc.get("chasms", {}) as Dictionary).has(gp):
			picked = "T_CHASM"
		elif (doc.get("wooden_bridges", {}) as Dictionary).has(gp):
			picked = "T_BRIDGE"
		elif (doc.get("ramps", {}) as Dictionary).has(gp):
			picked = "T_RAMP"
			brush_dir = (doc["ramps"] as Dictionary)[gp] as Vector2i
		elif (doc.get("weak_ledges", {}) as Dictionary).has(gp):
			picked = "T_WEAK_LEDGE"
		elif (doc.get("carpets", {}) as Dictionary).has(gp):
			picked = "T_CARPET"
		elif (doc.get("floor_grates", {}) as Dictionary).has(gp):
			picked = "T_GRATE"
		else:
			var el: int = int((doc.get("elevation", {}) as Dictionary).get(gp, 1))
			match el:
				0: picked = "T_SUNKEN"
				2: picked = "T_HIGH"
				3: picked = "T_TIER3"
				4: picked = "T_TIER4"
				_: picked = "T_FLOOR"
	if picked == "":
		return false
	tool_mode = "BRUSH"
	select_brush(picked)
	var el_now: int = int((doc.get("elevation", {}) as Dictionary).get(gp, 1))
	set_toast("Picked %s (z=%d)" % [picked, el_now], 2.0)
	return true

func _warn_if_unframed(tp: Vector2i, label_s: String) -> bool:
	var walls_d: Dictionary = doc.get("walls", {})
	var framed_ns: bool = walls_d.has(tp + Vector2i(0, -1)) and walls_d.has(tp + Vector2i(0, 1))
	var framed_ew: bool = walls_d.has(tp + Vector2i(-1, 0)) and walls_d.has(tp + Vector2i(1, 0))
	if not framed_ns and not framed_ew:
		set_toast("Warning: %s at %s is unframed — flank with N+S or E+W walls!" % [label_s, str(tp)], 3.8)
		return true
	return false

func _commit_pending_flume(secret_pt: Vector2i, record_undo: bool) -> void:
	if pending_flume_pts.size() < 2:
		pending_flume_pts.clear()
		return
	if record_undo:
		push_undo()
	var entry_p: Vector2i = pending_flume_pts[0]
	var land_p: Vector2i = pending_flume_pts[1]
	pending_flume_pts.clear()
	var src_h: Vector2i = Vector2i(-1, -1)
	var wh_d: Dictionary = doc.get("wall_hazards", {})
	for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var nb: Vector2i = entry_p + d
		if wh_d.has(nb) and str((wh_d[nb] as Dictionary).get("kind", "")) == "WATER_GRATE":
			src_h = nb
			break
	var wps: Array = [entry_p]
	var mid_p := Vector2i(int((entry_p.x + land_p.x) / 2), int((entry_p.y + land_p.y) / 2))
	if mid_p != entry_p and mid_p != land_p:
		wps.append(mid_p)
	wps.append(land_p)
	_uid_counter += 1
	var fid: String = "mm_flume_%d" % _uid_counter
	var fl: Dictionary = {
		"id": fid,
		"source_hazard": src_h,
		"entry_tiles": [entry_p],
		"waypoints": wps,
		"landing_tile": land_p,
	}
	if secret_pt != Vector2i(-1, -1):
		fl["secret_window_u"] = [0.35, 0.65]
		fl["secret_waypoints"] = [mid_p, secret_pt]
		fl["secret_landing_tile"] = secret_pt
		fl["secret_prompt"] = "⚡ [E] CATCH SECRET LEDGE!"
	if not doc.has("waterfall_flumes"):
		doc["waterfall_flumes"] = []
	(doc["waterfall_flumes"] as Array).append(fl)
	_reset_selection_fields()
	selected_entity_kind = "FLUME"
	selected_entity_id = fid
	selected_tile = entry_p
	_mark_minimap_dirty()
	if secret_pt != Vector2i(-1, -1):
		set_toast("Placed Waterfall Flume '%s' with secret landing!" % fid, 3.2)
	else:
		set_toast("Placed Waterfall Flume '%s'." % fid, 2.8)

func _play_brush_sfx(bid: String, streak_idx: int = 0) -> void:
	if m == null or m.sfx == null:
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_brush_sfx_ms < 55:
		return
	_last_brush_sfx_ms = now_ms
	var cue: String = "ui_click"
	var vol: float = -18.0
	var pitch: float = 1.0
	if bid in ["S_WET", "S_ICE", "T_WATER_GRATE", "WF_FLUME", "SC_WATERFALL", "SC_SPILLWAY_GUTTER"]:
		cue = "step_water"
		vol = -16.0
	elif bid in ["S_OIL", "S_ACID", "S_GAS", "T_OIL_PIPE"]:
		cue = "step_oil"
		vol = -16.0
	elif bid in ["T_DOOR_WOOD", "T_DOOR_IRON"]:
		cue = "door_spill_open"
		vol = -16.0
	elif bid in ["O_FLAME_VENT", "O_BELLOWS_DAMPER", "O_SLAG_SLUICE", "P_BRAZIER", "SC_BLAST_FURNACE", "SC_MOLTEN_CASCADE", "SC_CAULDRON"]:
		cue = "oil_ignite"
		vol = -19.0
	elif bid.begins_with("O_") or bid in ["T_GRATE", "T_PORTCULLIS", "P_ANVIL", "D_WEAPON_RACK", "D_ORE_CART"]:
		cue = "iron_land"
		vol = -17.0
	elif bid in ["T_WALL", "T_CRACKED", "T_RAMP", "T_SUNKEN", "T_FLOOR", "T_HIGH", "T_TIER3", "T_TIER4", "P_BOULDER", "P_PILLAR"]:
		cue = "boulder_spark"
		vol = -18.0
		pitch = clampf(0.92 + float(streak_idx % 6) * 0.03, 0.90, 1.15)
	elif bid == "ERASE" or bid == "S_CLEAR":
		cue = "ui_click"
		vol = -17.0
		pitch = 0.84
	m.sfx.play(cue, vol, pitch)
	if streak_idx > 0 and bid != "ERASE" and bid != "S_CLEAR":
		var note: String = PENTATONIC_CHIMES[mini(streak_idx - 1, PENTATONIC_CHIMES.size() - 1)]
		m.sfx.play(note, -21.0, 1.0)

# ------------------------------------------------------------------------------
# Tool Modes, Stamps, Camera, Timeline & Lenses
# ------------------------------------------------------------------------------

func set_tool_mode(mode: String) -> void:
	var m_up: String = mode.strip_edges().to_upper()
	if not (m_up in ["BRUSH", "LINE", "RECT", "FILL", "MARQUEE", "STAMP", "PICK", "EYEDROPPER"]):
		return
	if m_up == "EYEDROPPER":
		m_up = "PICK"
	tool_mode = m_up
	_saved_tool_mode_before_shift = ""
	drag_start_tile = Vector2i(-1, -1)
	pending_stroke_tiles.clear()
	pending_link_mode = ""
	pending_link_origin = Vector2i(-1, -1)
	pending_flume_pts.clear()
	_pending_zone_corner = Vector2i(-1, -1)
	if m_up == "STAMP" and not active_stamp.is_empty():
		_refresh_stamp_preview()
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -16.0, 1.05)
	set_toast("Tool: %s" % m_up, 1.6)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func _refresh_stamp_preview() -> void:
	if active_stamp.is_empty():
		transformed_stamp_preview = {}
	else:
		transformed_stamp_preview = Stamps.transform_stamp(active_stamp, stamp_rot, stamp_flip_x)

func select_stamp(stamp: Dictionary) -> void:
	if stamp.is_empty():
		active_stamp = {}
		transformed_stamp_preview = {}
		if tool_mode == "STAMP":
			tool_mode = "BRUSH"
		return
	active_stamp = stamp.duplicate(true)
	stamp_rot = 0
	stamp_flip_x = false
	_refresh_stamp_preview()
	tool_mode = "STAMP"
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -15.0, 1.08)
	set_toast("Stamp: %s ([R] Rotate · [X] Flip · LMB Place)" % str(active_stamp.get("label", active_stamp.get("id", "Stamp"))), 2.8)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func rotate_stamp() -> void:
	if active_stamp.is_empty():
		return
	stamp_rot = (stamp_rot + 1) % 4
	_refresh_stamp_preview()
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0, 1.14)
	set_toast("Stamp rotated %d°." % (stamp_rot * 90), 1.5)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func flip_stamp_x() -> void:
	if active_stamp.is_empty():
		return
	stamp_flip_x = not stamp_flip_x
	_refresh_stamp_preview()
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0, 0.94)
	set_toast("Stamp flip-X: %s." % ("ON" if stamp_flip_x else "OFF"), 1.5)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func _place_active_stamp_at(gp: Vector2i) -> void:
	if active_stamp.is_empty():
		set_toast("No stamp selected.", 1.8)
		return
	var st_use: Dictionary = transformed_stamp_preview if not transformed_stamp_preview.is_empty() else Stamps.transform_stamp(active_stamp, stamp_rot, stamp_flip_x)
	push_undo()
	var res: Dictionary = Stamps.apply_stamp(doc, st_use, gp, _uid_counter + 1, brush_min_diff, brush_max_diff)
	_uid_counter = maxi(_uid_counter, int(res.get("next_uid", _uid_counter + 1)))
	var dt_arr: Array[Vector2i] = []
	for dt_v in res.get("dirty_tiles", []):
		if dt_v is Vector2i:
			dt_arr.append(dt_v as Vector2i)
	var tier_s: int = int(res.get("tier", RebuildTier.FULL))
	_play_brush_sfx("O_STAMP", 1)
	_apply_rebuild_tier(tier_s, dt_arr, true)
	set_toast("Stamped '%s' (%d items)." % [str(active_stamp.get("label", "Stamp")), int(res.get("placed_count", 0))], 2.4)

func copy_marquee_to_stamp() -> bool:
	if doc.is_empty() or marquee_rect.size.x <= 0 or marquee_rect.size.y <= 0:
		set_toast("Drag a Marquee box first.", 2.2)
		return false
	var st: Dictionary = Stamps.extract_region(doc, marquee_rect, "Selection")
	if st.is_empty():
		return false
	active_stamp = st
	stamp_rot = 0
	stamp_flip_x = false
	_refresh_stamp_preview()
	set_toast("Copied %dx%d selection — press [Ctrl+V] to stamp!" % [marquee_rect.size.x, marquee_rect.size.y], 2.8)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()
	return true

func save_marquee_as_custom_stamp(label: String) -> Dictionary:
	var clean_lbl: String = label.strip_edges()
	var st: Dictionary = {}
	if marquee_rect.size.x > 0 and marquee_rect.size.y > 0:
		st = Stamps.extract_region(doc, marquee_rect, clean_lbl if clean_lbl != "" else "Custom Stamp")
	elif not active_stamp.is_empty():
		st = active_stamp.duplicate(true)
		if clean_lbl != "":
			st["label"] = clean_lbl
	else:
		set_toast("Select a Marquee box or stamp first.", 2.4)
		return {"ok": false, "error": "No selection or active stamp."}
	var slug: String = Schema.sanitize_slug(str(st.get("label", "custom_stamp")))
	var res: Dictionary = Stamps.save_custom_stamp(st, slug)
	if bool(res.get("ok", false)):
		set_toast("Saved custom stamp '%s'." % str(st.get("label", slug)), 2.8)
	else:
		set_toast("Failed to save stamp: %s" % str(res.get("error", "unknown")), 3.0)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()
	return res

func delete_custom_stamp(slug: String) -> bool:
	var ok: bool = Stamps.delete_custom_stamp(slug)
	set_toast(("Deleted stamp '%s'." % slug) if ok else ("Could not delete stamp '%s'." % slug), 2.2)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()
	return ok

func cycle_camera_mode() -> String:
	var cur: String = get_camera_mode()
	var nxt: String = "GAMEPLAY" if cur == "SCULPT" else ("TOPDOWN" if cur == "GAMEPLAY" else "SCULPT")
	_cam_mode_cache = nxt
	if m != null and m.diorama_3d != null:
		m.diorama_3d.editor_cam_mode = nxt
	var lbl: String = "Sculpt (58°)" if nxt == "SCULPT" else ("Gameplay (39.5°)" if nxt == "GAMEPLAY" else "Top-Down (85°)")
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -16.0, 1.08)
	set_toast("Camera Mode: %s" % lbl, 1.8)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()
	return nxt

func get_camera_mode() -> String:
	if m != null and m.diorama_3d != null:
		return str(m.diorama_3d.editor_cam_mode)
	return _cam_mode_cache

func get_camera_yaw() -> float:
	if m != null and m.diorama_3d != null:
		return float(m.diorama_3d.editor_cam_yaw_deg)
	return _cam_yaw_cache

func nudge_camera_yaw(delta_deg: float) -> void:
	var ny: float = wrapf(get_camera_yaw() + delta_deg, -180.0, 180.0)
	_cam_yaw_cache = ny
	if m != null and m.diorama_3d != null:
		m.diorama_3d.editor_cam_yaw_deg = ny
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -18.0, 1.02)
	set_toast("Camera Yaw: %d°" % int(round(ny)), 1.4)

func reset_camera_yaw() -> void:
	_cam_yaw_cache = 0.0
	if m != null and m.diorama_3d != null:
		m.diorama_3d.editor_cam_yaw_deg = 0.0
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -16.0, 1.0)
	set_toast("Camera Yaw: 0° (North)", 1.5)

func toggle_timeline() -> void:
	timeline_playing = not timeline_playing
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -15.0, 1.10 if timeline_playing else 0.90)
	set_toast("Timing Scrubber: %s (t=%.2fs)" % ["PLAY" if timeline_playing else "PAUSE", timeline_t], 1.8)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func set_timeline_t(t: float) -> void:
	timeline_t = clampf(t, 0.0, 60.0)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_status()

func toggle_lens(lens_key: String) -> void:
	var k: String = lens_key.strip_edges().to_lower()
	var lbl: String = ""
	var state: bool = false
	match k:
		"grid":
			show_grid = not show_grid; state = show_grid; lbl = "Grid"
		"links":
			show_links = not show_links; state = show_links; lbl = "Links"
		"rulers":
			show_rulers = not show_rulers; state = show_rulers; lbl = "Jump/Kick Rulers"
		"routes":
			show_routes = not show_routes; state = show_routes; lbl = "Bypass & Routes"
		"vision":
			show_vision = not show_vision; state = show_vision; lbl = "Guard Vision"
		"synergy":
			show_synergy = not show_synergy; state = show_synergy; lbl = "Synergy & Runoff"
		"dead_sectors":
			show_dead_sectors = not show_dead_sectors; state = show_dead_sectors; lbl = "Dead Sectors & Gaps"
		"occlusion":
			show_occlusion = not show_occlusion; state = show_occlusion; lbl = "South-Wall Occlusion"
		"ghost_trail":
			show_ghost_trail = not show_ghost_trail; state = show_ghost_trail; lbl = "Ghost Trail"
		"minimap":
			show_minimap = not show_minimap; state = show_minimap; lbl = "Minimap"
		_:
			return
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -16.0, 1.06 if state else 0.94)
	set_toast("%s Lens: %s" % [lbl, "ON" if state else "OFF"], 1.6)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

# ------------------------------------------------------------------------------
# Auto-Tools, Generator, Share Codes & Dual-Root File Management
# ------------------------------------------------------------------------------

func run_autofix(penalty: Dictionary) -> Dictionary:
	var pid: String = str(penalty.get("id", ""))
	if doc.is_empty() or not AutoTools.can_autofix(pid):
		return {"ok": false, "msg": "No automatic fix for '%s'." % pid}
	push_undo()
	var res: Dictionary = AutoTools.apply_autofix(doc, penalty)
	if not bool(res.get("ok", false)):
		if not _undo_stack.is_empty():
			_undo_stack.pop_back()
		set_toast("Fix skipped: %s" % str(res.get("msg", "")), 2.8)
		return res
	rebuild_live_preview(true, false)
	if m != null and m.sfx != null:
		m.sfx.play("challenge_complete", -15.0, 1.2)
	set_toast("Fixed: %s" % str(res.get("msg", pid)), 3.2)
	return res

func run_autodress(erode_corners: bool = true) -> Dictionary:
	if doc.is_empty():
		return {"ok": false, "msg": "No active map."}
	push_undo()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var res: Dictionary = AutoTools.auto_dress_and_light(doc, rng, erode_corners)
	rebuild_live_preview(true, false)
	if m != null and m.sfx != null:
		m.sfx.play("challenge_complete", -15.0, 1.12)
	set_toast(str(res.get("msg", "Auto-dressed map.")), 3.6)
	return res

func run_auto_escalate() -> Dictionary:
	if doc.is_empty():
		return {"ok": false, "msg": "No active map."}
	push_undo()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var res: Dictionary = AutoTools.auto_escalate_difficulties(doc, rng)
	rebuild_live_preview(true, false)
	set_toast(str(res.get("msg", "Escalated Hard & Apex layers.")), 3.6)
	return res

func snap_selected_wave() -> Dictionary:
	if doc.is_empty():
		return {"ok": false, "count": 0, "period": 0.0, "msg": "No active map."}
	var anchor: Vector2i = hover_tile
	var kind_s: String = ""
	if selected_obs_id != "":
		var ob: Dictionary = _find_doc_obstacle(selected_obs_id)
		if not ob.is_empty():
			anchor = ob.get("pos", anchor) as Vector2i
			kind_s = str(ob.get("kind", ""))
	elif selected_tile.x >= 0:
		anchor = selected_tile
	if anchor.x < 0 or anchor.y < 0:
		set_toast("Select or hover an obstacle first to snap its wave.", 2.4)
		return {"ok": false, "count": 0, "period": 0.0, "msg": "No anchor obstacle selected."}
	push_undo()
	var res: Dictionary = AutoTools.snap_obstacles_to_wave(doc, anchor, kind_s, 10.0)
	if not bool(res.get("ok", false)):
		if not _undo_stack.is_empty():
			_undo_stack.pop_back()
	else:
		rebuild_live_preview(true, false)
		if m != null and m.sfx != null:
			m.sfx.play("ui_click", -13.0, 1.22)
	set_toast(str(res.get("msg", "Wave snap complete.")), 3.0)
	return res

func generate_draft_map(chapter: int, w: int, h: int, seed_val: int, candidates: int = 12, auto_dress: bool = true) -> Dictionary:
	var ch: int = clampi(chapter, 1, 6)
	var res: Dictionary = Generator.generate_draft(ch, w, h, seed_val, candidates, auto_dress)
	if bool(res.get("ok", false)) and res.get("doc", {}) is Dictionary and not (res["doc"] as Dictionary).is_empty():
		push_undo()
		doc = (res["doc"] as Dictionary)
		_reset_selection_fields()
		marquee_rect = Rect2i()
		clear_ghost_trail()
		var mw: int = int(doc.get("map_w", w))
		var mh: int = int(doc.get("map_h", h))
		edit_cam_pos = Vector2(float(mw) * TILE_SIZE * 0.5, float(mh) * TILE_SIZE * 0.5)
		edit_cam_zoom = 0.52 if mw >= 52 else (0.64 if mw >= 42 else 0.78)
		rebuild_live_preview(false, false)
		var sc: Dictionary = res.get("score", map_score) as Dictionary
		set_toast("Drafted Ch.%d %dx%d — %d/100 [%s] (seed %d, %d ms)" % [ch, mw, mh, int(sc.get("total", 0)), str(sc.get("grade", "?")), int(res.get("best_seed", seed_val)), int(res.get("elapsed_ms", 0))], 4.5)
	else:
		set_toast("Draft generation failed.", 3.0)
	return res

func import_png_sketch(path: String, biome_depth: int = -1, title: String = "") -> Dictionary:
	var use_depth: int = biome_depth if biome_depth >= 1 else get_active_biome_depth()
	var clean_t: String = title.strip_edges()
	var use_title: String = clean_t if clean_t != "" else "Sketch Map"
	var res: Dictionary = Generator.import_png_sketch(path, use_depth, use_title)
	if bool(res.get("ok", false)) and res.get("doc", {}) is Dictionary and not (res["doc"] as Dictionary).is_empty():
		push_undo()
		doc = (res["doc"] as Dictionary)
		_reset_selection_fields()
		marquee_rect = Rect2i()
		clear_ghost_trail()
		var mw: int = int(doc.get("map_w", 36))
		var mh: int = int(doc.get("map_h", 24))
		edit_cam_pos = Vector2(float(mw) * TILE_SIZE * 0.5, float(mh) * TILE_SIZE * 0.5)
		edit_cam_zoom = 0.52 if mw >= 52 else (0.64 if mw >= 42 else 0.78)
		rebuild_live_preview(false, false)
		set_toast("Imported PNG sketch '%s' (%dx%d)." % [use_title, mw, mh], 3.6)
	else:
		set_toast("PNG import failed: %s" % str(res.get("error", "unknown")), 3.6)
	return res

func export_share_code() -> String:
	if doc.is_empty():
		return ""
	var code: String = Schema.encode_share_code(doc)
	set_toast("Exported KC1 share code (%d chars)." % code.length(), 2.6)
	return code

func import_share_code(raw: String) -> bool:
	var decoded: Dictionary = Schema.decode_share_code(raw)
	if decoded.is_empty():
		set_toast("Invalid KC1 share code.", 3.0)
		return false
	push_undo()
	doc = decoded
	_reset_selection_fields()
	marquee_rect = Rect2i()
	clear_ghost_trail()
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	edit_cam_pos = Vector2(float(mw) * TILE_SIZE * 0.5, float(mh) * TILE_SIZE * 0.5)
	edit_cam_zoom = 0.52 if mw >= 52 else (0.64 if mw >= 42 else 0.78)
	rebuild_live_preview(false, false)
	set_toast("Imported '%s' (%dx%d) from share code!" % [str(doc.get("title", "Shared Map")), mw, mh], 3.8)
	return true

func duplicate_current_map(new_title: String = "") -> Dictionary:
	if doc.is_empty():
		return {"ok": false, "error": "No active map."}
	var dup: Dictionary = doc.duplicate(true)
	var clean_t: String = new_title.strip_edges()
	var base_title: String = str(doc.get("title", "Untitled Crucible"))
	dup["title"] = clean_t if clean_t != "" else ("%s (Copy)" % base_title)
	var base_slug: String = Schema.sanitize_slug(str(doc.get("id", base_title)))
	var new_slug: String = Schema.sanitize_slug(clean_t) if clean_t != "" else ("%s_copy" % base_slug)
	if new_slug == base_slug:
		new_slug = "%s_copy" % base_slug
	dup["id"] = new_slug
	var empty_vd: Array[int] = []
	dup["verified_diffs"] = empty_vd
	dup["verified_hash"] = ""
	var res: Dictionary = Schema.save_map_json(dup, new_slug, "user")
	if bool(res.get("ok", false)):
		push_undo()
		doc = dup
		doc["id"] = str(res.get("slug", new_slug))
		rebuild_live_preview(true, false)
		set_toast("Duplicated -> %s" % str(doc["title"]), 3.2)
	else:
		set_toast("Duplicate FAILED: %s" % str(res.get("error", "unknown")), 3.4)
	return res

func delete_user_map_slug(slug: String) -> bool:
	var ok: bool = Schema.delete_user_map(slug)
	set_toast(("Deleted user map '%s'." % slug) if ok else ("Cannot delete '%s' (built-in or missing)." % slug), 2.8)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()
	return ok

func set_abyss_glow(hex: String) -> void:
	if doc.is_empty():
		return
	var clean_h: String = hex.strip_edges()
	if str(doc.get("abyss_glow", "")) == clean_h:
		return
	push_undo()
	doc["abyss_glow"] = clean_h
	rebuild_live_preview(true, true)
	set_toast("Abyss Glow: %s" % (clean_h if clean_h != "" else "Biome Default"), 2.0)

func set_clerestory_tint(tint_id: String) -> void:
	var tid: String = tint_id.strip_edges().to_upper()
	for ct in CLERESTORY_TINTS:
		if str(ct["id"]) == tid:
			clerestory_tint = tid
			if m != null and m.sfx != null:
				m.sfx.play("ui_click", -16.0, 1.05)
			set_toast("Light Shaft Tint: %s" % str(ct["label"]), 1.6)
			if m != null and m.map_maker_ui != null:
				m.map_maker_ui.refresh_all()
			return

func _get_clerestory_tint_color(tint_id: String) -> Color:
	for ct in CLERESTORY_TINTS:
		if str(ct["id"]) == tint_id:
			return ct["color"] as Color
	return CLERESTORY_TINTS[0]["color"] as Color

func get_tool_display(td: Dictionary, biome_depth: int = -1) -> Dictionary:
	var bd: int = biome_depth if biome_depth >= 1 else get_active_biome_depth()
	var chap: int = Schema.get_chapter_for_depth(bd)
	var tid: String = str(td.get("id", ""))
	var lbl: String = str(td.get("label", tid))
	var hint: String = str(td.get("hint", ""))
	var warn_tag: String = ""
	if tid == "T_CARPET" and chap >= 5:
		lbl = "Metal Deck Plate"
		hint = "Conductive, fireproof foundry iron deck plate (Ch. V-VI)."
	elif tid == "O_CALTROPS" and chap >= 5:
		warn_tag = "OUT-OF-STRATUM"
		if hint == "":
			hint = "Out-of-stratum in Ch. V-VI; prefer Steam Floor Grate."
	elif tid.begins_with("O_"):
		var ok: String = str(td.get("kind", ""))
		if ok != "" and Schema.is_obstacle_native_to_chapter(ok, bd) == "ANACHRONISTIC":
			warn_tag = "OUT-OF-STRATUM"
	return {"label": lbl, "hint": hint, "warn_tag": warn_tag}

# ------------------------------------------------------------------------------
# Unified Selection & Context Inspector Mutators
# ------------------------------------------------------------------------------

func _select_obstacle_dict(ob: Dictionary) -> void:
	_reset_selection_fields()
	selected_obs_id = str(ob.get("id", ""))
	selected_entity_kind = "OBSTACLE"
	selected_entity_id = selected_obs_id
	selected_tile = ob.get("pos", Vector2i(-1, -1)) as Vector2i
	obs_length = int(ob.get("length", 3))
	obs_period = float(ob.get("period", 3.4))
	obs_active_dur = float(ob.get("active_dur", 1.0))
	obs_phase = float(ob.get("phase", 0.0))
	obs_damage = int(ob.get("damage", 6))
	brush_dir = ob.get("dir", Vector2i(1, 0)) as Vector2i
	brush_min_diff = int(ob.get("min_diff", 1))
	brush_max_diff = int(ob.get("max_diff", 3))

func _find_doc_obstacle_or_lane_at(gp: Vector2i) -> Dictionary:
	var direct: Dictionary = _find_doc_obstacle_at(gp)
	if not direct.is_empty():
		return direct
	for ob_raw in doc.get("obstacles", []):
		var ob: Dictionary = ob_raw as Dictionary
		var ok: String = str(ob.get("kind", ""))
		if ok in ["FLAME_VENT", "SHOCK_COIL", "SAW_TRACK", "RAIL_SHUTTLE", "BELLOWS_DAMPER", "SLAG_SLUICE"]:
			var op: Vector2i = ob.get("pos", Vector2i(-99, -99)) as Vector2i
			var odir: Vector2i = ob.get("dir", Vector2i(1, 0)) as Vector2i
			var olen: int = maxi(1, int(ob.get("length", 1)))
			for li in range(1, olen):
				if op + odir * li == gp:
					return ob
	return {}

func _find_doc_trap_at(gp: Vector2i) -> Dictionary:
	for tr_raw in doc.get("traps", []):
		var tr: Dictionary = tr_raw as Dictionary
		if (tr.get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			return tr
		if tr.has("nozzle_pos") and (tr.get("nozzle_pos", Vector2i(-99, -99)) as Vector2i) == gp:
			return tr
	return {}

func _find_doc_scenic_idx_at(gp: Vector2i) -> int:
	var arr: Array = doc.get("scenic_landmarks", [])
	for i in range(arr.size()):
		if ((arr[i] as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
			return i
	return -1

func _flume_hits_tile(fl: Dictionary, gp: Vector2i) -> bool:
	for et in fl.get("entry_tiles", []):
		if (et as Vector2i) == gp:
			return true
	if (fl.get("landing_tile", Vector2i(-99, -99)) as Vector2i) == gp:
		return true
	if fl.has("secret_landing_tile") and (fl.get("secret_landing_tile", Vector2i(-99, -99)) as Vector2i) == gp:
		return true
	return false

func _find_doc_flume_at(gp: Vector2i) -> Dictionary:
	for fl_raw in doc.get("waterfall_flumes", []):
		var fl: Dictionary = fl_raw as Dictionary
		if _flume_hits_tile(fl, gp):
			return fl
	return {}

func clear_selection() -> void:
	_reset_selection_fields()
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func get_selected_entity() -> Dictionary:
	if doc.is_empty():
		return {}
	match selected_entity_kind:
		"OBSTACLE":
			return _find_doc_obstacle(selected_obs_id if selected_obs_id != "" else selected_entity_id)
		"MONSTER":
			return _find_doc_monster(selected_mon_id if selected_mon_id != "" else selected_entity_id)
		"PROP":
			for pr_raw in doc.get("props", []):
				var pr: Dictionary = pr_raw as Dictionary
				if selected_entity_id != "" and str(pr.get("id", "")) == selected_entity_id:
					return pr
				if (pr.get("pos", Vector2i(-99, -99)) as Vector2i) == selected_tile:
					return pr
		"DOOR":
			var doors_d: Dictionary = doc.get("doors", {})
			if doors_d.has(selected_tile):
				return doors_d[selected_tile] as Dictionary
		"TRAP":
			return _find_doc_trap_at(selected_tile)
		"SCENIC":
			var arr: Array = doc.get("scenic_landmarks", [])
			var si: int = int(selected_entity_id) if selected_entity_id.is_valid_int() else -1
			if si >= 0 and si < arr.size() and ((arr[si] as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) == selected_tile:
				return arr[si] as Dictionary
			var fb_i: int = _find_doc_scenic_idx_at(selected_tile)
			if fb_i >= 0:
				return arr[fb_i] as Dictionary
		"FLUME":
			for fl_raw in doc.get("waterfall_flumes", []):
				var fl: Dictionary = fl_raw as Dictionary
				if str(fl.get("id", "")) == selected_entity_id:
					return fl
	if selected_obs_id != "":
		return _find_doc_obstacle(selected_obs_id)
	if selected_mon_id != "":
		return _find_doc_monster(selected_mon_id)
	return {}

func mutate_selected_prop_prism_rotate() -> void:
	if selected_entity_kind != "PROP":
		return
	var pr: Dictionary = get_selected_entity()
	if pr.is_empty() or str(pr.get("prop_kind", "")) != "PRISM":
		return
	push_undo()
	var cur: String = str(pr.get("orientation", "NE")).to_upper()
	var idx: int = PRISM_ORIENTS.find(cur)
	var nxt: String = PRISM_ORIENTS[(idx + 1) % PRISM_ORIENTS.size()] if idx >= 0 else "SE"
	pr["orientation"] = nxt
	_mark_minimap_dirty()
	rebuild_live_preview(true, true)
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0, 1.18)
	set_toast("Prism orientation: %s" % nxt, 1.8)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func mutate_selected_door(field: String, val: Variant) -> void:
	if selected_entity_kind != "DOOR":
		return
	var doors_d: Dictionary = doc.get("doors", {})
	if not doors_d.has(selected_tile):
		return
	var dd: Dictionary = doors_d[selected_tile] as Dictionary
	match field:
		"material":
			var mat_s: String = str(val).strip_edges().to_upper()
			if mat_s != "WOOD" and mat_s != "IRON":
				return
			push_undo()
			dd["material"] = mat_s
		"barred":
			push_undo()
			dd["barred"] = bool(val)
		"open":
			push_undo()
			dd["open"] = bool(val)
		_:
			return
	_mark_minimap_dirty()
	rebuild_live_preview(true, true)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func mutate_selected_trap_jet_kind() -> void:
	if selected_entity_kind != "TRAP":
		return
	var tr: Dictionary = get_selected_entity()
	if tr.is_empty() or str(tr.get("kind", "")) != "PRESSURE_PLATE":
		return
	push_undo()
	var cur: String = str(tr.get("jet_kind", "WALL_FLAME_JET"))
	var nxt: String = "WALL_GALE_VENT" if cur == "WALL_FLAME_JET" else "WALL_FLAME_JET"
	tr["jet_kind"] = nxt
	rebuild_live_preview(true, true)
	set_toast("Plate Nozzle: %s" % nxt, 2.0)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func mutate_selected_obstacle_flag(field: String, val: Variant) -> void:
	var oid: String = selected_obs_id if selected_obs_id != "" else (selected_entity_id if selected_entity_kind == "OBSTACLE" else "")
	if oid == "":
		return
	var ob: Dictionary = _find_doc_obstacle(oid)
	if ob.is_empty():
		return
	if field == "start_open":
		push_undo()
		ob["start_open"] = bool(val)
		rebuild_live_preview(true, true)
		if m != null and m.map_maker_ui != null:
			m.map_maker_ui.refresh_all()

func mutate_selected_monster(field: String, val: Variant) -> void:
	var mid: String = selected_mon_id if selected_mon_id != "" else (selected_entity_id if selected_entity_kind == "MONSTER" else "")
	if mid == "":
		return
	var mon: Dictionary = _find_doc_monster(mid)
	if mon.is_empty():
		return
	_push_undo_coalesced("mon:%s:%s" % [mid, field])
	match field:
		"name":
			mon["name"] = str(val).strip_edges()
		"hp":
			mon["hp"] = maxi(1, int(val))
		"atk":
			mon["atk"] = maxi(0, int(val))
		"armor":
			mon["armor"] = maxi(0, int(val))
		"caster_elem":
			var ce: String = str(val).strip_edges().to_upper()
			if ce in ["", "FIRE", "LIGHTNING"]:
				mon["caster_elem"] = ce
		"is_overseer":
			mon["is_overseer"] = bool(val)
		"min_diff":
			var lo: int = clampi(int(val), 1, 3)
			mon["min_diff"] = lo
			if int(mon.get("max_diff", 3)) < lo:
				mon["max_diff"] = lo
		"max_diff":
			var hi: int = clampi(int(val), 1, 3)
			mon["max_diff"] = hi
			if int(mon.get("min_diff", 1)) > hi:
				mon["min_diff"] = hi
		_:
			return
	_mark_minimap_dirty()
	rebuild_live_preview(true, true)
	if m != null and m.map_maker_ui != null and field != "name":
		m.map_maker_ui.refresh_all()

func clear_selected_monster_patrol() -> void:
	var mid: String = selected_mon_id if selected_mon_id != "" else (selected_entity_id if selected_entity_kind == "MONSTER" else "")
	if mid == "":
		return
	var mon: Dictionary = _find_doc_monster(mid)
	if mon.is_empty():
		return
	push_undo()
	mon["patrol_pts"] = [mon.get("pos", Vector2i.ZERO)]
	rebuild_live_preview(true, true)
	set_toast("Cleared patrol for '%s'." % str(mon.get("name", mid)), 2.0)

func mutate_selected_scenic(field: String, val: Variant) -> void:
	if selected_entity_kind != "SCENIC":
		return
	var sc_e: Dictionary = get_selected_entity()
	if sc_e.is_empty():
		return
	_push_undo_coalesced("scenic:%s:%s" % [str(selected_tile), field])
	match field:
		"scale":
			sc_e["scale"] = clampf(float(val), 0.4, 2.5)
		"length":
			sc_e["length"] = clampi(int(val), 1, 16)
		"axis":
			var ax: String = str(val).strip_edges().to_upper()
			if ax == "X" or ax == "Z":
				sc_e["axis"] = ax
		_:
			return
	rebuild_live_preview(true, true)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func rename_room_meta(idx: int, name_s: String) -> void:
	var arr: Array = doc.get("room_meta", [])
	if idx < 0 or idx >= arr.size():
		return
	var clean_n: String = name_s.strip_edges()
	if clean_n == "":
		return
	push_undo()
	(arr[idx] as Dictionary)["name"] = clean_n
	set_toast("Renamed wing to '%s'." % clean_n, 1.8)

func remove_room_meta(idx: int) -> void:
	var arr: Array = doc.get("room_meta", [])
	if idx < 0 or idx >= arr.size():
		return
	push_undo()
	arr.remove_at(idx)
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func add_accident_challenge(title_s: String, desc_s: String, kind_id: String = "chasm_drop") -> void:
	if doc.is_empty():
		return
	var ct: String = title_s.strip_edges()
	var cd: String = desc_s.strip_edges()
	var ck: String = kind_id.strip_edges()
	if ct == "":
		ct = "Crucible Accident"
	if ck == "":
		ck = "chasm_drop"
	push_undo()
	if not doc.has("accident_challenges"):
		doc["accident_challenges"] = []
	(doc["accident_challenges"] as Array).append({
		"id": ck,
		"title": ct,
		"desc": cd,
		"reward_slag": 75,
		"done": false,
	})
	_mark_score_dirty()
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

func remove_accident_challenge(idx: int) -> void:
	var arr: Array = doc.get("accident_challenges", [])
	if idx < 0 or idx >= arr.size():
		return
	push_undo()
	arr.remove_at(idx)
	_mark_score_dirty()
	if m != null and m.map_maker_ui != null:
		m.map_maker_ui.refresh_all()

# ------------------------------------------------------------------------------
# Viewport Capture (Thumbnails & 4-View Review Sheet)
# ------------------------------------------------------------------------------

func _can_capture_viewport() -> bool:
	if m == null or not m.is_inside_tree() or m.get_viewport() == null:
		return false
	if DisplayServer.get_name().to_lower() == "headless":
		return false
	var tex: ViewportTexture = m.get_viewport().get_texture()
	return tex != null

func capture_review_thumbnail() -> String:
	if doc.is_empty() or not _can_capture_viewport():
		return ""
	var tex: ViewportTexture = m.get_viewport().get_texture()
	if tex == null:
		return ""
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return ""
	img.resize(256, 144, Image.INTERPOLATE_LANCZOS)
	var abs_dir: String = ProjectSettings.globalize_path("user://map_thumbs")
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var slug: String = Schema.sanitize_slug(str(doc.get("id", doc.get("title", "custom_map"))))
	var user_path: String = "user://map_thumbs/%s.png" % slug
	if img.save_png(user_path) != OK:
		return ""
	return user_path

func capture_4view_sheet() -> String:
	if doc.is_empty() or not _can_capture_viewport():
		set_toast("4-View capture unavailable in headless mode.", 2.4)
		return ""
	var saved_pos: Vector2 = edit_cam_pos
	var saved_cam_pos: Vector2 = m.cam.position if m.cam != null else edit_cam_pos
	var saved_zoom: float = edit_cam_zoom
	var saved_t_zoom: float = m.target_zoom
	var saved_mode: String = get_camera_mode()
	var saved_yaw: float = get_camera_yaw()
	var saved_drawer: bool = false
	if m.map_maker_ui != null and "drawer_open" in m.map_maker_ui:
		saved_drawer = bool(m.map_maker_ui.drawer_open)
		m.map_maker_ui.drawer_open = false
		m.map_maker_ui.refresh_all()

	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var center_p := Vector2(float(mw) * TILE_SIZE * 0.5, float(mh) * TILE_SIZE * 0.5)
	var sp_p: Vector2i = doc.get("player_pos", Vector2i(4, 4)) as Vector2i
	var ex_p: Vector2i = doc.get("stairs_pos", Vector2i(mw - 5, mh - 5)) as Vector2i
	var vista_p: Vector2 = center_p
	var sl_arr: Array = doc.get("scenic_landmarks", [])
	if not sl_arr.is_empty():
		var acc := Vector2.ZERO
		for sl_v in sl_arr:
			var lp: Vector2i = (sl_v as Dictionary).get("pos", Vector2i(mw / 2, mh / 2)) as Vector2i
			acc += _tile_center(lp)
		vista_p = acc / float(sl_arr.size())

	var views: Array[Dictionary] = [
		{"mode": "TOPDOWN", "pos": center_p, "zoom": 0.44},
		{"mode": "GAMEPLAY", "pos": _tile_center(sp_p), "zoom": 1.25},
		{"mode": "GAMEPLAY", "pos": vista_p, "zoom": 1.05},
		{"mode": "GAMEPLAY", "pos": _tile_center(ex_p), "zoom": 1.20},
	]
	var sheet: Image = Image.create(1280, 720, false, Image.FORMAT_RGBA8)
	var slots: Array[Vector2i] = [Vector2i(0, 0), Vector2i(640, 0), Vector2i(0, 360), Vector2i(640, 360)]
	var captured_any: bool = false
	for vi in range(views.size()):
		var vw: Dictionary = views[vi]
		edit_cam_pos = vw["pos"] as Vector2
		edit_cam_zoom = float(vw["zoom"])
		m.target_zoom = edit_cam_zoom
		if m.cam != null:
			m.cam.position = edit_cam_pos
			m._apply_camera_zoom()
		if m.diorama_3d != null:
			m.diorama_3d.editor_cam_mode = str(vw["mode"])
			m.diorama_3d.editor_cam_yaw_deg = 0.0
			if m.diorama_3d.has_method("step"):
				m.diorama_3d.call("step", 2.0)
		RenderingServer.force_draw(false)
		var tex: ViewportTexture = m.get_viewport().get_texture()
		if tex != null:
			var shot: Image = tex.get_image()
			if shot != null and not shot.is_empty():
				if shot.get_format() != Image.FORMAT_RGBA8:
					shot.convert(Image.FORMAT_RGBA8)
				shot.resize(640, 360, Image.INTERPOLATE_BILINEAR)
				sheet.blit_rect(shot, Rect2i(0, 0, 640, 360), slots[vi])
				captured_any = true

	# Restore camera & drawer
	edit_cam_pos = saved_pos
	edit_cam_zoom = saved_zoom
	m.target_zoom = saved_t_zoom
	if m.cam != null:
		m.cam.position = saved_cam_pos
		m._apply_camera_zoom()
	if m.diorama_3d != null:
		m.diorama_3d.editor_cam_mode = saved_mode
		m.diorama_3d.editor_cam_yaw_deg = saved_yaw
	if m.map_maker_ui != null and "drawer_open" in m.map_maker_ui:
		m.map_maker_ui.drawer_open = saved_drawer
		m.map_maker_ui.refresh_all()

	if not captured_any:
		return ""
	var abs_dir: String = ProjectSettings.globalize_path("user://map_captures")
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var slug: String = Schema.sanitize_slug(str(doc.get("id", doc.get("title", "custom_map"))))
	var out_path: String = "user://map_captures/%s_sheet.png" % slug
	if sheet.save_png(out_path) != OK:
		return ""
	set_toast("Saved 4-view sheet -> %s" % out_path, 3.6)
	return out_path

# ------------------------------------------------------------------------------
# Live 3D-Projected Authoring Overlays (Delegated to MapMakerOverlays)
# ------------------------------------------------------------------------------

func draw_3d_overlay(ctrl: Control, cam3d: Camera3D, font: Font, disp_font: Font) -> void:
	if overlays == null:
		return
	overlays.draw_3d_overlay(self, ctrl, cam3d, font, disp_font)

func _tile_center(p: Vector2i) -> Vector2:
	return Vector2((float(p.x) + 0.5) * TILE_SIZE, (float(p.y) + 0.5) * TILE_SIZE)
