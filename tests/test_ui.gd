extends "res://tests/test_base.gd"
## Smoke tests: load the real main scene headless and play nights through the UI code.
## Each test uses its own save file, so progress never leaks between tests.

const Career := preload("res://scripts/case/career.gd")
const Session := preload("res://scripts/case/case_session.gd")
const CaseSession := Session
const MainScript := preload("res://scripts/main.gd")
const SAVE := "user://test_ui_career.json"

var main: Node


func _wipe_save() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


## Writes a week in progress: `current` nights played, with these strikes and flags.
func _save_week(current: int, strikes := 0, flags: Dictionary = {}, mode := "standard") -> void:
	var c := Career.new(SAVE)
	c.load_campaign()
	c.begin_week("test.analyst", mode, true)
	c.current = current
	c.strikes = strikes
	c.flags = flags
	for i in current:
		c.results.append({"night": i, "number": i + 1, "passed": true, "strike": false, "grade": "good",
			"reason": "", "score": 0.7, "stars": 4, "max_stars": 6, "incidents": []})
	c.save()


## Loads the game. With a mode, it leaves the rota and signs in straight away.
func _load_main(mode := "", timed := true, keep_save := false) -> void:
	if not keep_save:
		_wipe_save()
	# LOOK=2d runs these on the pixel-art office, LOOK=eyes in first person (tests/run.sh does all three).
	preload("res://scripts/case/settings.gd").look_3d = OS.get_environment("LOOK") != "2d"
	preload("res://scripts/case/settings.gd").first_person = OS.get_environment("LOOK") == "eyes"
	main = load("res://scenes/main.tscn").instantiate()
	main.career_path = SAVE
	main.show_title = false
	tree.root.add_child(main)
	await tree.process_frame
	if mode != "":
		main.begin_night()
		main.login.start_with(mode, timed)
		main.show_app("siem")


func teardown() -> void:
	if is_instance_valid(main):
		main.queue_free()
	_wipe_save()


func _pin_tasks_via_ui(i: int) -> void:
	main.session.set_active(i)
	for cp: Dictionary in main.session.incident(i).checkpoints:
		if not cp.has("how") or str(cp.row_ids[0]).begins_with("m-"):
			var mail_id: String = cp.row_ids.filter(func(id: String) -> bool: return id.begins_with("m-"))[0]
			main.show_app("mail")
			main.mail.open_message(mail_id)
			check(main.mail.pin_current(), "%s pinned from Mail" % cp.id)
			main.show_app("siem")
			continue
		var r: Dictionary = main.run_query(cp.how)
		var index: int = -1
		for j in r.row_ids.size():
			if cp.row_ids.has(r.row_ids[j]):
				index = j
				break
		check(index >= 0 and main.logs.pin_result_row(index), "%s pinned via UI" % cp.id)


## With nothing open, fast-forwards until the next alert comes in, then back to normal speed.
func _wait_for_next_alert() -> void:
	var before: int = main.session.arrived_indices().size()
	main.set_fast_forward(true)
	var guard := 0
	while main.session.arrived_indices().size() == before and main.session.fast_forward and guard < 4000:
		main.session.advance(0.25)
		guard += 1
	main.set_fast_forward(false)


func _close_all_correctly() -> void:
	for i in main.session.incidents.size():
		if not main.session.is_arrived(i) or main.session.is_closed(i):
			continue
		main.incidents.open_incident(i)
		main.session.assign()
		_pin_tasks_via_ui(i)
		var inc: Dictionary = main.session.incident(i)
		var actions: Array = inc.responses.get("required", []) + inc.responses.get("recommended", [])
		main.close_with(inc.truth.classification, "Checked.", actions)
		main.debrief.continue_requested.emit()
	if main.session.can_fast_forward():
		_wait_for_next_alert()


# --- The title screen, the rota and the office ---------------------------------------------

func test_title_screen_clocks_in_to_the_rota() -> void:
	_wipe_save()
	MainScript.title_done = false
	main = load("res://scenes/main.tscn").instantiate()
	main.career_path = SAVE
	tree.root.add_child(main)
	await tree.process_frame
	check(main.title != null and main.title.visible, "the title screen comes first")
	check_eq(main.title.status_line, "TONIGHT: NIGHT 1 OF 5", "it says which night is next")
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	main.title._gui_input(key)
	check(main.title.is_clocking_in(), "Enter punches the time card")
	await tree.create_timer(main.title.leave_time() + 0.3).timeout
	check(main.title == null, "after the stamp and the fade, the title screen is gone")
	check(main.week.visible, "and the rota is shown")
	check(MainScript.title_done, "the title isn't shown again this session")


func test_no_walking_behind_the_rota() -> void:
	await _load_main()
	var from: Vector2 = main.room.player
	var key := InputEventKey.new()
	key.keycode = KEY_D
	key.physical_keycode = KEY_D
	key.pressed = true
	Input.parse_input_event(key)
	await tree.create_timer(0.3).timeout
	check_eq(main.room.player, from, "keys pressed on the rota don't move you in the office behind it")
	main.begin_night()
	await tree.create_timer(0.3).timeout
	check(main.room.player.x > from.x, "and they do once you're in it")
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await tree.process_frame


