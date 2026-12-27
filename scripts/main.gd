extends Control
## One night of the week. Shows the night rota first, then the office; the laptop opens
## the analyst's desktop (SIEM, Mail, Chat) wired to one CaseSession. When every incident
## is closed, or the day shift arrives at 08:30, Morgan reviews the night and the career
## records it. The next night starts from a fresh scene.

const Style := preload("res://scripts/ui/style.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")
const IncidentsPage := preload("res://scripts/ui/incidents_page.gd")
const LogsPage := preload("res://scripts/ui/logs_page.gd")
const IntelPage := preload("res://scripts/ui/intel_page.gd")
const CloseDialog := preload("res://scripts/ui/close_dialog.gd")
const DebriefView := preload("res://scripts/ui/debrief_view.gd")
const LoginScreen := preload("res://scripts/ui/login_screen.gd")
const MailApp := preload("res://scripts/ui/mail_app.gd")
const EntityCard := preload("res://scripts/ui/entity_card.gd")
const OfficeRoom := preload("res://scripts/room/office_room.gd")
const OfficeRoom3D := preload("res://scripts/room3d/office_room_3d.gd")
const Eyelids := preload("res://scripts/ui/eyelids.gd")
const CaseBoard := preload("res://scripts/ui/case_board.gd")
const CaseFile := preload("res://scripts/ui/case_file.gd")
const ChatScript := preload("res://scripts/case/chat_script.gd")
const ChatApp := preload("res://scripts/ui/chat_app.gd")
const Phone := preload("res://scripts/case/phone.gd")
const Career := preload("res://scripts/case/career.gd")
const WeekView := preload("res://scripts/ui/week_view.gd")
const NightReview := preload("res://scripts/ui/night_review.gd")
const TitleScreen := preload("res://scripts/ui/title_screen.gd")
const TitleScreen3D := preload("res://scripts/ui/title_screen_3d.gd")
const DesktopIcon := preload("res://scripts/ui/desktop_icon.gd")
const Audio := preload("res://scripts/audio/audio.gd")
const Settings := preload("res://scripts/case/settings.gd")
const PauseMenu := preload("res://scripts/ui/pause_menu.gd")
const TipCard := preload("res://scripts/ui/tip_card.gd")
const TIPS := {
	"desktop": "This is your workstation. Double-click Nightjar SIEM to see tonight's incidents. Mail has the evening shift's handover.",
	"incident": "Assign the incident to yourself first: that acknowledges it before the first SLA deadline. Then investigate in Logs and Mail.",
	"logs": "Pick a table on the left, write a query and press Ctrl+Enter. Select a result row and press P to pin it to the incident as evidence.",
	"pin": "Pinned evidence shows on the incident. Each task you back with evidence scores points; unrelated rows cost points.",
	"close": "True Positive: an attack. Benign Positive: it happened, but it's legitimate. False Positive: the alert itself is wrong. Only tick the responses that fit.",
	"debrief": "The report shows what really happened and, for anything you missed, how you could have found it.",
	"focus": "Your focus is dropping, fastest between 4 and 6 am. Below 45% your eyelids get heavy; below 30% you'll nod off and lose minutes; at zero you fall asleep at the desk. Coffee and the snacks in the fridge help, but they cost a few minutes.",
	"quiet": "The queue is clear for now, but more alerts are due tonight. The clock keeps running: get a coffee, read your mail, or fast-forward (taskbar, or F in the office). Fast-forward doesn't stop by itself: when an alert comes in, its SLA runs at that speed too.",
}
const APPS := {"siem": "Nightjar SIEM", "mail": "Mail", "chat": "Chat"}
const APP_NAME := "Nightjar SIEM"

## The title screen shows once per session (the scene reloads between nights).
static var title_done := false
## A finished night being replayed for practice (-1: none). Set by the rota, then the scene reloads.
static var practice_night := -1

## Where progress is saved. Tests point this elsewhere before adding the scene.
var career_path := Career.DEFAULT_SAVE
## Tests switch the title screen off.
var show_title := true
var career: Career
var night_index := 0
var session := CaseSession.new()
var incidents: IncidentsPage
var logs: LogsPage
var intel: IntelPage
var close_dialog: CloseDialog
var debrief: DebriefView
var login: LoginScreen
var mail: MailApp
var chat := ChatScript.new()
var phone := Phone.new()
var chat_app: ChatApp
var entity_card: EntityCard
var room: OfficeRoom
var _covered := 0  # How many of the first children aren't drawn: see _skip_covered.
var week: WeekView
var review: NightReview
var eyelids: Eyelids
var case_board: CaseBoard
var case_file: CaseFile
var _case_result: Dictionary = {}
var _wait_btn: Button
var _ring_t := 0.0
var _shake_t := 0.0
var pause_menu: PauseMenu
var tip_card: TipCard
var title: TitleScreen
var started := false
var night_over := false
var practice := false  ## Replaying a finished night: no strikes, nothing saved.

