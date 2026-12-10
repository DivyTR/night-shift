extends ColorRect
## Modal "Close incident" dialog: classification, closing comment, and a reminder of
## open tasks before the player commits.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")

signal confirmed(classification: String, comment: String)

const DESCRIPTIONS := {
	"TruePositive": "The activity happened and it is malicious.",
	"BenignPositive": "The activity happened and matches the rule, but it is legitimate.",
	"FalsePositive": "The rule fired wrongly: the described activity did not happen.",
}

var session: CaseSession
var _group := ButtonGroup.new()
var _choices := {}
var _comment: TextEdit
var _summary: RichTextLabel
var _confirm: Button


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
	win.custom_minimum_size = Vector2(560, 0)
	center.add_child(win)
	var outer := Style.vbox(0)
	win.add_child(outer)

	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.box(Style.BG_SURFACE_2, Color.TRANSPARENT, 6, 10))
	bar.add_child(Style.label("Close incident %s" % session.data.alert.id, 15, Style.TEXT, true))
	outer.add_child(bar)

	var m := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 16)
	outer.add_child(m)
	var v := Style.vbox(10)
	m.add_child(v)

	v.add_child(Style.heading("Classification"))
	for c: String in CaseSession.CLASSIFICATIONS:
		var row := Style.vbox(0)
		var cb := CheckBox.new()
		cb.text = CaseSession.CLASSIFICATION_LABELS[c]
		cb.button_group = _group
		cb.add_theme_font_override("font", Style.font("ui_bold"))
		cb.toggled.connect(func(_on: bool) -> void: _update_confirm())
		_choices[c] = cb
		row.add_child(cb)
		var d := Style.label("      " + DESCRIPTIONS[c], 12, Style.MUTED)
		row.add_child(d)
		v.add_child(row)

	v.add_child(Style.heading("Closing comment (optional)"))
	_comment = TextEdit.new()
	_comment.custom_minimum_size = Vector2(0, 70)
	_comment.placeholder_text = "What happened, what you checked, what you recommend."
	_comment.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	v.add_child(_comment)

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


func open() -> void:
	for c: String in _choices:
		_choices[c].button_pressed = false
	_comment.text = ""
	var tasks := session.task_status()
	var done := tasks.filter(func(t: Dictionary) -> bool: return t.done).size()
	var pins := session.pinned_evidence().size()
	var text := "[color=#%s]Evidence pinned: %d[/color]" % [Style.hex(Style.MUTED), pins]
	if session.mode == "guided":
		text = "[color=#%s]Evidence pinned: %d   ·   Tasks done: %d of %d[/color]" % [Style.hex(Style.MUTED), pins, done, tasks.size()]
	if not session.is_assigned():
		text += "\n[color=#%s]Closing assigns the incident to you.[/color]" % Style.hex(Style.MUTED)
	if session.mode == "guided" and done < tasks.size():
		text += "\n[color=#%s]⚠ %d task%s still %s no evidence. You can close anyway.[/color]" % [
			Style.hex(Style.AMBER), tasks.size() - done, "" if tasks.size() - done == 1 else "s",
			"has" if tasks.size() - done == 1 else "have"]
	_summary.text = text
	_update_confirm()
	visible = true


## For tests and keyboard-free flows: choose and confirm in one call.
func choose(classification: String, comment := "") -> void:
	_choices[classification].button_pressed = true
	_comment.text = comment
	_on_confirm()


func _update_confirm() -> void:
	_confirm.disabled = _selected() == ""


func _selected() -> String:
	for c: String in _choices:
		if _choices[c].button_pressed:
			return c
	return ""


func _on_confirm() -> void:
	var c := _selected()
	if c == "":
		return
	visible = false
	confirmed.emit(c, _comment.text.strip_edges())