func test_starts_with_the_rota() -> void:
	await _load_main()
	check(main.week.visible, "the night rota is shown first")
	check_eq(main.week._start.text, "Start night 1", "night 1 is tonight")
	check(not main.week._new_week.visible, "nothing to wipe yet")
	main.week._start.pressed.emit()
	check(not main.week.visible and main.is_in_room(), "starting the night leads into the office")
	check_eq(main.room.night_label, "Night 1, Thu 10 Dec", "the office knows which night it is")


func test_desktop_opens_apps_in_a_window() -> void:
	await _load_main()
	main.begin_night()
	main.login.start_with("standard", true)
	check(main.is_desktop_visible(), "signing in shows the desktop")
	check_eq(main.current_app(), "", "no app is open yet")
	check_eq(main.desktop_icons.keys(), ["siem", "mail", "chat"], "three apps on the desktop")
	check(main.desktop_icons["chat"].badge >= 1, "Chat's icon shows Morgan's unread message")
	main.desktop_icons["mail"].opened.emit()
	check(not main.is_desktop_visible() and main.current_app() == "mail", "double-clicking Mail opens it")
	main.desktop_icons["siem"].opened.emit()
	check_eq(main.current_app(), "siem", "the SIEM comes to the front")
	check(main.is_app_open("mail"), "Mail keeps running behind it")
	main.minimise_app()
	check(main.is_desktop_visible() and main.is_app_open("siem"), "minimising shows the desktop; the app keeps running")
	main._on_taskbar_app("siem")
	check_eq(main.current_app(), "siem", "the taskbar brings it back")
	main.close_app()
	check_eq(main.current_app(), "mail", "closing the SIEM brings Mail forward")
	main.close_app()
	check(main.is_desktop_visible() and not main.is_app_open("mail"), "closing the last app shows the desktop")
	main.desktop_icons["chat"].opened.emit()
	check_eq(main.chat.unread, 0, "opening Chat reads Morgan's message")


func test_starts_in_the_office() -> void:
	await _load_main()
	main.begin_night()
	check(main.is_in_room(), "the game starts in the office")
	check(not main.room.near_desk(), "the player starts away from the desk")
	check_eq(main.room.interact(), "", "nothing to use from where you start... or at least not the laptop")
	main.room.stand_at("laptop")
	check(main.room.near_desk(), "now at the desk")
	check_eq(main.room.interact(), "laptop", "laptop opens at the desk")
	await tree.create_timer(main.room.open_time() + 0.8).timeout
	check(not main.is_in_room(), "room fades out after opening the laptop")
	check(main.login.visible, "sign-in screen behind it")
	main.close_laptop()
	check(main.is_in_room(), "closing the laptop returns to the office")


func test_office_interactions() -> void:
	await _load_main("standard", true)
	main.close_laptop()
	var room = main.room
	room.stand_at("server")
	check_eq(room.interact(), "server", "server room door")
	check(room.is_talking(), "a message box is shown")
	room.close_dialogue()
	main.session.focus = 40.0
	var before: float = main.session.clock
	room.stand_at("coffee")
	check_eq(room.interact(), "coffee", "coffee machine")
	check(main.session.focus > 75.0, "coffee restores focus")
	room.close_dialogue()
	room.stand_at("fridge")
	check_eq(room.interact(), "fridge", "the fridge")
	check_eq(room.option_count(), 2, "offers your snack")
	room.choose_option(1)
	check_eq(main.session.snacks, 1, "and you eat it")
	check(main.session.clock > before, "and takes shift time")
	room.close_dialogue()
	room.stand_at("dev")
	check(room.dev.seated(), "Dev is at his desk")
	check_eq(room.interact(), "dev", "talk to Dev")
	var options: int = room.option_count()
	check(options >= 3, "Dev has things to say")
	room.choose_option(options)  # last option ends the conversation
	check(not room.is_talking(), "conversation ends")


func test_dev_knows_about_the_internet_drop() -> void:
	await _load_main("standard", false)
	var room = main.room
	var labels := func() -> Array: return room._dlg_options.get_children().map(func(b): return b.text)
	room.stand_at("dev")
	room.interact()
	check(not labels.call().any(func(t): return t.contains("internet")), "no clue before the alert")
	room.close_dialogue()
	main.close_with("BenignPositive")  # Lena's; the clock skips to the next alert
	room.interact()
	check(labels.call().any(func(t): return t.contains("internet")), "Dev mentions the internet drop once it's relevant")


func test_starts_at_sign_in_with_clock_stopped() -> void:
	await _load_main()
	main.begin_night()
	check(main.login.visible, "sign-in screen shown first")
	check(not main.started, "shift not started")
	var before: float = main.session.clock
	main._process(10.0)
	check_eq(main.session.clock, before, "clock does not run before the shift starts")
	main.login.start_with("standard", true)
	check(not main.login.visible, "sign-in screen hidden after start")
	check_eq(main.session.mode, "standard", "mode applied")
	check(main.career.has_week(), "signing in on night 1 starts the week")
	main._process(10.0)
	check(main.session.clock > before, "clock runs once the shift starts")


# --- Investigating -----------------------------------------------------------------------

