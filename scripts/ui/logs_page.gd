extends HBoxContainer
## The SIEM's Logs page: table browser, query editor with autocomplete, results grid,
## and pinning result rows to the incident as evidence.

const Style := preload("res://scripts/ui/style.gd")
const Completion := preload("res://scripts/query/nql_completion.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")
const Audio := preload("res://scripts/audio/audio.gd")

const NQL_KEYWORDS := ["where", "project", "take", "limit", "order", "sort", "by", "asc", "desc",
	"distinct", "count", "summarize", "and", "or", "not", "in", "contains", "startswith", "true", "false"]
const HISTORY_SIZE := 12
const PIN_MARK := "●"

signal toast_requested(text: String)

var session: CaseSession
var _editor: CodeEdit
var _schema: Tree
var _results: Tree
var _status: Label
var _count: Label
var _pin_btn: Button
var _range: Label
var _history: MenuButton
var _last_result: Dictionary = {}


func setup(s: CaseSession) -> void:
	session = s
	add_theme_constant_override("separation", 10)
	add_child(_build_schema())
	add_child(_build_main())
	session.pins_changed.connect(_refresh_pin_marks)


# --- Public API ------------------------------------------------------------------

func set_query(text: String, run := true) -> Dictionary:
	_editor.text = text
	_editor.set_caret_line(_editor.get_line_count() - 1)
	_editor.set_caret_column(_editor.get_line(_editor.get_line_count() - 1).length())
	if run:
		return run_query()
	_editor.grab_focus()
	return {}


func run_query() -> Dictionary:
	var text := _editor.text.strip_edges()
	var result: Dictionary = session.run_query(text)
	_last_result = result
	update_range()
	if not result.ok:
		_set_status(result.error, Style.RED)
		return result
	# The count sits above the grid; the status line is only for hints.
	var hints: Array[String] = []
	if result.get("truncated", false):
		hints.append("Showing the first %d rows. Narrow the query with where or take." % CaseSession.DISPLAY_ROW_LIMIT)
	if result.total == 0 and text.contains("=="):
		hints.append("No results. Note: == only matches the whole value exactly. To match part of a value, use contains, for example: where UserPrincipalName contains \"lena\"")
	if result.total > 0 and result.row_ids.is_empty():
		hints.append("Rows made by count or distinct summarise data, so they can't be pinned as evidence.")
	_set_status(" ".join(hints), Style.AMBER if not hints.is_empty() else Style.MUTED)
	_count.text = "%d result%s" % [result.total, "" if result.total == 1 else "s"]
	_fill_results(result)
	return result


## Shows how recent the searchable data is (it follows the shift clock).
func update_range() -> void:
	if _range:
		_range.text = "Data up to %s UTC" % Style.short_time(session.now_iso()).left(-3)


## Recent queries, newest first, without repeats.
func history_items() -> Array:
	var out: Array = []
	for i in range(session.query_history.size() - 1, -1, -1):
		var q: String = session.query_history[i]
		if q != "" and not out.has(q):
			out.append(q)
		if out.size() >= HISTORY_SIZE:
			break
	return out


func _fill_history() -> void:
	var popup := _history.get_popup()
	popup.clear()
	var items := history_items()
	if items.is_empty():
		popup.add_item("No queries yet")
		popup.set_item_disabled(0, true)
		return
	for i in items.size():
		var q: String = items[i]
		popup.add_item(q if q.length() <= 90 else q.left(88) + "…", i)
		popup.set_item_tooltip(i, q)


func last_result() -> Dictionary:
	return _last_result


func status_text() -> String:
	return _status.text


func editor() -> CodeEdit:
	return _editor


## Inserts text where the cursor is (used by entity cards) and focuses the editor.
func insert_at_caret(text: String) -> void:
	_editor.insert_text_at_caret(text)
	_editor.grab_focus()


## Selects result row `index` (0-based) and pins it. Returns true if pinned.
func pin_result_row(index: int) -> bool:
	var root := _results.get_root()
	if root == null or index >= root.get_child_count():
		return false
	var item := root.get_child(index)
	item.select(1 if _results.columns > 1 else 0)
	return pin_selected()


