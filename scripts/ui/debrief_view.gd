extends ColorRect
## End-of-case report: stars, points, what really happened, and task-by-task feedback
## including the query that would have found anything the player missed.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")

signal replay_requested

var _stars: Label
var _points: Label
var _criteria: VBoxContainer
var _body: RichTextLabel
var last: Dictionary = {}


func setup() -> void:
	color = Color(0, 0, 0, 0.7)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var win := Style.surface(0)
	win.custom_minimum_size = Vector2(860, 620)
	center.add_child(win)
	var outer := Style.vbox(0)
	win.add_child(outer)

	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.box(Style.BG_SURFACE_2, Color.TRANSPARENT, 6, 10))
	bar.add_child(Style.label("Incident closed  ·  Shift report", 15, Style.TEXT, true))
	outer.add_child(bar)

	var m := MarginContainer.new()
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 18)
	outer.add_child(m)
	var v := Style.vbox(12)
	m.add_child(v)

	var top := Style.hbox(24)
	var star_box := Style.vbox(0)
	_stars = Style.label("", 44, Style.GOLD)
	star_box.add_child(_stars)
	_points = Style.label("", 14, Style.MUTED, true)
	star_box.add_child(_points)
	top.add_child(star_box)
	_criteria = Style.vbox(4)
	_criteria.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_criteria)
	v.add_child(top)
	v.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body = Style.rich()
	scroll.add_child(_body)
	v.add_child(scroll)

	var buttons := Style.hbox(8)
	buttons.add_child(Style.spacer())
	var again := Style.button("Replay case", true)
	again.pressed.connect(func() -> void: replay_requested.emit())
	buttons.add_child(again)
	v.add_child(buttons)


func show_report(d: Dictionary) -> void:
	last = d
	var stars := ""
	for i in 3:
		stars += "★" if i < d.star_count else "☆"
	_stars.text = stars
	_points.text = "%d / %d points" % [d.points, d.max_points]

	for c in _criteria.get_children():
		c.queue_free()
	var label_of: Dictionary = CaseSession.CLASSIFICATION_LABELS
	_add_criterion(d.stars.verdict, "Right call",
		"You closed it as %s." % label_of[d.chosen] if d.correct
		else "You chose %s; the answer was %s." % [label_of[d.chosen], label_of[d.truth]])
	_add_criterion(d.stars.thorough, "Thorough",
		"%d of %d tasks backed by pinned evidence." % [d.tasks_done, d.tasks.size()])
	var clean_text := "No known noise in your evidence."
	if d.pins == 0:
		clean_text = "You pinned no evidence."
	elif d.noise_count == 0 and d.tasks_done * 2 < d.tasks.size():
		clean_text = "No noise, but too little evidence: needs at least half the tasks backed."
	elif d.noise_count > 0:
		clean_text = "%d pinned row%s %s unrelated noise (−%d points each)." % [
			d.noise_count, "" if d.noise_count == 1 else "s", "was" if d.noise_count == 1 else "were",
			CaseSession.PENALTY_PER_NOISE_PIN]
	_add_criterion(d.stars.clean, "Clean", clean_text)
	_add_sla_row(d)

	var muted := Style.hex(Style.MUTED)
	var good := Style.hex(Style.ACCENT)
	var bad := Style.hex(Style.RED)
	var t := ""
	t += "%s\n\n" % Style.esc(d.feedback)
	t += "[b]What really happened[/b]\n%s\n\n" % Style.esc(d.summary)
	for step: Dictionary in d.timeline:
		t += "[color=#%s]%s[/color]   %s\n" % [muted, Style.esc(step.time), Style.esc(step.text)]
	t += "\n[b]Tasks[/b]\n"
	for task: Dictionary in d.tasks:
		if task.done:
			t += "[color=#%s]✓[/color]  [b]%s[/b]\n" % [good, Style.esc(task.finding)]
			t += "[color=#%s]%s[/color]\n\n" % [muted, Style.esc(task.why)]
		else:
			t += "[color=#%s]✗[/color]  [b]%s[/b]  [color=#%s](missed: %s)[/color]\n" % [
				bad, Style.esc(task.finding), muted, Style.esc(task.task)]
			t += "[color=#%s]%s[/color]\n" % [muted, Style.esc(task.why)]
			t += "[color=#%s]How to find it:[/color] [font=res://assets/fonts/JetBrainsMonoNL-Regular.ttf][font_size=12]%s[/font_size][/font]\n" % [
				muted, Style.esc(task.how)]
			if task.has("how_alt"):
				t += "[color=#%s]%s[/color]\n" % [muted, Style.esc(task.how_alt)]
			t += "\n"
	if not d.noise.is_empty():
		t += "[b]Noise you pinned[/b]\n"
		for n: Dictionary in d.noise:
			t += "[color=#%s]●[/color]  %s\n[color=#%s]%s[/color]\n\n" % [Style.hex(Style.AMBER), Style.esc(n.label), muted, Style.esc(n.why)]
	if d.comment != "":
		t += "[b]Your closing comment[/b]\n[color=#%s]%s[/color]\n\n" % [muted, Style.esc(d.comment)]
	t += "[color=#%s]%s mode · %d %s run.[/color]" % [muted, CaseSession.MODE_LABELS.get(d.mode, d.mode),
		d.queries_run, "query" if d.queries_run == 1 else "queries"]
	_body.text = t
	visible = true


## SLA is reported next to the stars but is not one: it costs points, not a star.
func _add_sla_row(d: Dictionary) -> void:
	var s: Dictionary = d.sla
	var row := Style.hbox(8)
	var ok: bool = d.sla_breaches == 0
	var mark := Style.label("●", 12, Style.MUTED if not s.tracked else (Style.ACCENT if ok else Style.RED))
	mark.custom_minimum_size = Vector2(22, 0)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(mark)
	row.add_child(Style.label("SLA", 14, Style.TEXT, true))
	var text := "Not tracked (relaxed clock)."
	if s.tracked:
		text = "Acknowledged %s (due %s), resolved %s (due %s)." % [
			CaseSession.format_clock(s.ack_due - s.ack_remaining),
			CaseSession.format_clock(s.ack_due),
			CaseSession.format_clock(s.resolve_due - s.resolve_remaining),
			CaseSession.format_clock(s.resolve_due)]
		if d.sla_breaches > 0:
			text += "  %d breach%s: −%d points." % [d.sla_breaches, "" if d.sla_breaches == 1 else "es",
				d.sla_breaches * CaseSession.PENALTY_PER_SLA_BREACH]
	var l := Style.label(text, 13, Style.MUTED if ok else Style.RED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	_criteria.add_child(row)


func _add_criterion(ok: bool, title: String, detail: String) -> void:
	var row := Style.hbox(8)
	var mark := Style.label("★" if ok else "☆", 18, Style.GOLD if ok else Style.FAINT)
	mark.custom_minimum_size = Vector2(22, 0)
	row.add_child(mark)
	row.add_child(Style.label(title, 14, Style.TEXT if ok else Style.MUTED, true))
	var d := Style.label(detail, 13, Style.MUTED)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(d)
	_criteria.add_child(row)
