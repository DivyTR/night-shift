extends HBoxContainer
## The Chat app. On the left, tonight's people: Morgan, the shift lead, on chat, and the
## phone book. On the right, the conversation with Morgan (quick replies, and a button to
## ask for a hint on the incident you're working on, at a price) or a phone call.

signal search_requested(query: String)

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")
const ChatScript := preload("res://scripts/case/chat_script.gd")
const Phone := preload("res://scripts/case/phone.gd")
const Audio := preload("res://scripts/audio/audio.gd")

var chat: ChatScript
var phone: Phone
var selected := ""  ## "" for Morgan's chat, otherwise the phone contact on screen.
var ring_seconds := 1.4  ## How long a call rings before it connects (0 in tests).
var hint_button: Button
var call_button: Button
var hang_up_button: Button
var _people: VBoxContainer
var _people_key := ""
var _chat_view: Control
var _chat_sub: Label
var _thread: VBoxContainer
var _scroll: ScrollContainer
var _replies: HBoxContainer
var _call_view: Control
var _call_name: Label
var _call_role: Label
var _call_thread: VBoxContainer
var _call_scroll: ScrollContainer
var _call_bar: HFlowContainer
var _call_end: HBoxContainer  # Right of the bar: Hang up.
var _ring_timer: Timer
var _ringing := ""  # The contact being rung, until the call connects.


func setup(c: ChatScript, p: Phone = null) -> void:
	chat = c
	phone = p
	add_theme_constant_override("separation", 0)
	add_child(_build_people())
	_chat_view = _build_chat()
	add_child(_chat_view)
	_call_view = _build_call()
	add_child(_call_view)
	_ring_timer = Timer.new()
	_ring_timer.one_shot = true
	_ring_timer.timeout.connect(_connect_call)
	add_child(_ring_timer)
	# Who picks up changes with the shift clock (someone gets in to work), so look now and then.
	var tick := Timer.new()
	tick.wait_time = 1.0
	tick.autostart = true
	tick.timeout.connect(func() -> void:
		if is_visible_in_tree() and _contacts_key() != _people_key:
			_refresh())
	add_child(tick)
	chat.changed.connect(_refresh)
	chat.session.active_changed.connect(_refresh)
	chat.session.incident_arrived.connect(func(_id: String) -> void: _refresh())
	if phone:
		phone.changed.connect(_refresh)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree() and selected == "":
			chat.mark_read())
	_refresh()


## Shows Morgan's chat ("") or a phone contact.
func select(id: String) -> void:
	selected = id
	_refresh()


func _refresh() -> void:
	if phone and selected != "" and phone.contact(selected).is_empty():
		selected = ""
	_fill_people()
	_chat_view.visible = selected == ""
	_call_view.visible = selected != ""
	if selected == "":
		_fill_chat()
	else:
		_fill_call()


# --- People ------------------------------------------------------------------------

func _build_people() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.box(Color("10151c"), Color.TRANSPARENT, 0, 12))
	panel.custom_minimum_size = Vector2(236, 0)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_people = Style.vbox(6)
	_people.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_people)
	panel.add_child(scroll)
	return panel


func _contacts_key() -> String:
	return str(phone.contacts()) + phone.on_call if phone else ""


func _fill_people() -> void:
	for c in _people.get_children():
		c.queue_free()
	_people.add_child(Style.label("Chat", 18, Style.TEXT, true))
	_people.add_child(Style.heading("Messages"))
	var on_call := chat.session.lead_on_call()
	_people.add_child(_person("Morgan Reyes", "Shift lead, on call" if on_call else str(chat.session.data.get("lead_status", "Off tonight")),
		Style.OK if on_call else Style.FAINT, selected == "",
		chat.unread if selected != "" else 0, func() -> void: select("")))
	_people_key = _contacts_key()
	if phone == null or phone.contacts().is_empty():
		return
	_people.add_child(Style.heading("Phone"))
	for c: Dictionary in phone.contacts():
		var id: String = c.id
		var status: String = "On the line" if phone.on_call == id else c.status
		_people.add_child(_person(c.name, status, Style.OK if c.answers else Style.FAINT, selected == id, 0,
			func() -> void: select(id)))


func _person(name: String, status: String, dot: Color, on: bool, unread: int, pressed: Callable) -> Button:
	var b := Style.button("")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_stylebox_override("normal", Style.box(Style.BG_SELECT if on else Color.TRANSPARENT, Color.TRANSPARENT, Style.RADIUS, 8))
	b.pressed.connect(pressed)
	var rows := Style.vbox(0)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.position = Vector2(10, 5)
	var top := Style.hbox(7)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mark := Style.label("●", 11, dot)
	mark.custom_minimum_size = Vector2(10, 0)
	top.add_child(mark)
	top.add_child(Style.label(name, 14, Style.TEXT, true))
	if unread > 0:
		top.add_child(Style.label("%d new" % unread, 11, Style.BLUE, true))
	rows.add_child(top)
	var sub := Style.hbox(7)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 0)
	sub.add_child(gap)
	sub.add_child(Style.label(status, 11, Style.MUTED))
	rows.add_child(sub)
	b.add_child(rows)
	return b


