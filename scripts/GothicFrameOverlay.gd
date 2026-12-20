extends Control
class_name GothicFrameOverlay

## Forged-iron & tarnished-gold Gothic frame overlay with graceful 9-slice texture support.
## Mounts as a PRESET_FULL_RECT mouse-ignored child on HUD panels & modals.
## Falls back cleanly to crisp vector _draw() when the 9-slice PNG is absent or panel is compact.

const FRAME_9SLICE_PATH: String = "res://art/ui/hud_panel_frame_9slice.png"
const FRAME_9SLICE_PATCH: int = 28
const FRAME_9SLICE_MIN_W: float = 64.0
const FRAME_9SLICE_MIN_H: float = 52.0

const BTN_NORMAL_PATH: String = "res://art/ui/btn_forged_normal.png"
const BTN_HOVER_PATH: String = "res://art/ui/btn_forged_hover.png"
const BTN_PRESSED_PATH: String = "res://art/ui/btn_forged_pressed.png"
const BTN_CTA_EMBER_PATH: String = "res://art/ui/btn_cta_ember.png"
const GAUGE_FRAME_PATH: String = "res://art/ui/hud_gauge_frame_9slice.png"

static var _frame_9slice_tex: Texture2D = null
static var _frame_9slice_checked: bool = false
static var _ui_tex_cache: Dictionary = {}
static var _ui_tex_checked: Dictionary = {}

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

static func _get_ui_tex(path: String) -> Texture2D:
	if not _ui_tex_checked.has(path):
		_ui_tex_checked[path] = true
		if ResourceLoader.exists(path):
			var loaded: Resource = ResourceLoader.load(path)
			if loaded is Texture2D:
				_ui_tex_cache[path] = loaded as Texture2D
	return _ui_tex_cache.get(path, null) as Texture2D

static func make_forged_button_style(
	state: String = "normal",
	tint: Color = Color.WHITE,
	margin_h: int = 16,
	margin_v: int = 8
) -> StyleBox:
	var path: String = BTN_NORMAL_PATH
	var mod_col: Color = tint
	var is_ember: bool = state.begins_with("ember")
	var pad_l: float = 19.0
	var pad_r: float = 19.0
	var pad_t: float = 9.0
	var pad_b: float = 9.0
	match state:
		"hover":
			path = BTN_HOVER_PATH
		"pressed":
			path = BTN_PRESSED_PATH
		"ember", "ember_normal":
			path = BTN_CTA_EMBER_PATH
			pad_l = 32.0
			pad_r = 32.0
			pad_t = 10.0
			pad_b = 10.0
		"ember_hover":
			path = BTN_CTA_EMBER_PATH
			pad_l = 32.0
			pad_r = 32.0
			pad_t = 10.0
			pad_b = 10.0
			mod_col = Color(minf(tint.r * 1.18, 1.32), minf(tint.g * 1.15, 1.28), minf(tint.b * 1.06, 1.18), tint.a)
		"ember_pressed":
			path = BTN_CTA_EMBER_PATH
			pad_l = 32.0
			pad_r = 32.0
			pad_t = 10.0
			pad_b = 10.0
			mod_col = Color(tint.r * 0.78, tint.g * 0.74, tint.b * 0.70, tint.a)
		_:
			path = BTN_NORMAL_PATH
	var tex: Texture2D = _get_ui_tex(path)
	if tex != null:
		var sbt := StyleBoxTexture.new()
		sbt.texture = tex
		sbt.modulate_color = mod_col
		sbt.texture_margin_left = pad_l
		sbt.texture_margin_right = pad_r
		sbt.texture_margin_top = pad_t
		sbt.texture_margin_bottom = pad_b
		sbt.content_margin_left = float(margin_h)
		sbt.content_margin_right = float(margin_h)
		sbt.content_margin_top = float(margin_v)
		sbt.content_margin_bottom = float(margin_v)
		sbt.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sbt.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		return sbt
	# Graceful StyleBoxFlat fallback when textures are absent.
	var fb := StyleBoxFlat.new()
	fb.bg_color = Color(0.18, 0.10, 0.04, 0.92) if is_ember else Color(0.08, 0.09, 0.13, 0.94)
	fb.border_color = Color("#d99b3d") if is_ember else Color("#705c38")
	fb.set_border_width_all(2 if state == "hover" or is_ember else 1)
	fb.set_corner_radius_all(5)
	fb.content_margin_left = float(margin_h)
	fb.content_margin_right = float(margin_h)
	fb.content_margin_top = float(margin_v)
	fb.content_margin_bottom = float(margin_v)
	return fb

