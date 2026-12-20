extends Control
## The SIEM's Incidents page: the queue of tonight's incidents, and the incident view
## (alert details, SLA, entities, comments, playbook or tasks, pinned evidence) for
## whichever incident is open. The open incident is the session's active one.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")

signal investigate_requested(query: String)
signal entity_selected(entity: Dictionary)
signal close_requested
signal contain_requested
signal incident_opened

var session: CaseSession

var _queue_view: Control
var _detail_view: Control
var _detail_body: VBoxContainer
var _queue: Tree
var _queue_items := {}  # incident index -> TreeItem
var _preview: VBoxContainer
var _open_pill: PanelContainer
# Widgets of the incident view (rebuilt per incident).
var _status_slot: HBoxContainer
var _assign_btn: Button
var _close_btn: Button
var _contain_btn: Button
var _owner_value: Label
var _sla_ack: Label
var _sla_resolve: Label
var _guide_panel: PanelContainer
var _guide_heading: Label
var _guide_box: VBoxContainer
var _evidence_heading: Label
var _evidence_box: VBoxContainer


func setup(s: CaseSession) -> void:
	session = s
	_queue_view = _build_queue_view()
	add_child(_queue_view)
	_detail_view = Style.vbox(0)
	_detail_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_detail_view.visible = false
	add_child(_detail_view)
	session.pins_changed.connect(refresh)
	session.assigned.connect(func(_id: String) -> void: _on_assigned())
	session.incident_arrived.connect(func(_id: String) -> void: _fill_queue())


## Call once the difficulty is known (after the sign-in screen).
func apply_mode() -> void:
	refresh()


func show_queue() -> void:
	_queue_view.visible = true
	_detail_view.visible = false
	_fill_queue()


## Opens incident i (default: the active one) and makes it the active incident.
func open_incident(i := -1) -> void:
	if i >= 0:
		session.set_active(i)
	_build_detail()
	_queue_view.visible = false
	_detail_view.visible = true
	refresh()
	incident_opened.emit()


func is_detail_visible() -> bool:
	return _detail_view.visible


func refresh() -> void:
	if _guide_box == null or not is_instance_valid(_guide_box):
		return
	_fill_guide()
	_fill_evidence()
	_refresh_status()
	update_sla()


## Refreshes SLA countdowns; called a few times a second by the desktop.
func update_sla() -> void:
	for i: int in _queue_items:
		var item: TreeItem = _queue_items[i]
		var s := session.sla(i)
		var text := "Met" if session.is_closed(i) and s.tracked and not (s.ack_breached or s.resolve_breached) else "—"
		if session.is_closed(i) and (s.ack_breached or s.resolve_breached):
			text = "Breached"
		elif not session.is_closed(i) and s.tracked:
			if not s.acknowledged:
				text = "Breached" if s.ack_breached else CaseSession.format_duration(s.ack_remaining)
			else:
				text = "Breached" if s.resolve_breached else CaseSession.format_duration(s.resolve_remaining)
		item.set_text(6, text)
		item.set_custom_color(6, Style.RED if text == "Breached" else (Style.FAINT if session.is_closed(i) else Style.AMBER))
	if _sla_ack == null or not is_instance_valid(_sla_ack):
		return
	var s := session.sla()
	if not s.tracked:
		for l: Label in [_sla_ack, _sla_resolve]:
			l.text = "Paused (relaxed mode)"
			l.add_theme_color_override("font_color", Style.MUTED)
	else:
		_set_sla_label(_sla_ack, s.acknowledged, s.ack_remaining, s.ack_breached,
			"Acknowledged at " + CaseSession.format_clock(session.assigned_at()))
		_set_sla_label(_sla_resolve, s.resolved, s.resolve_remaining, s.resolve_breached, "Resolved")


func _set_sla_label(l: Label, done: bool, remaining: float, breached: bool, done_text: String) -> void:
	if done:
		l.text = done_text + ("  (late)" if breached else "  ✓")
		l.add_theme_color_override("font_color", Style.RED if breached else Style.ACCENT)
	elif breached:
		l.text = "Breached  %s overdue" % CaseSession.format_duration(-remaining)
		l.add_theme_color_override("font_color", Style.RED)
	else:
		l.text = "%s left" % CaseSession.format_duration(remaining)
		l.add_theme_color_override("font_color", Style.AMBER if remaining < 300 else Style.TEXT)


