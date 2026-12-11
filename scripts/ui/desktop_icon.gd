extends Control
## An app icon on the workstation desktop: a drawn tile, a label and an unread badge.
## Click selects it, double-click opens the app.

const Style := preload("res://scripts/ui/style.gd")

signal opened
signal selected

var kind := "siem"  ## siem | mail | chat
var title := ""
var badge := 0
var is_selected := false
var _hover := false


func setup(p_kind: String, p_title: String) -> void:
	kind = p_kind
	title = p_title
	custom_minimum_size = Vector2(104, 96)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Double-click to open %s" % p_title
	mouse_entered.connect(func() -> void:
		_hover = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_hover = false
		queue_redraw())


func set_badge(n: int) -> void:
	badge = n
	queue_redraw()


func set_selected(on: bool) -> void:
	is_selected = on
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		set_selected(true)
		selected.emit()
		if event.double_click:
			opened.emit()
		accept_event()


func _draw() -> void:
	if is_selected or _hover:
		var hl := StyleBoxFlat.new()
		hl.bg_color = Color(1, 1, 1, 0.12 if is_selected else 0.06)
		hl.set_corner_radius_all(6)
		if is_selected:
			hl.border_color = Color(1, 1, 1, 0.25)
			hl.set_border_width_all(1)
		hl.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
	var tile := Rect2(Vector2((size.x - 52) / 2.0, 8), Vector2(52, 52))
	draw_app_glyph(self, kind, tile)
	var f := Style.font("ui_medium")
	var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var p := Vector2((size.x - tw) / 2.0, tile.end.y + 20)
	draw_string(f, p + Vector2(0, 1), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0, 0, 0, 0.8))
	draw_string(f, p, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Style.TEXT)
	if badge > 0:
		var c := tile.position + Vector2(tile.size.x - 2, 2)
		draw_circle(c, 10.0, Style.RED)
		var bf := Style.font("ui_bold")
		var s := str(badge)
		var bw := bf.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(bf, c + Vector2(-bw / 2.0, 4.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


## Draws an app's icon tile into `r` on any canvas item (desktop icons, window title bars).
static func draw_app_glyph(ci: CanvasItem, app: String, r: Rect2) -> void:
	var s := r.size.x
	var tile := StyleBoxFlat.new()
	tile.set_corner_radius_all(int(s * 0.22))
	var c := r.get_center()
	match app:
		"siem":
			# Nightjar: a crescent moon with the bird's eye catching the light.
			tile.bg_color = Color("161a25")
			tile.border_color = Color("39415a")
			tile.set_border_width_all(maxi(1, int(s / 40.0)))
			tile.draw(ci.get_canvas_item(), r)
			ci.draw_circle(c, s * 0.30, Style.TEXT)
			ci.draw_circle(c + Vector2(s * 0.13, -s * 0.10), s * 0.26, tile.bg_color)
			ci.draw_circle(c + Vector2(-s * 0.08, s * 0.08), s * 0.05, tile.bg_color)
		"mail":
			tile.bg_color = Color("35588f")
			tile.draw(ci.get_canvas_item(), r)
			var env := Rect2(r.position + Vector2(s * 0.2, s * 0.3), Vector2(s * 0.6, s * 0.42))
			ci.draw_rect(env, Color("eef1f6"))
			var w := maxf(1.5, s / 22.0)
			ci.draw_polyline(PackedVector2Array([env.position, Vector2(c.x, env.position.y + env.size.y * 0.55),
				Vector2(env.end.x, env.position.y)]), tile.bg_color, w)
		"chat":
			tile.bg_color = Color("2c7356")
			tile.draw(ci.get_canvas_item(), r)
			var bubble := StyleBoxFlat.new()
			bubble.bg_color = Color("eef1f6")
			bubble.set_corner_radius_all(int(s * 0.12))
			var br := Rect2(r.position + Vector2(s * 0.18, s * 0.24), Vector2(s * 0.64, s * 0.4))
			bubble.draw(ci.get_canvas_item(), br)
			ci.draw_colored_polygon(PackedVector2Array([br.position + Vector2(s * 0.14, br.size.y - 1),
				br.position + Vector2(s * 0.12, br.size.y + s * 0.14), br.position + Vector2(s * 0.3, br.size.y - 1)]),
				Color("eef1f6"))
			for i in 3:
				ci.draw_circle(br.get_center() + Vector2((i - 1) * s * 0.14, 0), s * 0.045, tile.bg_color)
