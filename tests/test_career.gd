extends "res://tests/test_base.gd"
## The week on nights: judging a night, strikes, being fired, promotion, carried-over
## flags, and saving and loading progress.

const Career := preload("res://scripts/case/career.gd")
const Commendations := preload("res://scripts/case/commendations.gd")
const Session := preload("res://scripts/case/case_session.gd")
const SAVE := "user://test_career.json"


func _career() -> Career:
	var c := Career.new(SAVE)
	check_eq(c.load_campaign(), "", "campaign loads")
	c.load_save()
	return c


func _summary(score: float, missed_attack := false) -> Dictionary:
	return {"score": score, "missed_attack": missed_attack, "points": int(score * 100), "max_points": 100,
		"stars": 3, "max_stars": 6, "sla_breaches": 0, "response_mistakes": 0, "unfinished": 0, "incidents": []}


## Plays a night of the real data: every incident closed correctly, or deliberately badly.
func _play_night(c: Career, good: bool, actions_for := {}) -> Dictionary:
	var s := Session.new()
	check_eq(s.load_from_file(c.night().shift, c.flags), "", "night loads")
	for i in s.incidents.size():
		var inc: Dictionary = s.incident(i)
		if good:
			s.set_active(i)
			for cp: Dictionary in inc.checkpoints:
				s.pin(cp.row_ids[0])
		var chosen: String = inc.truth.classification if good else ("BenignPositive" if inc.truth.classification != "BenignPositive" else "TruePositive")
		var actions: Array = actions_for.get(inc.id, inc.responses.get("required", []) if good else [])
		s.close_case(chosen, "", actions, i)
	return c.record_night(c.current, s.night_summary())


func teardown() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func test_a_new_week_starts_at_night_one() -> void:
	teardown()
	var c := _career()
	check(not c.has_week(), "no week yet")
	check_eq(c.current, 0, "night 1 is next")
	check(c.is_playable(), "and playable")
	check_eq(c.strikes, 0, "no strikes")


func test_judging_a_night() -> void:
	check(Career.evaluate(_summary(0.5)).passed, "the pass mark passes")
	check(not Career.evaluate(_summary(0.49)).passed, "below it is a strike")
	check_eq(Career.evaluate(_summary(0.9)).grade, "excellent", "excellent")
	check_eq(Career.evaluate(_summary(0.7)).grade, "good", "good")
	check_eq(Career.evaluate(_summary(0.55)).grade, "pass", "scraped through")
	var thin := Career.evaluate(_summary(0.48))
	check(str(thin.reason).contains("evidence"), "right calls with too little evidence say so: %s" % thin.reason)
	check(Career.review_line(thin.merged({"fired": false, "promoted": false, "strikes": 1}), "j").contains("evidence"),
		"and so does Morgan")
	var missed := Career.evaluate(_summary(0.95, true))
	check(not missed.passed, "a missed attack is a strike whatever the score")
	check(str(missed.reason).contains("attack"), "and says why")


func test_two_strikes_and_you_are_fired() -> void:
	teardown()
	var c := _career()
	c.begin_week("jane.doe", "standard", true)
	var first := _play_night(c, false)
	check(first.strike and not first.fired, "a bad first night is strike one")
	check_eq(c.current, 1, "the week moves on to night 2")
	check(Career.review_line(first, "jane.doe").contains("One more"), "Morgan warns you")
	var second := _play_night(c, false)
	check(second.fired, "strike two: fired")
	check_eq(c.status, "fired", "the week is over")
	check(not c.is_playable(), "no more nights")
	check(Career.review_line(second, "jane.doe").contains("last shift"), "Morgan breaks the news")


func test_good_nights_and_promotion() -> void:
	teardown()
	var c := _career()
	c.begin_week("jane.doe", "standard", true)
	var n1 := _play_night(c, true)
	check(n1.passed and n1.grade == "excellent", "a perfect night 1 is excellent")
	check(c.is_playable(), "night 2 is playable")
	var n2 := _play_night(c, true)
	check(n2.passed, "night 2 passed")
	check(c.is_playable(), "night 3 is playable")
	var n3 := _play_night(c, true)
	check(n3.passed and n3.grade == "excellent", "a perfect night 3")
	check(c.is_playable(), "night 4 is playable")
	var n4 := _play_night(c, true)
	check(n4.passed, "night 4 passed: %s" % n4.reason)
	check_eq(c.status, "active", "not promoted yet")
	check(c.is_playable() and not c.waiting_for_content(), "night 5 is playable")
	var n5 := _play_night(c, true)
	check(n5.passed, "night 5 passed: %s" % n5.reason)
	check(n5.promoted and c.status == "promoted", "five good nights: promoted")
	check(Career.review_line(n5, "jane.doe").contains("Tier 2"), "Morgan puts you forward")
	check(c.clues.has("c_hotfix") and c.clues.has("c_northgate"), "the case board filled up over the week")
	# The last night has to go well: a breach on it ends the week without promotion.
	var c3 := Career.new(SAVE)
	c3.nights = [{"id": "a", "number": 1, "shift": "x"}]
	c3.begin_week("jane.doe", "standard", true)
	var lost := c3.record_night(0, _summary(0.9, true))
	check(lost.finished and not lost.promoted and not lost.fired, "a breach on the last night: finished, not promoted")
	check_eq(c3.status, "finished", "the week is over")
	check(not c3.is_playable(), "no more nights")
	check(Career.review_line(lost, "jane.doe").contains("Run the week again"), "Morgan says why")
	# A one-night campaign checks the end of the week.
	var c2 := Career.new(SAVE)
	c2.nights = [{"id": "a", "number": 1, "shift": "x"}]
	c2.begin_week("jane.doe", "standard", true)
	var out := c2.record_night(0, _summary(0.9))
	check(out.promoted, "surviving the last night means promotion")
	check(Career.review_line(out, "jane.doe").contains("Tier 2"), "Morgan says so")


