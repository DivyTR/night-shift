extends Control
## A rubber stamp on paper: a double border, heavy capitals, a slight tilt, and small gaps
## where the ink didn't take. Used on the rota and in Morgan's review.

const Style := preload("res://scripts/ui/style.gd")

var text := ""
var color := Color.RED
var font_size := 24
var angle := -0.12
var ink_seed := 1
var left := false  ## Sit at the left edge instead of the middle (in table cells).


func setup(p_text: String, p_color: Color, p_size := 24, p_angle := -0.12) -> void:
	text = p_text
	color = p_color
	font_size = p_size
	angle = p_angle
	ink_seed = p_text.hash()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = _box_size() + Vector2(10, 14)
	queue_redraw()


func _box_size() -> Vector2:
	var f := Style.font("ui_heavy")
	var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	return ts + Vector2(font_size * 0.9, font_size * 0.45)


func _draw() -> void:
	if text == "":
		return
	var f := Style.font("ui_heavy")
	var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var bs := _box_size()
	var c := Vector2(bs.x / 2.0 + 4.0, size.y / 2.0) if left else size / 2.0
	draw_set_transform(c, angle, Vector2.ONE)
	var r := Rect2(-bs / 2.0, bs)
	var ink := Color(color, 0.88)
	var line := maxf(2.0, font_size / 9.0)
	draw_rect(r, ink, false, line)
	draw_rect(r.grow(-line * 2.2), ink, false, maxf(1.0, line * 0.5))
	draw_string(f, Vector2(-ts.x / 2.0, -ts.y / 2.0 + f.get_ascent(font_size)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
	var rng := RandomNumberGenerator.new()
	rng.seed = ink_seed
	var paper := Color(Style.PAPER, 0.8)
	for i in int(bs.x * bs.y / 60.0):
		var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
		draw_rect(Rect2(p, Vector2(rng.randf_range(1.0, 3.0), 1.0)), paper)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