var _nav := {}
var _clock: Label
var _siem: Control
var _window: Control  ## The app window; hidden while you look at the desktop.
var _window_icon: Control
var _open_apps: Array[String] = []  ## Running apps, most recently used last.
var _active_app := ""  ## The app in the window; "" = the desktop.
var desktop_icons := {}
var _title_label: Label
var _title_sub: Label
var _who_label: Label
var _taskbar_user: Label
var _taskbar_apps := {}
var _sla_tick := 0.0
var _focus_label: Label
var _toast: PanelContainer
var _toast_label: Label
var _toast_tween: Tween


func _ready() -> void:
	theme = Style.make_theme()
	Settings.ensure_loaded()
	career = Career.new(career_path)
	var err := career.load_campaign()
	if err == "":
		career.load_save()
		night_index = _night_to_load()
		var flags: Dictionary = career.flags
		var replay := career.result_for(practice_night)
		if not replay.is_empty() and career.is_built(practice_night):
			# Practice: the night as it was, with the flags it started with.
			practice = true
			night_index = practice_night
			flags = replay.get("flags_before", {})
		practice_night = -1
		err = session.load_from_file(str(career.nights[night_index].shift), flags)
	if err != "":
		_show_fatal(err)
		return
	# Last night's incidents, closed by you, sit at the top of the closed queue.
	var queue: Array = career.previous_closures(night_index)
	queue.append_array(session.data.get("queue", []))
	session.data.queue = queue
	_build()
	show_page("incidents")
	# Every button clicks; buttons made later (rebuilt pages, dialogs) are hooked as they appear.
	get_tree().node_added.connect(_hook_sound)
	for n: Node in find_children("*", "BaseButton", true, false):
		_hook_sound(n)
	Audio.ambience("street" if title != null else "office")
	if practice:
		begin_night()


## The next night to play. If it isn't built yet (or the week is over), the last built
## night is loaded behind the rota so the desktop exists; the rota won't start it.
func _night_to_load() -> int:
	var i := mini(career.current, career.nights.size() - 1)
	while i > 0 and str(career.nights[i].get("shift", "")) == "":
		i -= 1
	return i


func _process(delta: float) -> void:
	_skip_covered()
	if not started:
		return
	session.advance(delta)
	eyelids.active = not night_over and not is_paused()
	if not session.ringing_call().is_empty() and not is_paused() and not night_over:
		_ring_t -= delta
		if _ring_t <= 0.0:
			_ring_t = 2.8
			Audio.play("trill")
	eyelids.dark = not session.lights_on() and not is_in_room()
	_shake(delta)
	_clock.text = CaseSession.format_clock(session.clock) + ("  %dx" % int(CaseSession.FAST_FORWARD) if session.fast_forward else "")
	_sla_tick += delta
	if _sla_tick >= 0.25:
		_sla_tick = 0.0
		incidents.update_sla()
		_update_wait_button()
		var state := ""
		for pair: Array in [[session.is_tired(), "tired"], [session.is_drowsy(), "drowsy"],
				[session.is_jittery(), "jittery"], [session.is_steady(), "steady"]]:
			if pair[0]:
				state = "  (%s)" % pair[1]
				break
		_focus_label.text = "Focus %d%%%s" % [int(session.focus), state]
		_focus_label.add_theme_color_override("font_color",
			Style.RED if session.is_tired() else (Style.AMBER if session.focus < 50 else Style.MUTED))
		if session.focus < 50:
			tip("focus")


## Doesn't draw what the title screen or the office covers completely: with the whole desktop
## under them, that's most of the work on a weak graphics card. Nothing's `visible` changes.
func _skip_covered() -> void:
	var top: Control = title if title != null and is_instance_valid(title) else room
	var below := top.get_index() if top.visible and top.modulate.a >= 1.0 else 0
	if below == _covered:
		return
	_covered = below
	for i in get_child_count():
		var c := get_child(i) as Control
		if c:
			RenderingServer.canvas_item_set_visible(c.get_canvas_item(), c.visible and i >= below)


# --- Public API (used by tests) ---------------------------------------------------

## Shows tip `id` the first time it comes up (unless tips are off).
func tip(id: String) -> void:
	if tip_card != null and started:
		tip_card.show_tip(id, TIPS[id])


func show_page(name: String) -> void:
	if name == "logs":
		tip("logs")
	incidents.visible = name == "incidents"
	logs.visible = name == "logs"
	intel.visible = name == "intel"
	for key: String in _nav:
		var b: Button = _nav[key]
		var sb := Style.box(Style.BG_SELECT if key == name else Color.TRANSPARENT, Color.TRANSPARENT, Style.RADIUS, 8)
		if key == name:
			sb.border_color = Style.TEXT
			sb.border_width_left = 2
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_color_override("font_color", Style.TEXT if key == name else Style.MUTED)


func current_page() -> String:
	return "logs" if logs.visible else ("intel" if intel.visible else "incidents")


## Leaves the rota for the office (the shift itself starts at the laptop's sign-in).
## Pauses the night: the clock stops and the menu opens. On the rota it opens the settings.
func pause() -> void:
	if pause_menu.is_open() or (title != null and is_instance_valid(title)) or review.visible:
		return
	if week.visible:
		pause_menu.open_settings()
		return
	session.paused = true
	room.paused = true
	pause_menu.open(true)


func resume() -> void:
	session.paused = false
	room.paused = false


func is_paused() -> bool:
	return session.paused


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if pause_menu.is_open():
			pause_menu.back()
		else:
			pause()
		get_viewport().set_input_as_handled()


