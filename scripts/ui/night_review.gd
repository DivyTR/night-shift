extends ColorRect
## Morgan's end-of-shift review, as a printed form: Morgan's ID photo and comments, the
## night's numbers in form boxes, a ruled list of tonight's incidents, what carries over,
## the strikes boxes, and a rubber stamp with the verdict.

const Style := preload("res://scripts/ui/style.gd")
const Career := preload("res://scripts/case/career.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")
const Sprites := preload("res://scripts/room/pixel_sprites.gd")
const Stamp := preload("res://scripts/ui/stamp.gd")
const WeekView := preload("res://scripts/ui/week_view.gd")
const Commendations := preload("res://scripts/case/commendations.gd")
const Settings := preload("res://scripts/case/settings.gd")

signal continue_requested

const SHEET := Vector2(980, 612)

var last_outcome: Dictionary = {}
var _fields: HBoxContainer
var _speech: RichTextLabel
var _stats: HBoxContainer
var _body: RichTextLabel
var _strikes: HBoxContainer
var _stamp_label: Stamp  ## The verdict stamp (named for the tests: it has .text).
var _continue: Button


func setup() -> void:
	color = Color(Style.NIGHT, 0.94)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := Style.vbox(18)
	center.add_child(col)
	var holder := Control.new()
	holder.custom_minimum_size = SHEET
	col.add_child(holder)
	var sheet := Style.paper_sheet(28)
	sheet.size = SHEET
	holder.add_child(sheet)
	var v := Style.vbox(10)
	sheet.add_child(v)

	v.add_child(Style.letterhead("FORM SOC-12"))
	v.add_child(Style.rule(Style.INK, 2))
	var head := Style.hbox(22)
	head.add_child(Style.ink("End-of-shift review", 30, Style.INK, "ui_heavy"))
	head.add_child(Style.spacer())
	_fields = Style.hbox(18)
	head.add_child(_fields)
	v.add_child(head)

	var top := Style.hbox(20)
	var photo_col := Style.vbox(4)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Style.box(Color("a9b5c4"), Color.WHITE, 1, 6, 4))
	var portrait := TextureRect.new()
	if Settings.look_3d:
		portrait.texture = load("res://assets/3d/morgan.png")
	else:
		portrait.texture = Sprites.sprite_texture(Sprites.MORGAN, Sprites.MORGAN_PAL)
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(60, 118)
	frame.add_child(portrait)
	photo_col.add_child(frame)
	photo_col.add_child(Style.ink("Morgan Reyes", 13, Style.INK, "ui_bold"))
	photo_col.add_child(Style.ink("Shift lead", 12, Style.INK_SOFT))
	top.add_child(photo_col)
	var say := Style.vbox(8)
	say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	say.add_child(Style.form_label("Reviewer's comments"))
	_speech = Style.rich("", false)
	_speech.add_theme_color_override("default_color", Style.INK)
	_speech.add_theme_font_override("normal_font", Style.font("ui_italic"))
	_speech.add_theme_font_size_override("normal_font_size", 18)
	say.add_child(_speech)
	_stats = Style.hbox(12)
	say.add_child(_stats)
	top.add_child(say)
	var stamp_space := Control.new()
	stamp_space.custom_minimum_size = Vector2(190, 0)
	top.add_child(stamp_space)
	v.add_child(top)
	v.add_child(Style.rule(Style.INK, 2))

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	Style.ink_scrollbar(scroll)
	_body = Style.rich()
	_body.add_theme_color_override("default_color", Style.INK)
	_body.add_theme_constant_override("line_separation", 4)
	scroll.add_child(_body)
	v.add_child(scroll)

	var foot := Style.hbox(10)
	foot.add_child(Style.form_label("Strikes", Style.INK_SOFT))
	_strikes = Style.hbox(6)
	foot.add_child(_strikes)
	foot.add_child(Style.spacer())
	foot.add_child(Style.ink("Signed", 12, Style.PENCIL))
	foot.add_child(Style.ink("M. Reyes", 18, Style.INK, "ui_italic"))
	v.add_child(foot)

	_stamp_label = Stamp.new()
	holder.add_child(_stamp_label)

	var buttons := Style.hbox(10)
	buttons.add_child(Style.spacer())
	_continue = Style.paper_button("", true)
	_continue.custom_minimum_size = Vector2(200, 46)
	_continue.add_theme_font_size_override("font_size", 17)
	_continue.pressed.connect(func() -> void: continue_requested.emit())
	buttons.add_child(_continue)
	col.add_child(buttons)


