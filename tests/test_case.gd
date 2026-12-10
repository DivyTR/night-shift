extends "res://tests/test_base.gd"
## Validates the shipped case file (a small "linter") and the scoring rules.

const Session := preload("res://scripts/case/case_session.gd")
const CASE_PATH := "res://data/cases/case01.json"


func _session() -> RefCounted:
	var s = Session.new()
	var err: String = s.load_from_file(CASE_PATH)
	check_eq(err, "", "case loads")
	return s


func _first_row(s: RefCounted, cp_id: String) -> String:
	for cp: Dictionary in s.data.checkpoints:
		if cp.id == cp_id:
			return cp.row_ids[0]
	return ""


func test_case_file_is_consistent() -> void:
	var s = _session()
	var ids := {}
	for name: String in s.tables:
		var t: Dictionary = s.tables[name]
		for row: Dictionary in t.rows:
			check(row.has("_id"), "%s row has _id" % name)
			check(not ids.has(row._id), "row id %s is unique" % row._id)
			ids[row._id] = true
			for c: String in t.columns:
				check(row.has(c), "%s row %s has column %s" % [name, row._id, c])
	for m: Dictionary in s.data.mail:
		check(not ids.has(m.id), "mail id %s is unique" % m.id)
		ids[m.id] = true
		for key: String in ["from", "to", "time", "subject", "body"]:
			check(m.has(key), "mail %s has %s" % [m.id, key])
	check(s.data.has("playbook") and s.data.playbook.steps.size() > 0, "case has a playbook")
	check(s.data.has("sla"), "case has an SLA policy")
	check(s.data.truth.classification in Session.CLASSIFICATIONS, "truth is a known classification")
	for c: String in Session.CLASSIFICATIONS:
		check(s.data.feedback.has(c), "feedback exists for %s" % c)
	var task_rows := {}
	for cp: Dictionary in s.data.checkpoints:
		check(not cp.row_ids.is_empty(), "%s lists rows" % cp.id)
		for key: String in ["task", "finding", "why", "how"]:
			check(cp.has(key) and str(cp[key]) != "", "%s has %s" % [cp.id, key])
		for id: String in cp.row_ids:
			check(ids.has(id), "task %s points at existing row %s" % [cp.id, id])
			task_rows[id] = true
	for decoy: Dictionary in s.data.decoys:
		for id: String in decoy.row_ids:
			check(ids.has(id), "decoy row %s exists" % id)
			check(not task_rows.has(id), "decoy row %s is not also task evidence" % id)


func test_every_task_is_solvable_with_its_hint_query() -> void:
	# Solvability: each task's "how" query runs and shows at least one row that completes it.
	var s = _session()
	for cp: Dictionary in s.data.checkpoints:
		var r: Dictionary = s.run_query(cp.how)
		check(r.ok, "%s hint query runs: %s" % [cp.id, r.error])
		var hit := false
		for id: String in r.row_ids:
			if cp.row_ids.has(id):
				hit = true
		check(hit, "%s hint query shows a row that completes it" % cp.id)


func test_entity_queries_run() -> void:
	var s = _session()
	for e: Dictionary in s.data.alert.entities:
		var r: Dictionary = s.run_query(e.query)
		check(r.ok and r.total > 0, "entity query for %s returns rows" % e.value)


func test_alert_row_matches_alert() -> void:
	var s = _session()
	var a: Dictionary = s.data.alert
	var r: Dictionary = s.run_query('SigninLogs | where TimeGenerated == "%s" and UserPrincipalName == "%s" | project Country, ResultType, DeviceName' % [a.time, a.user])
	check_eq(r.total, 1, "exactly one sign-in matches the alert")
	if r.total == 1:
		check_eq(r.rows[0], ["PT", 0, a.host], "alert row is a successful PT sign-in from the alerted host")


func test_pinning() -> void:
	var s = _session()
	var row := _first_row(s, "cp_device")
	check(s.pin(row), "pin works")
	check(not s.pin(row), "pinning twice is refused")
	check(not s.pin("no-such-row"), "unknown row refused")
	check(s.is_pinned(row), "is_pinned")
	check_eq(s.pinned_evidence().size(), 1, "one pinned item")
	check_eq(s.pinned_evidence()[0].table, "Devices", "pinned item knows its table")
	var done: Array = s.task_status().filter(func(t): return t.done).map(func(t): return t.id)
	check_eq(done, ["cp_device"], "only the device task is done")
	s.unpin(row)
	check_eq(s.pinned_evidence().size(), 0, "unpinned")


func test_perfect_run_gets_three_stars() -> void:
	var s = _session()
	for cp: Dictionary in s.data.checkpoints:
		s.pin(cp.row_ids[0])
	var d: Dictionary = s.close_case("BenignPositive", "Travel confirmed")
	check(d.correct, "correct")
	check_eq(d.star_count, 3, "three stars")
	check_eq(d.points, d.max_points, "full points")
	check_eq(d.comment, "Travel confirmed", "comment kept")


func test_right_call_without_evidence_gets_one_star() -> void:
	var s = _session()
	var d: Dictionary = s.close_case("BenignPositive")
	check_eq(d.stars, {"verdict": true, "thorough": false, "clean": false}, "only the verdict star")
	check_eq(d.points, Session.POINTS_VERDICT, "verdict points only")