# --- Morgan's chat -----------------------------------------------------------------

func _build_chat() -> Control:
	var v := Style.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := _header("Morgan Reyes", "SOC shift lead, on call from home")
	_chat_sub = head.get_child(0).get_child(1)
	v.add_child(head)
	_scroll = _transcript_scroll()
	_thread = _scroll.get_child(0).get_child(0)
	v.add_child(_scroll)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.box(Style.BG_SURFACE, Color.TRANSPARENT, 0, 12))
	_replies = Style.hbox(8)
	bar.add_child(_replies)
	v.add_child(bar)
	return v


func _fill_chat() -> void:
	_chat_sub.text = "SOC shift lead, on call from home" if chat.session.lead_on_call() \
		else "SOC shift lead, %s" % str(chat.session.data.get("lead_status", "off tonight")).to_lower()
	for c in _thread.get_children():
		c.queue_free()
	if chat.messages.is_empty():
		_thread.add_child(Style.label("No messages yet.", 13, Style.FAINT))
	for msg: Dictionary in chat.messages:
		var mine: bool = msg.from == "me"
		var caption := ("You, " if mine else "Morgan, ") + CaseSession.format_clock(msg.time).left(5)
		_thread.add_child(_bubble(msg.text, mine, caption, str(msg.get("query", ""))))
	for c in _replies.get_children():
		c.queue_free()
	if chat.replies.is_empty():
		_replies.add_child(Style.label("Morgan will message you when something happens." if chat.session.lead_on_call()
			else "Morgan is offline tonight.", 12, Style.FAINT))
	for i in chat.replies.size():
		var b := Style.button(chat.replies[i].label, i == 0)
		var n := i
		b.pressed.connect(func() -> void: chat.reply(n))
		_replies.add_child(b)
	_add_hint_button()
	if is_visible_in_tree():
		chat.mark_read()
	_scroll_to_end.call_deferred(_scroll)


## Right of the quick replies: ask for a hint on the active incident, with its cost.
func _add_hint_button() -> void:
	hint_button = null
	var s := chat.session
	if not s.lead_on_call() or not s.is_arrived() or s.is_closed():
		return
	_replies.add_child(Style.spacer())
	var id: String = s.incident().id
	if not s.can_hint():
		_replies.add_child(Style.label("No more hints on %s." % id, 12, Style.FAINT))
		return
	var left := CaseSession.MAX_HINTS - s.hints_used()
	_replies.add_child(Style.label("−%d points, %d left" % [CaseSession.PENALTY_PER_HINT, left], 12, Style.FAINT))
	hint_button = Style.button("Ask for a hint on %s" % id)
	hint_button.pressed.connect(func() -> void: chat.ask_hint())
	_replies.add_child(hint_button)


# --- Phone calls -------------------------------------------------------------------

func _build_call() -> Control:
	var v := Style.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.visible = false
	var head := _header("", "")
	_call_name = head.get_child(0).get_child(0)
	_call_role = head.get_child(0).get_child(1)
	v.add_child(head)
	_call_scroll = _transcript_scroll()
	_call_thread = _call_scroll.get_child(0).get_child(0)
	v.add_child(_call_scroll)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.box(Style.BG_SURFACE, Color.TRANSPARENT, 0, 12))
	var row := Style.hbox(16)
	_call_bar = HFlowContainer.new()
	_call_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_call_bar.add_theme_constant_override("h_separation", 8)
	_call_bar.add_theme_constant_override("v_separation", 8)
	row.add_child(_call_bar)
	_call_end = Style.hbox(0)
	_call_end.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(_call_end)
	bar.add_child(row)
	v.add_child(bar)
	return v