func test_guided_play_through() -> void:
	await _load_main("guided", true)
	check_eq(main.current_page(), "incidents", "starts on the incident queue")

	var bad: Dictionary = main.run_query("SigninLogs | where user == \"lena.marsh\"")
	check(not bad.ok, "unknown column reports an error")
	check(main.status_text().contains("UserPrincipalName"), "error suggests UserPrincipalName")
	var empty: Dictionary = main.run_query("SigninLogs | where userprincipalname == \"lena.marsh\"")
	check(empty.ok and empty.total == 0, "partial value with == finds nothing")
	check(main.status_text().contains("contains"), "zero rows after == hints at contains")

	main.session.assign()
	_pin_tasks_via_ui(0)
	var d: Dictionary = main.close_with("BenignPositive", "Approved travel; own device.")
	check(main.is_debrief_visible(), "debrief shown")
	check(d.correct, "correct classification")
	check_eq(d.star_count, 3, "three stars on a clean, thorough, correct run")
	check_eq(d.sla_breaches, 0, "no SLA breach on a fast run")


func test_standard_mode_hides_task_progress() -> void:
	await _load_main("standard", true)
	var toasts: Array = []
	main.logs.toast_requested.connect(func(t: String) -> void: toasts.append(t))
	var r: Dictionary = main.run_query('Devices | where DeviceName == "LAPTOP-LM01"')
	check(r.ok and r.total == 1, "device query")
	main.logs.pin_result_row(0)
	check_eq(toasts.size(), 1, "one toast")
	check(not str(toasts[0]).contains("Task"), "no task confirmation in Standard mode: %s" % toasts[0])
	main.close_dialog.open()
	check(not main.close_dialog._summary.text.contains("Tasks done"), "close dialog does not reveal task progress")
	main.close_dialog.visible = false


func test_entity_card_by_mode() -> void:
	await _load_main("standard", true)
	var account: Dictionary = main.session.incident().alert.entities[0]
	main.incidents.entity_selected.emit(account)
	check(main.entity_card.visible, "entity card opens")
	check(not main.entity_card._lookup.visible, "no ready-made lookup in Standard mode")
	main.entity_card.insert_requested.emit("\"%s\"" % account.value)
	check_eq(main.current_page(), "logs", "insert switches to Logs")
	check(main.logs.editor().text.contains(account.value), "value inserted into the query box")
	main.queue_free()
	await _load_main("guided", true)
	main.incidents.entity_selected.emit(account)
	check(main.entity_card._lookup.visible, "Guided mode offers the lookup")


func test_mail_evidence() -> void:
	await _load_main("standard", true)
	main.show_app("mail")
	check_eq(main.current_app(), "mail", "mail app shown")
	var unread_before: int = main.mail.unread_count()
	main.mail.open_message("m-01")
	check_eq(main.mail.unread_count(), unread_before - 1, "reading marks as read")
	check(main.mail.pin_current(), "email pinned")
	var done: Array = main.session.task_status().filter(func(t): return t.done).map(func(t): return t.id)
	check_eq(done, ["cp_reason"], "the expo email counts as the business reason")


func test_assign_acknowledges() -> void:
	await _load_main("standard", true)
	check(not main.session.is_assigned(), "unassigned at start")
	main._process(5.0)
	main.session.assign()
	check(main.session.sla().acknowledged, "assigning acknowledges")
	check(not main.session.sla().ack_breached, "acknowledged within SLA")


func test_query_history() -> void:
	await _load_main("standard", true)
	main.run_query("SigninLogs | take 3")
	main.run_query("Devices | take 1")
	main.run_query("SigninLogs | take 3")
	check_eq(main.logs.history_items(), ["SigninLogs | take 3", "Devices | take 1"], "newest first, no repeats")
	main.logs._fill_history()
	main.logs._history.get_popup().id_pressed.emit(1)
	check_eq(main.logs.editor().text, "Devices | take 1", "picking one puts it back in the editor")


func test_pause_stops_the_clock() -> void:
	await _load_main("standard", true)
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	main._unhandled_key_input(key)
	check(main.is_paused() and main.pause_menu.is_open(), "Esc pauses the night")
	var before: float = main.session.clock
	main._process(30.0)
	check_eq(main.session.clock, before, "the clock doesn't move while paused")
	main._unhandled_key_input(key)
	check(not main.is_paused() and not main.pause_menu.is_open(), "Esc again resumes")
	main._process(1.0)
	check(main.session.clock > before, "and the clock runs again")


func test_settings_are_kept() -> void:
	const Settings := preload("res://scripts/case/settings.gd")
	var real_path: String = Settings.path
	Settings.path = "user://test_settings.cfg"
	Settings.reset()
	Settings.ensure_loaded()
	Settings.set_volume("sfx", 0.3)
	Settings.tips = false
	Settings.screen_effects = false
	Settings.save()
	Settings.reset()
	Settings.ensure_loaded()
	check(absf(Settings.sfx - 0.3) < 0.001 and not Settings.tips, "settings survive a restart")
	check(not Settings.screen_effects, "including screen effects")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	Settings.path = real_path
	Settings.reset()