func pin_selected() -> bool:
	var item := _results.get_selected()
	if item == null:
		_set_status("Select a row in the results first, then pin it.", Style.AMBER)
		return false
	var id: Variant = item.get_metadata(0)
	if id == null or str(id) == "":
		_set_status("This row summarises data (count or distinct), so it can't be pinned. Pin an original row instead.", Style.AMBER)
		return false
	if session.is_pinned(id):
		session.unpin(id)
		toast_requested.emit("Removed from evidence")
		return false
	var before := _done_task_ids()
	if not session.pin(id):
		_set_status("Evidence goes to the open incident, and %s is closed. Open an active incident first." % session.incident().alert.id, Style.AMBER)
		return false
	# Only Guided mode confirms tasks as you go; other modes reveal results in the debrief.
	var newly: Array = []
	if session.mode == "guided":
		for t: Dictionary in session.task_status():
			if t.done and not before.has(t.id):
				newly.append(t.task)
	Audio.play("pin")
	if newly.is_empty():
		toast_requested.emit("Pinned to %s as evidence" % session.incident().alert.id)
	else:
		toast_requested.emit("✓ Task complete: %s" % newly[0])
	return true


# --- Layout ------------------------------------------------------------------------

func _build_schema() -> Control:
	var panel := Style.surface(8)
	panel.custom_minimum_size = Vector2(210, 0)
	var v := Style.vbox(6)
	panel.add_child(v)
	v.add_child(Style.heading("Tables"))
	_schema = Tree.new()
	_schema.hide_root = true
	_schema.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_schema.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_schema.add_theme_font_size_override("font_size", 13)
	_schema.columns = 1
	var root := _schema.create_item()
	for name: String in session.tables:
		var t: Dictionary = session.tables[name]
		var ti := _schema.create_item(root)
		ti.set_text(0, name)
		ti.set_custom_color(0, Style.BLUE)
		ti.set_custom_font(0, Style.font("ui_bold"))
		ti.set_tooltip_text(0, "%s\nDouble-click to use in the query." % t.description)
		ti.set_metadata(0, name)
		ti.collapsed = true
		for c: String in t.columns:
			var ci := _schema.create_item(ti)
			ci.set_text(0, c)
			ci.set_custom_font(0, Style.font("mono"))
			ci.set_custom_color(0, Style.TEXT)
			ci.set_tooltip_text(0, "Double-click to insert")
			ci.set_metadata(0, c)
	_schema.item_activated.connect(_on_schema_activated)
	v.add_child(_schema)
	var tip := Style.label("Expand a table to see its columns.\nDouble-click a name to insert it.", 11, Style.FAINT)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(tip)
	return panel


