extends Control
## Desk-mode prototype: one screen with the alert, handover, schema, query terminal,
## results table, and the close-case and debrief overlays.

const CaseSession := preload("res://scripts/case/case_session.gd")
const CASE_PATH := "res://data/cases/case01.json"

const C_BG := Color("0d1117")
const C_PANEL := Color("161b22")
const C_BORDER := Color("30363d")
const C_TEXT := Color("c9d1d9")
const C_MUTED := Color("8b949e")
const C_ACCENT := Color("3fb68b")
const C_AMBER := Color("e0a43a")
const C_RED := Color("e5534b")
const NQL_KEYWORDS := ["where", "project", "take", "limit", "order", "sort", "by", "asc", "desc",
	"distinct", "count", "and", "or", "not", "in", "contains", "startswith", "true", "false"]

var session := CaseSession.new()

var _mono: Font
var _query_edit: CodeEdit
var _results: Tree
var _status: Label
var _queries_label: Label
var _close_overlay: Control
var _debrief_overlay: Control
var _debrief_text: RichTextLabel
var _last_debrief: Dictionary = {}


func _ready() -> void:
	_mono = _make_mono_font()
	var err := session.load_from_file(CASE_PATH)
	if err != "":
		_show_fatal(err)
		return
	_build_ui()


# --- Public API (also used by tests) --------------------------------------------

func run_query(text: String) -> Dictionary:
	_query_edit.text = text
	return _on_run_pressed()


func close_with(classification: String) -> Dictionary:
	_last_debrief = session.close_case(classification)
	_close_overlay.visible = false
	_render_debrief(_last_debrief)
	_debrief_overlay.visible = true
	return _last_debrief


func status_text() -> String:
	return _status.text


func is_debrief_visible() -> bool:
	return _debrief_overlay != null and _debrief_overlay.visible


# --- Layout ------------------------------------------------------------------------

func _build_ui() -> void:
	theme = _make_theme()
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	root.add_child(_build_header())

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 0
	root.add_child(split)
	split.add_child(_build_sidebar())
	split.add_child(_build_workspace())

	_close_overlay = _build_close_overlay()
	add_child(_close_overlay)
	_debrief_overlay = _build_debrief_overlay()
	add_child(_debrief_overlay)