func begin_night() -> void:
	week.visible = false
	room.grab_focus()


func is_review_visible() -> bool:
	return review != null and review.visible


func start_shift(mode: String, timed: bool, username := "") -> void:
	session.start(mode, timed, username)
	_who_label.text = ("Practice night: nothing is saved" if practice else "Signed in as %s" % session.analyst)
	_taskbar_user.text = session.analyst
	mail.update_account()
	chat.on_shift_start()
	_refresh_taskbar()
	incidents.apply_mode()
	session.fast_forward = false  # Nothing pressed before signing in carries over.
	room.shift_started = true
	started = true
	tip("desktop")
	_clock.text = CaseSession.format_clock(session.clock)
	if not timed:
		_clock.tooltip_text = "Shift time (UTC), paused: relaxed mode"
		_clock.add_theme_color_override("font_color", Style.MUTED)


## Opens an app (or brings it to the front) in the app window.
func show_app(name: String) -> void:
	_open_apps.erase(name)
	_open_apps.append(name)
	var was_hidden := not _window.visible
	_active_app = name
	_siem.visible = name == "siem"
	mail.visible = name == "mail"
	chat_app.visible = name == "chat"
	_title_label.text = APPS[name]
	_title_sub.text = {"siem": "Halden & Rowe Security Operations", "mail": session.analyst_email(),
		"chat": "Halden & Rowe"}[name]
	_window_icon.set_meta("app", name)
	_window_icon.queue_redraw()
	_window.visible = true
	if was_hidden:
		Audio.play("open")
		# Open with a quick zoom and fade, like a window does.
		_window.pivot_offset = _window.size / 2.0
		_window.scale = Vector2(0.97, 0.97)
		_window.modulate.a = 0.0
		var tw := create_tween().set_parallel()
		tw.tween_property(_window, "scale", Vector2.ONE, 0.14).set_ease(Tween.EASE_OUT)
		tw.tween_property(_window, "modulate:a", 1.0, 0.12)
	if name == "chat":
		chat.mark_read()
	_refresh_taskbar()


## Hides the window to the taskbar; the app keeps running.
func minimise_app() -> void:
	_window.visible = false
	_active_app = ""
	_refresh_taskbar()


## Closes an app (default: the one in front). The next running app comes forward, or the desktop.
func close_app(name := "") -> void:
	var app := _active_app if name == "" else name
	_open_apps.erase(app)
	if app == _active_app:
		if _open_apps.is_empty():
			minimise_app()
		else:
			show_app(_open_apps[-1])
	_refresh_taskbar()


func is_app_open(name: String) -> bool:
	return _open_apps.has(name)


func is_desktop_visible() -> bool:
	return not _window.visible


## Taskbar buttons: a bright underline for the app in front, a faint one for apps running
## behind it, none for closed apps.
func _refresh_taskbar() -> void:
	for key: String in _taskbar_apps:
		var b: Button = _taskbar_apps[key]
		var front := key == _active_app
		var running := _open_apps.has(key)
		var sb := Style.box(Style.BG_SURFACE_2 if front else Color.TRANSPARENT, Color.TRANSPARENT, 2, 6)
		sb.border_color = Style.TEXT if front else Style.FAINT
		sb.border_width_bottom = 2 if running else 0
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_color_override("font_color", Style.TEXT if front or running else Style.MUTED)


func is_in_room() -> bool:
	return room.visible


func close_laptop() -> void:
	if DisplayServer.get_name() != "headless":
		room.show_on_laptop(ImageTexture.create_from_image(get_viewport().get_texture().get_image()))
	room.reset_after_laptop()
	room.modulate.a = 1.0
	room.visible = true
	room.grab_focus()


func _on_laptop_opened() -> void:
	var tw := create_tween()
	tw.tween_interval(room.open_time())
	tw.tween_property(room, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func() -> void:
		room.visible = false
		if not started:
			login.focus_name())


## The app in front, or "" when you're looking at the desktop.
func current_app() -> String:
	return _active_app


func run_query(text: String) -> Dictionary:
	show_page("logs")
	return logs.set_query(text, true)


func status_text() -> String:
	return logs.status_text()


func close_with(classification: String, comment := "", actions: Array = []) -> Dictionary:
	close_dialog.choose(classification, comment, actions)
	return debrief.last


func is_debrief_visible() -> bool:
	return debrief != null and debrief.visible


# --- Layout ------------------------------------------------------------------------