# --- Queue -------------------------------------------------------------------------

func _build_queue_view() -> Control:
	var root := Style.vbox(12)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var head := Style.hbox(10)
	var titles := Style.vbox(2)
	titles.add_child(Style.label("Incidents", 22, Style.TEXT, true))
	titles.add_child(Style.label("Night %d, %s. Shift 02:30 to 08:30 UTC." % [
		int(session.data.get("night", 1)), str(session.data.get("date_label", ""))], 13, Style.MUTED))
	head.add_child(titles)
	head.add_child(Style.spacer())
	_open_pill = Style.pill("", Style.AMBER)
	head.add_child(_open_pill)
	head.add_child(Style.pill("%d closed earlier" % session.data.get("queue", []).size(), Style.MUTED))
	root.add_child(head)

	var body := Style.hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	_queue = Tree.new()
	_queue.hide_root = true
	_queue.column_titles_visible = true
	_queue.select_mode = Tree.SELECT_ROW
	_queue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_queue.size_flags_stretch_ratio = 2.4
	_queue.columns = 7
	var titles_text := ["Severity", "ID", "Title", "Status", "Owner", "Created", "SLA"]
	var widths := [92, 92, 0, 70, 96, 118, 74]
	for i in titles_text.size():
		_queue.set_column_title(i, titles_text[i])
		_queue.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
		_queue.set_column_expand(i, widths[i] == 0)
		if widths[i] > 0:
			_queue.set_column_custom_minimum_width(i, widths[i])
	_queue.add_theme_font_override("title_button_font", Style.font("ui_bold"))
	_queue.add_theme_font_size_override("title_button_font_size", 12)
	_queue.item_selected.connect(_on_queue_selected)
	_queue.item_activated.connect(func() -> void:
		var meta: Variant = _queue.get_selected().get_metadata(0)
		if typeof(meta) == TYPE_INT:
			open_incident(meta))
	body.add_child(_queue)

	var side := Style.surface(14)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.custom_minimum_size = Vector2(290, 0)
	_preview = Style.vbox(10)
	side.add_child(_preview)
	body.add_child(side)
	_fill_queue()
	return root


func _fill_queue() -> void:
	_queue.clear()
	_queue_items.clear()
	var root := _queue.create_item()
	var first: TreeItem = null
	# Tonight's incidents: open ones first, newest first; then closed ones.
	var order: Array = session.arrived_indices()
	order.sort_custom(func(a: int, b: int) -> bool:
		if session.is_closed(a) != session.is_closed(b):
			return not session.is_closed(a)
		return session.incident(a).alert.time > session.incident(b).alert.time)
	for i: int in order:
		var a: Dictionary = session.incident(i).alert
		var item := _queue.create_item(root)
		item.set_metadata(0, i)
		var closed := session.is_closed(i)
		_queue_row(item, a.severity, a.id, a.rule, _status_text(i), _owner_text(i), a.time, closed)
		_queue_items[i] = item
		if first == null:
			first = item
	for q: Dictionary in session.data.get("queue", []):
		var qi := _queue.create_item(root)
		qi.set_metadata(0, q)
		_queue_row(qi, q.severity, q.id, q.title, q.status, q.owner, q.created, true)
		qi.set_text(6, "Met")
		qi.set_custom_color(6, Style.FAINT)
	var open := session.open_count()
	(_open_pill.get_child(0) as Label).text = "%d open" % open
	if first:
		first.select(0)
	_on_queue_selected()
	update_sla()


func _queue_row(item: TreeItem, severity: String, id: String, title: String, status: String,
		owner: String, created: String, dim: bool) -> void:
	var values := ["●  " + severity, id, title, status, owner, Style.short_time(created)]
	for i in values.size():
		item.set_text(i, values[i])
		item.set_custom_color(i, Style.FAINT if dim else Style.TEXT)
	item.set_tooltip_text(2, title)
	item.set_custom_color(0, Color(Style.SEVERITY_COLORS.get(severity, Style.MUTED), 0.55 if dim else 1.0))
	if not dim:
		item.set_custom_font(2, Style.font("ui_bold"))
		item.set_custom_color(3, Style.AMBER)