func _build_main() -> Control:
	var v := Style.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var bar := Style.hbox(8)
	bar.add_child(Style.label("New query", 14, Style.TEXT, true))
	bar.add_child(Style.pill("NQL", Style.BLUE))
	bar.add_child(Style.spacer())
	_range = Style.label("", 12, Style.MUTED)
	_range.tooltip_text = "Logs arrive as they happen: nothing newer than the shift clock is in yet."
	bar.add_child(_range)
	update_range()
	_history = MenuButton.new()
	_history.text = "History"
	_history.tooltip_text = "Your recent queries"
	_history.focus_mode = Control.FOCUS_NONE
	_history.flat = false
	_history.add_theme_stylebox_override("normal", Style.box(Style.BG_SURFACE_2, Style.BORDER, Style.RADIUS, 8))
	_history.add_theme_stylebox_override("hover", Style.box(Style.BG_HOVER, Style.BORDER_STRONG, Style.RADIUS, 8))
	_history.add_theme_stylebox_override("pressed", Style.box(Style.BG_SELECT, Style.BORDER_STRONG, Style.RADIUS, 8))
	_history.add_theme_font_override("font", Style.font("ui_medium"))
	_history.about_to_popup.connect(_fill_history)
	_history.get_popup().id_pressed.connect(func(id: int) -> void:
		var items := history_items()
		if id >= 0 and id < items.size():
			set_query(items[id], false))
	bar.add_child(_history)
	var run := Style.button("Run query", true)
	run.tooltip_text = "Run the query (Ctrl+Enter)"
	run.pressed.connect(run_query)
	bar.add_child(run)
	v.add_child(bar)

	_editor = CodeEdit.new()
	_editor.custom_minimum_size = Vector2(0, 120)
	_editor.add_theme_font_override("font", Style.font("mono"))
	_editor.add_theme_font_size_override("font_size", 14)
	_editor.syntax_highlighter = _make_highlighter()
	_editor.placeholder_text = "SigninLogs | take 20        (start typing for suggestions; Ctrl+Space shows them)"
	_editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_editor.code_completion_enabled = true
	_editor.auto_brace_completion_enabled = true
	_editor.code_completion_requested.connect(_on_completion_requested)
	_editor.text_changed.connect(_on_text_changed)
	_editor.gui_input.connect(_on_editor_input)
	if OS.has_feature("web"):
		_editor.focus_entered.connect(func() -> void: DisplayServer.clipboard_get())
	v.add_child(_editor)

	_status = Style.label("Write a query and press Ctrl+Enter. Pick a table on the left to see what data you have.", 13, Style.MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status)

	var rbar := Style.hbox(8)
	_count = Style.label("No results yet", 13, Style.MUTED, true)
	rbar.add_child(_count)
	rbar.add_child(Style.spacer())
	rbar.add_child(Style.label("Ctrl+C copies a cell. Double-click a cell to filter on it.", 12, Style.FAINT))
	_pin_btn = Style.button("Pin row as evidence", true)
	_pin_btn.tooltip_text = "Add the selected row to the incident's evidence (P). Press again to remove it."
	_pin_btn.pressed.connect(pin_selected)
	rbar.add_child(_pin_btn)
	v.add_child(rbar)

	_results = Tree.new()
	_results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_results.hide_root = true
	_results.column_titles_visible = true
	_results.select_mode = Tree.SELECT_SINGLE
	_results.add_theme_font_override("font", Style.font("mono"))
	_results.add_theme_font_size_override("font_size", 13)
	_results.add_theme_font_override("title_button_font", Style.font("ui_bold"))
	_results.add_theme_font_size_override("title_button_font_size", 12)
	_results.columns = 1
	_results.set_column_title(0, "")
	_results.gui_input.connect(_on_results_input)
	_results.item_activated.connect(_on_result_cell_activated)
	v.add_child(_results)
	return v


func _make_highlighter() -> CodeHighlighter:
	var h := CodeHighlighter.new()
	h.number_color = Style.CODE_NUMBER
	h.symbol_color = Style.MUTED
	h.function_color = Style.TEXT
	h.member_variable_color = Style.TEXT
	for k: String in NQL_KEYWORDS:
		h.add_keyword_color(k, Style.CODE_KEYWORD)
	h.add_color_region("\"", "\"", Style.CODE_STRING)
	h.add_color_region("'", "'", Style.CODE_STRING)
	h.add_color_region("//", "", Style.FAINT, true)
	for name: String in session.tables:
		h.add_keyword_color(name, Style.BLUE)
		h.add_keyword_color(name.to_lower(), Style.BLUE)
	return h


# --- Results -----------------------------------------------------------------------

