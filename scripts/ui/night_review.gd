extends ColorRect
## Morgan's end-of-shift review: the verdict on the night (passed or a strike), the
## numbers behind it, a line on each incident, and what carries over to the next nights.

const Style := preload("res://scripts/ui/style.gd")
const Career := preload("res://scripts/case/career.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")
const Sprites := preload("res://scripts/room/pixel_sprites.gd")

signal continue_requested

var last_outcome: Dictionary = {}
var _bar_title: Label
var _speech: RichTextLabel
var _stamp: PanelContainer
var _stamp_label: Label
var _stats: HBoxContainer
var _body: RichTextLabel
var _strikes: HBoxContainer
var _continue: Button


func setup() -> void:
	color = Color(0, 0, 0, 0.78)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var win := Style.surface(0)
	win.custom_minimum_size = Vector2(940, 640)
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

	var top := Style.hbox(18)
	var portrait := TextureRect.new()
	portrait.texture = Sprites.sprite_texture(Sprites.MORGAN, Sprites.MORGAN_PAL)
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(72, 150)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Style.box(Color("1f2534"), Style.BORDER, 6, 8))
	frame.add_child(portrait)
	top.add_child(frame)
	var say := Style.vbox(6)
	say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	say.add_child(Style.label("Morgan Reyes  ·  SOC Shift Lead", 13, Style.ACCENT, true))
	_speech = Style.rich("", false)
	_speech.add_theme_font_size_override("normal_font_size", 17)
	say.add_child(_speech)
	_stats = Style.hbox(18)
	say.add_child(_stats)
	top.add_child(say)
	# Containers reset their children's rotation, so the tilted stamp sits in a plain Control.
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(230, 120)
	top.add_child(holder)
	_stamp = PanelContainer.new()
	_stamp_label = Style.label("", 22, Style.TEXT, true)
	_stamp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp.add_child(_stamp_label)
	_stamp.rotation = -0.12
	holder.add_child(_stamp)
	var place := func() -> void:
		_stamp.reset_size()
		_stamp.pivot_offset = _stamp.size / 2.0
		_stamp.position = (holder.size - _stamp.size) / 2.0
	holder.resized.connect(place)
	_stamp.resized.connect(place)
	v.add_child(top)
	v.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body = Style.rich()
	scroll.add_child(_body)
	v.add_child(scroll)

	var buttons := Style.hbox(8)
	buttons.add_child(Style.label("Strikes", 13, Style.MUTED, true))
	_strikes = Style.hbox(6)
	buttons.add_child(_strikes)
	buttons.add_child(Style.spacer())
	_continue = Style.button("", true)
	_continue.custom_minimum_size = Vector2(180, 40)
	_continue.pressed.connect(func() -> void: continue_requested.emit())
	buttons.add_child(_continue)
	v.add_child(buttons)


## outcome: Career.record_night(); summary: CaseSession.night_summary().
func show_review(outcome: Dictionary, summary: Dictionary, analyst: String) -> void:
	last_outcome = outcome
	var n: Dictionary = outcome.night
	_bar_title.text = "End-of-shift review  ·  Night %d  ·  %s" % [int(n.get("number", 0)), str(n.get("date", ""))]
	_speech.text = Style.esc(Career.review_line(outcome, analyst))

	var stamp_text := "NIGHT PASSED"
	var stamp_color := Style.ACCENT
	if outcome.fired:
		stamp_text = "DISMISSED"
		stamp_color = Style.RED
	elif outcome.promoted:
		stamp_text = "PROMOTED"
		stamp_color = Style.GOLD
	elif outcome.strike:
		stamp_text = "STRIKE %d" % int(outcome.strikes)
		stamp_color = Style.RED
	_stamp_label.text = stamp_text
	_stamp_label.add_theme_color_override("font_color", stamp_color)
	_stamp.add_theme_stylebox_override("panel", Style.box(Color(stamp_color, 0.08), stamp_color, 4, 12, 3))

	for c in _stats.get_children():
		c.queue_free()
	var score_pct := roundi(float(summary.score) * 100.0)
	_stats.add_child(_stat("Score", "%d%%" % score_pct, Style.ACCENT if outcome.passed else Style.RED,
		"pass mark %d%%" % roundi(Career.PASS_SCORE * 100.0)))
	_stats.add_child(_stat("Stars", "%d / %d" % [int(summary.stars), int(summary.max_stars)], Style.GOLD, ""))
	_stats.add_child(_stat("SLA breaches", str(summary.sla_breaches), Style.RED if summary.sla_breaches > 0 else Style.TEXT, ""))
	_stats.add_child(_stat("Response mistakes", str(summary.response_mistakes),
		Style.RED if summary.response_mistakes > 0 else Style.TEXT, ""))

	var muted := Style.hex(Style.MUTED)
	var t := ""
	if not outcome.passed and str(outcome.reason) != "":
		t += "[color=#%s][b]Why it's a strike:[/b] %s[/color]\n\n" % [Style.hex(Style.RED), Style.esc(outcome.reason)]
	t += "[b]Tonight's incidents[/b]\n"
	for r: Dictionary in summary.incidents:
		var stars := ""
		for i in 3:
			stars += "★" if i < int(r.star_count) else "☆"
		var verdict := "Left open for the day shift" if r.get("unfinished", false) else (
			"Right call" if r.correct else "Wrong call: it was %s" % CaseSession.CLASSIFICATION_LABELS.get(r.truth, r.truth))
		t += "[color=#%s]%s[/color]  [b]%s[/b]  %s\n" % [Style.hex(Style.GOLD), stars, Style.esc(r.incident_id), Style.esc(r.title)]
		t += "[color=#%s]%s · %d / %d points[/color]\n" % [muted, verdict, int(r.points), int(r.max_points)]
		if str(r.get("lead_line", "")) != "":
			t += "[i]\"%s\"[/i]\n" % Style.esc(r.lead_line)
		t += "\n"
	var carried: Dictionary = outcome.get("flags_set", {})
	if not carried.is_empty():
		t += "[b]Carried into the next nights[/b]\n"
		for f: String in carried:
			if str(carried[f]) != "":
				t += "[color=#%s]●[/color]  %s\n" % [Style.hex(Style.AMBER), Style.esc(carried[f])]
		t += "\n"
	if outcome.get("waiting", false):
		t += "[color=#%s]That's the last night built so far. Your week is saved; the next nights arrive in later updates.[/color]" % muted
	_body.text = t

	for c in _strikes.get_children():
		c.queue_free()
	for i in Career.STRIKES_TO_FIRE:
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(16, 16)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var on := i < int(outcome.strikes)
		dot.add_theme_stylebox_override("panel", Style.box(Style.RED if on else Color.TRANSPARENT, Style.RED if on else Style.FAINT, 8, 0, 2))
		_strikes.add_child(dot)
	_continue.text = "Clear your desk" if outcome.fired else ("Celebrate  →" if outcome.promoted else "Go home  →")
	visible = true


func _stat(title: String, value: String, color: Color, note: String) -> Control:
	var v := Style.vbox(0)
	v.add_child(Style.label(title.to_upper(), 11, Style.MUTED, true))
	v.add_child(Style.label(value, 22, color, true))
	if note != "":
		v.add_child(Style.label(note, 11, Style.FAINT))
	return v
