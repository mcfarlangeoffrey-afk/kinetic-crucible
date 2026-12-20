extends Control
class_name GothicFrameOverlay

## Forged-iron & tarnished-gold Gothic frame overlay with graceful 9-slice texture support.
## Mounts as a PRESET_FULL_RECT mouse-ignored child on HUD panels & modals.
## Falls back cleanly to crisp vector _draw() when the 9-slice PNG is absent or panel is compact.

const FRAME_9SLICE_PATH: String = "res://art/ui/hud_panel_frame_9slice.png"
const FRAME_9SLICE_PATCH: int = 28
const FRAME_9SLICE_MIN_W: float = 64.0
const FRAME_9SLICE_MIN_H: float = 52.0

static var _frame_9slice_tex: Texture2D = null
static var _frame_9slice_checked: bool = false

var frame_gold: Color = Color("#c89b44")
var frame_dark: Color = Color("#4d381c")
var show_crest: bool = true
var corner_len: float = 11.0
var inset_px: float = 2.0
var _frame_9slice: NinePatchRect = null

static func _get_frame_9slice_tex() -> Texture2D:
	if not _frame_9slice_checked:
		_frame_9slice_checked = true
		if ResourceLoader.exists(FRAME_9SLICE_PATH):
			var loaded: Resource = ResourceLoader.load(FRAME_9SLICE_PATH)
			if loaded is Texture2D:
				_frame_9slice_tex = loaded as Texture2D
	return _frame_9slice_tex

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_ensure_frame_9slice()
	_sync_frame_9slice()
	resized.connect(_on_overlay_resized)

func _on_overlay_resized() -> void:
	_sync_frame_9slice()
	queue_redraw()

func _get_parent_panel_margins() -> Vector4:
	# Returns Vector4(left, top, right, bottom) content margins when mounted inside a PanelContainer.
	var p: Node = get_parent()
	if p is PanelContainer:
		var sb: StyleBox = (p as PanelContainer).get_theme_stylebox("panel")
		if sb != null:
			var ml: float = maxf(0.0, sb.get_margin(SIDE_LEFT))
			var mt: float = maxf(0.0, sb.get_margin(SIDE_TOP))
			var mr: float = maxf(0.0, sb.get_margin(SIDE_RIGHT))
			var mb: float = maxf(0.0, sb.get_margin(SIDE_BOTTOM))
			return Vector4(ml, mt, mr, mb)
	return Vector4.ZERO

func _ensure_frame_9slice() -> void:
	if _frame_9slice != null and is_instance_valid(_frame_9slice):
		return
	var tex: Texture2D = _get_frame_9slice_tex()
	if tex == null:
		return
	var np := NinePatchRect.new()
	np.name = "ForgedFrame9Slice"
	np.texture = tex
	np.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	np.set_anchors_preset(Control.PRESET_FULL_RECT)
	np.mouse_filter = Control.MOUSE_FILTER_IGNORE
	np.draw_center = false
	np.patch_margin_left = FRAME_9SLICE_PATCH
	np.patch_margin_right = FRAME_9SLICE_PATCH
	np.patch_margin_top = FRAME_9SLICE_PATCH
	np.patch_margin_bottom = FRAME_9SLICE_PATCH
	add_child(np)
	_frame_9slice = np

func _sync_frame_9slice() -> void:
	if _frame_9slice == null or not is_instance_valid(_frame_9slice):
		return
	var m: Vector4 = _get_parent_panel_margins()
	var outer_w: float = size.x + m.x + m.z
	var outer_h: float = size.y + m.y + m.w
	var fits: bool = (outer_w >= FRAME_9SLICE_MIN_W and outer_h >= FRAME_9SLICE_MIN_H)
	_frame_9slice.visible = fits
	if not fits:
		return
	_frame_9slice.offset_left = -m.x
	_frame_9slice.offset_top = -m.y
	_frame_9slice.offset_right = m.z
	_frame_9slice.offset_bottom = m.w
	_frame_9slice.modulate = Color(
		clampf(frame_gold.r * 1.15, 0.72, 1.0),
		clampf(frame_gold.g * 1.15, 0.68, 1.0),
		clampf(frame_gold.b * 1.15, 0.64, 1.0),
		0.94
	)

func _is_9slice_active() -> bool:
	return _frame_9slice != null and is_instance_valid(_frame_9slice) and _frame_9slice.visible

func setup_filigree(gold_col: Color = Color("#c89b44"), crest: bool = true, c_len: float = 13.0) -> void:
	frame_gold = gold_col
	frame_dark = gold_col.darkened(0.56)
	show_crest = crest
	corner_len = c_len
	_sync_frame_9slice()
	queue_redraw()