func _fill_results(result: Dictionary) -> void:
	_results.clear()
	var cols: Array = result.columns
	_results.columns = cols.size() + 1
	_results.set_column_title(0, "")
	_results.set_column_expand(0, false)
	_results.set_column_custom_minimum_width(0, 26)
	var font := Style.font("mono")
	var title_font := Style.font("ui_bold")
	for i in cols.size():
		var widest := title_font.get_string_size(str(cols[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		for values: Array in result.rows:
			widest = maxf(widest, font.get_string_size(str(values[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
		_results.set_column_title(i + 1, cols[i])
		_results.set_column_title_alignment(i + 1, HORIZONTAL_ALIGNMENT_LEFT)
		_results.set_column_expand(i + 1, false)
		_results.set_column_custom_minimum_width(i + 1, int(clampf(widest + 24, 60, 460)))
	var root := _results.create_item()
	var ids: Array = result.row_ids
	for r in result.rows.size():
		var values: Array = result.rows[r]
		var item := _results.create_item(root)
		item.set_metadata(0, ids[r] if r < ids.size() else "")
		item.set_custom_color(0, Style.TEXT)
		item.set_selectable(0, false)
		for i in values.size():
			var v: Variant = values[i]
			item.set_text(i + 1, "" if v == null else str(v))
			if v is bool:
				item.set_custom_color(i + 1, Style.ACCENT if v else Style.RED)
	_refresh_pin_marks()


func _refresh_pin_marks() -> void:
	var root := _results.get_root()
	if root == null:
		return
	for item in root.get_children():
		var id: Variant = item.get_metadata(0)
		var pinned := id != null and str(id) != "" and session.is_pinned(id)
		item.set_text(0, PIN_MARK if pinned else "")
		item.set_tooltip_text(0, "Pinned as evidence" if pinned else "")


func _on_results_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	if event.keycode == KEY_C and (event.ctrl_pressed or event.meta_pressed):
		var value := _selected_cell_text()
		if value != "":
			DisplayServer.clipboard_set(value)
			toast_requested.emit("Copied: %s" % value)
			_results.accept_event()
	elif event.keycode == KEY_P and not event.ctrl_pressed and not event.meta_pressed:
		pin_selected()
		_results.accept_event()


## Double-click a cell: add "| where Column == value" to the query and run it.
func _on_result_cell_activated() -> void:
	var item := _results.get_selected()
	var col := _results.get_selected_column()
	if item == null or col < 1:
		return
	var column := _results.get_column_title(col)
	var raw := item.get_text(col)
	var literal := raw if raw.is_valid_float() or raw in ["true", "false"] else "\"%s\"" % raw.replace("\\", "\\\\").replace("\"", "\\\"")
	_editor.text = _editor.text.strip_edges() + "\n| where %s == %s" % [column, literal]
	run_query()


func _selected_cell_text() -> String:
	var item := _results.get_selected()
	var col := _results.get_selected_column()
	if item == null or col < 1:
		return ""
	return item.get_text(col)


func _done_task_ids() -> Array:
	return session.task_status().filter(func(t: Dictionary) -> bool: return t.done).map(func(t: Dictionary) -> String: return t.id)


func _set_status(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)


# --- Editor behaviour -------------------------------------------------------------

func _on_editor_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ENTER \
			and (event.ctrl_pressed or event.meta_pressed):
		_editor.accept_event()
		_editor.cancel_code_completion()
		run_query()
		return
	# Web builds read the system clipboard asynchronously: clipboard_get() returns the
	# previously fetched text and starts a new fetch. Fetch early (when Ctrl/Cmd goes down,
	# or on a click) so the text is ready by the time V is pressed or Paste is chosen.
	if OS.has_feature("web"):
		var is_modifier: bool = event is InputEventKey and event.pressed \
				and (event.keycode == KEY_CTRL or event.keycode == KEY_META)
		if is_modifier or (event is InputEventMouseButton and event.pressed):
			DisplayServer.clipboard_get()


## Show suggestions while a word is being typed, and right after "| ".
func _on_text_changed() -> void:
	Audio.key_tap()
	var before := text_before_caret()
	if before == "":
		return
	var last := before[before.length() - 1]
	var typing_word := (last >= "a" and last <= "z") or (last >= "A" and last <= "Z") or last == "_"
	if typing_word or before.ends_with("| "):
		_editor.request_code_completion()
	else:
		_editor.cancel_code_completion()


func _on_completion_requested() -> void:
	for s: Dictionary in Completion.suggest(text_before_caret(), session.tables):
		var kind := CodeEdit.KIND_PLAIN_TEXT
		var color := Style.TEXT
		match s.kind:
			"table":
				kind = CodeEdit.KIND_CLASS
				color = Style.BLUE
			"column":
				kind = CodeEdit.KIND_MEMBER
			"operator", "keyword":
				kind = CodeEdit.KIND_FUNCTION
				color = Style.CODE_KEYWORD
		var insert: String = s.text
		if s.kind == "operator" and s.text not in ["count"]:
			insert += " "
		_editor.add_code_completion_option(kind, s.text, insert, color)
	_editor.update_code_completion_options(true)


func text_before_caret() -> String:
	var line := _editor.get_caret_line()
	var col := _editor.get_caret_column()
	var parts: Array = []
	for i in line:
		parts.append(_editor.get_line(i))
	parts.append(_editor.get_line(line).substr(0, col))
	return "\n".join(PackedStringArray(parts))


func _on_schema_activated() -> void:
	var item := _schema.get_selected()
	if item == null:
		return
	_editor.insert_text_at_caret(str(item.get_metadata(0)))
	_editor.grab_focus()