func _build() -> void:
	# The laptop's wallpaper: something generic, from tools/wallpaper.py.
	var wallpaper := TextureRect.new()
	wallpaper.texture = preload("res://assets/ui/wallpaper.png")
	wallpaper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wallpaper.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	wallpaper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(wallpaper)

	var col := Style.vbox(0)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(col)

	# The desk area is a plain Control, so the window can zoom when it opens.
	var desk := Control.new()
	desk.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desk.mouse_filter = Control.MOUSE_FILTER_STOP
	desk.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			for icon: DesktopIcon in desktop_icons.values():
				icon.set_selected(false))
	col.add_child(desk)
	var icons := Style.vbox(6)
	icons.position = Vector2(22, 22)
	desk.add_child(icons)
	for key: String in APPS:
		var icon := DesktopIcon.new()
		icon.setup(key, APPS[key])
		var app_key := key
		icon.opened.connect(func() -> void: show_app(app_key))
		icon.selected.connect(func() -> void:
			for other: String in desktop_icons:
				if other != app_key:
					desktop_icons[other].set_selected(false))
		desktop_icons[key] = icon
		icons.add_child(icon)
	var hint := Style.label("Double-click an app to open it.", 12, Color(Style.TEXT, 0.55))
	icons.add_child(hint)
	var station := Style.label("HR-WS-0412", 12, Color(Style.TEXT, 0.35))
	station.add_theme_font_override("font", Style.font("mono"))
	station.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	station.position = Vector2(-110, -30)
	desk.add_child(station)
	_window = _build_window()
	_window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["offset_left", "offset_top"]:
		_window.set(side, 10)
	for side: String in ["offset_right", "offset_bottom"]:
		_window.set(side, -10)
	_window.visible = false
	desk.add_child(_window)
	col.add_child(_build_taskbar())

	entity_card = EntityCard.new()
	entity_card.setup()
	entity_card.intel_available = session.has_intel()
	entity_card.insert_requested.connect(func(text: String) -> void:
		show_app("siem")
		show_page("logs")
		logs.insert_at_caret(text))
	entity_card.lookup_requested.connect(func(q: String) -> void: _on_investigate(q))
	entity_card.intel_requested.connect(func(v: String) -> void:
		show_app("siem")
		show_page("intel")
		intel.lookup(v))
	entity_card.copied.connect(func(v: String) -> void: toast("Copied: %s" % v))
	add_child(entity_card)

	close_dialog = CloseDialog.new()
	close_dialog.setup(session)
	close_dialog.confirmed.connect(_on_close_confirmed)
	close_dialog.contain_confirmed.connect(func(actions: Array) -> void:
		if not actions.is_empty():
			session.contain_now(actions)
			toast("Done: %s." % ", ".join(actions.map(func(a: String) -> String: return session.action_label(a).to_lower())), Style.OK))
	add_child(close_dialog)
	debrief = DebriefView.new()
	debrief.setup()
	debrief.continue_requested.connect(_on_debrief_continue)
	session.incident_arrived.connect(_on_incident_arrived)
	session.desk_phone.connect(_on_desk_phone)
	session.lights_changed.connect(func(on: bool) -> void:
		if not on:
			Audio.play("click", 0.5)
			toast("The lights over your desk clicked off: the motion sensor hasn't seen you move for a while. The dark makes you sleepier.", Style.AMBER))
	session.shift_ended.connect(func() -> void: end_night.call_deferred())
	add_child(debrief)
	_build_toast()

	login = LoginScreen.new()
	login.setup(session, career)
	login.started.connect(_on_sign_in)
	add_child(login)

	# The office comes first: walk to the desk and open the laptop to reach the desktop.
	if Settings.look_3d:
		var room_3d := OfficeRoom3D.new()
		room_3d.before_use = func() -> bool:
			# The mouse is turning your head, so it can't click "Got it".
			var tip_open: bool = tip_card != null and tip_card.visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			if tip_open:
				tip_card.visible = false
			return tip_open
		room_3d.pause_wanted.connect(pause)
		room_3d.behind = func() -> bool: return week.visible or review.visible or (title != null and is_instance_valid(title))
		room = room_3d
	else:
		room = OfficeRoom.new()
	room.covered = func() -> bool: return week.visible or review.visible or case_board.visible or case_file.visible \
		or (title != null and is_instance_valid(title))
	room.setup(session)
	room.night_label = "%s %d, %s" % ["Practice: night" if practice else "Night", int(session.data.get("night", 1)),
		str(session.data.get("date_label", ""))]
	room.laptop_opened.connect(_on_laptop_opened)
	room.board_requested.connect(func() -> void: case_board.open(career.clue_list()))
	room.board_cards = career.clues.size()
	_update_wallboard.call_deferred()
	add_child(room)

	review = NightReview.new()
	review.setup()
	review.continue_requested.connect(_go_home)
	add_child(review)
	# The rota comes first; starting tonight's night leads into the office.
	week = WeekView.new()
	week.setup(career)
	week.start_requested.connect(begin_night)
	week.settings_requested.connect(func() -> void: pause_menu.open_settings())
	week.board_requested.connect(func() -> void: case_board.open(career.clue_list()))
	week.practice_requested.connect(func(i: int) -> void:
		practice_night = i
		get_tree().reload_current_scene())
	week.new_week_requested.connect(func() -> void:
		career.new_week()
		get_tree().reload_current_scene())
	add_child(week)
	tip_card = TipCard.new()
	tip_card.setup()
	add_child(tip_card)
	case_board = CaseBoard.new()
	case_board.setup()
	add_child(case_board)
	case_file = CaseFile.new()
	case_file.setup()
	case_file.finished.connect(func(result: Dictionary) -> void:
		_case_result = result
		end_night())
	add_child(case_file)
	eyelids = Eyelids.new()
	eyelids.session = session
	eyelids.nodded_off.connect(_on_nodded_off)
	eyelids.fell_asleep.connect(_on_fell_asleep)
	add_child(eyelids)
	incidents.incident_opened.connect(func() -> void: tip("incident"))
	session.pins_changed.connect(func() -> void:
		if not session.pinned_evidence().is_empty():
			tip("pin"))
	debrief.visibility_changed.connect(func() -> void:
		if debrief.visible:
			tip("debrief"))
	close_dialog.visibility_changed.connect(func() -> void:
		if close_dialog.visible and not close_dialog.containing:  # The tip is about classifying.
			tip("close"))
	pause_menu = PauseMenu.new()
	pause_menu.setup()
	pause_menu.resumed.connect(resume)
	pause_menu.leave_requested.connect(func() -> void: get_tree().reload_current_scene())
	add_child(pause_menu)
	if show_title and not title_done:
		title = TitleScreen3D.new() if Settings.look_3d else TitleScreen.new()
		title.status_line = _title_status()
		title.clocked_in.connect(_on_clocked_in)
		add_child(title)


