extends Control
## Workstation sign-in screen shown at the start of a shift: pick difficulty and clock mode.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")

signal started(mode: String, timed: bool)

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


func setup(session: CaseSession) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.05, 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := Style.surface(26)
	card.custom_minimum_size = Vector2(520, 0)
	center.add_child(card)
	var v := Style.vbox(10)
	card.add_child(v)

	var brand := Style.label("HALDEN & ROWE", 13, Style.ACCENT, true)
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(brand)
	var sub := Style.label("Security Operations Centre", 12, Style.MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)

	var avatar_row := CenterContainer.new()
	var avatar := PanelContainer.new()
	avatar.custom_minimum_size = Vector2(64, 64)
	avatar.add_theme_stylebox_override("panel", Style.box(Style.ACCENT_DIM, Style.ACCENT, 32, 0))
	var initials := Style.label("JD", 22, Color.WHITE, true)
	initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_child(initials)
	avatar_row.add_child(avatar)
	v.add_child(avatar_row)

	var who := Style.label("%s  ·  Tier 1 analyst" % session.data.get("analyst", "analyst"), 16, Style.TEXT, true)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(who)
	var shift := Style.label("Night shift  ·  Thu 10 Dec  ·  02:30–08:30 UTC", 12, Style.MUTED)
	shift.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(shift)
	v.add_child(HSeparator.new())

	v.add_child(Style.heading("Difficulty"))
	for m: String in CaseSession.MODES:
		var cb := CheckBox.new()
		cb.text = CaseSession.MODE_LABELS[m] + ("   (recommended)" if m == "standard" else "")
		cb.button_group = _mode_group
		cb.add_theme_font_override("font", Style.font("ui_bold"))
		_modes[m] = cb
		v.add_child(cb)
		var indent := MarginContainer.new()
		indent.add_theme_constant_override("margin_left", 30)
		var d := Style.label(MODE_TEXT[m], 12, Style.MUTED)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		indent.add_child(d)
		v.add_child(indent)
	_modes["standard"].button_pressed = true

	v.add_child(Style.heading("Shift clock"))
	_timed = CheckBox.new()
	_timed.text = "Running: SLA targets apply (time runs %d× faster than real time)" % int(CaseSession.TIME_SCALE)
	_timed.button_group = _clock_group
	_timed.button_pressed = true
	v.add_child(_timed)
	_relaxed = CheckBox.new()
	_relaxed.text = "Relaxed: clock paused, no SLA"
	_relaxed.button_group = _clock_group
	v.add_child(_relaxed)

	var start := Style.button("Start shift  →", true)
	start.custom_minimum_size = Vector2(0, 40)
	start.pressed.connect(_on_start)
	v.add_child(start)


func _on_start() -> void:
	var mode := "standard"
	for m: String in _modes:
		if _modes[m].button_pressed:
			mode = m
	visible = false
	started.emit(mode, _timed.button_pressed)


## For tests: start without clicking.
func start_with(mode: String, timed: bool) -> void:
	_modes[mode].button_pressed = true
	_timed.button_pressed = timed
	_relaxed.button_pressed = not timed
	_on_start()