func test_flags_carry_over_to_the_next_night() -> void:
	teardown()
	var c := _career()
	c.begin_week("jane.doe", "standard", true)
	var n1 := _play_night(c, true, {"ALR-10442": ["disable_account"], "ALR-10443": ["tune_rule"]})
	check(c.flags.has("lena_locked_out"), "locking Lena out carries over")
	check(c.flags.has("geo_rule_tuned"), "the tuning request carries over")
	check(not c.flags.has("geo_rule_untuned"), "and the opposite flag isn't set")
	check((n1.flags_set as Dictionary).has("geo_rule_tuned"), "the review lists it")
	var s := Session.new()
	s.load_from_file(c.night().shift, c.flags)
	check(not s.incidents.any(func(i): return i.id == "ALR-10474"), "no repeat Iceland alert on night 2")
	check(s.data.mail.any(func(m): return m.id == "m-12"), "Ravi's complaint about Lena is in the inbox")
	var closed := c.previous_closures(1)
	check_eq(closed.size(), 2, "last night's incidents join tonight's closed queue")
	check_eq(closed[0].owner, "jane.doe", "closed by you")


func test_untuned_rule_fires_again_and_can_be_tuned_later() -> void:
	teardown()
	var c := _career()
	c.begin_week("jane.doe", "standard", true)
	_play_night(c, true)
	check(c.flags.has("geo_rule_untuned"), "no tuning request on night 1")
	var s := Session.new()
	s.load_from_file(c.night().shift, c.flags)
	check(s.incidents.any(func(i): return i.id == "ALR-10474"), "the Iceland alert fires again on night 2")
	_play_night(c, true, {"ALR-10474": ["tune_rule"]})
	check(c.flags.has("geo_rule_tuned") and not c.flags.has("geo_rule_untuned"), "tuned on night 2 instead")


func test_night_two_consequences_reach_night_three() -> void:
	teardown()
	var c := _career()
	c.begin_week("jane.doe", "standard", true)
	_play_night(c, true)
	# Contain Aisha but don't warn Mei: Friday's payment goes to the attacker.
	_play_night(c, true, {"ALR-10471": ["reset_password", "revoke_sessions", "remove_rule"]})
	check(c.flags.has("mei_not_warned"), "nobody warned Mei")
	var s := Session.new()
	s.load_from_file(c.night().shift, c.flags)
	var mail: Array = s.data.mail.map(func(m): return m.id)
	check(mail.has("m-20") and not mail.has("m-21"), "Finance reports the lost payment")
	check(s.data.queue.any(func(q): return q.id == "ALR-10486"), "the bank-details change is in the closed queue")
	check(s.data.lead_intro.lines.filter(s.included).any(func(l): return str(l.text).contains("Bad news")),
		"Morgan brings it up")


func test_commendations() -> void:
	const Commendations := preload("res://scripts/case/commendations.gd")
	var r := {"correct": true, "truth": "FalsePositive", "severity": "Medium", "picked_actions": ["tune_rule"],
		"missed_actions": [], "tasks_done": 4, "noise_count": 0, "unfinished": false}
	var night := {"incidents": [r], "stars": 3, "max_stars": 3, "response_mistakes": 0, "sla_breaches": 0}
	var got := Commendations.earned(night, {"timed": true, "coffees": 4})
	for id: String in ["clean_sweep", "steady_hand", "on_the_clock", "signal", "by_the_book", "caffeine"]:
		check(got.has(id), "earns %s" % id)
	check(not got.has("first_responder") and not got.has("cool_head"), "not the ones it didn't do")
	var high := {"correct": true, "truth": "BenignPositive", "severity": "High", "picked_actions": ["isolate_host"],
		"missed_actions": [], "tasks_done": 1, "noise_count": 0}
	check(not Commendations.earned({"incidents": [high], "stars": 1, "max_stars": 3, "response_mistakes": 1,
		"sla_breaches": 0}).has("cool_head"), "isolating the false alarm loses Cool head")
	teardown()
	var c := _career()
	c.begin_week("jane.doe", "standard", true)
	var out := _play_night(c, true, {"ALR-10443": ["tune_rule"]})
	check((out.new_commendations as Array).has("clean_sweep") and (out.new_commendations as Array).has("by_the_book"),
		"a perfect night 1 with the tuning request earns both: %s" % [out.new_commendations])
	c.new_week()
	var again := _career()
	check(again.commendations.has("clean_sweep"), "commendations outlast the week")