## The line above the time card on the title screen.
func _title_status() -> String:
	match career.status:
		"fired":
			return "YOUR WEEK IS OVER. START A NEW ONE."
		"promoted":
			return "PROMOTED. START A NEW WEEK?"
		"finished":
			return "THE WEEK IS OVER. TRY AGAIN?"
	if career.waiting_for_content():
		return "NIGHT %d ISN'T BUILT YET" % (career.current + 1)
	return "TONIGHT: NIGHT %d OF %d" % [career.current + 1, career.nights.size()]


func _on_clocked_in() -> void:
	title_done = true
	Audio.ambience("office")
	title.queue_free()
	title = null
	week.modulate.a = 0.0
	create_tween().tween_property(week, "modulate:a", 1.0, 0.4)


func _build_window() -> Control:
	var win := PanelContainer.new()
	var sb := Style.box(Style.BG_WINDOW, Style.BORDER, 4, 0)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 16
	win.add_theme_stylebox_override("panel", sb)
	var v := Style.vbox(0)
	win.add_child(v)

	var title := PanelContainer.new()
	var tsb := Style.box(Style.BG_SURFACE, Color.TRANSPARENT, 4, 0)
	tsb.corner_radius_bottom_left = 0
	tsb.corner_radius_bottom_right = 0
	tsb.content_margin_left = 12
	tsb.content_margin_right = 12
	tsb.content_margin_top = 7
	tsb.content_margin_bottom = 7
	title.add_theme_stylebox_override("panel", tsb)
	var th := Style.hbox(10)
	_window_icon = _AppGlyph.new()
	th.add_child(_window_icon)
	_title_label = Style.label("", 13, Style.TEXT, true)
	th.add_child(_title_label)
	_title_sub = Style.label("", 12, Style.FAINT)
	th.add_child(_title_sub)
	th.add_child(Style.spacer())
	_who_label = Style.label("Not signed in", 12, Style.FAINT)
	th.add_child(_who_label)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(8, 0)
	th.add_child(gap)
	for ctl: Array in [["–", "Minimise", minimise_app], ["×", "Close", func() -> void: close_app()]]:
		var b := Button.new()
		b.text = ctl[0]
		b.tooltip_text = ctl[1]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(30, 22)
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_stylebox_override("normal", Style.box(Color.TRANSPARENT, Color.TRANSPARENT, 2, 0))
		b.add_theme_stylebox_override("hover", Style.box(Style.RED if ctl[0] == "×" else Style.BG_HOVER, Color.TRANSPARENT, 2, 0))
		b.add_theme_stylebox_override("pressed", Style.box(Style.BG_SELECT, Color.TRANSPARENT, 2, 0))
		b.add_theme_color_override("font_color", Style.MUTED)
		b.pressed.connect(ctl[2])
		th.add_child(b)
	title.add_child(th)
	v.add_child(title)

	var apps := Control.new()
	apps.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(apps)
	var app := Style.hbox(0)
	app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	apps.add_child(app)
	_siem = app
	mail = MailApp.new()
	mail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mail.setup(session)
	mail.toast_requested.connect(toast)
	apps.add_child(mail)
	chat.setup(session)
	phone.setup(session)
	chat_app = ChatApp.new()
	chat_app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chat_app.setup(chat, phone)
	chat_app.search_requested.connect(func(q: String) -> void: _on_investigate(q))
	apps.add_child(chat_app)
	chat.new_message.connect(func(text: String) -> void:
		Audio.play("message")
		if current_app() != "chat" or chat_app.selected != "":  # No toast for what you're reading.
			toast("Morgan: " + text.left(70) + ("…" if text.length() > 70 else ""), Style.BLUE))
	app.add_child(_build_nav())

	var content := MarginContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		content.add_theme_constant_override("margin_" + side, 14)
	app.add_child(content)
	var stack := Control.new()
	content.add_child(stack)

	incidents = IncidentsPage.new()
	incidents.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	incidents.setup(session)
	incidents.investigate_requested.connect(_on_investigate)
	incidents.close_requested.connect(func() -> void: close_dialog.open())
	incidents.contain_requested.connect(func() -> void: close_dialog.open(true))
	session.stage_fired.connect(_on_stage_fired)
	incidents.entity_selected.connect(func(e: Dictionary) -> void: entity_card.open(e, session.mode == "guided"))
	stack.add_child(incidents)

	logs = LogsPage.new()
	logs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	logs.setup(session)
	logs.toast_requested.connect(toast)
	stack.add_child(logs)

	intel = IntelPage.new()
	intel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	intel.setup(session)
	intel.search_requested.connect(func(q: String) -> void: _on_investigate(q))
	stack.add_child(intel)
	return win