func test_tips_show_once() -> void:
	const Settings := preload("res://scripts/case/settings.gd")
	var real_path: String = Settings.path
	Settings.path = "user://test_settings.cfg"
	Settings.reset()
	await _load_main("standard", true)
	check(main.tip_card.visible and main.tip_card.current == "desktop", "a first tip on the desktop")
	main.show_page("logs")
	check_eq(main.tip_card.current, "logs", "a tip the first time you open Logs")
	main.tip_card.visible = false
	main.show_page("incidents")
	main.show_page("logs")
	check(not main.tip_card.visible, "but only once")
	Settings.tips = false
	main.incidents.open_incident(0)
	check(not main.tip_card.visible, "no tips once they're turned off")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	Settings.path = real_path
	Settings.reset()


func test_count_rows_cannot_be_pinned() -> void:
	await _load_main("standard", true)
	var r: Dictionary = main.run_query("SigninLogs | count")
	check(r.ok, "count runs")
	check(not main.logs.pin_result_row(0), "count row is not pinnable")
	check(main.status_text().contains("can't be pinned"), "explains why")


func test_autocomplete_in_editor() -> void:
	await _load_main("standard", true)
	main.show_page("logs")
	var ed: CodeEdit = main.logs.editor()
	ed.text = "SigninLogs | where user"
	ed.set_caret_column(ed.text.length())
	ed.grab_focus()
	ed.request_code_completion()
	await tree.process_frame
	var names: Array = ed.get_code_completion_options().map(func(o): return o.display_text)
	check(names.has("UserPrincipalName"), "editor offers UserPrincipalName for 'user' (got %s)" % [names])


func test_closed_incident_takes_no_more_evidence() -> void:
	await _load_main("standard", true)
	main.close_with("BenignPositive")
	main.session.set_active(0)
	var r: Dictionary = main.run_query("SigninLogs | take 1")
	check(r.ok, "query runs")
	check(not main.logs.pin_result_row(0), "can't pin to a closed incident")
	check(main.status_text().contains("closed"), "explains why")


func test_username_sign_in() -> void:
	await _load_main()
	main.begin_night()
	main.login._name.text = "  "
	main.login._on_start()
	check(main.login.visible and not main.started, "an empty username does not start the shift")
	check(main.login._error.text != "", "and says why")
	main.login.start_with("standard", true, "Jane Doe!")
	check_eq(main.session.analyst, "jane.doe", "name cleaned: lower case, space to dot, symbols dropped")
	check_eq(main._taskbar_user.text, "jane.doe", "taskbar shows the name")
	main.session.assign()
	check_eq(main.incidents._owner_text(), "jane.doe", "assigned incidents are owned by the player")
	check(main.mail._account.text.begins_with("jane.doe@"), "mail account uses the name")


func test_shift_lead_chat() -> void:
	await _load_main("standard", true)
	check(main.chat.messages.size() == 1 and main.chat.unread == 1, "Morgan says hello at the start of the shift")
	check_eq(main._taskbar_apps["chat"].text, "Chat (1)", "unread badge on the taskbar")
	main.show_app("chat")
	check_eq(main.chat.unread, 0, "opening Chat marks it read")
	main.chat.reply(1)
	check_eq(main.chat.messages.size(), 3, "my reply and Morgan's answer")
	check(main.chat.messages[2].text.contains("strike"), "Morgan explains how nights are judged")
	# Over-react on the benign case: Morgan reacts to the consequence.
	main.close_with("BenignPositive", "", ["disable_account"])
	check(main.chat.messages[-1].text.contains("disabled"), "Morgan mentions Lena's disabled account")


# --- Whole nights -----------------------------------------------------------------------

func test_night_one_through_ui() -> void:
	await _load_main("standard", true)
	var arrived: Array = []
	main.session.incident_arrived.connect(func(id: String) -> void: arrived.append(id))
	main.incidents.open_incident(0)
	main.session.assign()
	_pin_tasks_via_ui(0)
	var d1: Dictionary = main.close_with("BenignPositive", "Travel.")
	check_eq(d1.star_count, 3, "Lena: three stars")
	check(arrived.is_empty() and main._wait_btn.visible, "nothing new yet: the taskbar offers to fast-forward")
	_wait_for_next_alert()
	check_eq(arrived, ["ALR-10443"], "the Iceland alert arrives after the wait")
	check_eq(main.room.open_incidents, 1, "wallboard shows the new incident")
	main.debrief.continue_requested.emit()
	check(not main.debrief.visible, "back to the queue")
	main.incidents.open_incident(1)
	main.session.assign()
	_pin_tasks_via_ui(1)
	var d2: Dictionary = main.close_with("FalsePositive", "New office line, wrong location.", ["tune_rule"])
	check(d2.correct and d2.response_mistakes == 0, "Iceland alert: right call, no over-reaction")
	check_eq(d2.star_count, 3, "three stars")
	main.debrief.continue_requested.emit()
	check(main.is_review_visible(), "Morgan's end-of-shift review")
	check(main.review.last_outcome.passed, "night passed")
	check_eq(main.review._stamp_label.text, "NIGHT PASSED", "stamped")
	check_eq(main.career.current, 1, "night 2 is next")
	check(main.career.flags.has("geo_rule_tuned"), "the tuning request is carried over")
	var saved := Career.new(SAVE)
	saved.load_campaign()
	saved.load_save()
	check_eq(saved.current, 1, "and the career is saved")