func _status_text(i := -1) -> String:
	if session.is_closed(i):
		return "Closed"
	return "Active" if session.is_assigned(i) else "New"


func _owner_text(i := -1) -> String:
	return session.analyst if session.is_assigned(i) else "Unassigned"


func _on_queue_selected() -> void:
	for c in _preview.get_children():
		c.queue_free()
	var item := _queue.get_selected()
	if item == null:
		return
	var meta: Variant = item.get_metadata(0)
	if typeof(meta) == TYPE_INT:
		var i: int = meta
		var a: Dictionary = session.incident(i).alert
		var pills := Style.hbox(6)
		pills.add_child(Style.pill(a.severity, Style.SEVERITY_COLORS.get(a.severity, Style.MUTED)))
		pills.add_child(Style.pill(_status_text(i), Style.MUTED if session.is_closed(i) else Style.AMBER))
		_preview.add_child(pills)
		var t := Style.label(a.rule, 16, Style.TEXT, true)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_preview.add_child(t)
		_preview.add_child(Style.rich("%s   [color=#%s]%s UTC[/color]\n\n%s" % [
			Style.mono(Style.esc(a.id), 13), Style.hex(Style.MUTED), Style.short_time(a.time), Style.esc(a.summary)]))
		var row := Style.hbox(8)
		if not session.is_assigned(i) and not session.is_closed(i):
			var assign := Style.button("Assign to me")
			assign.pressed.connect(func() -> void: session.assign(i))
			row.add_child(assign)
		var open := Style.button("Open incident", true)
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.pressed.connect(func() -> void: open_incident(i))
		row.add_child(open)
		_preview.add_child(row)
	else:
		var q: Dictionary = meta
		_preview.add_child(Style.pill("Closed: %s" % CaseSession.CLASSIFICATION_LABELS.get(q.classification, q.classification), Style.MUTED))
		var t := Style.label(q.title, 16, Style.TEXT, true)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_preview.add_child(t)
		_preview.add_child(Style.rich("%s   [color=#%s]created %s, closed by %s[/color]\n\n[b]Closing note[/b]\n%s" % [
			Style.mono(Style.esc(q.id), 13), Style.hex(Style.MUTED), Style.short_time(q.created), Style.esc(q.owner), Style.esc(q.note)]))


func _on_assigned() -> void:
	_refresh_status()
	if _queue_view.visible:
		_fill_queue()


# --- Incident view -------------------------------------------------------------------

