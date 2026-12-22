extends "res://scripts/ui/title_screen.gd"
## The title screen in 3D: the same street with depth, traffic and a wet road. Clocking in
## stamps the card and flies the camera up to your window.

const Stage := preload("res://scripts/room3d/street_stage.gd")
const StageView := preload("res://scripts/room3d/stage_view.gd")

const PAGE := Vector2(1280, 720)
const CARD_SIZE := Vector2(372, 134)
const CARD_AT := Vector2(1036, 610)  ## The card's middle.
const TILT := -0.035
const FLY_AFTER := 0.45
const FLY_FOR := 2.0

var stage: Stage
var _view: StageView
var _raised := 0.0


func leave_time() -> float:
	return 2.55


func _setup_look() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	stage = Stage.new()
	add_child(stage)
	_view = StageView.new(stage)
	add_child(_view)


func _process(delta: float) -> void:
	super(delta)
	if not visible:
		return
	_view.fit(delta)
	_raised = move_toward(_raised, float(_hover and _stamped_at < 0.0), delta * 7.0)
	if _stamped_at >= 0.0:
		stage.fly = clampf((_time - _stamped_at - FLY_AFTER) / FLY_FOR, 0.0, 1.0)


func _page_scale() -> float:
	return minf(size.x / PAGE.x, size.y / PAGE.y)


## Things hang off the window's right edge, so a wider window shows more street.
func _place(p: Vector2) -> Vector2:
	var k := _page_scale()
	return Vector2(size.x - (PAGE.x - p.x) * k, size.y - (PAGE.y - p.y) * k)


func _over_card(p: Vector2) -> bool:
	var local := (p - _place(CARD_AT)).rotated(-TILT) / _page_scale()
	return Rect2(-CARD_SIZE / 2.0, CARD_SIZE).has_point(local)


func _draw() -> void:
	var k := _page_scale()
	var gone := clampf((_time - _stamped_at - 0.35) / 0.5, 0.0, 1.0) if _stamped_at >= 0.0 else 0.0
	_draw_title(k, 1.0 - gone)
	_draw_time_card(k, gone * gone)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var a := clampf(1.0 - _time / 0.9, 0.0, 1.0)
	if _stamped_at >= 0.0:
		a = maxf(a, clampf((_time - _stamped_at - 2.0) / 0.5, 0.0, 1.0))
	if a > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, a))


## Card with smooth edges, which plain tilted rectangles don't have.
func _sheet(color: Color, top: int, bottom := 3) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.corner_radius_top_left = top
	b.corner_radius_top_right = top
	b.corner_radius_bottom_left = bottom
	b.corner_radius_bottom_right = bottom
	return b


func _write(face: String, text: String, at: Vector2, px: int, color: Color, spacing := 0) -> float:
	var f := Style.font(face)
	if spacing != 0:
		var v := FontVariation.new()
		v.base_font = f
		v.spacing_glyph = spacing
		f = v
	draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


func _draw_title(k: float, a: float) -> void:
	if a <= 0.0:
		return
	draw_set_transform(Vector2(_place(Vector2(850, 0)).x, 0.0), 0.0, Vector2(k, k))
	var y := 0.0
	for word: String in ["NIGHT", "SHIFT"]:
		y += 96.0
		_write("ui_heavy", word, Vector2(5, y + 5 + 24), 118, Color(Style.SODIUM_DIM, a * 0.9))
		_write("ui_heavy", word, Vector2(0, y + 24), 118, Color(Style.PAPER, a))
	_write("ui_medium", "The logs never sleep.", Vector2(5, y + 64), 23, Color("aeb6cc", a))
	draw_set_transform(Vector2(_place(PAGE).x, size.y), 0.0, Vector2(k, k))
	var version := "v" + str(ProjectSettings.get_setting("application/config/version", ""))
	_write("ui", version, Vector2(-44, -10), 13, Color(Style.MUTED, a * 0.8))


func _draw_time_card(k: float, away: float) -> void:
	if away >= 1.0:
		return
	var punched := _stamped_at >= 0.0
	var down := 7.0 if punched and _time - _stamped_at < 0.1 else 0.0  # ka-chunk
	var at := _place(CARD_AT + Vector2(0, down - 6.0 * _raised + 260.0 * away))
	var s := CARD_SIZE
	var o := -s / 2.0
	draw_set_transform(at + Vector2(6, 9 + 5 * _raised) * k, TILT, Vector2(k, k))
	for i in 5:
		draw_rect(Rect2(o - Vector2.ONE * i * 1.5, s + Vector2.ONE * i * 3.0), Color(0, 0, 0, 0.13))
	draw_set_transform(at, TILT, Vector2(k, k))
	if status_line != "":
		var f := Style.font("ui_bold")
		var w := f.get_string_size(status_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 24
		draw_rect(Rect2(o + Vector2(0, -36), Vector2(w, 27)), Color(0.03, 0.04, 0.08, 0.82))
		_write("ui_bold", status_line, o + Vector2(12, -17), 16, Style.SODIUM)
	draw_style_box(_sheet(Style.PAPER, 3), Rect2(o, s))
	draw_style_box(_sheet(Style.INK, 3, 0), Rect2(o, Vector2(s.x, 30)))
	_write("ui_heavy", "HALDEN & ROWE", o + Vector2(14, 21), 15, Style.PAPER, 1)
	_write("ui_medium", "Time card", o + Vector2(s.x - 82, 21), 15, Color(Style.PAPER, 0.8))
	if _raised > 0.0:
		var edge := _sheet(Color.TRANSPARENT, 3)
		edge.set_border_width_all(3)
		edge.border_color = Color(Style.SODIUM, _raised)
		draw_style_box(edge, Rect2(o, s))
	_write("ui_heavy", "Clock in", o + Vector2(14, 82), 46, Style.INK)
	_write("ui_medium", "Press Enter or click the card", o + Vector2(16, 116), 15, Style.INK_SOFT)
	# The box the clock prints the time in.
	var slot := Rect2(o + Vector2(s.x - 134, 44), Vector2(118, 50))
	for p: Array in [[slot.position, Vector2(slot.end.x, slot.position.y)], [Vector2(slot.position.x, slot.end.y), slot.end],
			[slot.position, Vector2(slot.position.x, slot.end.y)], [Vector2(slot.end.x, slot.position.y), slot.end]]:
		draw_dashed_line(p[0], p[1], Style.PENCIL, 1.5, 5.0)
	_write("ui", "No. 0412", o + Vector2(s.x - 74, 116), 14, Style.INK_SOFT)
	if punched:
		draw_set_transform(at + (slot.get_center() * k).rotated(TILT), TILT - 0.07, Vector2(k, k))
		var f := Style.font("ui_heavy")
		var text := "IN " + stamp_time
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
		draw_string(f, Vector2(-w / 2.0, 10), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color(Style.STAMP_RED, 0.9))