func _build_nav() -> Control:
	var panel := PanelContainer.new()
	var sb := Style.box(Style.BG_INPUT, Color.TRANSPARENT, 0, 12)
	sb.border_color = Style.BORDER
	sb.border_width_right = 1
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(184, 0)
	var v := Style.vbox(4)
	panel.add_child(v)

	var brand := Style.hbox(9)
	brand.add_child(_NightjarMark.new())
	var names := Style.vbox(-2)
	var word := Style.label("Nightjar", 17, Style.TEXT)
	word.add_theme_font_override("font", Style.font("ui_heavy"))
	names.add_child(word)
	names.add_child(Style.label("hr-prod workspace", 11, Style.FAINT))
	brand.add_child(names)
	v.add_child(brand)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	v.add_child(gap)

	var pages: Array = [["incidents", "Incidents"], ["logs", "Logs"]]
	if session.has_intel():
		pages.append(["intel", "Threat intel"])
	for entry: Array in pages:
		var b := Button.new()
		b.text = entry[1]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("hover", Style.box(Style.BG_SURFACE_2, Color.TRANSPARENT, Style.RADIUS, 8))
		b.add_theme_font_override("font", Style.font("ui_medium"))
		var key: String = entry[0]
		b.pressed.connect(func() -> void:
			if key == "incidents" and not incidents.is_detail_visible():
				incidents.show_queue()
			show_page(key))
		_nav[key] = b
		v.add_child(b)

	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 10)
	v.add_child(gap2)
	v.add_child(Style.heading("Not on your licence", Style.FAINT))
	var locked: Array = ["Playbooks", "Watchlists"] if session.has_intel() else ["Threat intel", "Playbooks", "Watchlists"]
	for name: String in locked:
		var b := Button.new()
		b.text = name
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = true
		b.tooltip_text = "Your account doesn't have access to this yet."
		b.add_theme_stylebox_override("disabled", Style.box(Color.TRANSPARENT, Color.TRANSPARENT, Style.RADIUS, 8))
		b.add_theme_font_override("font", Style.font("ui"))
		v.add_child(b)

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(fill)
	v.add_child(Style.heading("NQL quick reference", Style.FAINT))
	var help := Style.rich(
		"[color=#%s]%s[/color]\n" % [Style.hex(Style.MUTED), Style.mono("SigninLogs\n| where City == \"x\"\n| where City contains \"x\"\n| where City in (\"a\",\"b\")\n| project City, Country\n| order by City desc\n| distinct City\n| summarize count() by City\n| count\n| take 20", 11)]
		+ "[font_size=11][color=#%s]Compare with == != =~ > < >= <=\nNames ignore case.\nCtrl+Space shows suggestions.[/color][/font_size]" % Style.hex(Style.FAINT))
	help.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(help)
	return panel


func _build_taskbar() -> Control:
	var bar := PanelContainer.new()
	var sb := Style.box(Style.BG_INPUT, Color.TRANSPARENT, 0, 0)
	sb.border_color = Style.BORDER
	sb.border_width_top = 1
	sb.content_margin_left = 10
	sb.content_margin_right = 14
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	bar.add_theme_stylebox_override("panel", sb)
	var h := Style.hbox(10)
	bar.add_child(h)
	var leave := Style.button("Close laptop")
	leave.add_theme_font_size_override("font_size", 12)
	leave.tooltip_text = "Back to the office"
	leave.pressed.connect(close_laptop)
	h.add_child(leave)
	var pause_btn := Style.button("Pause")
	pause_btn.add_theme_font_size_override("font_size", 12)
	pause_btn.tooltip_text = "Pause the shift (Esc)"
	pause_btn.pressed.connect(pause)
	h.add_child(pause_btn)
	h.add_child(VSeparator.new())
	for entry: Array in [["siem", APP_NAME], ["mail", "Mail"]]:
		var b := Style.button(entry[1])
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_stylebox_override("hover", Style.box(Style.BG_HOVER, Color.TRANSPARENT, 2, 6))
		var key: String = entry[0]
		b.pressed.connect(func() -> void: _on_taskbar_app(key))
		_taskbar_apps[key] = b
		h.add_child(b)
	mail.unread_changed.connect(func(n: int) -> void:
		_taskbar_apps["mail"].text = "Mail (%d)" % n if n > 0 else "Mail"
		desktop_icons["mail"].set_badge(n))
	_taskbar_apps["mail"].text = "Mail (%d)" % mail.unread_count()
	desktop_icons["mail"].set_badge(mail.unread_count())
	var chat_btn := Style.button("Chat")
	chat_btn.add_theme_font_size_override("font_size", 12)
	chat_btn.add_theme_stylebox_override("hover", Style.box(Style.BG_HOVER, Color.TRANSPARENT, 2, 6))
	chat_btn.pressed.connect(func() -> void: _on_taskbar_app("chat"))
	_taskbar_apps["chat"] = chat_btn
	h.add_child(chat_btn)
	chat.changed.connect(func() -> void:
		chat_btn.text = "Chat (%d)" % chat.unread if chat.unread > 0 else "Chat"
		desktop_icons["chat"].set_badge(chat.unread))
	h.add_child(VSeparator.new())
	_wait_btn = Style.button("Fast-forward")
	_wait_btn.add_theme_font_size_override("font_size", 12)
	_wait_btn.tooltip_text = "Run the clock %d times faster until you stop it. Alerts still come in, and their SLAs keep running." % int(CaseSession.FAST_FORWARD)
	_wait_btn.pressed.connect(func() -> void: set_fast_forward(not session.fast_forward))
	_wait_btn.visible = false
	h.add_child(_wait_btn)
	h.add_child(Style.spacer())
	h.add_child(Style.label("●", 9, Style.OK))
	h.add_child(Style.label("VPN", 12, Style.MUTED))
	h.add_child(VSeparator.new())
	_taskbar_user = Style.label("—", 12, Style.MUTED)
	h.add_child(_taskbar_user)
	h.add_child(VSeparator.new())
	h.add_child(Style.label(str(session.data.get("date_label", "")), 12, Style.MUTED))
	_focus_label = Style.label("", 12, Style.MUTED)
	_focus_label.tooltip_text = "Focus drains through the night. Coffee in the kitchen helps."
	h.add_child(_focus_label)
	h.add_child(VSeparator.new())
	_clock = Style.label("--:--:--", 14, Style.SODIUM, true)
	_clock.add_theme_font_override("font", Style.font("mono_bold"))
	_clock.tooltip_text = "Shift time (UTC)"
	h.add_child(_clock)
	return bar