func test_night_two_follows_night_one() -> void:
	_wipe_save()
	_save_week(1, 0, {"lena_locked_out": "x", "geo_rule_untuned": "x"})
	var c := Career.new(SAVE)
	c.load_campaign()
	c.load_save()
	c.results[0].incidents = [{"id": "ALR-10442", "title": "t", "rule": "Sign-in from a country not seen",
		"severity": "Medium", "created": "2026-12-10T02:14:37Z", "chosen": "BenignPositive", "comment": "Travel.",
		"unfinished": false}]
	c.save()
	await _load_main("", true, true)
	check_eq(main.session.data.id, "night2", "night 2 is loaded")
	check_eq(main.week._start.text, "Start night 2", "the rota offers night 2")
	check(main.week._new_week.visible, "a week in progress can be wiped")
	main.begin_night()
	check(main.login._name.text == "test.analyst" and not main.login._name.editable, "same analyst, locked")
	main.login._on_start()
	check(main.started, "night 2 starts")
	check(main.chat.messages[0].text.contains("Night two"), "Morgan greets you first")
	check(main.chat.messages[1].text.contains("Ravi"), "then brings up Lena's lock-out")
	check(main.session.incidents.any(func(i): return i.id == "ALR-10474"), "the untuned rule fires again tonight")
	check_eq(main.session.data.queue[0].id, "ALR-10442", "last night's closure tops the closed queue")
	check_eq(main.session.data.queue[0].owner, "test.analyst", "closed by you")
	check(main.mail.unread_count() < main.session.data.mail.size(), "last night's mail is already read")


func test_night_two_through_ui() -> void:
	_wipe_save()
	_save_week(1)
	await _load_main("", true, true)
	main.begin_night()
	main.login._on_start()
	var guard := 0
	while not main.session.all_closed() and guard < 10:
		guard += 1
		_close_all_correctly()
	check(main.is_review_visible(), "review after the last incident")
	check(main.review.last_outcome.passed, "a correct night 2 passes")
	check(main.career.is_playable(), "night 3 is next")


func test_night_three_through_ui() -> void:
	_wipe_save()
	_save_week(2)
	await _load_main("", true, true)
	check_eq(main.session.data.id, "night3", "night 3 is loaded")
	check(main.session.tables.has("DeviceEvents"), "with the endpoint logs")
	main.begin_night()
	main.login._on_start()
	var guard := 0
	while not main.session.all_closed() and guard < 10:
		guard += 1
		_close_all_correctly()
	check(main.is_review_visible(), "review after the last incident")
	check(main.review.last_outcome.passed, "a correct night 3 passes")
	check(main.career.is_playable() and main.career.current == 3, "night 4 is next")


func test_practice_replay_changes_nothing() -> void:
	_wipe_save()
	_save_week(1)
	var c := Career.new(SAVE)
	c.load_campaign()
	c.load_save()
	c.results[0]["flags_before"] = {}
	c.save()
	MainScript.practice_night = 0
	await _load_main("", true, true)
	check(main.practice, "night 1 loads for practice")
	check_eq(main.session.data.id, "night1", "the right night")
	check(not main.week.visible, "straight into the office")
	main.login._on_start()
	main.show_app("siem")
	for i in main.session.incidents.size():
		main.session.set_active(i)
		main.close_with(main.session.incident(i).truth.classification)
		main.debrief.continue_requested.emit()
	check(main.is_review_visible(), "a review at the end")
	check(main.review._stamp_label.text.begins_with("PRACTICE"), "stamped as practice")
	check_eq(main.review._continue.text, "Back to the rota", "and back to the rota")
	var after := Career.new(SAVE)
	after.load_campaign()
	after.load_save()
	check_eq([after.current, after.strikes, after.results.size()], [1, 0, 1], "the career is untouched")


func test_no_fast_forward_before_signing_in() -> void:
	await _load_main()
	main.begin_night()
	var room = main.room
	var press := InputEventKey.new()
	press.keycode = KEY_F
	press.pressed = true
	room._gui_input(press)
	check(not main.session.fast_forward, "F does nothing before you've signed in")
	main.session.fast_forward = true  # Even if it were set somehow...
	main.login.start_with("standard", true)
	check(not main.session.fast_forward, "...signing in starts the shift at normal speed")
	check(room.shift_started, "the office knows the shift has started")


func test_answering_the_desk_phone_in_the_office() -> void:
	await _load_main("standard", true)
	main.session.data["desk_calls"] = [{"id": "test_call", "at": "2026-12-10T02:40:00Z", "caller": "Ellie Ward",
		"contact": "ellie", "greeting": "Dispatch here.", "voicemail": "Ring me back.",
		"topics": [{"label": "What's up?", "text": "Someone asked for the door code.",
			"learn": {"flag": "door_code_call_known", "note": "Ellie told you."}}]}]
	main.close_laptop()
	var room = main.room
	main.session.advance(10.0 * 60.0 / Session.TIME_SCALE)
	room._process(0.01)
	room.stand_at("deskphone")
	check_eq(room.current_spot(), "deskphone", "the ringing phone is what you reach for")
	check_eq(room.interact(), "deskphone", "you pick it up")
	check(room.is_talking() and main.session.desk_call_state("test_call") == "answered", "and talk")
	room.choose_option(1)
	check(main.session.night_flags.has("door_code_call_known"), "what she tells you is remembered")
	room.choose_option(room.option_count())
	check(not room.is_talking(), "hang up")
	room._process(0.01)
	check(room.spots.deskphone.pos.x < 0.0, "the phone is quiet again")


