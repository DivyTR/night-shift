extends Control
## The SIEM's Incidents page: the queue, and the incident view with alert details,
## entities, comments, investigation tasks and pinned evidence.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")

signal investigate_requested(query: String)
signal close_requested

var session: CaseSession
var opened := false

var _queue_view: Control
var _detail_view: Control
var _queue: Tree
var _preview: VBoxContainer
var _status_slot: HBoxContainer
var _tasks_heading: Label
var _tasks_box: VBoxContainer
var _evidence_heading: Label
var _evidence_box: VBoxContainer


func setup(s: CaseSession) -> void:
	session = s
	_queue_view = _build_queue_view()
	add_child(_queue_view)
	_detail_view = _build_detail_view()
	add_child(_detail_view)
	_detail_view.visible = false
	session.pins_changed.connect(refresh)
	refresh()


func show_queue() -> void:
	_queue_view.visible = true
	_detail_view.visible = false
	_fill_queue()


func open_incident() -> void:
	opened = true
	_queue_view.visible = false
	_detail_view.visible = true
	_refresh_status()
	refresh()


func is_detail_visible() -> bool:
	return _detail_view.visible


func refresh() -> void:
	if _tasks_box == null:
		return
	_fill_tasks()
	_fill_evidence()


# --- Queue -------------------------------------------------------------------------

func _build_queue_view() -> Control:
	var root := Style.vbox(12)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var head := Style.hbox(10)
	var titles := Style.vbox(2)
	titles.add_child(Style.label("Incidents", 22, Style.TEXT, true))
	titles.add_child(Style.label("Workspace hr-prod · Night shift 02:30–08:30 UTC", 12, Style.MUTED))
	head.add_child(titles)
	head.add_child(Style.spacer())
	head.add_child(Style.pill("1 open", Style.AMBER))
	head.add_child(Style.pill("%d closed tonight" % session.data.get("queue", []).size(), Style.MUTED))
	root.add_child(head)

	var body := Style.hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	_queue = Tree.new()
	_queue.hide_root = true
	_queue.column_titles_visible = true
	_queue.select_mode = Tree.SELECT_ROW
	_queue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_queue.size_flags_stretch_ratio = 2.2
	_queue.columns = 6
	var titles_text := ["Severity", "ID", "Title", "Status", "Owner", "Created"]
	var widths := [90, 100, 0, 90, 110, 140]
	for i in 6:
		_queue.set_column_title(i, titles_text[i])
		_queue.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
		_queue.set_column_expand(i, widths[i] == 0)
		if widths[i] > 0:
			_queue.set_column_custom_minimum_width(i, widths[i])
	_queue.add_theme_font_override("title_button_font", Style.font("ui_bold"))
	_queue.add_theme_font_size_override("title_button_font_size", 12)
	_queue.item_selected.connect(_on_queue_selected)
	_queue.item_activated.connect(func() -> void:
		if str(_queue.get_selected().get_metadata(0)) == "open":
			open_incident())
	body.add_child(_queue)

	var side := Style.surface(14)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.custom_minimum_size = Vector2(300, 0)
	_preview = Style.vbox(10)
	side.add_child(_preview)
	body.add_child(side)

	_fill_queue()
	return root


func _fill_queue() -> void:
	_queue.clear()
	var root := _queue.create_item()
	var a: Dictionary = session.data.alert
	var item := _queue.create_item(root)
	item.set_metadata(0, "open")
	_queue_row(item, a.severity, a.id, a.rule, "Active" if opened else "New",
		session.data.get("analyst", "you") if opened else "Unassigned", a.time, false)
	for q: Dictionary in session.data.get("queue", []):
		var qi := _queue.create_item(root)
		qi.set_metadata(0, q)
		_queue_row(qi, q.severity, q.id, q.title, q.status, q.owner, q.created, true)
	item.select(0)
	_on_queue_selected()