func test_progress_is_saved_and_loaded() -> void:
	teardown()
	var c := _career()
	c.begin_week("jane.doe", "expert", false)
	_play_night(c, false)
	var again := _career()
	check(again.has_week(), "the week survives a reload")
	check_eq([again.username, again.mode, again.timed], ["jane.doe", "expert", false], "settings")
	check_eq(again.current, 1, "next night")
	check_eq(again.strikes, 1, "strikes")
	check_eq(again.results.size(), 1, "results")
	check_eq(again.flags, c.flags, "flags")


func test_a_new_week_wipes_progress_but_remembers_the_name() -> void:
	teardown()
	var c := _career()
	c.begin_week("jane.doe", "guided", true)
	_play_night(c, false)
	c.new_week()
	var again := _career()
	check(not again.has_week(), "settings can be chosen again")
	check_eq([again.current, again.strikes, again.results.size()], [0, 0, 0], "progress wiped")
	check_eq(again.username, "jane.doe", "username remembered for the sign-in box")


func test_a_broken_save_starts_fresh() -> void:
	teardown()
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	var c := _career()
	check(not c.has_week() and c.current == 0, "unreadable save: a fresh week")


func test_a_night_left_entirely_open() -> void:
	var summary := {"score": 0.0, "missed_attack": false, "incidents": [
		{"correct": false, "unfinished": true}, {"correct": false, "unfinished": true}]}
	var v: Dictionary = Career.evaluate(summary)
	check(not v.passed and v.all_open, "leaving everything to the day shift is a strike")
	check(v.reason.contains("Nothing was closed"), "and the reason says so: %s" % v.reason)
	var out := v.duplicate()
	out.merge({"practice": false, "fired": false, "promoted": false, "strikes": 1})
	check(Career.review_line(out, "sam").contains("didn't close a single incident"), "Morgan says it plainly")


func test_things_learned_on_a_call_carry_over() -> void:
	var c := Career.new("user://test_career_learn.json")
	c.load_campaign()
	c.begin_week("sam", "standard", true)
	var summary := {"score": 0.8, "missed_attack": false, "points": 80, "max_points": 100, "stars": 3, "max_stars": 3,
		"sla_breaches": 0, "response_mistakes": 0, "unfinished": 0, "hints": 0, "incidents": [],
		"learned": {"door_code_call_known": "Ellie told you about a caller after the door code."}}
	var out: Dictionary = c.record_night(0, summary)
	check(c.flags.has("door_code_call_known"), "a flag learned on the phone is kept for later nights")
	check(out.flags_set.has("door_code_call_known"), "and shown in the review")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_career_learn.json"))


func test_clues_go_up_on_the_board() -> void:
	var c := Career.new("user://test_career_clues.json")
	c.load_campaign()
	c.campaign["clues"] = [
		{"id": "a", "night": 1, "title": "A", "text": "x", "from": "ALR-1/cp_x"},
		{"id": "b", "night": 1, "title": "B", "text": "y", "from": "flag:door_code_reported"},
		{"id": "c", "night": 1, "title": "C", "text": "z", "from": "ALR-1/cp_y"}]
	c.begin_week("sam", "standard", true)
	var summary := {"score": 0.8, "missed_attack": false, "points": 80, "max_points": 100, "stars": 3, "max_stars": 3,
		"sla_breaches": 0, "response_mistakes": 0, "unfinished": 0, "hints": 0,
		"learned": {"door_code_reported": "x"},
		"incidents": [{"incident_id": "ALR-1", "title": "t", "chosen": "TruePositive", "truth": "TruePositive", "correct": true,
			"points": 80, "max_points": 100, "star_count": 3, "tasks": [{"id": "cp_x", "done": true}, {"id": "cp_y", "done": false}]}]}
	var out: Dictionary = c.record_night(0, summary)
	check_eq(out.new_clues, ["a", "b"], "a task with evidence and a learned fact each pin a clue")
	var list := c.clue_list()
	check(list[0].earned and list[1].earned and not list[2].earned, "the board shows what's found and what isn't")
	c.new_week()
	check(c.clues.is_empty(), "a new week starts a clean board")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_career_clues.json"))


func test_case_closed_commendation() -> void:
	var got := Commendations.earned({"stars": 0, "max_stars": 3, "incidents": [{"correct": false, "truth": "BenignPositive", "unfinished": true}], "case": {"right": 3, "of": 3}})
	check(got.has("case_closed"), "every case question right earns Case closed")
	var not_quite := Commendations.earned({"stars": 0, "max_stars": 3, "incidents": [{"correct": false, "truth": "BenignPositive", "unfinished": true}], "case": {"right": 2, "of": 3}})
	check(not not_quite.has("case_closed"), "two out of three doesn't")
