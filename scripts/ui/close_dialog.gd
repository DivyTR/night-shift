extends ColorRect
## Modal "Close incident" dialog for the active incident: classification, response
## actions, closing comment, and a reminder of open work before the player commits.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")

signal confirmed(classification: String, comment: String, actions: Array)
signal contain_confirmed(actions: Array)  ## "Contain now": actions only, the incident stays open.

const DESCRIPTIONS := {
	"TruePositive": "The activity happened and it is malicious.",
	"BenignPositive": "The activity happened and matches the rule, but it is legitimate.",
	"FalsePositive": "The rule fired wrongly: the described activity did not happen.",
}

var session: CaseSession
var _group := ButtonGroup.new()
var _choices := {}
var _actions := {}
var _comment: TextEdit
var _summary: RichTextLabel
var _confirm: Button
var _title: Label
var _left: Control
var containing := false


func setup(s: CaseSession) -> void:
	session = s
	color = Color(0, 0, 0, 0.6)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var win := Style.surface(0, Style.BG_SURFACE)
	win.custom_minimum_size = Vector2(860, 0)
	center.add_child(win)
	var outer := Style.vbox(0)
	win.add_child(outer)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.box(Style.BG_SURFACE_2, Color.TRANSPARENT, 6, 10))
	_title = Style.label("", 15, Style.TEXT, true)
	bar.add_child(_title)
	outer.add_child(bar)

	var m := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 16)
	outer.add_child(m)
	var v := Style.vbox(12)
	m.add_child(v)
	var cols := Style.hbox(24)
	v.add_child(cols)

	var left := Style.vbox(8)
	_left = left
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	left.add_child(Style.heading("Classification"))
	for c: String in CaseSession.CLASSIFICATIONS:
		var cb := CheckBox.new()
		cb.text = CaseSession.CLASSIFICATION_LABELS[c]
		cb.button_group = _group
		cb.add_theme_font_override("font", Style.font("ui_bold"))
		cb.toggled.connect(func(_on: bool) -> void: _update_confirm())
		_choices[c] = cb
		left.add_child(cb)
		var indent := MarginContainer.new()
		indent.add_theme_constant_override("margin_left", 30)
		var d := Style.label(DESCRIPTIONS[c], 12, Style.MUTED)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		indent.add_child(d)
		left.add_child(indent)
	left.add_child(Style.heading("Closing comment (optional)"))
	_comment = TextEdit.new()
	_comment.custom_minimum_size = Vector2(0, 80)
	_comment.placeholder_text = "What happened, what you checked, what you did."
	_comment.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	left.add_child(_comment)

	var right := Style.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(Style.heading("Response actions"))
	var hint := Style.label("Tick everything you're doing now. Leave all unticked if no action is needed.", 12, Style.FAINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(hint)
	for a: Dictionary in CaseSession.RESPONSE_ACTIONS:
		var cb := CheckBox.new()
		cb.text = a.label
		_actions[a.id] = cb
		right.add_child(cb)

	_summary = Style.rich("", false)
	v.add_child(_summary)
	var buttons := Style.hbox(8)
	buttons.add_child(Style.spacer())
	var cancel := Style.button("Keep investigating")
	cancel.pressed.connect(func() -> void: visible = false)
	buttons.add_child(cancel)
	_confirm = Style.button("Close incident", true)
	_confirm.pressed.connect(_on_confirm)
	buttons.add_child(_confirm)
	v.add_child(buttons)


func open(contain := false) -> void:
	containing = contain
	_left.visible = not contain
	_title.text = ("Contain now: %s" if contain else "Close incident %s") % session.incident().alert.id
	_confirm.text = "Take these actions now" if contain else "Close incident"
	for c: String in _choices:
		_choices[c].button_pressed = false
	var taken := session.taken_actions()
	for a: String in _actions:
		_actions[a].button_pressed = taken.has(a)
		_actions[a].disabled = taken.has(a)  # Already done: it stays done.
		_actions[a].text = session.action_label(a)
	_comment.text = ""
	var tasks := session.task_status()
	var done := tasks.filter(func(t: Dictionary) -> bool: return t.done).size()
	var pins := session.pinned_evidence().size()
	var text := "[color=#%s]Evidence pinned: %d[/color]" % [Style.hex(Style.MUTED), pins]
	if session.mode == "guided":
		text = "[color=#%s]Evidence pinned: %d.   Tasks done: %d of %d.[/color]" % [Style.hex(Style.MUTED), pins, done, tasks.size()]
		if done < tasks.size():
			text += "\n[color=#%s]⚠ %d task%s without evidence. You can close anyway.[/color]" % [
				Style.hex(Style.AMBER), tasks.size() - done, "" if tasks.size() - done == 1 else "s"]
	if not session.is_assigned():
		text += "\n[color=#%s]Closing assigns the incident to you.[/color]" % Style.hex(Style.MUTED)
	if contain:
		text = "[color=#%s]Actions you take now count from this moment: an attacker's next steps can still be stopped. The incident stays open.[/color]" % Style.hex(Style.MUTED)
	_summary.text = text
	_update_confirm()
	visible = true


## For tests: tick these actions and take them now.
func contain_with(actions: Array) -> void:
	open(true)
	for a: String in _actions:
		if actions.has(a):
			_actions[a].button_pressed = true
	_on_confirm()


## For tests and keyboard-free flows: choose and confirm in one call.
func choose(classification: String, comment := "", actions: Array = []) -> void:
	containing = false  # Choosing a classification is always a close, never Contain now.
	_choices[classification].button_pressed = true
	for a: String in _actions:
		_actions[a].button_pressed = actions.has(a)
	_comment.text = comment
	_on_confirm()


func _update_confirm() -> void:
	_confirm.disabled = _selected() == "" and not containing


func _selected() -> String:
	for c: String in _choices:
		if _choices[c].button_pressed:
			return c
	return ""


func _on_confirm() -> void:
	var chosen: Array = []
	for a: String in _actions:
		if _actions[a].button_pressed:
			chosen.append(a)
	if containing:
		visible = false
		contain_confirmed.emit(chosen)
		return
	var c := _selected()
	if c == "":
		return
	visible = false
	confirmed.emit(c, _comment.text.strip_edges(), chosen)
