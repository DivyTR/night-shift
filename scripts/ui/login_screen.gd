extends Control
## Workstation sign-in screen shown at the start of a shift. On the first night you pick
## a username, difficulty and clock mode; they stay fixed for the rest of the week.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")
const Career := preload("res://scripts/case/career.gd")

signal started(mode: String, timed: bool, username: String)

const MODE_TEXT := {
	"guided": "Case-specific tasks that tick off as you find evidence. Good for a first shift.",
	"standard": "A generic triage playbook. You decide what to check; results are revealed at the end.",
	"expert": "No playbook. Just you, the incident and the logs.",
}

var _mode_group := ButtonGroup.new()
var _clock_group := ButtonGroup.new()
var _modes := {}
var _timed: CheckBox
var _relaxed: CheckBox
var _name: LineEdit
var _initials: Label
var _error: Label
var _start: Button
var _choices: Array[Control] = []  ## Difficulty and clock widgets, hidden once the week has started.
var _locked := false


const DAYS := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August",
	"September", "October", "November", "December"]


func setup(session: CaseSession, career: Career) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# The workstation's lock screen: it hides the desktop until you sign in.
	var bg := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Style.BG_DESKTOP_TOP)
	grad.set_color(1, Style.BG_DESKTOP_BOTTOM)
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0.3, 1)
	bg.texture = tex
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var frame := MarginContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		frame.add_theme_constant_override("margin_" + side, 90)
	for side: String in ["top", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 50)
	add_child(frame)
	var cols := Style.hbox(40)
	frame.add_child(cols)

	# Left: the time and date, as a lock screen shows them.
	var left := Style.vbox(4)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_END
	var clock := Style.label(CaseSession.format_clock(session.clock).left(5), 96, Style.TEXT)
	clock.add_theme_font_override("font", Style.font("ui_bold"))
	left.add_child(clock)
	left.add_child(Style.label(_long_date(str(session.data.shift_clock)), 22, Style.MUTED))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	left.add_child(gap)
	left.add_child(Style.label("Night %d of %d on the rota. Shift 02:30 to 08:30 UTC." % [
		int(session.data.get("night", 1)), career.nights.size()], 15, Style.MUTED))
	left.add_child(Style.label("Workstation HR-WS-0412, SOC floor 3", 12, Style.FAINT))
	cols.add_child(left)

	# Right: the sign-in card.
	var card := Style.surface(28)
	card.custom_minimum_size = Vector2(440, 0)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cols.add_child(card)
	var v := Style.vbox(8)
	card.add_child(v)

	var brand := Style.hbox(10)
	var mark := PanelContainer.new()
	mark.add_theme_stylebox_override("panel", Style.box(Style.TEXT, Color.TRANSPARENT, 2, 5))
	var mark_l := Style.label("H&R", 13, Style.ON_PRIMARY)
	mark_l.add_theme_font_override("font", Style.font("ui_heavy"))
	mark.add_child(mark_l)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brand.add_child(mark)
	var names := Style.vbox(0)
	var company := Style.label("Halden & Rowe", 16, Style.TEXT)
	company.add_theme_font_override("font", Style.font("ui_heavy"))
	names.add_child(company)
	names.add_child(Style.label("Security Operations Centre", 12, Style.MUTED))
	brand.add_child(names)
	brand.add_child(Style.spacer())
	var avatar := PanelContainer.new()
	avatar.custom_minimum_size = Vector2(44, 44)
	avatar.add_theme_stylebox_override("panel", Style.box(Style.BG_SELECT, Style.BORDER_STRONG, 22, 0))
	_initials = Style.label("?", 16, Style.TEXT, true)
	_initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_child(_initials)
	brand.add_child(avatar)
	v.add_child(brand)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 8)
	v.add_child(gap2)

	v.add_child(Style.heading("Username"))
	_name = LineEdit.new()
	_name.placeholder_text = "e.g. jane.doe"
	_name.max_length = 20
	_name.add_theme_font_size_override("font_size", 17)
	_name.add_theme_font_override("font", Style.font("mono"))
	_name.text_changed.connect(_on_name_changed)
	_name.keep_editing_on_text_submit = true  # After an error, keep typing without clicking again.
	_name.text_submitted.connect(func(_t: String) -> void: _on_start())
	v.add_child(_name)
	_error = Style.label("", 12, Style.RED)
	v.add_child(_error)

	var diff_heading := Style.heading("Difficulty")
	v.add_child(diff_heading)
	_choices.append(diff_heading)
	for m: String in CaseSession.MODES:
		var cb := CheckBox.new()
		cb.text = CaseSession.MODE_LABELS[m] + ("  (recommended)" if m == "standard" else "")
		cb.button_group = _mode_group
		cb.add_theme_font_override("font", Style.font("ui_bold"))
		_modes[m] = cb
		v.add_child(cb)
		_choices.append(cb)
		var indent := MarginContainer.new()
		indent.add_theme_constant_override("margin_left", 30)
		var d := Style.label(MODE_TEXT[m], 12, Style.MUTED)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		indent.add_child(d)
		v.add_child(indent)
		_choices.append(indent)
	_modes["standard"].button_pressed = true

	var clock_heading := Style.heading("Shift clock")
	v.add_child(clock_heading)
	_choices.append(clock_heading)
	_timed = CheckBox.new()
	_timed.text = "Running: SLA targets apply (time runs %d× faster than real time)" % int(CaseSession.TIME_SCALE)
	_timed.button_group = _clock_group
	_timed.button_pressed = true
	v.add_child(_timed)
	_relaxed = CheckBox.new()
	_relaxed.text = "Relaxed: clock paused, no SLA"
	_relaxed.button_group = _clock_group
	v.add_child(_relaxed)
	_choices.append_array([_timed, _relaxed])

	_start = Style.button("Sign in and start", true)
	_start.custom_minimum_size = Vector2(0, 40)
	_start.pressed.connect(_on_start)
	v.add_child(_start)
	_name.text = career.username
	_on_name_changed(_name.text)
	if career.has_week():
		_lock(career)