## outcome: Career.record_night(); summary: CaseSession.night_summary().
func show_review(outcome: Dictionary, summary: Dictionary, analyst: String) -> void:
	last_outcome = outcome
	var n: Dictionary = outcome.night
	for c in _fields.get_children():
		c.queue_free()
	_fields.add_child(Style.form_field("Night", str(int(n.get("number", 0))), 50))
	_fields.add_child(Style.form_field("Date", str(n.get("date", "")), 110))
	_fields.add_child(Style.form_field("Analyst", analyst, 130))
	_speech.text = Style.esc(Career.review_line(outcome, analyst))

	var practice: bool = outcome.get("practice", false)
	var verdict := "NIGHT PASSED"
	var ink := Style.STAMP_GREEN
	if outcome.fired:
		verdict = "DISMISSED"
		ink = Style.STAMP_RED
	elif outcome.promoted:
		verdict = "PROMOTED"
	elif outcome.get("finished", false):
		verdict = "NOT THIS TIME"  # The last night went wrong: the week ends without promotion.
		ink = Style.STAMP_RED
	elif outcome.strike:
		verdict = "STRIKE %d" % int(outcome.strikes)
		ink = Style.STAMP_RED
	if practice:
		verdict = "PRACTICE: " + ("PASS" if outcome.passed else "STRIKE")
	_stamp_label.setup(verdict, ink, 30 if not practice else 24, -0.16)
	_stamp_label.size = _stamp_label.custom_minimum_size
	# In the empty column to the right of Morgan's comments, clear of the form fields.
	_stamp_label.position = Vector2(SHEET.x - _stamp_label.size.x - 24, 178)

	for c in _stats.get_children():
		c.queue_free()
	var pct := roundi(float(summary.score) * 100.0)
	_stats.add_child(_stat("Score", "%d%%" % pct, not outcome.passed, "Pass mark %d%%" % roundi(Career.PASS_SCORE * 100.0)))
	_stats.add_child(_stat("Stars", "%d / %d" % [int(summary.stars), int(summary.max_stars)], false, ""))
	_stats.add_child(_stat("SLA breaches", str(summary.sla_breaches), summary.sla_breaches > 0, ""))
	_stats.add_child(_stat("Response mistakes", str(summary.response_mistakes), summary.response_mistakes > 0, ""))

	var soft := Style.hex(Style.INK_SOFT)
	var red := Style.hex(Style.STAMP_RED)
	var t := ""
	if not outcome.passed and str(outcome.reason) != "":
		t += "[color=#%s][b]Why it's a strike:[/b] %s[/color]\n\n" % [red, Style.esc(outcome.reason)]
	for id: String in outcome.get("new_commendations", []):
		var c: Dictionary = Commendations.info(id)
		t += "[color=#%s][b]Commendation: %s.[/b] %s[/color]\n" % [Style.hex(Style.STAMP_GREEN), Style.esc(c.name), Style.esc(c.desc)]
	if not (outcome.get("new_commendations", []) as Array).is_empty():
		t += "\n"
	var case: Dictionary = outcome.get("case", {})
	if not case.is_empty():
		t += "[b]Case file:[/b] %d of %d right.\n\n" % [int(case.right), int(case.of)]
	t += "[b]Tonight's incidents[/b]\n"
	for r: Dictionary in summary.incidents:
		var stars := ""
		for i in 3:
			stars += "★" if i < int(r.star_count) else "☆"
		var call := "Left open for the day shift" if r.get("unfinished", false) else (
			"Right call" if r.correct else "Wrong call: it was %s" % CaseSession.CLASSIFICATION_LABELS.get(r.truth, r.truth))
		var hints := int(r.get("hints", 0))
		var hint_note := "" if hints == 0 else ", %d hint%s" % [hints, "" if hints == 1 else "s"]
		t += "%s   [b]%s[/b]   %s   [color=#%s]%s, %d of %d points%s[/color]\n" % [
			Style.mono(Style.esc(r.incident_id), 13), Style.esc(r.title), stars, red if not r.correct else soft,
			call, int(r.points), int(r.max_points), hint_note]
		if str(r.get("lead_line", "")) != "":
			t += "[i][color=#%s]\"%s\"[/color][/i]\n" % [soft, Style.esc(r.lead_line)]
		t += "[font_size=6] [/font_size]\n"
	var carried: Dictionary = outcome.get("flags_set", {})
	if not carried.is_empty():
		t += "[b]Carried into the next nights[/b]\n"
		for f: String in carried:
			if str(carried[f]) != "":
				t += "■  %s\n" % Style.esc(carried[f])
		t += "\n"
	if outcome.get("waiting", false):
		t += "[i][color=#%s]That's the last night built so far. Your week is kept on file; the next nights arrive in later updates.[/color][/i]" % soft
	_body.text = t

	for c in _strikes.get_children():
		c.queue_free()
	for i in Career.STRIKES_TO_FIRE:
		var box: Control = WeekView._Box.new()
		box.crossed = i < int(outcome.strikes)
		_strikes.add_child(box)
	_continue.text = "Clear your desk" if outcome.fired else ("Celebrate" if outcome.promoted else "Go home")
	if practice:
		_continue.text = "Back to the rota"
	visible = true


## A boxed form field with a big value; red ink when it counts against you.
func _stat(title: String, value: String, bad: bool, note: String) -> Control:
	var p := PanelContainer.new()
	var sb := Style.box(Color.TRANSPARENT, Style.INK_SOFT, 1, 8, 1)
	sb.content_margin_left = 10
	sb.content_margin_right = 14
	p.add_theme_stylebox_override("panel", sb)
	var v := Style.vbox(0)
	v.add_child(Style.form_label(title))
	v.add_child(Style.ink(value, 22, Style.STAMP_RED if bad else Style.INK, "ui_heavy"))
	if note != "":
		v.add_child(Style.ink(note, 11, Style.PENCIL))
	p.add_child(v)
	return p
