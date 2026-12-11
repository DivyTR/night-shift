extends Control
## A commendation seal for paper: a round stamp with a two-letter mark. Earned seals are
## inked; locked ones are a faint dashed outline, so you can see what there is to earn.

const Style := preload("res://scripts/ui/style.gd")

var mark := ""
var earned := false


func setup(p_mark: String, p_earned: bool, tip: String) -> void:
	mark = p_mark
	earned = p_earned
	tooltip_text = tip
	custom_minimum_size = Vector2(40, 40)
	mouse_filter = Control.MOUSE_FILTER_PASS
	queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 2.0
	if earned:
		var ink := Color(Style.STAMP_GREEN, 0.9)
		draw_arc(c, r, 0.0, TAU, 48, ink, 2.5, true)
		draw_arc(c, r - 4.0, 0.0, TAU, 48, ink, 1.0, true)
		_draw_mark(c, ink)
	else:
		var faint := Color(Style.PENCIL, 0.6)
		for i in 16:
			var a := TAU * i / 16.0
			draw_arc(c, r, a, a + TAU / 32.0, 4, faint, 1.5, true)
		_draw_mark(c, Color(Style.PENCIL, 0.45))


func _draw_mark(c: Vector2, col: Color) -> void:
	var f := Style.font("ui_heavy")
	var w := f.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(f, c + Vector2(-w / 2.0, 5.0), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
