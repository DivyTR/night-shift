extends "res://tests/test_base.gd"
## Smoke tests: load the real main scene headless and play case 1 through the UI code.

var main: Node


func _load_main(mode := "", timed := true) -> void:
	main = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	if mode != "":
		main.login.start_with(mode, timed)


func test_starts_in_the_office() -> void:
	await _load_main()
	check(main.is_in_room(), "the game starts in the office")
	check(not main.room.near_desk(), "the player starts away from the desk")
	check(not main.room.interact(), "can't open the laptop from across the room")
	main.room.player_x = main.room.DESK_X - 40.0
	check(main.room.near_desk(), "now at the desk")
	check(main.room.interact(), "laptop opens at the desk")
	await tree.create_timer(0.8).timeout
	check(not main.is_in_room(), "room fades out after opening the laptop")
	check(main.login.visible, "sign-in screen behind it")
	main.close_laptop()
	check(main.is_in_room(), "closing the laptop returns to the office")


func test_starts_at_sign_in_with_clock_stopped() -> void:
	await _load_main()
	check(main.login.visible, "sign-in screen shown first")
	check(not main.started, "shift not started")
	var before: float = main.session.clock
	main._process(10.0)
	check_eq(main.session.clock, before, "clock does not run before the shift starts")
	main.login.start_with("standard", true)
	check(not main.login.visible, "sign-in screen hidden after start")
	check_eq(main.session.mode, "standard", "mode applied")
	main._process(10.0)
	check(main.session.clock > before, "clock runs once the shift starts")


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
	for cp: Dictionary in main.session.data.checkpoints:
		var r: Dictionary = main.run_query(cp.how)
		var index: int = -1
		for i in r.row_ids.size():
			if cp.row_ids.has(r.row_ids[i]):
				index = i
				break
		check(index >= 0, "%s: hint query shows a supporting row" % cp.id)
		if index >= 0:
			check(main.logs.pin_result_row(index), "%s: row pinned through the UI" % cp.id)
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
	var account: Dictionary = main.session.data.alert.entities[0]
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


func teardown() -> void:
	if is_instance_valid(main):
		main.queue_free()
