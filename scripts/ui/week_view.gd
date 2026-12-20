extends ColorRect
## The night rota: a printed sheet pinned to the wall of the SOC. One ruled row per
## night (result stamps, scores, notes), your details as form fields, the strikes boxes,
## and a note from Morgan. Shown when the game starts and after every night.

const Style := preload("res://scripts/ui/style.gd")
const Career := preload("res://scripts/case/career.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")
const Stamp := preload("res://scripts/ui/stamp.gd")
const Seal := preload("res://scripts/ui/seal.gd")
const Commendations := preload("res://scripts/case/commendations.gd")

signal start_requested
signal new_week_requested
signal settings_requested
signal board_requested
signal practice_requested(night_index: int)

const SHEET := Vector2(1040, 600)
const COLS := [64, 108, 196, 150, 72, 72]  # night, date, shift, result, score, stars; notes take the rest

var career: Career
var _sheet_body: VBoxContainer
var _over_stamp: Stamp
var _start: Button
var _new_week: Button
var _confirming := false


func setup(c: Career) -> void:
	career = c
	color = Style.NIGHT
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	# A faint pool of light on the wall behind the sheet.
	var glow := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(Style.NIGHT_2, 1.0))
	grad.set_color(1, Color(Style.NIGHT, 1.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.42)
	tex.fill_to = Vector2(1.05, 1.05)
	glow.texture = tex
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := Style.vbox(22)
	center.add_child(col)

	var holder := Control.new()
	holder.custom_minimum_size = SHEET
	col.add_child(holder)
	var sheet := Style.paper_sheet(30)
	sheet.size = SHEET
	holder.add_child(sheet)
	_sheet_body = Style.vbox(10)
	sheet.add_child(_sheet_body)
	_over_stamp = Stamp.new()
	holder.add_child(_over_stamp)
	var pin := _Pin.new()
	pin.position = Vector2(SHEET.x / 2.0 - 9, -9)
	holder.add_child(pin)

	var buttons := Style.hbox(12)
	var settings := Style.paper_button("Settings")
	settings.add_theme_color_override("font_color", Style.PAPER)
	settings.add_theme_color_override("font_hover_color", Style.PAPER)
	settings.add_theme_stylebox_override("normal", Style.box(Color.TRANSPARENT, Color(Style.PAPER, 0.4), 2, 10, 1))
	settings.add_theme_stylebox_override("hover", Style.box(Color(Style.PAPER, 0.08), Color(Style.PAPER, 0.7), 2, 10, 1))
	settings.custom_minimum_size = Vector2(0, 46)
	settings.pressed.connect(func() -> void: settings_requested.emit())
	buttons.add_child(settings)
	if not career.clues.is_empty():
		var board := Style.paper_button("Case board")
		for k: String in ["font_color", "font_hover_color"]:
			board.add_theme_color_override(k, Style.PAPER)
		board.add_theme_stylebox_override("normal", settings.get_theme_stylebox("normal"))
		board.add_theme_stylebox_override("hover", settings.get_theme_stylebox("hover"))
		board.custom_minimum_size = Vector2(0, 46)
		board.pressed.connect(func() -> void: board_requested.emit())
		buttons.add_child(board)
	buttons.add_child(Style.spacer())
	_new_week = Style.paper_button("Start a new week")
	_new_week.add_theme_color_override("font_color", Style.PAPER)
	_new_week.add_theme_color_override("font_hover_color", Style.PAPER)
	_new_week.add_theme_stylebox_override("normal", Style.box(Color.TRANSPARENT, Color(Style.PAPER, 0.4), 2, 10, 1))
	_new_week.add_theme_stylebox_override("hover", Style.box(Color(Style.PAPER, 0.08), Color(Style.PAPER, 0.7), 2, 10, 1))
	_new_week.custom_minimum_size = Vector2(0, 46)
	_new_week.pressed.connect(_on_new_week)
	buttons.add_child(_new_week)
	_start = Style.paper_button("", true)
	_start.custom_minimum_size = Vector2(230, 46)
	_start.add_theme_font_size_override("font_size", 17)
	_start.pressed.connect(_on_start)
	buttons.add_child(_start)
	col.add_child(buttons)
	refresh()


func refresh() -> void:
	_confirming = false
	for c in _sheet_body.get_children():
		c.queue_free()
	var b := _sheet_body
	b.add_child(Style.letterhead("FORM SOC-07"))
	b.add_child(Style.rule(Style.INK, 2))

	var title := Style.hbox(14)
	title.add_child(Style.ink("Night rota", 34, Style.INK, "ui_heavy"))
	var dates := Style.ink(str(career.campaign.get("dates", "")), 17, Style.INK_SOFT)
	dates.size_flags_vertical = Control.SIZE_SHRINK_END
	title.add_child(dates)
	b.add_child(title)

	var fields := Style.hbox(26)
	var week := career.has_week()
	fields.add_child(Style.form_field("Analyst", career.username if week else "", 170))
	fields.add_child(Style.form_field("Difficulty", CaseSession.MODE_LABELS.get(career.mode, career.mode) if week else "", 120))
	fields.add_child(Style.form_field("Clock", ("Running" if career.timed else "Relaxed") if week else "", 110))
	fields.add_child(Style.form_field("Goal", str(career.campaign.get("promotion", "Tier 2 analyst")), 170))
	var strikes := Style.vbox(4)
	strikes.add_child(Style.form_label("Strikes"))
	var boxes := Style.hbox(6)
	for i in Career.STRIKES_TO_FIRE:
		var box := _Box.new()
		box.crossed = i < career.strikes
		boxes.add_child(box)
	strikes.add_child(boxes)
	fields.add_child(strikes)
	b.add_child(fields)

	var table := Style.vbox(0)
	table.add_child(_row(["Night", "Date", "Shift", "Result", "Score", "Stars", "Notes"], true))
	var head_gap := Control.new()
	head_gap.custom_minimum_size = Vector2(0, 5)
	table.add_child(head_gap)
	table.add_child(Style.rule(Style.INK, 2))
	for i in career.nights.size():
		table.add_child(_night_row(i))
		table.add_child(Style.rule())
	b.add_child(table)

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_child(fill)
	b.add_child(_commendations_row())
	var note := Style.ink(note(), 15, Style.INK, "ui_italic")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_child(note)

	_over_stamp.visible = career.status in ["fired", "promoted", "finished"]
	if career.status == "fired":
		_over_stamp.setup("DISMISSED", Style.STAMP_RED, 54, -0.14)
	elif career.status == "promoted":
		_over_stamp.setup("PROMOTED", Style.STAMP_GREEN, 54, -0.14)
	elif career.status == "finished":
		_over_stamp.setup("NOT THIS TIME", Style.STAMP_RED, 44, -0.14)
	_over_stamp.size = _over_stamp.custom_minimum_size
	_over_stamp.position = Vector2(SHEET.x - _over_stamp.size.x - 40, 74)

	_new_week.visible = career.has_week() and career.status == "active" and career.current > 0
	_new_week.text = "Start a new week"
	_start.disabled = false
	match career.status:
		"fired", "promoted", "finished":
			_start.text = "Start a new week"
		_:
			if career.is_playable():
				_start.text = "Start night %d" % int(career.night().number)
			else:
				_start.text = "Night %d isn't built yet" % (career.current + 1)
				_start.disabled = true


## The commendations strip: every seal, inked once earned. Hover for what each one is.
func _commendations_row() -> Control:
	var row := Style.hbox(8)
	var label := Style.vbox(0)
	label.add_child(Style.form_label("Commendations"))
	label.add_child(Style.ink("%d of %d" % [career.commendations.size(), Commendations.LIST.size()], 13, Style.INK_SOFT))
	label.custom_minimum_size = Vector2(128, 0)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	for c: Dictionary in Commendations.LIST:
		var seal := Seal.new()
		var got: bool = career.commendations.has(c.id)
		var tip := "%s\n%s" % [c.name, c.desc]
		if got:
			tip += "\nEarned on night %d." % int(career.commendations[c.id])
		seal.setup(c.mark, got, tip)
		row.add_child(seal)
	return row


## Morgan's handwritten note at the foot of the rota.
const DAY_NAMES := {"Mon": "Monday", "Tue": "Tuesday", "Wed": "Wednesday", "Thu": "Thursday", "Fri": "Friday",
	"Sat": "Saturday", "Sun": "Sunday"}


## Morgan's handwritten note under the rota: a welcome for a fresh week, then a word on how
## the last night went and what it means for tonight.
func note() -> String:
	var who := career.username if career.has_week() else "new starter"
	match career.status:
		"fired":
			return "Sorry it didn't work out, %s. Clear your desk before the day shift comes in. M. Reyes" % who
		"promoted":
			return "Tier 2 suits you, %s. Drinks on me. M. Reyes" % who
		"finished":
			return "You got through the week, %s, but Monday night got away from us. Next rota, we go again. M. Reyes" % who
	if career.waiting_for_content():
		return "That's every night we've rostered so far, %s. The rest of the week is still being planned, and your sheet is kept on file. M. Reyes" % who
	if career.results.is_empty():
		var strike_rule := "the second one ends it" if Career.STRIKES_TO_FIRE == 2 else "strike %d ends it" % Career.STRIKES_TO_FIRE
		var hello := "Welcome to nights, %s." % who if career.has_week() else "Welcome to nights."
		return "%s Five of them, then we talk about Tier 2. I review every night in the morning. A bad night is a strike, and %s. M. Reyes" % [hello, strike_rule]
	var last: Dictionary = career.results[-1]
	var day: String = DAY_NAMES.get(str(last.get("date", "")).get_slice(" ", 0), "Last night")
	var left := Career.STRIKES_TO_FIRE - career.strikes
	var text := ""
	if last.get("strike", false):
		var why := "you left everything for the day shift. " if _all_open(last) else ""
		text = "%s was a strike, %s: %s" % [day, who, why]
		text += "One more and it's out of my hands, so take tonight carefully." if left == 1 else "%d more and it's out of my hands." % left
	else:
		match str(last.get("grade", "")):
			"excellent":
				text = "%s was excellent, %s. More of the same tonight, please." % [day, who]
			"good":
				text = "Solid work on %s, %s. Tonight asks a bit more of you." % [day, who]
			_:
				text = "You got through %s, %s, just. Read your debriefs before you start tonight." % [day, who]
		if left == 1:
			text += " You're still on one strike, so no slips."
	return text + " M. Reyes"


static func _all_open(r: Dictionary) -> bool:
	var n := (r.get("incidents", []) as Array).size()
	return n > 0 and int(r.get("unfinished", 0)) == n


func _row(cells: Array, header := false) -> Control:
	var h := Style.hbox(0)
	for i in cells.size():
		var cell: Control = cells[i] if cells[i] is Control else (
			Style.form_label(str(cells[i]), Style.INK_SOFT) if header else Style.ink(str(cells[i]), 15))
		if i < COLS.size():
			cell.custom_minimum_size.x = COLS[i]
		else:
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(cell)
	return h


func _night_row(i: int) -> Control:
	var n: Dictionary = career.nights[i]
	var result: Dictionary = {}
	for r: Dictionary in career.results:
		if int(r.night) == i:
			result = r
	var built := str(n.get("shift", "")) != ""
	var tonight: bool = i == career.current and career.is_playable()
	var dash := func() -> Label: return Style.ink("—", 15, Style.PENCIL)
	var cells: Array = [Style.ink(str(int(n.number)), 15, Style.INK, "mono"), Style.ink(str(n.date), 15, Style.INK_SOFT)]
	cells.append(Style.ink(str(n.title) if built else "In development", 15,
		Style.INK if built else Style.PENCIL, "ui_bold" if built else "ui_italic"))
	var note := ""
	if not result.is_empty():
		var stamp := Stamp.new()
		stamp.setup("PASSED" if result.passed else "STRIKE", Style.STAMP_GREEN if result.passed else Style.STAMP_RED, 14, -0.05)
		stamp.left = true
		cells.append(stamp)
		cells.append(Style.ink("%d%%" % roundi(float(result.score) * 100.0), 15, Style.INK, "mono"))
		cells.append(Style.ink("%d/%d" % [int(result.stars), int(result.max_stars)], 15, Style.INK, "mono"))
		note = _result_note(result)
	elif tonight:
		cells.append(Style.ink("Tonight", 15, Style.INK, "ui_heavy"))
		cells.append(dash.call())
		cells.append(dash.call())
		note = str(n.get("teaser", ""))
	else:
		for k in 3:
			cells.append(dash.call())
	var notes := Style.ink(note, 13, Style.INK_SOFT, "ui_italic" if tonight else "ui")
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not result.is_empty() and built and career.has_week():
		# A played night can be replayed for practice: no strikes, nothing saved.
		var cell := Style.hbox(8)
		cell.add_child(notes)
		var replay := Style.paper_button("Practise")
		replay.add_theme_font_size_override("font_size", 12)
		for st: String in ["normal", "hover", "pressed"]:
			var sb: StyleBoxFlat = replay.get_theme_stylebox(st).duplicate()
			sb.set_content_margin_all(4)
			sb.content_margin_left = 8
			sb.content_margin_right = 8
			replay.add_theme_stylebox_override(st, sb)
		replay.tooltip_text = "Replay this night for practice. No strikes, and nothing is saved."
		replay.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var idx := i
		replay.pressed.connect(func() -> void: practice_requested.emit(idx))
		cell.add_child(replay)
		cells.append(cell)
	else:
		cells.append(notes)
	var row := PanelContainer.new()
	var sb := Style.box(Style.HIGHLIGHTER if tonight else Color.TRANSPARENT, Color.TRANSPARENT, 1, 0)
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.content_margin_left = 4
	row.add_theme_stylebox_override("panel", sb)
	row.custom_minimum_size = Vector2(0, 50)
	row.add_child(_row(cells))
	return row


static func _result_note(r: Dictionary) -> String:
	if not r.passed:
		return str(r.reason)
	return {"excellent": "Excellent night.", "good": "Good night.", "pass": "Scraped through."}.get(str(r.grade), "")


func _on_start() -> void:
	if career.status in ["fired", "promoted", "finished"]:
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


## A drawing pin holding the rota to the wall.
class _Pin extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(18, 18)
		size = Vector2(18, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_circle(Vector2(10, 11), 8.0, Color(0, 0, 0, 0.35))
		draw_circle(Vector2(9, 9), 8.0, Color("a83a2c"))
		draw_circle(Vector2(9, 9), 5.0, Color("c4513f"))
		draw_circle(Vector2(7, 7), 2.0, Color(1, 1, 1, 0.55))


## A printed tick box; crossed in red ink for a strike.
class _Box extends Control:
	var crossed := false

	func _init() -> void:
		custom_minimum_size = Vector2(22, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2(1, 1), size - Vector2(2, 2))
		draw_rect(r, Color("24262e"), false, 1.5)
		if crossed:
			var red := Color("c0392b")
			draw_line(r.position + Vector2(3, 3), r.end - Vector2(3, 3), red, 2.5)
			draw_line(Vector2(r.end.x - 3, r.position.y + 3), Vector2(r.position.x + 3, r.end.y - 3), red, 2.5)