func _build_header() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	var title := Label.new()
	title.text = "NIGHT SHIFT"
	title.add_theme_color_override("font_color", C_ACCENT)
	title.add_theme_font_size_override("font_size", 20)
	bar.add_child(title)
	var case_label := Label.new()
	case_label.text = "Case 1 · %s" % session.data.title
	case_label.add_theme_color_override("font_color", C_TEXT)
	bar.add_child(case_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_queries_label = Label.new()
	_queries_label.add_theme_color_override("font_color", C_MUTED)
	bar.add_child(_queries_label)
	_update_query_count()
	var clock := Label.new()
	clock.text = "Shift clock %s UTC" % str(session.data.get("shift_clock", "")).substr(11, 5)
	clock.add_theme_color_override("font_color", C_AMBER)
	bar.add_child(clock)
	var close_btn := Button.new()
	close_btn.text = "Close case…"
	close_btn.pressed.connect(func() -> void: _close_overlay.visible = true)
	bar.add_child(close_btn)
	return bar


func _build_sidebar() -> Control:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	scroll.add_child(col)

	var a: Dictionary = session.data.alert
	var sev_color := C_RED if a.severity == "High" else C_AMBER
	col.add_child(_panel("ALERT %s" % a.id, (
		"[b]%s[/b]\n[color=#%s]Severity: %s[/color]\n\n[color=#%s]Time[/color]  %s\n[color=#%s]User[/color]  %s\n[color=#%s]Host[/color]  %s\n\n%s"
		% [_esc(a.rule), sev_color.to_html(false), _esc(a.severity),
		   C_MUTED.to_html(false), _esc(a.time), C_MUTED.to_html(false), _esc(a.user),
		   C_MUTED.to_html(false), _esc(a.host), _esc(a.summary)])))

	col.add_child(_panel("HANDOVER NOTE", _esc(session.data.get("handover", ""))))

	var schema := ""
	for name: String in session.tables:
		var t: Dictionary = session.tables[name]
		schema += "[url=table:%s][color=#%s][b]%s[/b][/color][/url]  [color=#%s]%d rows[/color]\n" % [
			name, C_ACCENT.to_html(false), name, C_MUTED.to_html(false), t.rows.size()]
		if t.description != "":
			schema += "[color=#%s]%s[/color]\n" % [C_MUTED.to_html(false), _esc(t.description)]
		schema += "[font_size=13]%s[/font_size]\n\n" % ", ".join(PackedStringArray(t.columns))
	schema += "[color=#%s]Click a table name to put it in the query box.[/color]" % C_MUTED.to_html(false)
	var schema_panel := _panel("TABLES", schema)
	(schema_panel.get_meta("body") as RichTextLabel).meta_clicked.connect(_on_schema_link)
	col.add_child(schema_panel)

	col.add_child(_panel("NQL QUICK REFERENCE", (
		"[font_size=13]Table | where Column == \"value\"\n"
		+ "      | where Column contains \"text\" and Other > 5\n"
		+ "      | where Column in (\"a\", \"b\")\n"
		+ "      | project ColA, ColB\n"
		+ "      | order by Column desc\n"
		+ "      | distinct Column\n"
		+ "      | count\n"
		+ "      | take 20[/font_size]\n\n"
		+ "Operators: == != =~ (ignores case) > < >= <= contains startswith in\n"
		+ "Text needs quotes. Table and column names ignore case.")))
	return scroll


func _build_workspace() -> Control:
	var split := VSplitContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	var qlabel := Label.new()
	qlabel.text = "QUERY  (Ctrl+Enter to run)"
	qlabel.add_theme_color_override("font_color", C_MUTED)
	top.add_child(qlabel)

	_query_edit = CodeEdit.new()
	_query_edit.custom_minimum_size = Vector2(0, 120)
	_query_edit.add_theme_font_override("font", _mono)
	_query_edit.add_theme_font_size_override("font_size", 15)
	_query_edit.syntax_highlighter = _make_highlighter()
	_query_edit.placeholder_text = "SigninLogs | take 20"
	_query_edit.gutters_draw_line_numbers = false
	_query_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_query_edit.gui_input.connect(_on_query_input)
	if OS.has_feature("web"):
		_query_edit.focus_entered.connect(func() -> void: DisplayServer.clipboard_get())
	top.add_child(_query_edit)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var run_btn := Button.new()
	run_btn.text = "Run query"
	run_btn.pressed.connect(_on_run_pressed)
	row.add_child(run_btn)
	var hint := Label.new()
	hint.text = "Suggested:"
	hint.add_theme_color_override("font_color", C_MUTED)
	row.add_child(hint)
	var suggestions: Array = session.data.get("suggested_queries", [])
	for i in suggestions.size():
		var b := Button.new()
		b.text = "Query %d" % (i + 1)
		b.tooltip_text = suggestions[i]
		var q: String = suggestions[i]
		b.pressed.connect(func() -> void: _query_edit.text = q; _query_edit.grab_focus())
		row.add_child(b)
	top.add_child(row)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", C_MUTED)
	_status.text = "Start by looking at the alert, then query the logs to work out what happened."
	top.add_child(_status)
	split.add_child(top)

	_results = Tree.new()
	_results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_results.custom_minimum_size = Vector2(0, 240)
	_results.hide_root = true
	_results.column_titles_visible = true
	_results.select_mode = Tree.SELECT_SINGLE  # One cell at a time, so it can be copied.
	_results.gui_input.connect(_on_results_input)
	_results.item_activated.connect(_on_result_cell_activated)
	_results.add_theme_font_override("font", _mono)
	_results.add_theme_font_size_override("font_size", 13)
	_results.columns = 1
	_results.set_column_title(0, "Results appear here")

	var results_box := VBoxContainer.new()
	results_box.add_theme_constant_override("separation", 4)
	results_box.add_child(_results)
	var tip := Label.new()
	tip.text = "Click a cell, then Ctrl+C to copy it. Double-click a cell to filter the query on that value."
	tip.add_theme_color_override("font_color", C_MUTED)
	tip.add_theme_font_size_override("font_size", 12)
	results_box.add_child(tip)
	split.add_child(results_box)
	return split


func _build_close_overlay() -> Control:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	var intro := RichTextLabel.new()
	intro.bbcode_enabled = true
	intro.fit_content = true
	intro.custom_minimum_size = Vector2(560, 0)
	intro.text = (
		"[b]How do you classify %s?[/b]\n\n" % _esc(session.data.alert.id)
		+ "[color=#%s]True Positive[/color]: the activity happened and it is malicious.\n" % C_RED.to_html(false)
		+ "[color=#%s]Benign Positive[/color]: the activity happened and matches the rule, but it is legitimate.\n" % C_ACCENT.to_html(false)
		+ "[color=#%s]False Positive[/color]: the rule fired wrongly; the described activity did not happen.\n" % C_AMBER.to_html(false))
	body.add_child(intro)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	for c: String in CaseSession.CLASSIFICATIONS:
		var b := Button.new()
		b.text = CaseSession.CLASSIFICATION_LABELS[c]
		b.custom_minimum_size = Vector2(170, 40)
		b.pressed.connect(close_with.bind(c))
		buttons.add_child(b)
	body.add_child(buttons)
	var cancel := Button.new()
	cancel.text = "Keep investigating"
	cancel.flat = true
	cancel.pressed.connect(func() -> void: _close_overlay.visible = false)
	body.add_child(cancel)
	return _overlay("CLOSE CASE", body)


func _build_debrief_overlay() -> Control:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 460)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_debrief_text = RichTextLabel.new()
	_debrief_text.bbcode_enabled = true
	_debrief_text.fit_content = true
	_make_selectable(_debrief_text)
	_debrief_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_debrief_text)
	body.add_child(scroll)
	var again := Button.new()
	again.text = "Play the case again"
	again.pressed.connect(_restart)
	body.add_child(again)
	return _overlay("DEBRIEF", body)


