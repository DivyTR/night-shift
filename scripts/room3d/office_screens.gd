extends SubViewport
## The displays in the 3D office, drawn on one texture: the wallboard, the wall clock, Dev's
## monitor and your laptop. The stage maps a region of it onto each screen. It redraws only
## when asked (UPDATE_ONCE), a few times a second.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")

const SIZE := Vector2i(1024, 1024)
## Where each display sits on the texture.
const REGIONS := {
	"wallboard": Rect2(0, 0, 1000, 528),
	"clock": Rect2(0, 536, 500, 172),
	"dev": Rect2(0, 716, 480, 268),
	"laptop": Rect2(500, 600, 512, 316),
}

var clock := 9060.0
var open_incidents := 1
var worst := "Medium"
var signed_in := false
var night_label := ""
var time := 0.0
var _canvas: Control


func _init() -> void:
	size = SIZE
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.size = SIZE
	_canvas.draw.connect(_paint)
	add_child(_canvas)


## Draws the displays again on the next frame.
func refresh() -> void:
	_canvas.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE


## A display's place on the texture, 0-1, for the screen shader.
static func region(id: String) -> Vector4:
	var r: Rect2 = REGIONS[id]
	return Vector4(r.position.x / SIZE.x, r.position.y / SIZE.y, r.size.x / SIZE.x, r.size.y / SIZE.y)


func _text(font: String, pos: Vector2, s: String, px: int, col: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_canvas.draw_string(Style.font(font), pos, s, align, width, px, col)


func _paint() -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, SIZE), Color.BLACK)
	_paint_wallboard(REGIONS.wallboard)
	_paint_clock(REGIONS.clock)
	_paint_dev(REGIONS.dev)
	_paint_laptop(REGIONS.laptop)


## The SOC's wallboard: how many incidents are open, the worst of them, and a quiet graph.
func _paint_wallboard(r: Rect2) -> void:
	var c := _canvas
	var o := r.position
	var clear := open_incidents <= 0
	var sev: Color = Style.ACCENT if clear else Style.SEVERITY_COLORS.get(worst, Style.ACCENT)
	c.draw_rect(r, Color("0c1420"))
	c.draw_rect(Rect2(o, Vector2(r.size.x, 58)), Color("132031"))
	_text("ui_heavy", o + Vector2(28, 40), "Halden & Rowe SOC", 28, Color("c9d6e6"))
	_text("ui", o + Vector2(600, 39), night_label, 22, Color("7f93ab"), 372, HORIZONTAL_ALIGNMENT_RIGHT)
	c.draw_rect(Rect2(o + Vector2(28, 84), Vector2(330, 416)), Color("111b29"))
	c.draw_rect(Rect2(o + Vector2(28, 84), Vector2(8, 416)), sev)
	_text("ui_bold", o + Vector2(60, 130), "OPEN INCIDENTS", 24, Color("8fa3ba"))
	_text("mono_bold", o + Vector2(52, 370), str(maxi(open_incidents, 0)), 250, sev)
	_text("ui_heavy", o + Vector2(60, 464), "ALL CLEAR" if clear else worst.to_upper(), 46, sev)
	# Events per minute: a made-up but steady heartbeat of the night's traffic.
	var g := Rect2(o + Vector2(384, 84), Vector2(588, 250))
	c.draw_rect(g, Color("111b29"))
	_text("ui_bold", g.position + Vector2(22, 38), "EVENTS PER MINUTE", 22, Color("8fa3ba"))
	var pts := PackedVector2Array()
	var step := floorf(clock / 60.0)
	for i in 50:
		var k := step - 49.0 + i
		var v := 0.42 + 0.2 * sin(k * 0.31) + 0.13 * sin(k * 0.83 + 1.0) + 0.1 * sin(k * 2.1)
		pts.append(g.position + Vector2(20 + i * (g.size.x - 40) / 49.0, g.size.y - 24 - v * 160.0))
	for i in 4:
		c.draw_line(g.position + Vector2(20, 66 + i * 52), g.position + Vector2(g.size.x - 20, 66 + i * 52), Color("1c2a3c"), 2.0)
	var fill := pts.duplicate()
	fill.append(Vector2(pts[-1].x, g.end.y - 20))
	fill.append(Vector2(pts[0].x, g.end.y - 20))
	c.draw_colored_polygon(fill, Color(0.22, 0.62, 0.62, 0.22))
	c.draw_polyline(pts, Color("5cc9c0"), 4.0, true)
	c.draw_circle(pts[-1], 7.0, Color("d6fffb"))
	# Sources, all green for once.
	for i in 6:
		var cell := Rect2(o + Vector2(384 + (i % 3) * 200, 352 + (i / 3) * 78), Vector2(188, 66))
		c.draw_rect(cell, Color("111b29"))
		c.draw_circle(cell.position + Vector2(26, 33), 8.0, Color("3fb68b"))
		_text("ui_medium", cell.position + Vector2(48, 41), ["Sign-ins", "Email", "Mailboxes", "Endpoints", "VPN", "Doors"][i], 23, Color("b6c4d6"))