func _queue_row(item: TreeItem, severity: String, id: String, title: String, status: String,
		owner: String, created: String, dim: bool) -> void:
	var values := ["●  " + severity, id, title, status, owner, Style.short_time(created)]
	for i in values.size():
		item.set_text(i, values[i])
		item.set_custom_color(i, Style.FAINT if dim else Style.TEXT)
	item.set_custom_color(0, Color(Style.SEVERITY_COLORS.get(severity, Style.MUTED), 0.55 if dim else 1.0))
	if not dim:
		item.set_custom_font(2, Style.font("ui_bold"))
		item.set_custom_color(3, Style.AMBER)


func _on_queue_selected() -> void:
	for c in _preview.get_children():
		c.queue_free()
	var item := _queue.get_selected()
	if item == null:
		return
	var meta: Variant = item.get_metadata(0)
	if str(meta) == "open":
		var a: Dictionary = session.data.alert
		var pills := Style.hbox(6)
		pills.add_child(Style.pill(a.severity, Style.SEVERITY_COLORS.get(a.severity, Style.MUTED)))
		pills.add_child(Style.pill("Active" if opened else "New", Style.AMBER))
		_preview.add_child(pills)
		var t := Style.label(a.rule, 16, Style.TEXT, true)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_preview.add_child(t)
		_preview.add_child(Style.rich("[color=#%s]%s · %s[/color]\n\n%s" % [
			Style.hex(Style.MUTED), Style.esc(a.id), Style.short_time(a.time), Style.esc(a.summary)]))
		var open := Style.button("Open incident  →", true)
		open.pressed.connect(open_incident)
		_preview.add_child(open)
	else:
		var q: Dictionary = meta
		_preview.add_child(Style.pill("Closed · %s" % CaseSession.CLASSIFICATION_LABELS.get(q.classification, q.classification), Style.MUTED))
		var t := Style.label(q.title, 16, Style.TEXT, true)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_preview.add_child(t)
		_preview.add_child(Style.rich("[color=#%s]%s · closed by %s[/color]\n\n[b]Closing note[/b]\n%s" % [
			Style.hex(Style.MUTED), Style.esc(q.id), Style.esc(q.owner), Style.esc(q.note)]))


# --- Incident view -------------------------------------------------------------------

