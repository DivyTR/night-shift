extends "res://tests/test_base.gd"
## Smoke tests: load the real main scene headless and play case 1 through the UI code.

var main: Node


func _load_main() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(main)
	await tree.process_frame


func test_play_case_through_ui() -> void:
	await _load_main()
	check(main.session.data.size() > 0, "case loaded in scene")
	check_eq(main.current_page(), "incidents", "starts on the incident queue")

	var bad: Dictionary = main.run_query("SigninLogs | where user == \"lena.marsh\"")
	check(not bad.ok, "unknown column reports an error")
	check(main.status_text().contains("UserPrincipalName"), "error suggests UserPrincipalName")
	var empty: Dictionary = main.run_query("SigninLogs | where userprincipalname == \"lena.marsh\"")
	check(empty.ok and empty.total == 0, "partial value with == finds nothing")
	check(main.status_text().contains("contains"), "zero rows after == hints at contains")

	# Pin one supporting row for every task via the task's own hint query.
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
	var done: Array = main.session.task_status().filter(func(t): return t.done)
	check_eq(done.size(), main.session.data.checkpoints.size(), "all tasks done")

	var d: Dictionary = main.close_with("BenignPositive", "Approved travel; own device.")
	check(main.is_debrief_visible(), "debrief shown")
	check(d.correct, "correct classification")
	check_eq(d.star_count, 3, "three stars on a clean, thorough, correct run")


func test_count_rows_cannot_be_pinned() -> void:
	await _load_main()
	var r: Dictionary = main.run_query("SigninLogs | count")
	check(r.ok, "count runs")
	check(not main.logs.pin_result_row(0), "count row is not pinnable")
	check(main.status_text().contains("can't be pinned"), "explains why")


func test_entity_pivot_opens_logs() -> void:
	await _load_main()
	var entity: Dictionary = main.session.data.alert.entities[0]
	main.incidents.investigate_requested.emit(entity.query)
	check_eq(main.current_page(), "logs", "pivot switches to Logs")
	check(main.incidents.opened, "incident marked as opened")
	check(main.logs.last_result().get("total", 0) > 0, "pivot query ran and returned rows")


func test_autocomplete_in_editor() -> void:
	await _load_main()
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
	if main:
		main.queue_free()