func _build_detail() -> void:
	for c in _detail_view.get_children():
		c.queue_free()
	var inc := session.incident()
	var a: Dictionary = inc.alert
	var root := Style.vbox(12)
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_view.add_child(root)

	var head := Style.hbox(10)
	var back := Style.button("←  Incidents")
	back.pressed.connect(show_queue)
	head.add_child(back)
	head.add_child(Style.label(a.id, 14, Style.MUTED))
	var title := Style.label(a.rule, 17, Style.TEXT, true)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # A cut-off title shows it is cut.
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.tooltip_text = a.rule
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	head.add_child(title)
	head.add_child(Style.pill(a.severity, Style.SEVERITY_COLORS.get(a.severity, Style.MUTED)))
	_status_slot = Style.hbox(0)
	head.add_child(_status_slot)
	_assign_btn = Style.button("Assign to me")
	_assign_btn.pressed.connect(func() -> void: session.assign())
	head.add_child(_assign_btn)
	var inv := Style.button("Open Logs")
	inv.pressed.connect(func() -> void: investigate_requested.emit(""))
	head.add_child(inv)
	_contain_btn = Style.button("Contain now…")
	_contain_btn.tooltip_text = "Take response actions now and keep investigating."
	_contain_btn.pressed.connect(func() -> void: contain_requested.emit())
	head.add_child(_contain_btn)
	_close_btn = Style.button("Close incident…", true)
	_close_btn.pressed.connect(func() -> void: close_requested.emit())
	head.add_child(_close_btn)
	root.add_child(head)

	var body := Style.hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var left := _scroll_column(body, 1.25)
	var right := _scroll_column(body, 1.0)

	var desc := Style.surface()
	var dv := Style.vbox(8)
	desc.add_child(dv)
	dv.add_child(Style.heading("Description"))
	dv.add_child(Style.rich(Style.esc(a.summary)))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 4)
	for pair: Array in [["Time", Style.short_time(a.time) + " UTC"], ["User", a.user], ["Host", a.host]]:
		grid.add_child(Style.label(pair[0], 13, Style.MUTED))
		grid.add_child(Style.rich(Style.esc(pair[1])))
	grid.add_child(Style.label("Owner", 13, Style.MUTED))
	_owner_value = Style.label("", 14)
	grid.add_child(_owner_value)
	dv.add_child(grid)
	left.add_child(desc)

	var sla_panel := Style.surface()
	var sv := Style.vbox(6)
	sla_panel.add_child(sv)
	var policy: Dictionary = inc.get("sla", {})
	var sla_head := Style.hbox(8)
	sla_head.add_child(Style.heading("SLA"))
	sla_head.add_child(Style.spacer())
	sla_head.add_child(Style.label(str(policy.get("name", "")), 12, Style.FAINT))
	sv.add_child(sla_head)
	var sgrid := GridContainer.new()
	sgrid.columns = 3
	sgrid.add_theme_constant_override("h_separation", 16)
	sgrid.add_theme_constant_override("v_separation", 4)
	sgrid.add_child(Style.label("Acknowledge", 13, Style.MUTED))
	sgrid.add_child(Style.label("within %d min" % int(policy.get("acknowledge_minutes", 0)), 12, Style.FAINT))
	_sla_ack = Style.label("", 14, Style.TEXT, true)
	sgrid.add_child(_sla_ack)
	sgrid.add_child(Style.label("Resolve", 13, Style.MUTED))
	sgrid.add_child(Style.label("within %d min" % int(policy.get("resolve_minutes", 0)), 12, Style.FAINT))
	_sla_resolve = Style.label("", 14, Style.TEXT, true)
	sgrid.add_child(_sla_resolve)
	sv.add_child(sgrid)
	sv.add_child(Style.label("Clocks start when the alert is created. Assigning the incident to yourself acknowledges it.", 11, Style.FAINT))
	left.add_child(sla_panel)

	var ents := Style.surface()
	var ev := Style.vbox(8)
	ents.add_child(ev)
	ev.add_child(Style.heading("Entities"))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	for e: Dictionary in a.get("entities", []):
		var b := Button.new()
		b.text = "%s   %s" % [e.type, e.value]
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Entity details"
		b.add_theme_stylebox_override("normal", Style.box(Style.BG_INPUT, Style.BORDER, Style.RADIUS, 6))
		b.add_theme_stylebox_override("hover", Style.box(Style.BG_SELECT, Style.BORDER_STRONG, Style.RADIUS, 6))
		var entity := e
		b.pressed.connect(func() -> void: entity_selected.emit(entity))
		flow.add_child(b)
	ev.add_child(flow)
	left.add_child(ents)

	var comments: Array = inc.get("comments", [])
	if not comments.is_empty():
		var cpanel := Style.surface()
		var cv := Style.vbox(8)
		cpanel.add_child(cv)
		cv.add_child(Style.heading("Comments"))
		for c: Dictionary in comments:
			cv.add_child(Style.rich("[b]%s[/b]  [color=#%s]%s[/color]\n%s" % [
				Style.esc(c.author), Style.hex(Style.FAINT), Style.short_time(c.time), Style.esc(c.text)]))
		left.add_child(cpanel)

	_guide_panel = Style.surface()
	var tv := Style.vbox(8)
	_guide_panel.add_child(tv)
	_guide_heading = Style.heading("")
	tv.add_child(_guide_heading)
	_guide_box = Style.vbox(6)
	tv.add_child(_guide_box)
	_guide_panel.visible = session.mode != "expert"
	right.add_child(_guide_panel)

	var evidence := Style.surface()
	var evv := Style.vbox(8)
	evidence.add_child(evv)
	_evidence_heading = Style.heading("Evidence")
	evv.add_child(_evidence_heading)
	_evidence_box = Style.vbox(8)
	evv.add_child(_evidence_box)
	right.add_child(evidence)