func test_a_missed_call_leaves_a_voicemail_in_chat() -> void:
	await _load_main("standard", true)
	main.session.data["desk_calls"] = [{"id": "test_call", "at": "2026-12-10T02:40:00Z", "caller": "Ellie Ward",
		"contact": "ellie", "greeting": "Dispatch here.", "voicemail": "Ring me back on the dispatch line.", "topics": []}]
	main.session.advance(20.0 * 60.0 / Session.TIME_SCALE)
	var lines: Array = main.phone.transcript("ellie")
	check(lines.size() >= 2 and str(lines[-1].text).contains("Ring me back"), "the voicemail is on Ellie's page")


func test_alert_heard_from_the_office() -> void:
	await _load_main("standard", true)
	main.close_laptop()
	check(not main.room.has_alert(), "nothing new yet")
	main.session.clock = float(Session.seconds_of_day(main.session.incidents[1].arrives_at)) - 1.0
	main.session.advance(1.0)
	check(main.room.has_alert(), "a new alert while you're in the office flashes in the room")
	var Audio := preload("res://scripts/audio/audio.gd")
	var played: int = Audio._next
	for i in 10:
		main.session.clock += 120.0
		main.room._process(0.016)
	check(main.room.has_alert(), "the wallboard keeps flashing until you've seen it")
	check_eq(Audio._next, played, "but it makes one sound when it comes in, and no more")
	main.room.stand_at("laptop")
	check_eq(main.room.interact(), "laptop", "back to the laptop")
	check(not main.room.has_alert(), "which clears it")


func test_heavy_eyelids_and_nodding_off() -> void:
	await _load_main("standard", true)
	var lids = main.eyelids
	main._process(0.01)
	check(lids.active, "eyelids watch the shift")
	main.session.focus = 30.0
	lids.blink_now()
	check(lids.blinking(), "drowsy: the eyes close")
	for i in 30:
		lids._process(0.1)
	check(not lids.blinking(), "and open again")
	main.session.focus = 5.0
	var before: float = main.session.clock
	lids.nodded_off.emit()
	check_eq(main.session.clock - before, CaseSession.NOD_OFF_MINUTES * 60.0, "nodding off costs minutes")
	main.session.focus = 0.0
	before = main.session.clock
	for i in 40:
		lids._process(0.1)  # Out of focus: the eyes close for a long time.
	var slept: float = (main.session.clock - before) / 60.0
	check(slept >= CaseSession.SLEEP_MINUTES_MIN and slept <= CaseSession.SLEEP_MINUTES_MAX + 1.0, "asleep at the desk for %.0f minutes" % slept)
	check_eq(main.session.focus, CaseSession.FOCUS_AFTER_SLEEP, "and you wake up groggy")
	main.pause()
	main._process(0.01)
	check(not lids.active, "nothing happens while paused")
	main.resume()


func test_dawn_through_the_window() -> void:
	await _load_main("standard", true)
	check_eq(main.room.dawn_amount(), 0.0, "night at half two")
	check(main.room._view_outside().contains("asleep"), "the city sleeps")
	main.session.clock = 7.0 * 3600.0
	check(main.room._view_outside().contains("First light"), "first light at seven")
	main.session.clock = 8.3 * 3600.0
	check(main.room.dawn_amount() > 0.8, "sunrise by twenty past eight")
	check(main.room._view_outside().contains("sun is coming up"), "and the view says so")
	main.room.queue_redraw()
	await tree.process_frame


func test_night_four_through_ui() -> void:
	_wipe_save()
	_save_week(3)
	await _load_main("", true, true)
	check_eq(main.session.data.id, "night4", "night 4 is loaded")
	main.begin_night()
	main.login._on_start()
	main.show_app("chat")
	check(main.chat_app.hint_button == null, "no hints: Morgan is off sick")
	check(CaseSession.format_clock(main.chat.messages[0].time).begins_with("21:42"), "her message is from last night")
	main.show_app("siem")
	main.incidents.open_incident(0)
	main.close_dialog.open()
	check(main.close_dialog._actions["escalate"].text.contains("Ravi"), "escalation goes to Ravi tonight")
	main.close_dialog.visible = false
	main.session.clock = float(Session.seconds_of_day("2026-12-13T03:07:50Z"))
	main.session.advance(5.0)
	check(not main.session.ringing_call().is_empty(), "Ellie rings the desk phone")
	main.close_laptop()
	main.room._process(0.01)
	main.room.stand_at("deskphone")
	check_eq(main.room.interact(), "deskphone", "you pick up")
	main.room.choose_option(3)
	check(main.session.night_flags.has("door_code_reported"), "and get the door code changed")
	main.room.close_dialogue()
	main.show_app("siem")
	var guard := 0
	while not main.session.all_closed() and guard < 10:
		guard += 1
		_close_all_correctly()
	check(main.is_review_visible(), "review after the last incident")
	check(main.review.last_outcome.passed, "a correct night 4 passes")
	check(main.career.flags.has("door_code_reported"), "night 5 will know about the door code")
	check(main.career.is_playable() and not main.career.waiting_for_content(), "night 5 is next")