func _on_taskbar_app(key: String) -> void:
	if key == _active_app:
		minimise_app()
	else:
		show_app(key)


func _build_toast() -> void:
	_toast = PanelContainer.new()
	_toast_label = Style.label("", 13, Style.TEXT)
	_toast_label.add_theme_font_override("font", Style.font("ui_medium"))
	_toast.add_child(_toast_label)
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.z_index = 10  # above the office room too
	add_child(_toast)


# --- Behaviour ---------------------------------------------------------------------

## A short notification above the taskbar; the bar on its left is coloured by meaning.
func toast(text: String, color := Style.MUTED) -> void:
	var sb := Style.box(Style.BG_SURFACE_2, Color.TRANSPARENT, Style.RADIUS, 12)
	sb.border_color = color
	sb.border_width_left = 3
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 10
	_toast.add_theme_stylebox_override("panel", sb)
	_toast_label.text = text
	_toast.reset_size()
	# Bottom-left: dialogs keep their buttons on the right, so a toast never covers them.
	_toast.position = Vector2(24, size.y - _toast.size.y - 52)
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.2)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)


func _on_investigate(query: String) -> void:
	show_app("siem")
	show_page("logs")
	if query != "":
		logs.set_query(query, true)
	else:
		logs.editor().grab_focus()


func _on_close_confirmed(classification: String, comment: String, actions: Array) -> void:
	var d := session.close_case(classification, comment, actions)
	debrief.show_report(d, session.all_closed())
	_update_wait_button()
	# Only when nothing that has come in is still open: the tip says the queue is clear.
	if session.can_fast_forward() and session.arrived_indices().all(func(k: int) -> bool: return session.is_closed(k)):
		tip("quiet")
	chat.on_closed(d)
	_update_wallboard()


func _on_sign_in(mode: String, timed: bool, username: String) -> void:
	if not career.has_week():
		career.begin_week(username, mode, timed)
	start_shift(career.mode, career.timed, career.username)


func _on_debrief_continue() -> void:
	if session.all_closed():
		end_night()
		return
	debrief.visible = false
	show_app("siem")
	show_page("incidents")
	incidents.show_queue()


func _hook_sound(n: Node) -> void:
	if n is BaseButton and is_ancestor_of(n) and not n.pressed.is_connected(_click):
		n.pressed.connect(_click)


## Too much coffee: the screen trembles in short bursts (unless screen effects are off).
func _shake(delta: float) -> void:
	_shake_t += delta
	var on := session.is_jittery() and Settings.screen_effects and not night_over and not is_paused()
	if on and fmod(_shake_t, 2.6) < 0.7:
		if fmod(_shake_t, 0.05) < delta:
			position = Vector2(randf_range(-1.6, 1.6), randf_range(-1.2, 1.2)).round()
	elif position != Vector2.ZERO:
		position = Vector2.ZERO


## The SOC desk phone: it rings (main keeps it ringing, the office shows it), you answer it
## at your desk, or the caller leaves a voicemail on their page in Chat.
func _on_desk_phone(id: String, state: String) -> void:
	var call: Dictionary = {}
	for c: Dictionary in session.desk_calls():
		if c.id == id:
			call = c
	match state:
		"ringing":
			_ring_t = 0.0
			if not is_in_room():
				toast("Your desk phone is ringing. Close the laptop to answer it.", Style.AMBER)
		"missed":
			toast("Missed call from %s. Their voicemail is in Chat." % str(call.get("caller", "someone")), Style.AMBER)
			if call.has("contact"):
				phone.add_voicemail(str(call.contact), str(call.get("voicemail", "")))