func _draw() -> void:
	var sz: Vector2 = size
	if sz.x < 24.0 or sz.y < 18.0:
		return
	var ins: float = inset_px
	var r := Rect2(ins, ins, sz.x - ins * 2.0, sz.y - ins * 2.0)
	var hi_c := frame_gold.lightened(0.24)
	var using_9slice: bool = _is_9slice_active()

	if not using_9slice:
		# 1. Subtle recessed top highlight & inner tarnished-bronze hairline bevel
		draw_line(Vector2(r.position.x + corner_len, r.position.y), Vector2(r.end.x - corner_len, r.position.y), Color(frame_gold.r, frame_gold.g, frame_gold.b, 0.34), 1.0)
		draw_line(Vector2(r.position.x + corner_len, r.end.y), Vector2(r.end.x - corner_len, r.end.y), Color(frame_dark.r, frame_dark.g, frame_dark.b, 0.42), 1.0)
		draw_line(Vector2(r.position.x, r.position.y + corner_len), Vector2(r.position.x, r.end.y - corner_len), Color(frame_gold.r, frame_gold.g, frame_gold.b, 0.22), 1.0)
		draw_line(Vector2(r.end.x, r.position.y + corner_len), Vector2(r.end.x, r.end.y - corner_len), Color(frame_dark.r, frame_dark.g, frame_dark.b, 0.32), 1.0)

		# 2. Forged tarnished-gold L-corner brackets + mitered diamond rivets!
		var cl: float = minf(corner_len, minf(sz.x, sz.y) * 0.28)
		var corners: Array = [
			[r.position, Vector2(1, 0), Vector2(0, 1)],
			[Vector2(r.end.x, r.position.y), Vector2(-1, 0), Vector2(0, 1)],
			[Vector2(r.position.x, r.end.y), Vector2(1, 0), Vector2(0, -1)],
			[r.end, Vector2(-1, 0), Vector2(0, -1)],
		]
		for cdef in corners:
			var pt: Vector2 = cdef[0]
			var dx: Vector2 = cdef[1]
			var dy: Vector2 = cdef[2]
			draw_line(pt, pt + dx * cl, hi_c, 1.8)
			draw_line(pt, pt + dy * cl, hi_c, 1.8)
			draw_line(pt + dx * 3.0 + dy * 3.0, pt + dx * (cl * 0.65) + dy * 3.0, Color(frame_gold.r, frame_gold.g, frame_gold.b, 0.55), 1.0)
			draw_line(pt + dx * 3.0 + dy * 3.0, pt + dx * 3.0 + dy * (cl * 0.65), Color(frame_gold.r, frame_gold.g, frame_gold.b, 0.55), 1.0)
			# Tiny forged diamond corner stud nestled tightly on the bezel corner
			var rv: Vector2 = pt + (dx + dy) * 1.4
			var dpts := PackedVector2Array([rv + Vector2(0, -1.8), rv + Vector2(1.8, 0), rv + Vector2(0, 1.8), rv + Vector2(-1.8, 0)])
			draw_colored_polygon(dpts, hi_c)

	# 3. Optional centered Gothic top heraldic diamond filigree crest!
	var m: Vector4 = _get_parent_panel_margins() if using_9slice else Vector4.ZERO
	var outer_w: float = sz.x + m.x + m.z
	if show_crest and outer_w >= 120.0:
		var cx: float = (-m.x + sz.x + m.z) * 0.5 if using_9slice else (sz.x * 0.5)
		var ty: float = (-m.y + ins) if using_9slice else r.position.y
		var top_d := PackedVector2Array([
			Vector2(cx, ty - 3.6),
			Vector2(cx + 6.5, ty),
			Vector2(cx, ty + 3.6),
			Vector2(cx - 6.5, ty),
		])
		draw_colored_polygon(top_d, frame_dark)
		var inner_d := PackedVector2Array([
			Vector2(cx, ty - 2.2),
			Vector2(cx + 4.2, ty),
			Vector2(cx, ty + 2.2),
			Vector2(cx - 4.2, ty),
		])
		draw_colored_polygon(inner_d, hi_c)
		draw_line(Vector2(cx - 24.0, ty), Vector2(cx - 8.0, ty), Color(hi_c.r, hi_c.g, hi_c.b, 0.62), 1.2)
		draw_line(Vector2(cx + 8.0, ty), Vector2(cx + 24.0, ty), Color(hi_c.r, hi_c.g, hi_c.b, 0.62), 1.2)