func test_night_five_through_ui() -> void:
	_wipe_save()
	_save_week(4, 0, {"door_code_reported": 4})
	await _load_main("", true, true)
	check_eq(main.session.data.id, "night5", "night 5 is loaded")
	main.begin_night()
	main.login._on_start()
	check(main.session.lead_on_call(), "Morgan's back")
	var i: int = main.session.index_of("ALR-10531")
	main.session.clock = float(Session.seconds_of_day("2026-12-14T02:41:40Z"))
	main.session.advance(1.0)
	main.show_app("siem")
	main.incidents.open_incident(i)
	main.close_dialog.contain_with(["isolate_host"])
	check(main.session.taken_actions(i).has("isolate_host"), "contained before the attacker moves")
	var guard := 0
	while not main.session.all_closed() and guard < 12:
		guard += 1
		_close_all_correctly()
	main.end_night()
	check(main.case_file.visible and not main.is_review_visible(), "the week ends with the case file")
	main.case_file.answer([0, 0, 1])
	main.case_file._on_submit()
	main.case_file._on_submit()
	check(main.is_review_visible(), "then Morgan's review")
	check_eq(main.review.last_outcome.case, {"right": 3, "of": 3}, "every answer right")
	check(main.review.last_outcome.promoted, "a clean last night: promoted")
	check(main.career.commendations.has("case_closed"), "and the case closed commendation")


func test_the_attackers_next_step_is_announced() -> void:
	_wipe_save()
	_save_week(4)
	await _load_main("", true, true)
	main.begin_night()
	main.login._on_start()
	main.show_app("siem")
	main.session.clock = float(Session.seconds_of_day("2026-12-14T03:05:08Z"))
	main.session.advance(1.0)
	check(main.session.stage_fired_named("ALR-10531:lateral"), "at 03:05 the attacker reaches the file server")
	check(main._toast_label.text.begins_with("ALR-10531: "), "the red toast names the incident: %s" % main._toast_label.text)
	check(main.chat.messages[-1].text.contains("file server"), "and Morgan says so in Chat")

func test_a_lost_last_night_ends_the_week() -> void:
	_wipe_save()
	_save_week(4)
	await _load_main("", true, true)
	main.begin_night()
	main.login._on_start()
	main.session.clock = float(Session.seconds_of_day("2026-12-14T05:00:00Z"))
	main.session.advance(1.0)
	for i in main.session.incidents.size():
		main.session.close_case(main.session.incident(i).truth.classification, "", [], i)
	main.end_night()
	main.case_file.answer([0, 1, 1])
	main.case_file._on_submit()
	main.case_file._on_submit()
	var out: Dictionary = main.review.last_outcome
	check(out.finished and not out.promoted, "nothing isolated: the file server is lost, and so is the promotion")
	check_eq(main.review._stamp_label.text, "NOT THIS TIME", "the review says so")
	check(main.review._body.text.contains("Case file:[/b] 2 of 3"), "with the case file's score")
	main.queue_free()
	await _load_main("", true, true)
	check_eq(main.week._over_stamp.text, "NOT THIS TIME", "the rota is stamped")
	check(main.week.note().contains("got away from us"), "Morgan's note: %s" % main.week.note())
	check_eq(main._title_status(), "THE WEEK IS OVER. TRY AGAIN?", "and the title screen knows")

func test_contain_now_from_the_incident() -> void:
	await _load_main("standard", true)
	main.incidents.open_incident(0)
	main.close_dialog.contain_with(["isolate_host"])
	check_eq(main.session.taken_actions(0), ["isolate_host"], "Contain now takes the action at once")
	check(not main.session.is_closed(0), "and the incident stays open")
	main.close_dialog.open()
	check(main.close_dialog._actions["isolate_host"].button_pressed and main.close_dialog._actions["isolate_host"].disabled,
		"closing later shows it as done")
	main.close_dialog.visible = false


func test_case_board_and_case_file() -> void:
	await _load_main("standard", true)
	main.close_laptop()
	main.room.stand_at("board")
	check_eq(main.room.interact(), "board", "the corkboard by Morgan's door")
	check(main.case_board.visible, "opens the case board")
	main.case_board.close_board()
	main.session.data["case_file"] = {"intro": "x", "questions": [
		{"id": "q1", "q": "One?", "options": ["a", "b"], "answer": 1, "explain": "b."},
		{"id": "q2", "q": "Two?", "options": ["a", "b"], "answer": 0, "explain": "a."}]}
	for i in main.session.incidents.size():
		main.session.close_case(main.session.incident(i).truth.classification, "", [], i)
	main.end_night()
	check(main.case_file.visible and not main.is_review_visible(), "the last night ends with the case file")
	main.case_file.answer([1, 1])
	check(not main.is_review_visible(), "marked first, with explanations")
	main.case_file._on_submit()
	check(main.is_review_visible(), "then Morgan's review")
	check_eq(main.review.last_outcome.case, {"right": 1, "of": 2}, "with the case file's result")