func _paint_clock(r: Rect2) -> void:
	_canvas.draw_rect(r, Color("0a0806"))
	var s := CaseSession.format_clock(clock).left(5)
	var f := Style.font("mono_bold")
	var w := f.get_string_size("88:88", HORIZONTAL_ALIGNMENT_LEFT, -1, 168).x
	var p := r.position + Vector2((r.size.x - w) / 2.0, 146)
	_text("mono_bold", p, "88:88", 168, Color(1.0, 0.6, 0.15, 0.06))
	_text("mono_bold", p, s, 168, Color("ffb648"))


## Dev's screen: the warehouse portal, scrolling with tonight's pallets.
func _paint_dev(r: Rect2) -> void:
	var c := _canvas
	c.draw_rect(r, Color("0f2733"))
	c.draw_rect(Rect2(r.position, Vector2(r.size.x, 30)), Color("1c4657"))
	_text("ui_bold", r.position + Vector2(12, 21), "Warehouse Portal", 16, Color("cfeaf2"))
	var off := int(time * 1.3)
	for i in 9:
		var k := i + off
		var y := r.position.y + 44 + i * 24
		c.draw_rect(Rect2(r.position.x + 12, y, r.size.x - 24, 18), Color("14323f") if k % 2 == 0 else Color("173a49"))
		c.draw_rect(Rect2(r.position.x + 18, y + 5, 60 + (k * 37) % 50, 8), Color("7fb7c9"))
		c.draw_rect(Rect2(r.position.x + 160, y + 5, 90 + (k * 53) % 80, 8), Color("4f8ea3"))
		c.draw_rect(Rect2(r.position.x + 380, y + 4, 60, 10), Color("3fb68b") if (k * 7) % 5 != 0 else Color("e0a43a"))


## Your laptop, before the camera reaches it: locked, or the desktop you left.
func _paint_laptop(r: Rect2) -> void:
	var c := _canvas
	c.draw_rect(r, Color("10182a"))
	c.draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.5), Vector2(r.size.x, r.size.y * 0.5)), Color("0d1322"))
	if signed_in:
		c.draw_rect(Rect2(r.position + Vector2(14, 12), r.size - Vector2(28, 44)), Color("1a2233"))
		c.draw_rect(Rect2(r.position + Vector2(14, 12), Vector2(r.size.x - 28, 18)), Color("26314a"))
		c.draw_rect(Rect2(r.position + Vector2(14, 30), Vector2(80, r.size.y - 62)), Color("131a28"))
		for i in 8:
			c.draw_rect(Rect2(r.position + Vector2(108, 46 + i * 26), Vector2(380, 16)), Color("232d42") if i % 2 == 0 else Color("1e2739"))
			c.draw_rect(Rect2(r.position + Vector2(114, 50 + i * 26), Vector2(120 + (i * 61) % 140, 8)), Color("8fa0bd"))
			c.draw_rect(Rect2(r.position + Vector2(400, 50 + i * 26), Vector2(56, 8)), [Color("e5534b"), Color("e0843a"), Color("5b8dd6")][(i * 5) % 3])
		c.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 22), Vector2(r.size.x, 22)), Color("0a0e18"))
	else:
		_text("ui_bold", r.position + Vector2(36, 232), CaseSession.format_clock(clock).left(5), 72, Color("dfe5ef"))
		c.draw_rect(Rect2(r.position + Vector2(286, 40), Vector2(190, 236)), Color("1c2434"))
		c.draw_rect(Rect2(r.position + Vector2(304, 62), Vector2(36, 18)), Color("dfe5ef"))
		for i in 4:
			c.draw_rect(Rect2(r.position + Vector2(304, 100 + i * 32), Vector2(154, 16)), Color("2a3448"))
		c.draw_rect(Rect2(r.position + Vector2(304, 238), Vector2(154, 22)), Color("dfe5ef"))