# --- Behaviour ---------------------------------------------------------------------

func _on_query_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ENTER \
			and (event.ctrl_pressed or event.meta_pressed):
		_query_edit.accept_event()
		_on_run_pressed()
		return
	# Web builds read the system clipboard asynchronously: clipboard_get() returns the
	# previously fetched text and starts a new fetch. Fetch early (when Ctrl/Cmd goes down,
	# or on a click) so the text is ready by the time V is pressed or Paste is chosen.
	if OS.has_feature("web"):
		var is_modifier: bool = event is InputEventKey and event.pressed \
				and (event.keycode == KEY_CTRL or event.keycode == KEY_META)
		if is_modifier or (event is InputEventMouseButton and event.pressed):
			DisplayServer.clipboard_get()


func _on_run_pressed() -> Dictionary:
	var text := _query_edit.text.strip_edges()
	var result: Dictionary = session.run_query(text)
	_update_query_count()
	if not result.ok:
		_status.text = result.error
		_status.add_theme_color_override("font_color", C_RED)
		return result
	_status.add_theme_color_override("font_color", C_MUTED)
	var msg := "%d row%s" % [result.total, "" if result.total == 1 else "s"]
	if result.get("truncated", false):
		msg += ", showing the first %d. Narrow the query with where or take." % CaseSession.DISPLAY_ROW_LIMIT
	if result.total == 0 and text.contains("=="):
		msg += ". Note: == only matches the whole value exactly. To match part of a value, use contains, for example: where UserPrincipalName contains \"lena\""
	_status.text = msg
	_fill_results(result)
	return result