func test_noise_costs_points_and_the_clean_star() -> void:
	var s = _session()
	for cp: Dictionary in s.data.checkpoints:
		s.pin(cp.row_ids[0])
	s.pin(s.data.decoys[0].row_ids[0])
	var d: Dictionary = s.close_case("BenignPositive")
	check_eq(d.noise_count, 1, "one noise pin")
	check(not d.stars.clean, "no clean star")
	check(d.stars.thorough, "still thorough")
	check_eq(d.points, d.max_points - Session.PENALTY_PER_NOISE_PIN, "penalty applied")


func test_wrong_call_keeps_investigation_credit() -> void:
	var s = _session()
	for cp: Dictionary in s.data.checkpoints:
		s.pin(cp.row_ids[0])
	var d: Dictionary = s.close_case("TruePositive")
	check(not d.correct, "wrong call")
	check_eq(d.points, Session.POINTS_PER_TASK * s.data.checkpoints.size(), "task points only")
	check_eq(d.star_count, 2, "thorough and clean stars")


func test_points_never_negative() -> void:
	var s = _session()
	for id: String in s.data.decoys[0].row_ids:
		s.pin(id)
	var d: Dictionary = s.close_case("FalsePositive")
	check_eq(d.points, 0, "floored at zero")


func test_handover_does_not_name_tables() -> void:
	# Context should be discovered, not handed over: no table names in comments or mail.
	var s = _session()
	var texts: Array = []
	for c: Dictionary in s.data.comments:
		texts.append(c.text)
	for m: Dictionary in s.data.mail:
		texts.append(m.subject + " " + m.body)
	for t: String in texts:
		for name: String in s.tables:
			check(not t.contains(name), "no table name '%s' in: %s" % [name, t.left(40)])


func test_mail_can_be_evidence() -> void:
	var s = _session()
	check(s.pin("m-01"), "mail pins")
	var done: Array = s.task_status().filter(func(t): return t.done).map(func(t): return t.id)
	check_eq(done, ["cp_reason"], "the expo email supports the business-reason task")
	check_eq(s.pinned_evidence()[0].table, "Mail", "pinned as Mail")
	check_eq(s.evidence_summary(s.pinned_evidence()[0])[1], "Ravi Menon", "summary shows the sender")


func test_sla_met() -> void:
	var s = _session()
	s.start("standard", true)
	s.advance(10)
	s.assign()
	s.advance(60)
	var d: Dictionary = s.close_case("BenignPositive")
	check_eq(d.sla_breaches, 0, "no breaches")
	check(d.sla.ack_remaining > 0 and d.sla.resolve_remaining > 0, "time to spare")


func test_sla_acknowledge_breach_costs_points() -> void:
	var s = _session()
	s.start("standard", true)
	# Alert at 02:14:37, shift starts 02:31:00, acknowledge target 30 min -> due 02:44:37.
	s.advance((14 * 60) / Session.TIME_SCALE)
	check(s.sla().ack_breached, "acknowledge deadline passed without assignment")
	s.assign()
	var d: Dictionary = s.close_case("BenignPositive")
	check(d.sla.ack_breached and not d.sla.resolve_breached, "only acknowledge breached")
	check_eq(d.points, Session.POINTS_VERDICT - Session.PENALTY_PER_SLA_BREACH, "one breach penalty")


func test_resolve_breach() -> void:
	var s = _session()
	s.start("standard", true)
	s.assign()
	s.advance((2 * 3600) / Session.TIME_SCALE)
	var d: Dictionary = s.close_case("BenignPositive")
	check(d.sla.resolve_breached, "resolve deadline passed")
	check(not d.sla.ack_breached, "acknowledged in time")


func test_relaxed_mode_never_breaches() -> void:
	var s = _session()
	s.start("standard", false)
	var before: float = s.clock
	s.advance(100000)
	check_eq(s.clock, before, "clock paused")
	var d: Dictionary = s.close_case("BenignPositive")
	check_eq(d.sla_breaches, 0, "no breaches when relaxed")
	check(not d.sla.tracked, "SLA marked as not tracked")


func test_closing_unassigned_assigns_first() -> void:
	var s = _session()
	s.start("standard", true)
	s.advance(5)
	check(not s.is_assigned(), "not assigned yet")
	s.close_case("BenignPositive")
	check(s.is_assigned(), "closing assigns")
	check_eq(s.assigned_at, s.closed_at, "assigned at close time")


func test_clock_formatting() -> void:
	check_eq(Session.format_clock(2 * 3600 + 31 * 60 + 5), "02:31:05", "clock")
	check_eq(Session.format_duration(754), "12:34", "minutes")
	check_eq(Session.format_duration(-65), "-1:05", "overdue")
	check_eq(Session.format_duration(3725), "1:02:05", "hours")


func test_one_pin_and_a_guess_is_not_clean() -> void:
	var s = _session()
	s.pin("m-01")
	var d: Dictionary = s.close_case("BenignPositive")
	check(not d.stars.clean, "one relevant pin is not enough for the clean star")
	check_eq(d.star_count, 1, "only the verdict star")
