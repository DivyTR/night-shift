extends ColorRect
## End-of-case report: stars, points, what really happened, and task-by-task feedback
## including the query that would have found anything the player missed.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")

signal replay_requested
signal continue_requested

var _stars: Label
var _points: Label
var _criteria: VBoxContainer
var _body: RichTextLabel
var last: Dictionary = {}
var _continue: Button
var _replay: Button
var _bar_title: Label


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
	_bar_title = Style.label("", 15, Style.TEXT, true)
	bar.add_child(_bar_title)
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
	_replay = Style.button("Replay shift")
	_replay.pressed.connect(func() -> void: replay_requested.emit())
	buttons.add_child(_replay)
	_continue = Style.button("Continue", true)
	_continue.pressed.connect(func() -> void: continue_requested.emit())
	buttons.add_child(_continue)
	v.add_child(buttons)


## Shows an incident's report. `last_one` is true when no incidents remain in the shift.
func show_report(d: Dictionary, last_one := false) -> void:
	last = d
	_bar_title.text = "%s closed  ·  Incident report" % d.incident_id
	_continue.text = "End of shift  →" if last_one else "Back to the queue"
	_continue.visible = true
	_replay.visible = false
	var stars := ""
	for i in 3:
		stars += "★" if i < d.star_count else "☆"
	_stars.text = stars
	_points.text = "%d / %d points" % [d.points, d.max_points]

	for c in _criteria.get_children():
		c.queue_free()
	var label_of: Dictionary = CaseSession.CLASSIFICATION_LABELS
	var verdict := "You closed it as %s." % label_of[d.chosen] if d.correct \
		else "You chose %s; the answer was %s." % [label_of[d.chosen], label_of[d.truth]]
	if d.response_mistakes > 0:
		verdict += "  %d response mistake%s (−%d points each)." % [d.response_mistakes,
			"" if d.response_mistakes == 1 else "s", CaseSession.PENALTY_PER_RESPONSE_MISTAKE]
	elif d.correct:
		verdict += "  Response was proportionate."
	_add_criterion(d.stars.verdict, "Right call", verdict)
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
	t += "[b]Your response[/b]\n"
	if d.no_action:
		t += "You took no action. %s\n" % ("None was needed." if d.none_needed else "")
	for r: Dictionary in d.responses:
		var mark := "[color=#%s]✓[/color]" % good if r.ok else "[color=#%s]✗[/color]" % bad
		var what := ""
		match r.kind:
			"required":
				what = "needed" if r.picked else "needed, but you didn't do it"
			"recommended":
				what = "good call" if r.picked else "worth doing (not scored)"
				if not r.picked:
					mark = "[color=#%s]○[/color]" % muted
			"harmful":
				what = "over-reaction"
			_:
				what = "not needed here (not scored)"
		t += "%s  [b]%s[/b]  [color=#%s](%s)[/color]\n" % [mark, Style.esc(r.label), muted, what]
		if r.why != "":
			t += "[color=#%s]%s[/color]\n" % [muted, Style.esc(r.why)]
	t += "\n[b]What really happened[/b]\n%s\n\n" % Style.esc(d.summary)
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
	if not d.techniques.is_empty():
		t += "[b]MITRE ATT&CK techniques[/b]\n"
		for tech: Dictionary in d.techniques:
			t += "[font=res://assets/fonts/JetBrainsMonoNL-Regular.ttf]%s[/font]  %s\n" % [Style.esc(tech.id), Style.esc(tech.name)]
		t += "[color=#%s]See attack.mitre.org for each technique.[/color]\n\n" % muted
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


## End-of-shift summary across all incidents.
func show_summary(sum: Dictionary) -> void:
	_bar_title.text = "Shift complete  ·  Shift report"
	var stars := ""
	for i in sum.max_stars:
		stars += "★" if i < sum.stars else "☆"
	_stars.text = stars
	_stars.add_theme_font_size_override("font_size", 34 if sum.max_stars > 3 else 44)
	_points.text = "%d / %d points" % [sum.points, sum.max_points]
	for c in _criteria.get_children():
		c.queue_free()
	var t := ""
	var muted := Style.hex(Style.MUTED)
	for r: Dictionary in sum.incidents:
		var s := ""
		for i in 3:
			s += "★" if i < r.star_count else "☆"
		t += "[color=#%s]%s[/color]  [b]%s[/b]  %s\n[color=#%s]%s · %d / %d points · answer: %s[/color]\n\n" % [
			Style.hex(Style.GOLD), s, Style.esc(r.incident_id), Style.esc(r.title), muted,
			"Right call" if r.correct else "Wrong call", r.points, r.max_points,
			CaseSession.CLASSIFICATION_LABELS[r.truth]]
	_add_criterion(sum.stars == sum.max_stars, "Shift", "%d of %d stars across %d incidents." % [sum.stars, sum.max_stars, sum.incidents.size()])
	t += "[color=#%s]Thanks for covering the night. Replay the shift to try a different approach.[/color]" % muted
	_body.text = t
	_continue.visible = false
	_replay.visible = true
	visible = true
