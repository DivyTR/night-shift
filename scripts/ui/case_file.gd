extends ColorRect
## The case file, at the end of the last night: a few questions about how the week's attacks
## fit together. The case board is the evidence. Answers are marked, explained, and go into
## Morgan's final review.

const Style := preload("res://scripts/ui/style.gd")

signal finished(result: Dictionary)  ## {"right": int, "of": int}

const SHEET := Vector2(980, 620)

var _body: VBoxContainer
var _groups: Array = []  # per question: {"q": Dictionary, "boxes": [CheckBox]}
var _submit: Button
var _questions: Array = []
var _marked := false


func setup() -> void:
	color = Color(Style.NIGHT, 0.94)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	z_index = 12
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := Style.vbox(14)
	center.add_child(col)
	var sheet := Style.paper_sheet(28)
	sheet.custom_minimum_size = SHEET
	col.add_child(sheet)
	var v := Style.vbox(10)
	sheet.add_child(v)
	v.add_child(Style.letterhead("FORM SOC-30"))
	v.add_child(Style.rule(Style.INK, 2))
	v.add_child(Style.ink("Case file", 30, Style.INK, "ui_heavy"))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	Style.ink_scrollbar(scroll)
	_body = Style.vbox(12)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_body)
	v.add_child(scroll)
	var buttons := Style.hbox(8)
	buttons.add_child(Style.spacer())
	_submit = Style.paper_button("File it", true)
	_submit.pressed.connect(_on_submit)
	buttons.add_child(_submit)
	col.add_child(buttons)


## Shows the questions from the shift's "case_file": {"intro", "questions": [{"id", "q",
## "options": [String], "answer": index, "explain"}]}.
func open(case_file: Dictionary) -> void:
	_questions = case_file.get("questions", [])
	_marked = false
	_groups = []
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var intro := Style.ink(str(case_file.get("intro", "")), 14, Style.INK_SOFT, "ui_italic")
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(intro)
	for q: Dictionary in _questions:
		var block := Style.vbox(4)
		var title := Style.ink(str(q.q), 16, Style.INK, "ui_bold")
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		block.add_child(title)
		var group := ButtonGroup.new()
		var boxes: Array = []
		for opt: String in q.options:
			var cb := CheckBox.new()
			cb.text = opt
			cb.button_group = group
			cb.add_theme_color_override("font_color", Style.INK)
			cb.add_theme_color_override("font_hover_color", Style.INK)
			cb.add_theme_color_override("font_pressed_color", Style.INK)
			cb.toggled.connect(func(_on: bool) -> void: _update())
			boxes.append(cb)
			block.add_child(cb)
		_groups.append({"q": q, "boxes": boxes})
		_body.add_child(block)
	_submit.text = "File it"
	_update()
	visible = true


## For tests: answer with option indexes and file it.
func answer(choices: Array) -> void:
	for i in mini(choices.size(), _groups.size()):
		(_groups[i].boxes[int(choices[i])] as CheckBox).button_pressed = true
	_on_submit()


func _update() -> void:
	_submit.disabled = not _marked and _groups.any(func(g: Dictionary) -> bool:
		return not (g.boxes as Array).any(func(b: CheckBox) -> bool: return b.button_pressed))


func _on_submit() -> void:
	if _marked:
		visible = false
		finished.emit(_result())
		return
	_marked = true
	for g: Dictionary in _groups:
		var right := int(g.q.answer)
		for i in (g.boxes as Array).size():
			var cb: CheckBox = g.boxes[i]
			cb.disabled = true
			if i == right:
				cb.text = "✓  " + cb.text
				cb.add_theme_color_override("font_disabled_color", Style.STAMP_GREEN)
			elif cb.button_pressed:
				cb.text = "✗  " + cb.text
				cb.add_theme_color_override("font_disabled_color", Style.STAMP_RED)
			else:
				cb.add_theme_color_override("font_disabled_color", Style.PENCIL)
		var why := Style.ink(str(g.q.get("explain", "")), 13, Style.INK_SOFT, "ui_italic")
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var parent: Node = (g.boxes[0] as CheckBox).get_parent()
		parent.add_child(why)
	var r := _result()
	_submit.text = "%d of %d right. On to Morgan's review" % [r.right, r.of]
	_submit.disabled = false


func _result() -> Dictionary:
	var right := 0
	for g: Dictionary in _groups:
		if (g.boxes[int(g.q.answer)] as CheckBox).button_pressed:
			right += 1
	return {"right": right, "of": _groups.size()}
