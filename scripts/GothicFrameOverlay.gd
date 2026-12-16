extends Control
class_name GothicFrameOverlay

## Lightweight vector-sharp Gothic forged-iron & tarnished-gold filigree frame overlay.
## Mounts as a PRESET_FULL_RECT mouse-ignored child on HUD panels & modals (0 extra textures, 100% crisp!).

var frame_gold: Color = Color("#c89b44")
var frame_dark: Color = Color("#4d381c")
var show_crest: bool = true
var corner_len: float = 11.0
var inset_px: float = 2.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)

func setup_filigree(gold_col: Color = Color("#c89b44"), crest: bool = true, c_len: float = 13.0) -> void:
	frame_gold = gold_col
	frame_dark = gold_col.darkened(0.56)
	show_crest = crest
	corner_len = c_len
	queue_redraw()

func _draw() -> void:
	var sz: Vector2 = size
	if sz.x < 24.0 or sz.y < 18.0:
		return
	var ins: float = inset_px
	var r := Rect2(ins, ins, sz.x - ins * 2.0, sz.y - ins * 2.0)

	# 1. Subtle recessed top highlight & inner tarnished-bronze hairline bevel
	draw_line(Vector2(r.position.x + corner_len, r.position.y), Vector2(r.end.x - corner_len, r.position.y), Color(frame_gold.r, frame_gold.g, frame_gold.b, 0.34), 1.0)
	draw_line(Vector2(r.position.x + corner_len, r.end.y), Vector2(r.end.x - corner_len, r.end.y), Color(frame_dark.r, frame_dark.g, frame_dark.b, 0.42), 1.0)
	draw_line(Vector2(r.position.x, r.position.y + corner_len), Vector2(r.position.x, r.end.y - corner_len), Color(frame_gold.r, frame_gold.g, frame_gold.b, 0.22), 1.0)
	draw_line(Vector2(r.end.x, r.position.y + corner_len), Vector2(r.end.x, r.end.y - corner_len), Color(frame_dark.r, frame_dark.g, frame_dark.b, 0.32), 1.0)

	# 2. Forged tarnished-gold L-corner brackets + mitered diamond rivets!
	var cl: float = minf(corner_len, minf(sz.x, sz.y) * 0.28)
	var hi_c := frame_gold.lightened(0.24)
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

	# 3. Optional centered Gothic top & bottom heraldic diamond filigree crest!
	if show_crest and sz.x >= 120.0:
		var cx: float = sz.x * 0.5
		var ty: float = r.position.y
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
