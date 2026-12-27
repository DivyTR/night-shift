extends PanelContainer
## A tip for new analysts, shown the first time you reach each part of the game. Each tip
## appears once (remembered in the settings) and can be turned off in Settings.

const Style := preload("res://scripts/ui/style.gd")
const Settings := preload("res://scripts/case/settings.gd")

var _text: Label
var _ok: Button
var current := ""


func setup() -> void:
	var sb := Style.box(Style.BG_SURFACE_2, Color.TRANSPARENT, Style.RADIUS, 14)
	sb.border_color = Style.BLUE
	sb.border_width_left = 3
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 12
	add_theme_stylebox_override("panel", sb)
	custom_minimum_size = Vector2(420, 0)
	visible = false
	z_index = 9
	var v := Style.vbox(8)
	add_child(v)
	var head := Style.hbox(8)
	head.add_child(Style.heading("Tip", Style.BLUE))
	head.add_child(Style.spacer())
	var off := Button.new()
	off.text = "Turn tips off"
	off.flat = true
	off.focus_mode = Control.FOCUS_NONE
	off.add_theme_font_size_override("font_size", 11)
	off.add_theme_color_override("font_color", Style.FAINT)
	off.pressed.connect(func() -> void:
		Settings.tips = false
		Settings.save()
		visible = false)
	head.add_child(off)
	v.add_child(head)
	_text = Style.label("", 14, Style.TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(390, 0)
	v.add_child(_text)
	var row := Style.hbox(8)
	row.add_child(Style.spacer())
	_ok = Style.button("Got it")
	_ok.pressed.connect(func() -> void: visible = false)
	row.add_child(_ok)
	v.add_child(row)


func _process(_delta: float) -> void:
	# While the mouse is turning your head, E or a click anywhere puts the tip away.
	if visible:
		_ok.text = "Got it (E)" if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else "Got it"


## Shows tip `id` unless it has been seen before or tips are off. Returns true if shown.
func show_tip(id: String, text: String) -> bool:
	if not Settings.tips or Settings.seen_tips.has(id):
		return false
	Settings.seen_tips.append(id)
	Settings.save()
	current = id
	_text.text = text
	visible = true
	reset_size()
	var host := get_parent() as Control
	if host:
		position = Vector2(24, host.size.y - size.y - 108)
	return true
