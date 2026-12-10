extends "res://tests/test_base.gd"
## Validates the shipped case file (a small "linter") and the scoring rules.

const Session := preload("res://scripts/case/case_session.gd")
const CASE_PATH := "res://data/cases/case01.json"


func _session() -> RefCounted:
	var s = Session.new()
	var err: String = s.load_from_file(CASE_PATH)
	check_eq(err, "", "case loads")
	return s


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
	check(s.data.truth.classification in Session.CLASSIFICATIONS, "truth is a known classification")
	for c: String in Session.CLASSIFICATIONS:
		check(s.data.feedback.has(c), "feedback exists for %s" % c)
	for ev: Dictionary in s.data.evidence:
		check(not ev.row_ids.is_empty(), "%s lists rows" % ev.id)
		for id: String in ev.row_ids:
			check(ids.has(id), "evidence %s points at existing row %s" % [ev.id, id])


func test_suggested_queries_run() -> void:
	var s = _session()
	for q: String in s.data.suggested_queries:
		var r: Dictionary = s.run_query(q)
		check(r.ok, "suggested query runs: %s (%s)" % [q, r.error])
		check(r.total > 0, "suggested query returns rows: %s" % q)


func test_every_evidence_item_is_reachable_by_suggested_queries() -> void:
	# Solvability check: following the guided path reveals all key evidence.
	var s = _session()
	for q: String in s.data.suggested_queries:
		s.run_query(q)
	for ev: Dictionary in s.evidence_status():
		check(ev.found, "evidence %s reachable via suggested queries" % ev.id)


func test_alert_row_matches_alert() -> void:
	var s = _session()
	var a: Dictionary = s.data.alert
	var r: Dictionary = s.run_query('SigninLogs | where TimeGenerated == "%s" and UserPrincipalName == "%s" | project Country, ResultType, DeviceName' % [a.time, a.user])
	check_eq(r.total, 1, "exactly one sign-in matches the alert")
	if r.total == 1:
		check_eq(r.rows[0], ["PT", 0, a.host], "alert row is a successful PT sign-in from the alerted host")


func test_scoring_correct_with_no_evidence() -> void:
	var s = _session()
	var d: Dictionary = s.close_case("BenignPositive")
	check(d.correct, "BenignPositive is correct")
	check_eq(d.score, Session.SCORE_CORRECT_CLASSIFICATION, "no evidence seen -> classification points only")


func test_scoring_wrong_with_all_evidence() -> void:
	var s = _session()
	for q: String in s.data.suggested_queries:
		s.run_query(q)
	var d: Dictionary = s.close_case("TruePositive")
	check(not d.correct, "TruePositive is wrong")
	check_eq(d.score, Session.SCORE_PER_EVIDENCE * s.data.evidence.size(), "evidence points only")
	check_eq(d.evidence_found, s.data.evidence.size(), "all evidence counted")


func test_derived_results_do_not_count_as_evidence() -> void:
	var s = _session()
	s.run_query("TravelRequests | count")
	s.run_query("Devices | distinct Owner")
	for ev: Dictionary in s.evidence_status():
		check(not ev.found, "%s not found via count/distinct" % ev.id)