func _build_detail_view() -> Control:
	var a: Dictionary = session.data.alert
	var root := Style.vbox(12)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var head := Style.hbox(10)
	var back := Style.button("←  Incidents")
	back.pressed.connect(show_queue)
	head.add_child(back)
	head.add_child(Style.label(a.id, 14, Style.MUTED))
	var title := Style.label(a.rule, 17, Style.TEXT, true)
	title.clip_text = true
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(Style.pill(a.severity, Style.SEVERITY_COLORS.get(a.severity, Style.MUTED)))
	_status_slot = Style.hbox(0)
	head.add_child(_status_slot)
	var inv := Style.button("Investigate in Logs")
	inv.pressed.connect(func() -> void: investigate_requested.emit(""))
	head.add_child(inv)
	var close := Style.button("Close incident…", true)
	close.pressed.connect(func() -> void: close_requested.emit())
	head.add_child(close)
	root.add_child(head)

	var body := Style.hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_stretch_ratio = 1.25
	var left := Style.vbox(12)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.add_child(left)
	body.add_child(left_scroll)

	var desc := Style.surface()
	var dv := Style.vbox(8)
	desc.add_child(dv)
	dv.add_child(Style.heading("Description"))
	dv.add_child(Style.rich(Style.esc(a.summary)))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 4)
	for pair: Array in [["Rule", a.rule], ["Time", Style.short_time(a.time) + " UTC"], ["User", a.user], ["Host", a.host]]:
		grid.add_child(Style.label(pair[0], 13, Style.MUTED))
		var value := Style.rich(Style.esc(pair[1]))
		grid.add_child(value)
	dv.add_child(grid)
	left.add_child(desc)

	var ents := Style.surface()
	var ev := Style.vbox(8)
	ents.add_child(ev)
	ev.add_child(Style.heading("Entities"))
	ev.add_child(Style.label("Click an entity to look it up in Logs.", 12, Style.FAINT))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	for e: Dictionary in a.get("entities", []):
		var b := Button.new()
		b.text = "%s   %s" % [e.type, e.value]
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Pivot to Logs:\n" + str(e.query)
		b.add_theme_stylebox_override("normal", Style.box(Style.BG_INPUT, Style.BORDER, 14, 6))
		b.add_theme_stylebox_override("hover", Style.box(Style.ACCENT_DIM, Style.ACCENT, 14, 6))
		var q: String = e.query
		b.pressed.connect(func() -> void: investigate_requested.emit(q))
		flow.add_child(b)
	ev.add_child(flow)
	left.add_child(ents)

	var comments := Style.surface()
	var cv := Style.vbox(8)
	comments.add_child(cv)
	cv.add_child(Style.heading("Comments"))
	for c: Dictionary in session.data.get("comments", []):
		cv.add_child(Style.rich("[b]%s[/b]  [color=#%s]%s[/color]\n%s" % [
			Style.esc(c.author), Style.hex(Style.FAINT), Style.short_time(c.time), Style.esc(c.text)]))
	left.add_child(comments)

	var right_scroll := ScrollContainer.new()
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var right := Style.vbox(12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(right)
	body.add_child(right_scroll)

	var tasks := Style.surface()
	var tv := Style.vbox(8)
	tasks.add_child(tv)
	_tasks_heading = Style.heading("Tasks")
	tv.add_child(_tasks_heading)
	var hint := Style.label("A task is done when you pin evidence that supports it.", 12, Style.FAINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(hint)
	_tasks_box = Style.vbox(6)
	tv.add_child(_tasks_box)
	right.add_child(tasks)

	var evidence := Style.surface()
	var evv := Style.vbox(8)
	evidence.add_child(evv)
	_evidence_heading = Style.heading("Evidence")
	evv.add_child(_evidence_heading)
	_evidence_box = Style.vbox(8)
	evv.add_child(_evidence_box)
	right.add_child(evidence)
	return root


func _refresh_status() -> void:
	for c in _status_slot.get_children():
		c.queue_free()
	_status_slot.add_child(Style.pill("Active" if opened else "New", Style.AMBER))


func _fill_tasks() -> void:
	for c in _tasks_box.get_children():
		c.queue_free()
	var tasks := session.task_status()
	var done := 0
	for t: Dictionary in tasks:
		if t.done:
			done += 1
		var row := Style.hbox(8)
		var mark := Style.label("✓" if t.done else "○", 15, Style.ACCENT if t.done else Style.FAINT, true)
		mark.custom_minimum_size = Vector2(18, 0)
		row.add_child(mark)
		var text := Style.label(t.task, 14, Style.MUTED if t.done else Style.TEXT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		_tasks_box.add_child(row)
	_tasks_heading.text = "TASKS   %d / %d" % [done, tasks.size()]


func _fill_evidence() -> void:
	for c in _evidence_box.get_children():
		c.queue_free()
	var items := session.pinned_evidence()
	_evidence_heading.text = "EVIDENCE   %d" % items.size()
	if items.is_empty():
		var empty := Style.label("Nothing pinned yet. In Logs, select a result row and press \"Pin row as evidence\".", 13, Style.FAINT)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_evidence_box.add_child(empty)
		return
	for e: Dictionary in items:
		var card := Style.surface(8, Style.BG_INPUT)
		var v := Style.vbox(4)
		card.add_child(v)
		var top := Style.hbox(6)
		top.add_child(Style.pill(e.table, Style.BLUE))
		top.add_child(Style.spacer())
		var unpin := Style.button("Remove")
		unpin.add_theme_font_size_override("font_size", 12)
		var id: String = e.id
		unpin.pressed.connect(func() -> void: session.unpin(id))
		top.add_child(unpin)
		v.add_child(top)
		var parts: Array = []
		for col: String in session.tables[e.table].summary_columns:
			parts.append(str(e.row.get(col, "")))
		var line := Style.rich("[font=res://assets/fonts/JetBrainsMonoNL-Regular.ttf][font_size=12]%s[/font_size][/font]" % Style.esc("  ·  ".join(PackedStringArray(parts))))
		v.add_child(line)
		_evidence_box.add_child(card)
