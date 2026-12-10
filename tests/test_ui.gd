extends "res://tests/test_base.gd"
## Smoke test: loads the real main scene headless and plays case 1 through the UI code.

var main: Node


func test_play_case_through_ui() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	check(main.session.data.size() > 0, "case loaded in scene")

	var bad: Dictionary = main.run_query("SigninLogs | where country == \"PT\"")
	check(not bad.ok, "bad query reports an error")
	var good: Dictionary = main.run_query("SigninLogs | where Country == \"PT\"")
	check(good.ok and good.total == 3, "Lena's three Lisbon sign-ins found")

	for q: String in main.session.data.suggested_queries:
		main.run_query(q)
	var d: Dictionary = main.close_with("BenignPositive")
	check(main.is_debrief_visible(), "debrief shown")
	check(d.correct, "correct classification")
	check_eq(d.score, d.max_score, "full score on the guided path")


func teardown() -> void:
	if main:
		main.queue_free()