## The attacker took their next step: a new alert-like toast, the wallboard flashes, and
## Morgan (if she's on) notices.
func _on_stage_fired(incident_id: String, stage: Dictionary) -> void:
	if night_over:
		return
	# Morgan's line first: its chat toast would otherwise replace the red one.
	if str(stage.get("lead", "")) != "" and session.lead_on_call():
		chat.say_lead(str(stage.lead))
	Audio.play("alert_high" if stage.get("critical", false) else "alert")
	toast("%s: %s" % [incident_id, str(stage.get("text", "The attacker moved on."))], Style.RED)
	if room != null and is_in_room():
		room.notify_alert(Style.RED)


## Out of focus: you slept at the desk.
func _on_fell_asleep() -> void:
	var m := session.fall_asleep()
	if m > 0.0:
		toast("You fell asleep at your desk and woke up at %s, %d minutes later." % [
			CaseSession.format_clock(session.clock).left(5), int(m)], Style.RED)


## Fast-forwards the shift clock (FAST_FORWARD x) until you stop it, or stops it.
func set_fast_forward(on := true) -> void:
	session.fast_forward = on and session.can_fast_forward()
	_update_wait_button()


func _update_wait_button() -> void:
	if _wait_btn == null:
		return
	_wait_btn.visible = started and session.can_fast_forward()
	_wait_btn.text = "Normal speed" if session.fast_forward else "Fast-forward"
	_wait_btn.add_theme_color_override("font_color", Style.SODIUM if session.fast_forward else Style.TEXT)


## Your eyes closed for a long moment: minutes went by.
func _on_nodded_off() -> void:
	if session.nod_off():
		toast("You nodded off for %d minutes. Get a coffee." % int(CaseSession.NOD_OFF_MINUTES), Style.RED)


func _click() -> void:
	Audio.play("click")


func _on_incident_arrived(incident_id: String) -> void:
	var inc := session.incident(session.index_of(incident_id))
	Audio.play("alert_high" if inc.alert.severity == "High" else "alert")
	toast("New %s incident %s: %s" % [str(inc.alert.severity).to_lower(), incident_id, inc.alert.rule],
		Style.SEVERITY_COLORS.get(inc.alert.severity, Style.MUTED))
	_update_wait_button()
	if room != null and is_in_room():
		room.notify_alert(Style.SEVERITY_COLORS.get(inc.alert.severity, Style.MUTED))
	_update_wallboard()


## Mirrors the open incident count on the office wallboard.
func _update_wallboard() -> void:
	if room == null:
		return
	room.open_incidents = session.open_count()
	var worst := ""
	for i: int in session.arrived_indices():
		if not session.is_closed(i):
			var sev: String = session.incident(i).alert.severity
			if worst == "" or (sev == "High") or (sev == "Medium" and worst == "Low"):
				worst = sev
	room.worst_severity = worst


## Ends the night: hands anything still open to the day shift, records the night in the
## career (strikes, flags, next night; saved) and shows Morgan's review.
func end_night() -> void:
	if night_over or not started:
		return
	# The last night closes with the case file, before Morgan's review.
	if session.data.has("case_file") and not practice and _case_result.is_empty():
		if not case_file.visible:
			session.fast_forward = false
			session.paused = true  # Filling in the form takes no shift time.
			case_file.open(session.data.case_file)
		return
	session.paused = false
	night_over = true
	session.fast_forward = false
	if tip_card != null:
		tip_card.visible = false  # Tips belong to the shift, not to Morgan's review.
	session.finish_shift()
	var summary := session.night_summary()
	if not _case_result.is_empty():
		summary["case"] = _case_result
	var outcome: Dictionary
	if practice:
		outcome = career.practice_outcome(night_index, summary)
	else:
		outcome = career.record_night(night_index, summary, {"timed": session.timed, "coffees": session.coffees})
	for overlay: Control in [close_dialog, debrief, entity_card]:
		overlay.visible = false
	_update_wallboard()
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 0.0
	review.show_review(outcome, summary, session.analyst)
	get_tree().create_timer(0.35).timeout.connect(func() -> void: Audio.play("stamp"))


## After the review: a fresh scene shows the rota with the next night.
func _go_home() -> void:
	get_tree().reload_current_scene()


func _show_fatal(msg: String) -> void:
	var l := Label.new()
	l.text = "Could not start the night:\n" + msg
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(l)
	push_error(msg)


## Nightjar's logo: a crescent moon with the bird's eye catching the light.
class _NightjarMark extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(26, 26)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size / 2.0
		draw_circle(c, 12.0, Color("e3e5ea"))
		draw_circle(c + Vector2(5, -4), 10.5, Color("0b0e15"))
		draw_circle(c + Vector2(-3, 3), 2.2, Color("0b0e15"))


## The running app's icon in the window's title bar.
class _AppGlyph extends Control:
	const Icon := preload("res://scripts/ui/desktop_icon.gd")

	func _init() -> void:
		custom_minimum_size = Vector2(18, 18)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Icon.draw_app_glyph(self, str(get_meta("app", "siem")), Rect2(Vector2.ZERO, size))
