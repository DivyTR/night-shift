extends ColorRect
## The pause menu (Esc, or Pause on the taskbar): stops the shift clock, with Resume,
## Settings and a way to leave the night. Settings can also open on their own, from the rota.

const Style := preload("res://scripts/ui/style.gd")
const Settings := preload("res://scripts/case/settings.gd")

signal resumed
signal leave_requested

var _main_page: VBoxContainer
var _settings_page: VBoxContainer
var _leave: Button
var _settings_only := false
var _confirm_leave := false
var _sliders := {}
var _tips: CheckBox
var _fullscreen: CheckBox
var _effects: CheckBox
var _look: CheckBox
var _first: CheckBox
var _first_rows: Array[Control] = []


func setup() -> void:
	color = Color(0, 0, 0, 0.72)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	z_index = 20
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := Style.surface(28)
	card.custom_minimum_size = Vector2(440, 0)
	center.add_child(card)
	var stack := Style.vbox(0)
	card.add_child(stack)

	_main_page = Style.vbox(12)
	stack.add_child(_main_page)
	var title := Style.label("Paused", 26, Style.TEXT)
	title.add_theme_font_override("font", Style.font("ui_heavy"))
	_main_page.add_child(title)
	_main_page.add_child(Style.label("The shift clock is stopped.", 14, Style.MUTED))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	_main_page.add_child(gap)
	var resume := Style.button("Resume", true)
	resume.custom_minimum_size = Vector2(0, 40)
	resume.pressed.connect(close)
	_main_page.add_child(resume)
	var settings := Style.button("Settings")
	settings.custom_minimum_size = Vector2(0, 40)
	settings.pressed.connect(_show_settings)
	_main_page.add_child(settings)
	_leave = Style.button("")
	_leave.custom_minimum_size = Vector2(0, 40)
	_leave.pressed.connect(_on_leave)
	_main_page.add_child(_leave)
	var keys := Style.label("Esc opens and closes this menu.", 12, Style.FAINT)
	_main_page.add_child(keys)

	_settings_page = Style.vbox(10)
	_settings_page.visible = false
	stack.add_child(_settings_page)
	var st := Style.label("Settings", 26, Style.TEXT)
	st.add_theme_font_override("font", Style.font("ui_heavy"))
	_settings_page.add_child(st)
	_settings_page.add_child(Style.heading("Sound"))
	for entry: Array in [["master", "Volume"], ["sfx", "Effects"], ["ambience", "Ambience"]]:
		var key: String = entry[0]
		_slider_row(key, entry[1], 0.0, 1.0, 0.05, func(v: float) -> void: Settings.set_volume(key, v))
	_settings_page.add_child(Style.heading("Game"))
	_tips = CheckBox.new()
	_tips.text = "Show tips for new analysts"
	_tips.toggled.connect(func(on: bool) -> void:
		Settings.tips = on
		if on:
			Settings.seen_tips.clear())
	_settings_page.add_child(_tips)
	_fullscreen = CheckBox.new()
	_fullscreen.text = "Fullscreen"
	_fullscreen.toggled.connect(func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply())
	_settings_page.add_child(_fullscreen)
	_effects = CheckBox.new()
	_effects.text = "Tiredness effects on screen (heavy eyelids, shaky hands)"
	_effects.toggled.connect(func(on: bool) -> void: Settings.screen_effects = on)
	_settings_page.add_child(_effects)
	_look = CheckBox.new()
	_look.text = "Detailed graphics (off: a simpler pixel look, for slower computers). Changes from the next night."
	_look.toggled.connect(func(on: bool) -> void: Settings.look_3d = on)
	_settings_page.add_child(_look)
	_first = CheckBox.new()
	_first.text = "See the office through your own eyes (with detailed graphics)"
	_first.toggled.connect(func(on: bool) -> void:
		Settings.first_person = on
		_show_first_rows())
	_settings_page.add_child(_first)
	for entry: Array in [["look_speed", "Mouse speed", 0.2, 3.0, 0.1], ["fov", "Field of view", 45.0, 75.0, 1.0]]:
		var key: String = entry[0]
		_first_rows.append(_slider_row(key, entry[1], entry[2], entry[3], entry[4], func(v: float) -> void:
			if key == "fov":
				Settings.fov = v
			else:
				Settings.look_speed = v))
	var done := Style.button("Done", true)
	done.custom_minimum_size = Vector2(0, 40)
	done.pressed.connect(_settings_done)
	_settings_page.add_child(done)


func _slider_row(key: String, title: String, low: float, high: float, step: float, changed: Callable) -> Control:
	var row := Style.hbox(12)
	var l := Style.label(title, 14, Style.TEXT)
	l.custom_minimum_size = Vector2(90, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(changed)
	_sliders[key] = s
	row.add_child(s)
	_settings_page.add_child(row)
	return row


## The mouse and the field of view only matter in first person.
func _show_first_rows() -> void:
	for r in _first_rows:
		r.visible = Settings.first_person


## Opens the pause menu. can_leave: offer to leave the night (not before it's started).
func open(can_leave: bool) -> void:
	_settings_only = false
	_confirm_leave = false
	_leave.visible = can_leave
	_leave.text = "Leave the night"
	_main_page.visible = true
	_settings_page.visible = false
	visible = true


## Opens straight onto the settings (from the rota).
func open_settings() -> void:
	_settings_only = true
	_show_settings()
	visible = true


func close() -> void:
	if not visible:
		return
	Settings.save()
	visible = false
	resumed.emit()


func is_open() -> bool:
	return visible


## Esc: back out of settings first, then close.
func back() -> void:
	if _settings_page.visible and not _settings_only:
		_settings_done()
	else:
		close()


func _show_settings() -> void:
	for key: String in _sliders:
		_sliders[key].set_value_no_signal(Settings.look_speed if key == "look_speed" else (Settings.fov if key == "fov" else Settings.volume(key)))
	_tips.set_pressed_no_signal(Settings.tips)
	_fullscreen.set_pressed_no_signal(Settings.fullscreen)
	_effects.set_pressed_no_signal(Settings.screen_effects)
	_look.set_pressed_no_signal(Settings.look_3d)
	_first.set_pressed_no_signal(Settings.first_person)
	_show_first_rows()
	_main_page.visible = false
	_settings_page.visible = true


func _settings_done() -> void:
	Settings.save()
	if _settings_only:
		close()
	else:
		_settings_page.visible = false
		_main_page.visible = true


func _on_leave() -> void:
	if not _confirm_leave:
		_confirm_leave = true
		_leave.text = "Leave and restart the night? Click again"
		return
	visible = false
	leave_requested.emit()
