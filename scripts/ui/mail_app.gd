extends HBoxContainer
## The analyst's mail client: inbox list and reading pane. Messages can be pinned to the
## incident as evidence, like log rows.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")
const Audio := preload("res://scripts/audio/audio.gd")

signal toast_requested(text: String)
signal unread_changed(count: int)

var session: CaseSession
var _list: Tree
var _subject: Label
var _meta: RichTextLabel
var _body: RichTextLabel
var _pin: Button
var _reader: Control
var _empty: Label
var _read := {}
var _current := ""
var _account: Label


func setup(s: CaseSession) -> void:
	session = s
	add_theme_constant_override("separation", 0)
	add_child(_build_folders())
	add_child(_build_list())
	add_child(_build_reader())
	session.pins_changed.connect(_refresh_pin)
	for m: Dictionary in session.data.get("mail", []):
		if m.get("read", false):
			_read[m.id] = true  # Already in the inbox on an earlier night.
	_fill_list()


## Shows the signed-in analyst's address.
func update_account() -> void:
	_account.text = session.analyst_email()


func unread_count() -> int:
	return session.data.get("mail", []).size() - _read.size()


func open_message(id: String) -> void:
	for m: Dictionary in session.data.get("mail", []):
		if m.id == id:
			_show(m)
			return


func pin_current() -> bool:
	if _current == "":
		return false
	if session.is_pinned(_current):
		session.unpin(_current)
		toast_requested.emit("Removed from evidence")
		return false
	if not session.pin(_current):
		toast_requested.emit("%s is closed: open an active incident to pin evidence" % session.incident().alert.id)
		return false
	Audio.play("pin")
	toast_requested.emit("Email pinned to %s as evidence" % session.incident().alert.id)
	return true


func _build_folders() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.box(Color("10151c"), Color.TRANSPARENT, 0, 12))
	panel.custom_minimum_size = Vector2(170, 0)
	var v := Style.vbox(6)
	panel.add_child(v)
	v.add_child(Style.label("Mail", 18, Style.TEXT, true))
	_account = Style.label("", 11, Style.FAINT)
	v.add_child(_account)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	v.add_child(gap)
	var inbox := Style.button("Inbox")
	inbox.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var inbox_sb := Style.box(Style.BG_SELECT, Color.TRANSPARENT, Style.RADIUS, 8)
	inbox_sb.border_color = Style.TEXT
	inbox_sb.border_width_left = 2
	inbox.add_theme_stylebox_override("normal", inbox_sb)
	v.add_child(inbox)
	for name: String in ["Sent", "Archive"]:
		var b := Style.button(name)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = true
		b.add_theme_stylebox_override("disabled", Style.box(Color.TRANSPARENT, Color.TRANSPARENT, 5, 8))
		v.add_child(b)
	return panel


func _build_list() -> Control:
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 12)
	_list = Tree.new()
	_list.hide_root = true
	_list.columns = 2
	_list.select_mode = Tree.SELECT_ROW
	_list.set_column_expand(1, false)
	_list.set_column_custom_minimum_width(1, 120)
	_list.item_selected.connect(func() -> void:
		var item := _list.get_selected()
		if item:
			open_message(str(item.get_metadata(0))))
	m.add_child(_list)
	return m


func _build_reader() -> Control:
	var panel := Style.surface(18)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.4
	var outer := Control.new()
	panel.add_child(outer)
	_empty = Style.label("Select a message to read it.", 14, Style.FAINT)
	outer.add_child(_empty)
	var v := Style.vbox(10)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.visible = false
	_reader = v
	outer.add_child(v)
	var top := Style.hbox(8)
	_subject = Style.label("", 18, Style.TEXT, true)
	_subject.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subject.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_subject)
	_pin = Style.button("Pin as evidence", true)
	_pin.tooltip_text = "Add this email to the incident's evidence. Press again to remove it."
	_pin.pressed.connect(pin_current)
	top.add_child(_pin)
	v.add_child(top)
	_meta = Style.rich()
	v.add_child(_meta)
	v.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body = Style.rich()
	scroll.add_child(_body)
	v.add_child(scroll)
	return panel


func _fill_list() -> void:
	_list.clear()
	var root := _list.create_item()
	var mails: Array = session.data.get("mail", []).duplicate()
	mails.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time > b.time)
	for m: Dictionary in mails:
		var item := _list.create_item(root)
		item.set_metadata(0, m.id)
		var unread := not _read.has(m.id)
		item.set_text(0, "%s\n%s" % [m.from, m.subject])
		item.set_custom_font(0, Style.font("ui_bold") if unread else Style.font("ui"))
		item.set_custom_color(0, Style.TEXT if unread else Style.MUTED)
		item.set_text(1, Style.short_time(m.time).left(-3))
		item.set_custom_color(1, Style.BLUE if unread else Style.FAINT)
		item.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
	unread_changed.emit(unread_count())


func _show(m: Dictionary) -> void:
	_current = m.id
	_empty.visible = false
	_reader.visible = true
	_subject.text = m.subject
	_meta.text = "[b]%s[/b]   [color=#%s]to %s, %s UTC[/color]" % [
		Style.esc(m.from), Style.hex(Style.MUTED), Style.esc(m.to), Style.short_time(m.time)]
	_body.text = Style.esc(m.body)
	if not _read.has(m.id):
		_read[m.id] = true
		# Update the bold/unread look without rebuilding (keeps the selection).
		for item in _list.get_root().get_children():
			if str(item.get_metadata(0)) == m.id:
				item.set_custom_font(0, Style.font("ui"))
				item.set_custom_color(0, Style.MUTED)
				item.set_custom_color(1, Style.FAINT)
		unread_changed.emit(unread_count())
	_refresh_pin()


func _refresh_pin() -> void:
	if _pin == null:
		return
	var pinned := _current != "" and session.is_pinned(_current)
	_pin.text = "Pinned ✓  (remove)" if pinned else "Pin as evidence"
