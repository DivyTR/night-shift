extends ColorRect
## The case board: the corkboard by Morgan's door, where the week's clues go up as you find
## them (a task backed by evidence, or something you learned on the phone). Clues you haven't
## found show as blank cards, so you can see there's more to the story.

const Style := preload("res://scripts/ui/style.gd")

signal closed

const SHEET := Vector2(1040, 600)
const CORK := Color("9a6b43")

var _grid: GridContainer
var _count: Label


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
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", Style.box(CORK, Color("5a3a22"), 4, 22, 8))
	board.custom_minimum_size = SHEET
	col.add_child(board)
	var v := Style.vbox(12)
	board.add_child(v)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", Style.box(Style.PAPER, Color.TRANSPARENT, 2, 12))
	head.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var hv := Style.vbox(2)
	hv.add_child(Style.ink("Who's been knocking?", 24, Style.INK, "ui_heavy"))
	_count = Style.ink("", 13, Style.INK_SOFT)
	hv.add_child(_count)
	head.add_child(hv)
	v.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	Style.ink_scrollbar(scroll)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(_grid)
	v.add_child(scroll)
	var buttons := Style.hbox(8)
	buttons.add_child(Style.spacer())
	var close := Style.paper_button("Back", true)
	close.pressed.connect(close_board)
	buttons.add_child(close)
	col.add_child(buttons)


## Shows the board with clues from Career.clue_list().
func open(clues: Array) -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var found := clues.filter(func(c: Dictionary) -> bool: return c.earned)
	_count.text = "%d of %d clues pinned up. The rest are still out there." % [found.size(), clues.size()] \
		if found.size() < clues.size() else "Every clue is on the board. Time to put a name to it."
	for c: Dictionary in clues:
		_grid.add_child(_card(c))
	visible = true


func close_board() -> void:
	visible = false
	closed.emit()


func _card(c: Dictionary) -> Control:
	var card := PanelContainer.new()
	var earned: bool = c.earned
	card.add_theme_stylebox_override("panel", Style.box(Style.PAPER if earned else Style.PAPER_2.darkened(0.25),
		Color.TRANSPARENT, 2, 10))
	card.custom_minimum_size = Vector2(236, 120)
	var v := Style.vbox(4)
	card.add_child(v)
	var pin := Style.ink("●", 14, Style.STAMP_RED)
	pin.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(pin)
	if not earned:
		v.add_child(Style.ink("?", 26, Style.PENCIL, "ui_heavy"))
		v.add_child(Style.ink("Night %d" % int(c.night), 11, Style.PENCIL))
		return card
	v.add_child(Style.ink(str(c.title), 15, Style.INK, "ui_bold"))
	var t := Style.ink(str(c.text), 12, Style.INK_SOFT)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(212, 0)
	v.add_child(t)
	v.add_child(Style.ink("Found on night %d" % int(c.found_on), 11, Style.PENCIL))
	return card


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close_board()
		get_viewport().set_input_as_handled()