## Later nights of a week: same analyst, same difficulty and clock, so the choices are
## replaced by a summary. Enter starts the shift.
func _lock(career: Career) -> void:
	_locked = true
	_name.editable = false
	_name.focus_mode = Control.FOCUS_NONE
	for m: String in _modes:
		_modes[m].button_pressed = m == career.mode
	_timed.button_pressed = career.timed
	_relaxed.button_pressed = not career.timed
	for c: Control in _choices:
		c.visible = false
	var parent := _start.get_parent()
	var summary := Style.label("%s difficulty, %s clock" % [CaseSession.MODE_LABELS.get(career.mode, career.mode),
		"running" if career.timed else "relaxed"], 14, Style.TEXT, true)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(summary)
	parent.move_child(summary, _start.get_index())
	var note := Style.label("Fixed for the week. Start a new week from the rota to change them.", 12, Style.FAINT)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(note)
	parent.move_child(note, _start.get_index())
	_start.text = "Sign in for night %d" % (career.current + 1)


func _unhandled_key_input(event: InputEvent) -> void:
	if _locked and visible and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_on_start()
		get_viewport().set_input_as_handled()


static func _long_date(iso: String) -> String:
	var d := Time.get_datetime_dict_from_datetime_string(iso, true)
	return "%s %d %s" % [DAYS[int(d.weekday)], int(d.day), MONTHS[int(d.month) - 1]]


## Focuses the username box (when the laptop opens).
func focus_name() -> void:
	if not _locked:
		_name.grab_focus()


func _on_name_changed(text: String) -> void:
	var clean := CaseSession.clean_username(text)
	_initials.text = CaseSession.initials_of(clean) if clean != "" else "?"
	_error.text = ""


func _on_start() -> void:
	var username := CaseSession.clean_username(_name.text)
	if username == "":
		_error.text = "Enter a username (at least 2 letters or digits)."
		_name.grab_focus()
		return
	var mode := "standard"
	for m: String in _modes:
		if _modes[m].button_pressed:
			mode = m
	visible = false
	started.emit(mode, _timed.button_pressed, username)


## For tests: start without clicking.
func start_with(mode: String, timed: bool, username := "test.analyst") -> void:
	_name.text = username
	_modes[mode].button_pressed = true
	_timed.button_pressed = timed
	_relaxed.button_pressed = not timed
	_on_start()