func _on_results_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_C \
			and (event.ctrl_pressed or event.meta_pressed):
		var value := _selected_cell_text()
		if value != "":
			DisplayServer.clipboard_set(value)
			_status.add_theme_color_override("font_color", C_MUTED)
			_status.text = "Copied: %s" % value
			_results.accept_event()


## Double-click a cell: add "| where Column == value" to the query and run it.
func _on_result_cell_activated() -> void:
	var item := _results.get_selected()
	var col := _results.get_selected_column()
	if item == null or col < 0:
		return
	var column := _results.get_column_title(col)
	var raw := item.get_text(col)
	var literal := raw if raw.is_valid_float() or raw in ["true", "false"] else "\"%s\"" % raw.replace("\\", "\\\\").replace("\"", "\\\"")
	_query_edit.text = _query_edit.text.strip_edges() + "\n| where %s == %s" % [column, literal]
	_on_run_pressed()


func _selected_cell_text() -> String:
	var item := _results.get_selected()
	var col := _results.get_selected_column()
	if item == null or col < 0:
		return ""
	return item.get_text(col)


func _fill_results(result: Dictionary) -> void:
	_results.clear()
	var cols: Array = result.columns
	_results.columns = maxi(cols.size(), 1)
	# Size each column to its longest value (capped) so timestamps and IDs stay readable;
	# the table scrolls horizontally when the columns are wider than the panel.
	var font := _results.get_theme_font("font")
	var font_size := _results.get_theme_font_size("font_size")
	var title_font := _results.get_theme_font("title_button_font")
	for i in cols.size():
		var widest := title_font.get_string_size(str(cols[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		for values: Array in result.rows:
			var w := font.get_string_size(str(values[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			widest = maxf(widest, w)
		_results.set_column_title(i, cols[i])
		_results.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
		_results.set_column_expand(i, false)
		_results.set_column_custom_minimum_width(i, int(clampf(widest + 28, 60, 460)))
	var root := _results.create_item()
	for values: Array in result.rows:
		var item := _results.create_item(root)
		for i in values.size():
			var v: Variant = values[i]
			item.set_text(i, "" if v == null else str(v))
			if v is bool:
				item.set_custom_color(i, C_ACCENT if v else C_RED)


func _on_schema_link(meta: Variant) -> void:
	var s := str(meta)
	if s.begins_with("table:"):
		_query_edit.text = s.substr(6) + " | take 20"
		_query_edit.grab_focus()


func _update_query_count() -> void:
	if _queries_label:
		_queries_label.text = "Queries run: %d" % session.query_history.size()


func _render_debrief(d: Dictionary) -> void:
	var good := C_ACCENT.to_html(false)
	var bad := C_RED.to_html(false)
	var muted := C_MUTED.to_html(false)
	var t := ""
	if d.correct:
		t += "[font_size=22][color=#%s]Correct: %s[/color][/font_size]\n" % [good, CaseSession.CLASSIFICATION_LABELS[d.chosen]]
	else:
		t += "[font_size=22][color=#%s]You chose %s. The answer was %s.[/color][/font_size]\n" % [
			bad, CaseSession.CLASSIFICATION_LABELS[d.chosen], CaseSession.CLASSIFICATION_LABELS[d.truth]]
	t += "%s\n\n" % _esc(d.feedback)
	t += "[b]Score: %d / %d[/b]  [color=#%s](classification %d, evidence %d of %d found, %d queries)[/color]\n\n" % [
		d.score, d.max_score, muted,
		CaseSession.SCORE_CORRECT_CLASSIFICATION if d.correct else 0,
		d.evidence_found, d.evidence.size(), d.queries_run]
	t += "[b]What really happened[/b]\n%s\n\n" % _esc(d.summary)
	for step: Dictionary in d.timeline:
		t += "[color=#%s]%s[/color]  %s\n" % [muted, _esc(step.time), _esc(step.text)]
	t += "\n[b]Key evidence[/b]\n"
	for ev: Dictionary in d.evidence:
		var mark := "[color=#%s]FOUND[/color]" % good if ev.found else "[color=#%s]MISSED[/color]" % bad
		t += "%s  %s\n[color=#%s]%s[/color]\n\n" % [mark, _esc(ev.label), muted, _esc(ev.why)]
	_debrief_text.text = t


func _restart() -> void:
	get_tree().reload_current_scene()


func _show_fatal(msg: String) -> void:
	var l := Label.new()
	l.text = "Could not start the case:\n" + msg
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(l)
	push_error(msg)


# --- Small UI helpers ----------------------------------------------------------

func _panel(title: String, bbcode: String) -> PanelContainer:
	var p := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	p.add_child(box)
	var h := Label.new()
	h.text = title
	h.add_theme_color_override("font_color", C_MUTED)
	h.add_theme_font_size_override("font_size", 12)
	box.add_child(h)
	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.scroll_active = false
	_make_selectable(body)
	body.text = bbcode
	box.add_child(body)
	p.set_meta("body", body)
	return p


func _overlay(title: String, content: Control) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.visible = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var h := Label.new()
	h.text = title
	h.add_theme_color_override("font_color", C_ACCENT)
	h.add_theme_font_size_override("font_size", 16)
	box.add_child(h)
	box.add_child(content)
	return dim


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 15
	var panel := StyleBoxFlat.new()
	panel.bg_color = C_PANEL
	panel.border_color = C_BORDER
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(6)
	panel.set_content_margin_all(12)
	th.set_stylebox("panel", "PanelContainer", panel)
	th.set_color("default_color", "RichTextLabel", C_TEXT)
	th.set_color("font_color", "Label", C_TEXT)
	var tree_bg := StyleBoxFlat.new()
	tree_bg.bg_color = C_PANEL
	tree_bg.border_color = C_BORDER
	tree_bg.set_border_width_all(1)
	th.set_stylebox("panel", "Tree", tree_bg)
	th.set_color("font_color", "Tree", C_TEXT)
	var edit_bg := StyleBoxFlat.new()
	edit_bg.bg_color = Color("0b0f14")
	edit_bg.border_color = C_BORDER
	edit_bg.set_border_width_all(1)
	edit_bg.set_content_margin_all(8)
	th.set_stylebox("normal", "CodeEdit", edit_bg)
	th.set_stylebox("normal", "TextEdit", edit_bg)
	return th


func _make_highlighter() -> CodeHighlighter:
	var h := CodeHighlighter.new()
	h.number_color = C_AMBER
	h.symbol_color = C_MUTED
	h.function_color = C_TEXT
	h.member_variable_color = C_TEXT
	for k: String in NQL_KEYWORDS:
		h.add_keyword_color(k, C_ACCENT)
	h.add_color_region("\"", "\"", C_AMBER)
	h.add_color_region("'", "'", C_AMBER)
	h.add_color_region("//", "", C_MUTED, true)
	for name: String in session.tables:
		h.add_keyword_color(name, Color("79c0ff"))
		h.add_keyword_color(name.to_lower(), Color("79c0ff"))
	return h


func _make_mono_font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["JetBrains Mono", "Cascadia Mono", "Consolas", "Menlo", "DejaVu Sans Mono", "monospace"])
	return f


## Lets the player select text with the mouse and copy it (Ctrl+C or right-click).
static func _make_selectable(label: RichTextLabel) -> void:
	label.selection_enabled = true
	label.context_menu_enabled = true


static func _esc(s: Variant) -> String:
	return str(s).replace("[", "[lb]")
