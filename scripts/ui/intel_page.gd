extends Control
## Threat intel (from night 3): look up an IP address, domain, email address or file name.
## Shows what outside feeds and IT's notes say about it, and where it appears in tonight's
## logs, with a shortcut to search them.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")

signal search_requested(query: String)

const VERDICT_COLORS := {"Malicious": Style.RED, "Suspicious": Style.AMBER, "Unknown": Style.MUTED,
	"Benign": Style.OK, "Internal": Style.BLUE}

var session: CaseSession
var last: Dictionary = {}
var _input: LineEdit
var _result: VBoxContainer
var _recent: VBoxContainer
var _recent_values: Array = []


func setup(s: CaseSession) -> void:
	session = s
	var root := Style.vbox(14)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var titles := Style.vbox(2)
	titles.add_child(Style.label("Threat intel", 22, Style.TEXT, true))
	titles.add_child(Style.label("Reputation from five outside feeds, plus Halden & Rowe's own notes.", 13, Style.MUTED))
	root.add_child(titles)
	var search := Style.hbox(8)
	_input = LineEdit.new()
	_input.placeholder_text = "An IP address, domain, email address or file name"
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input.add_theme_font_override("font", Style.font("mono"))
	_input.add_theme_font_size_override("font_size", 15)
	_input.text_submitted.connect(func(t: String) -> void: lookup(t))
	search.add_child(_input)
	var go := Style.button("Look up", true)
	go.custom_minimum_size = Vector2(110, 0)
	go.pressed.connect(func() -> void: lookup(_input.text))
	search.add_child(go)
	root.add_child(search)
	var body := Style.hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var card := Style.surface(16)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_result = Style.vbox(10)
	card.add_child(_result)
	body.add_child(card)
	var side := Style.surface(14)
	side.custom_minimum_size = Vector2(280, 0)
	var sv := Style.vbox(8)
	sv.add_child(Style.heading("Recent lookups"))
	_recent = Style.vbox(4)
	sv.add_child(_recent)
	side.add_child(sv)
	body.add_child(side)
	_show_empty()


## Looks a value up and shows the result.
func lookup(value: String) -> Dictionary:
	_input.text = value.strip_edges()
	last = session.intel_lookup(value)
	if last.value == "":
		_show_empty()
		return last
	_recent_values.erase(last.value)
	_recent_values.push_front(last.value)
	_fill_recent()
	_fill_result()
	return last


func _show_empty() -> void:
	for c in _result.get_children():
		c.queue_free()
	var l := Style.label("Look something up: an address from an alert, a domain from an email, a file from a device's events.", 14, Style.FAINT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.add_child(l)


func _fill_recent() -> void:
	for c in _recent.get_children():
		c.queue_free()
	for v: String in _recent_values.slice(0, 10):
		var b := Button.new()
		b.text = v
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.tooltip_text = v
		b.add_theme_font_override("font", Style.font("mono"))
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", Style.MUTED)
		var value := v
		b.pressed.connect(func() -> void: lookup(value))
		_recent.add_child(b)


func _fill_result() -> void:
	for c in _result.get_children():
		c.queue_free()
	var head := Style.hbox(10)
	var value := Style.label(last.value, 20, Style.TEXT)
	value.add_theme_font_override("font", Style.font("mono_bold"))
	value.clip_text = true
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(value)
	if last.found:
		var e: Dictionary = last.entry
		head.add_child(Style.pill(str(e.type), Style.MUTED))
		head.add_child(Style.pill(str(e.verdict), VERDICT_COLORS.get(e.verdict, Style.MUTED), true))
	_result.add_child(head)
	if not last.found:
		var l := Style.label("No intel on this indicator. Not every indicator is known, and that doesn't make it safe.", 14, Style.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_result.add_child(l)
	else:
		var e: Dictionary = last.entry
		if str(last.note) != "":
			_result.add_child(Style.label(last.note, 12, Style.FAINT))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 18)
		grid.add_theme_constant_override("v_separation", 6)
		for pair: Array in [["First seen", str(e.get("first_seen", "")) if str(e.get("first_seen", "")) != "" else "n/a"],
				["Listed by", "%d of 5 feeds" % int(e.get("feeds", 0))],
				["Tags", ", ".join(PackedStringArray(e.get("tags", [])))]]:
			grid.add_child(Style.label(pair[0], 13, Style.MUTED))
			grid.add_child(Style.label(pair[1], 14, Style.TEXT))
		_result.add_child(grid)
		var summary := Style.label(str(e.summary), 15, Style.TEXT)
		summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_result.add_child(summary)
	_result.add_child(HSeparator.new())
	_result.add_child(Style.heading("In tonight's logs"))
	var hits: Array = last.hits
	if hits.is_empty():
		_result.add_child(Style.label("Not found in any table so far.", 14, Style.MUTED))
		return
	for h: Dictionary in hits.slice(0, 5):
		_result.add_child(Style.label("%s, %s: %d %s" % [h.table, h.column, int(h.count), "row" if int(h.count) == 1 else "rows"], 14, Style.TEXT))
	var top: Dictionary = hits[0]
	var q := '%s | where %s contains "%s" | order by TimeGenerated desc' % [top.table, top.column, last.value] \
		if (session.tables[top.table].columns as Array).has("TimeGenerated") \
		else '%s | where %s contains "%s"' % [top.table, top.column, last.value]
	var b := Style.button("Search %s for it" % top.table)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func() -> void: search_requested.emit(q))
	_result.add_child(b)
