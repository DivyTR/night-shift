extends ColorRect
## The night rota: the five nights of the week, how each one went, your strikes, and the
## way into tonight's shift. Shown when the game starts and after every night.

const Style := preload("res://scripts/ui/style.gd")
const Career := preload("res://scripts/case/career.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")

signal start_requested
signal new_week_requested

var career: Career
var _cards: HBoxContainer
var _who: Label
var _strikes: HBoxContainer
var _banner: Label
var _start: Button
var _new_week: Button
var _confirming := false


func setup(c: Career) -> void:
	career = c
	color = Color("070a10")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 64)
	for side: String in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 44)
	add_child(m)
	var v := Style.vbox(14)
	m.add_child(v)

	v.add_child(Style.label("HALDEN & ROWE  ·  SECURITY OPERATIONS CENTRE", 13, Style.ACCENT, true))
	var title := Style.hbox(14)
	title.add_child(Style.label("Night rota", 34, Style.TEXT, true))
	var dates := Style.label(str(career.campaign.get("dates", "")), 16, Style.MUTED)
	dates.size_flags_vertical = Control.SIZE_SHRINK_END
	title.add_child(dates)
	v.add_child(title)
	var goal := Style.label(("Five nights on the night shift. Get through them for promotion to %s. Each morning "
		+ "Morgan Reyes, your shift lead, reviews your night: a bad night is a strike, and strike %d ends your time "
		+ "on the team.") % [str(career.campaign.get("promotion", "Tier 2 analyst")), Career.STRIKES_TO_FIRE], 15, Style.MUTED)
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(goal)

	var info := Style.hbox(12)
	_who = Style.label("", 14, Style.TEXT)
	info.add_child(_who)
	info.add_child(Style.spacer())
	info.add_child(Style.label("Strikes", 14, Style.MUTED, true))
	_strikes = Style.hbox(6)
	info.add_child(_strikes)
	v.add_child(info)

	_cards = Style.hbox(12)
	_cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_cards)

	_banner = Style.label("", 15, Style.TEXT, true)
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_banner)

	var buttons := Style.hbox(10)
	buttons.add_child(Style.spacer())
	_new_week = Style.button("Start a new week")
	_new_week.pressed.connect(_on_new_week)
	buttons.add_child(_new_week)
	_start = Style.button("", true)
	_start.custom_minimum_size = Vector2(220, 44)
	_start.add_theme_font_size_override("font_size", 16)
	_start.pressed.connect(_on_start)
	buttons.add_child(_start)
	v.add_child(buttons)
	refresh()


func refresh() -> void:
	_confirming = false
	if career.has_week():
		_who.text = "Analyst %s  ·  %s  ·  %s clock" % [career.username, CaseSession.MODE_LABELS.get(career.mode, career.mode),
			"running" if career.timed else "relaxed"]
	else:
		_who.text = "New week. You'll sign in at your laptop and choose a difficulty."
	for c in _strikes.get_children():
		c.queue_free()
	for i in Career.STRIKES_TO_FIRE:
		_strikes.add_child(_dot(i < career.strikes))
	for c in _cards.get_children():
		c.queue_free()
	for i in career.nights.size():
		_cards.add_child(_card(i))

	_new_week.visible = career.has_week() and career.status == "active" and career.current > 0
	_new_week.text = "Start a new week"
	_start.disabled = false
	_banner.add_theme_color_override("font_color", Style.TEXT)
	match career.status:
		"fired":
			_banner.text = "Dismissed after night %d with %d strikes." % [career.current, career.strikes]
			_banner.add_theme_color_override("font_color", Style.RED)
			_start.text = "Start a new week"
		"promoted":
			_banner.text = "Promoted to %s. Well done." % str(career.campaign.get("promotion", "Tier 2 analyst"))
			_banner.add_theme_color_override("font_color", Style.GOLD)
			_start.text = "Start a new week"
		_:
			if career.is_playable():
				var n: Dictionary = career.night()
				_banner.text = "Tonight: night %d, %s." % [int(n.number), n.date]
				_start.text = "Start night %d  →" % int(n.number)
			else:
				_banner.text = ("That's every night built so far. Your progress is saved in this browser; "
					+ "the remaining nights arrive in later updates.")
				_banner.add_theme_color_override("font_color", Style.AMBER)
				_start.text = "Night %d isn't built yet" % (career.current + 1)
				_start.disabled = true


func _dot(filled: bool) -> Control:
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(18, 18)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.add_theme_stylebox_override("panel", Style.box(Style.RED if filled else Color.TRANSPARENT,
		Style.RED if filled else Style.FAINT, 9, 0, 2))
	return dot


func _card(i: int) -> Control:
	var n: Dictionary = career.nights[i]
	var result: Dictionary = {}
	for r: Dictionary in career.results:
		if int(r.night) == i:
			result = r
	var built := str(n.get("shift", "")) != ""
	var tonight: bool = i == career.current and career.is_playable()
	var border := Style.BORDER
	if tonight:
		border = Style.ACCENT
	elif not result.is_empty():
		border = Style.ACCENT_DIM if result.passed else Color(Style.RED, 0.7)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Style.box(Style.BG_SURFACE if built else Color("0d1117"), border, 8, 14,
		2 if tonight else 1))
	var v := Style.vbox(6)
	card.add_child(v)
	v.add_child(Style.label("NIGHT %d" % int(n.number), 12, Style.ACCENT if tonight else Style.MUTED, true))
	v.add_child(Style.label(str(n.date), 13, Style.MUTED))
	var title := Style.label(str(n.title) if built else "In development", 17, Style.TEXT if built else Style.FAINT, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(title)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	v.add_child(gap)
	if not result.is_empty():
		v.add_child(Style.pill("PASSED" if result.passed else "STRIKE", Style.ACCENT if result.passed else Style.RED, true))
		v.add_child(Style.label("Score %d%%" % roundi(float(result.score) * 100.0), 14, Style.TEXT, true))
		v.add_child(Style.label("★ %d / %d" % [int(result.stars), int(result.max_stars)], 14, Style.GOLD))
		var note := Style.label(_grade_text(result), 12, Style.MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(note)
	elif tonight:
		v.add_child(Style.pill("TONIGHT", Style.ACCENT, true))
		var teaser := Style.label(str(n.get("teaser", "")), 12, Style.MUTED)
		teaser.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(teaser)
	elif built:
		v.add_child(Style.label("Coming up", 13, Style.FAINT))
	else:
		v.add_child(Style.label("Not built yet", 13, Style.FAINT))
	return card


static func _grade_text(r: Dictionary) -> String:
	if not r.passed:
		return str(r.reason)
	return {"excellent": "Excellent night.", "good": "Good night.", "pass": "Scraped through."}.get(str(r.grade), "")


func _on_start() -> void:
	if career.status in ["fired", "promoted"]:
		new_week_requested.emit()
		return
	if career.is_playable():
		start_requested.emit()


func _on_new_week() -> void:
	if not _confirming:
		_confirming = true
		_new_week.text = "Wipe this week? Click again"
		return
	new_week_requested.emit()