func test_hint_from_chat() -> void:
	await _load_main("standard", true)
	main.show_app("chat")
	var app = main.chat_app
	check(app.hint_button != null and app.hint_button.is_visible_in_tree(), "Chat offers a hint on the open incident")
	app.hint_button.pressed.emit()
	var last: Dictionary = main.chat.messages[-1]
	check(last.from == "lead" and last.text.contains("SigninLogs"), "Morgan answers: %s" % last.text)
	app.hint_button.pressed.emit()
	check(main.chat.messages[-1].has("query"), "the second hint carries the search")
	await tree.process_frame
	check(not is_instance_valid(app.hint_button) or not app.hint_button.is_inside_tree(), "and that's the last one")
	app.search_requested.emit(main.chat.messages[-1].query)
	check_eq(main.current_page(), "logs", "searching opens Logs")
	check_eq(main.logs.editor().text, main.chat.messages[-1].query, "with Morgan's query")
	main.session.close_case("BenignPositive", "", [], 0)
	check_eq(main.session.report(0).hints, 2, "the report counts the hints")


func test_phone_call_from_chat() -> void:
	await _load_main("standard", true)
	main.show_app("chat")
	var app = main.chat_app
	app.ring_seconds = 0.0
	app.select("owen")
	check(app._call_view.visible and app.call_button != null, "Owen's page has a Call button")
	app.call_button.pressed.emit()
	check_eq(main.phone.on_call, "owen", "he picks up")
	var asks: Array = app._call_bar.get_children().filter(func(n):
		return n is Button and n != app.hang_up_button and not n.is_queued_for_deletion())
	check(asks.size() >= 1, "with questions to ask")
	asks[0].pressed.emit()
	check_eq(main.phone.transcript("owen")[-1].from, "them", "Owen answers")
	app.hang_up_button.pressed.emit()
	check_eq(main.phone.on_call, "", "hung up")
	app.select("")
	check(app._chat_view.visible and not app._call_view.visible, "back to Morgan's chat")


func test_threat_intel_page() -> void:
	_wipe_save()
	_save_week(2)
	await _load_main("", true, true)
	check(main._nav.has("intel"), "night 3 has Threat intel in the menu")
	main.begin_night()
	main.login._on_start()
	main.show_app("siem")
	var host: Dictionary = main.session.incident().alert.entities[0]
	main.incidents.entity_selected.emit(host)
	check(main.entity_card._intel.visible, "entity cards offer a lookup")
	main.entity_card.intel_requested.emit("FS-01")
	check_eq(main.current_page(), "intel", "which opens Threat intel")
	var r: Dictionary = main.intel.lookup("ArchiveAgent.exe")
	check(r.found and r.entry.verdict == "Benign", "the archive agent is known good")
	main.queue_free()
	_wipe_save()
	await _load_main("standard", true)
	check(not main._nav.has("intel"), "night 1 doesn't have it yet")


func test_day_shift_takes_over() -> void:
	await _load_main("standard", true)
	main._process((main.session.shift_end - main.session.clock) / Session.TIME_SCALE + 5.0)
	await tree.process_frame
	check(main.is_review_visible(), "08:30 ends the night")
	check_eq(main.review.last_outcome.strike, true, "nothing closed: a strike")
	check(main.review._body.text.contains("Left open"), "the review lists the unfinished incidents")


func test_second_strike_is_fired() -> void:
	_wipe_save()
	_save_week(1, 1)
	await _load_main("", true, true)
	main.begin_night()
	main.login._on_start()
	for i in main.session.incidents.size():
		main.session.set_active(i)
		main.close_with("BenignPositive")
		main.debrief.continue_requested.emit()
	check(main.is_review_visible(), "review shown")
	check(main.review.last_outcome.fired, "Aisha's compromise closed as benign on a second strike: fired")
	check_eq(main.review._stamp_label.text, "DISMISSED", "stamped")
	check_eq(main.review._continue.text, "Clear your desk", "no going home tonight")
	main.week.refresh()
	check_eq(main.week._start.text, "Start a new week", "the rota only offers a new week")


func test_morgans_note_follows_the_week() -> void:
	_wipe_save()
	await _load_main()
	check(main.week.note().begins_with("Welcome to nights"), "a new starter is welcomed: %s" % main.week.note())
	main.queue_free()
	var c := Career.new(SAVE)
	c.load_campaign()
	c.begin_week("sam", "standard", true)
	c.current = 1
	c.strikes = 1
	var open := func(id: String) -> Dictionary:
		return {"id": id, "title": "Sign-in", "rule": "Sign-in", "severity": "Medium", "created": "", "chosen": "",
			"truth": "BenignPositive", "correct": false, "comment": "", "points": 0, "max_points": 90, "star_count": 0,
			"unfinished": true, "response_mistakes": 0, "sla_breaches": 0, "hints": 0}
	c.results.append({"night": 0, "id": "night1", "number": 1, "date": "Thu 10 Dec", "title": "Orientation",
		"passed": false, "strike": true, "grade": "strike", "reason": "Nothing was closed: the day shift found every incident still open.",
		"score": 0.0, "points": 0, "max_points": 180, "stars": 0, "max_stars": 6, "sla_breaches": 0,
		"response_mistakes": 0, "unfinished": 2, "hints": 0, "incidents": [open.call("ALR-10442"), open.call("ALR-10443")],
		"flags_set": {}, "flags_before": {}})
	c.save()
	await _load_main("", true, true)
	var n: String = main.week.note()
	check(n.contains("Thursday was a strike") and n.contains("left everything") and not n.contains("Welcome"),
		"after a bad first night, Morgan says so: %s" % n)
