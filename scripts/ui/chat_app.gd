extends HBoxContainer
## The Chat app: a conversation with the shift lead, with quick replies.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")
const ChatScript := preload("res://scripts/case/chat_script.gd")

var chat: ChatScript
var _thread: VBoxContainer
var _scroll: ScrollContainer
var _replies: HBoxContainer


func setup(c: ChatScript) -> void:
	chat = c
	add_theme_constant_override("separation", 0)
	add_child(_build_contacts())
	add_child(_build_thread())
	chat.changed.connect(_refresh)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			chat.mark_read())
	_refresh()


func _build_contacts() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.box(Color("10151c"), Color.TRANSPARENT, 0, 12))
	panel.custom_minimum_size = Vector2(220, 0)
	var v := Style.vbox(8)
	panel.add_child(v)
	v.add_child(Style.label("Chat", 18, Style.TEXT, true))
	v.add_child(Style.heading("People"))
	for person: Array in [["Morgan Reyes", "Shift lead, on call", Style.OK, true], ["Priya Shah", "Evening shift, offline", Style.FAINT, false]]:
		var b := Style.button("")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 46)
		b.disabled = not person[3]
		b.add_theme_stylebox_override("normal", Style.box(Style.BG_SELECT if person[3] else Color.TRANSPARENT, Color.TRANSPARENT, Style.RADIUS, 8))
		b.add_theme_stylebox_override("disabled", Style.box(Color.TRANSPARENT, Color.TRANSPARENT, 5, 8))
		var row := Style.vbox(0)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.position = Vector2(10, 5)
		row.add_child(Style.label("●  " + str(person[0]), 14, Style.TEXT if person[3] else Style.MUTED, true))
		row.add_child(Style.label("     " + str(person[1]), 11, person[2]))
		b.add_child(row)
		v.add_child(b)
	return panel


func _build_thread() -> Control:
	var v := Style.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", Style.box(Style.BG_SURFACE, Color.TRANSPARENT, 0, 12))
	var who := Style.hbox(10)
	who.add_child(Style.label("Morgan Reyes", 15, Style.TEXT, true))
	who.add_child(Style.label("SOC shift lead, on call from home", 12, Style.FAINT))
	head.add_child(who)
	v.add_child(head)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 16)
	_thread = Style.vbox(10)
	_thread.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(_thread)
	_scroll.add_child(m)
	v.add_child(_scroll)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.box(Style.BG_SURFACE, Color.TRANSPARENT, 0, 12))
	_replies = Style.hbox(8)
	bar.add_child(_replies)
	v.add_child(bar)
	return v


func _refresh() -> void:
	for c in _thread.get_children():
		c.queue_free()
	if chat.messages.is_empty():
		_thread.add_child(Style.label("No messages yet.", 13, Style.FAINT))
	for msg: Dictionary in chat.messages:
		var mine: bool = msg.from == "me"
		var row := Style.hbox(0)
		if mine:
			row.add_child(Style.spacer())
		var bubble := PanelContainer.new()
		bubble.add_theme_stylebox_override("panel", Style.box(Style.BG_SELECT if mine else Style.BG_SURFACE_2, Color.TRANSPARENT, 8, 10))
		var inner := Style.vbox(2)
		var text := Style.label(msg.text, 14, Style.TEXT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(minf(520.0, 9.0 * float(str(msg.text).length()) + 20.0), 0)
		inner.add_child(text)
		inner.add_child(Style.label(("You, " if mine else "Morgan, ") + CaseSession.format_clock(msg.time).left(5), 11, Style.FAINT))
		bubble.add_child(inner)
		row.add_child(bubble)
		if not mine:
			row.add_child(Style.spacer())
		_thread.add_child(row)
	for c in _replies.get_children():
		c.queue_free()
	if chat.replies.is_empty():
		_replies.add_child(Style.label("Morgan will message you when something happens.", 12, Style.FAINT))
	for i in chat.replies.size():
		var b := Style.button(chat.replies[i].label, i == 0)
		var n := i
		b.pressed.connect(func() -> void: chat.reply(n))
		_replies.add_child(b)
	if is_visible_in_tree():
		chat.mark_read()
	_scroll_to_end.call_deferred()


func _scroll_to_end() -> void:
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