func _scroll_column(parent: Control, ratio: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = ratio
	var col := Style.vbox(12)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	parent.add_child(scroll)
	return col


func _refresh_status() -> void:
	if _status_slot == null or not is_instance_valid(_status_slot):
		return
	for c in _status_slot.get_children():
		c.queue_free()
	_status_slot.add_child(Style.pill(_status_text(), Style.MUTED if session.is_closed() else Style.AMBER))
	_assign_btn.visible = not session.is_assigned() and not session.is_closed()
	_close_btn.disabled = session.is_closed()
	_contain_btn.visible = not session.is_closed()
	_owner_value.text = _owner_text()
	_owner_value.add_theme_color_override("font_color", Style.TEXT if session.is_assigned() else Style.AMBER)


## Guided: case-specific tasks that tick off live. Standard: the generic playbook, which the
## player ticks as personal notes. Expert: hidden.
func _fill_guide() -> void:
	for c in _guide_box.get_children():
		c.queue_free()
	if session.mode == "guided":
		var tasks := session.task_status()
		var done := tasks.filter(func(t: Dictionary) -> bool: return t.done).size()
		_guide_heading.text = "TASKS (%d OF %d)" % [done, tasks.size()]
		_guide_box.add_child(_hint("A task is done when you pin evidence that supports it."))
		for t: Dictionary in tasks:
			var row := Style.hbox(8)
			var mark := Style.label("✓" if t.done else "○", 15, Style.OK if t.done else Style.FAINT, true)
			mark.custom_minimum_size = Vector2(18, 0)
			row.add_child(mark)
			var text := Style.label(t.task, 14, Style.MUTED if t.done else Style.TEXT)
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(text)
			_guide_box.add_child(row)
	else:
		var pb: Dictionary = session.incident().get("playbook", {"name": "Playbook", "steps": []})
		_guide_heading.text = "PLAYBOOK: %s" % str(pb.name).to_upper()
		_guide_box.add_child(_hint("Your own checklist. Nothing here is checked for you; how well you did is revealed when you close the incident."))
		var checks := session.playbook_checks()
		for step: Dictionary in pb.steps:
			var cb := CheckBox.new()
			cb.text = step.text
			cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cb.button_pressed = checks.has(step.id)
			var id: String = step.id
			cb.toggled.connect(func(_on: bool) -> void: session.toggle_playbook_step(id))
			_guide_box.add_child(cb)


func _hint(text: String) -> Label:
	var l := Style.label(text, 12, Style.FAINT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _fill_evidence() -> void:
	for c in _evidence_box.get_children():
		c.queue_free()
	var items := session.pinned_evidence()
	_evidence_heading.text = "EVIDENCE (%d)" % items.size()
	if items.is_empty():
		_evidence_box.add_child(_hint("Nothing pinned yet. Pin rows from Logs (select a row, press P) or emails from Mail."))
		return
	for e: Dictionary in items:
		var card := Style.surface(8, Style.BG_INPUT)
		var v := Style.vbox(4)
		card.add_child(v)
		var top := Style.hbox(6)
		top.add_child(Style.pill(e.table, Style.AMBER if e.table == "Mail" else Style.BLUE))
		top.add_child(Style.spacer())
		if not session.is_closed():
			var unpin := Style.button("Remove")
			unpin.add_theme_font_size_override("font_size", 12)
			var id: String = e.id
			unpin.pressed.connect(func() -> void: session.unpin(id))
			top.add_child(unpin)
		v.add_child(top)
		var parts := session.evidence_summary(e)
		v.add_child(Style.rich(Style.mono(Style.esc("   ".join(PackedStringArray(parts))), 12)))
		_evidence_box.add_child(card)