func _fill_call() -> void:
	var c := phone.contact(selected)
	var first: String = str(c.name).get_slice(" ", 0)
	_call_name.text = c.name
	var status: String = "on the line" if phone.on_call == selected else str(c.status)
	_call_role.text = "%s, %s" % [c.role, status.left(1).to_lower() + status.substr(1)]  # "On call for IT" keeps IT.
	for n in _call_thread.get_children():
		n.queue_free()
	var lines := phone.transcript(selected)
	if lines.is_empty() and _ringing != selected:
		_call_thread.add_child(_note("You haven't called %s tonight." % first))
	for line: Dictionary in lines:
		if line.from == "note":
			_call_thread.add_child(_note(line.text))
		else:
			var mine: bool = line.from == "me"
			var caption := ("You, " if mine else first + ", ") + CaseSession.format_clock(line.time).left(5)
			_call_thread.add_child(_bubble(line.text, mine, caption))
	if _ringing == selected:
		_call_thread.add_child(_note("Calling %s…" % c.name))

	for n in _call_bar.get_children() + _call_end.get_children():
		n.queue_free()
	call_button = null
	hang_up_button = null
	if _ringing != "":
		_call_bar.add_child(_bar_label("Ringing…"))
	elif phone.on_call == selected:
		var topics := phone.topics()
		for i in topics.size():
			var b := Style.button(topics[i].label)
			var n := i
			b.pressed.connect(func() -> void: phone.ask(n))
			_call_bar.add_child(b)
		if topics.is_empty():
			_call_bar.add_child(_bar_label("Nothing else to ask %s for now." % first))
		hang_up_button = Style.button("Hang up")
		hang_up_button.pressed.connect(func() -> void:
			phone.hang_up()
			Audio.play("beep"))
		hang_up_button.add_theme_color_override("font_color", Style.RED)
		hang_up_button.add_theme_color_override("font_hover_color", Style.RED)
		_call_end.add_child(hang_up_button)
	else:
		var id := selected
		call_button = Style.button("Call %s" % first if lines.is_empty() else "Call again", true)
		call_button.pressed.connect(func() -> void: _start_call(id))
		_call_bar.add_child(call_button)
		var cost := "Takes a minute of shift time to get through, and a minute per question." if chat.session.timed \
			else "The clock is relaxed, so calls take no shift time."
		if phone.on_call != "":
			cost = "You'll hang up on %s." % phone.contact(phone.on_call).name
		_call_bar.add_child(_bar_label(cost))
	_scroll_to_end.call_deferred(_call_scroll)


func _start_call(id: String) -> void:
	if _ringing != "":
		return
	_ringing = id
	Audio.play("ring")
	if ring_seconds <= 0.0:
		_connect_call()
		return
	_refresh()
	_ring_timer.start(ring_seconds)


func _connect_call() -> void:
	var id := _ringing
	_ringing = ""
	var answered := phone.dial(id)
	Audio.play("pickup" if answered else "beep")
	_refresh()


# --- Shared pieces -----------------------------------------------------------------

func _header(title: String, sub: String) -> PanelContainer:
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", Style.box(Style.BG_SURFACE, Color.TRANSPARENT, 0, 12))
	var who := Style.hbox(10)
	who.add_child(Style.label(title, 15, Style.TEXT, true))
	who.add_child(Style.label(sub, 12, Style.FAINT))
	head.add_child(who)
	return head


## A scroll area holding a margin and a vbox of messages: scroll > margin > vbox.
func _transcript_scroll() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 16)
	var list := Style.vbox(10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(list)
	scroll.add_child(m)
	return scroll


## A message bubble: yours on the right, theirs on the left. A query gets a code box and
## a button that runs it in Logs.
func _bubble(text: String, mine: bool, caption: String, query := "") -> Control:
	var row := Style.hbox(0)
	if mine:
		row.add_child(Style.spacer())
	var bubble := PanelContainer.new()
	bubble.add_theme_stylebox_override("panel", Style.box(Style.BG_SELECT if mine else Style.BG_SURFACE_2, Color.TRANSPARENT, 8, 10))
	var inner := Style.vbox(2)
	var l := Style.label(text, 14, Style.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(minf(520.0, 9.0 * float(text.length()) + 20.0), 0)
	inner.add_child(l)
	if query != "":
		var code := Style.label(query, 13, Style.TEXT)
		code.add_theme_font_override("font", Style.font("mono"))
		code.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		code.custom_minimum_size = Vector2(520, 0)
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", Style.box(Style.BG_INPUT, Color.TRANSPARENT, 6, 8))
		box.add_child(code)
		inner.add_child(box)
		var run := Style.button("Search for it")
		run.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		run.pressed.connect(func() -> void: search_requested.emit(query))
		inner.add_child(run)
	inner.add_child(Style.label(caption, 11, Style.FAINT))
	bubble.add_child(inner)
	row.add_child(bubble)
	if not mine:
		row.add_child(Style.spacer())
	return row


func _note(text: String) -> Label:
	var l := Style.label(text, 12, Style.FAINT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _bar_label(text: String) -> Label:
	var l := Style.label(text, 12, Style.FAINT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(0, 34)
	return l


func _scroll_to_end(scroll: ScrollContainer) -> void:
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