static func style_forged_button(
	btn: Button,
	variant: String = "iron",
	tint: Color = Color.WHITE,
	text_col: Color = Color("#e2e8f0"),
	hover_col: Color = Color("#fef08a"),
	margin_h: int = 16,
	margin_v: int = 8
) -> void:
	if btn == null:
		return
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", hover_col)
	btn.add_theme_color_override("font_pressed_color", Color("#fef9c3"))
	btn.add_theme_color_override("font_outline_color", Color("#090b10"))
	btn.add_theme_constant_override("outline_size", 3)
	if variant == "ember":
		btn.add_theme_stylebox_override("normal", make_forged_button_style("ember_normal", tint, margin_h, margin_v))
		btn.add_theme_stylebox_override("hover", make_forged_button_style("ember_hover", tint, margin_h, margin_v))
		btn.add_theme_stylebox_override("pressed", make_forged_button_style("ember_pressed", tint, margin_h, margin_v))
	else:
		btn.add_theme_stylebox_override("normal", make_forged_button_style("normal", tint, margin_h, margin_v))
		btn.add_theme_stylebox_override("hover", make_forged_button_style("hover", tint, margin_h, margin_v))
		btn.add_theme_stylebox_override("pressed", make_forged_button_style("pressed", tint, margin_h, margin_v))

static func attach_gauge_bezel(
	bar_wrap: Control,
	tint: Color = Color.WHITE,
	outset_px: float = 3.0
) -> NinePatchRect:
	if bar_wrap == null:
		return null
	var tex: Texture2D = _get_ui_tex(GAUGE_FRAME_PATH)
	if tex == null:
		return null
	var old_bz := bar_wrap.get_node_or_null("GaugeBezel9Slice") as NinePatchRect
	if old_bz != null and is_instance_valid(old_bz):
		return old_bz
	var np := NinePatchRect.new()
	np.name = "GaugeBezel9Slice"
	np.texture = tex
	np.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	np.mouse_filter = Control.MOUSE_FILTER_IGNORE
	np.draw_center = false
	np.modulate = tint
	np.patch_margin_left = 36
	np.patch_margin_right = 36
	np.patch_margin_top = 15
	np.patch_margin_bottom = 15
	np.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_STRETCH
	np.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_STRETCH
	# Render 512x64 frame at 0.28x scale (~3.6x supersampled crisp 4.2px rails, zero vertical/horizontal overlap!)
	const BZ_SCALE: float = 0.28
	var ox: float = 3.0 if outset_px <= 2.5 else maxf(outset_px * 2.5, 7.5)
	var oy: float = 2.8
	np.scale = Vector2(BZ_SCALE, BZ_SCALE)
	var bw_ref: WeakRef = weakref(bar_wrap)
	var np_ref: WeakRef = weakref(np)
	var sync_fn := func() -> void:
		var bw_obj: Variant = bw_ref.get_ref()
		var np_obj: Variant = np_ref.get_ref()
		if bw_obj == null or np_obj == null or not is_instance_valid(bw_obj) or not is_instance_valid(np_obj):
			return
		var bwc := bw_obj as Control
		var npc := np_obj as NinePatchRect
		var bw: float = bwc.size.x
		var bh: float = bwc.size.y
		if bw <= 1.0:
			bw = bwc.custom_minimum_size.x
		if bh <= 1.0:
			bh = bwc.custom_minimum_size.y
		npc.position = Vector2(-ox, -oy)
		npc.size = Vector2((bw + ox * 2.0) / BZ_SCALE, (bh + oy * 2.0) / BZ_SCALE)
	bar_wrap.add_child(np)
	sync_fn.call()
	bar_wrap.resized.connect(sync_fn)
	return np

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
