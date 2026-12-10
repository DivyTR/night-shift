extends "res://tests/test_base.gd"
## Validates the shipped shift file (a "linter" for every incident) and the shift rules:
## arrivals, evidence, scoring, response actions, SLA and the shift summary.

const Session := preload("res://scripts/case/case_session.gd")
const SHIFT_PATH := "res://data/shifts/shift01.json"


func _session() -> RefCounted:
	var s = Session.new()
	check_eq(s.load_from_file(SHIFT_PATH), "", "shift loads")
	return s


func _all_ids(s) -> Dictionary:
	var ids := {}
	for name: String in s.tables:
		for row: Dictionary in s.tables[name].rows:
			ids[row._id] = true
	for m: Dictionary in s.data.mail:
		ids[m.id] = true
	return ids


func _pin_all_tasks(s, i: int) -> void:
	s.set_active(i)
	for cp: Dictionary in s.incident(i).checkpoints:
		s.pin(cp.row_ids[0])


func _required(s, i: int) -> Array:
	return s.incident(i).responses.get("required", [])


# --- Linter ------------------------------------------------------------------------

func test_shift_file_is_consistent() -> void:
	var s = _session()
	var seen := {}
	for name: String in s.tables:
		var t: Dictionary = s.tables[name]
		for row: Dictionary in t.rows:
			check(not seen.has(row._id), "row id %s is unique" % row._id)
			seen[row._id] = true
			for c: String in t.columns:
				check(row.has(c), "%s row %s has column %s" % [name, row._id, c])
	for m: Dictionary in s.data.mail:
		check(not seen.has(m.id), "mail id %s is unique" % m.id)
		seen[m.id] = true
	check(s.incidents.size() >= 2, "the shift has at least two incidents")


func test_every_incident_is_well_formed() -> void:
	var s = _session()
	var ids := _all_ids(s)
	var actions: Array = Session.RESPONSE_ACTIONS.map(func(a): return a.id)
	for inc: Dictionary in s.incidents:
		var where := "%s: " % inc.id
		check(inc.truth.classification in Session.CLASSIFICATIONS, where + "known classification")
		for c: String in Session.CLASSIFICATIONS:
			check(inc.feedback.has(c), where + "feedback for %s" % c)
		check(inc.has("playbook") and inc.playbook.steps.size() > 0, where + "playbook")
		check(inc.has("sla"), where + "SLA policy")
		var task_rows := {}
		for cp: Dictionary in inc.checkpoints:
			for key: String in ["task", "finding", "why", "how"]:
				check(str(cp.get(key, "")) != "", where + "%s has %s" % [cp.id, key])
			for id: String in cp.row_ids:
				check(ids.has(id), where + "%s points at existing %s" % [cp.id, id])
				task_rows[id] = true
		for d: Dictionary in inc.get("decoys", []):
			for id: String in d.row_ids:
				check(ids.has(id), where + "decoy %s exists" % id)
				check(not task_rows.has(id), where + "decoy %s is not also evidence" % id)
		var r: Dictionary = inc.responses
		var named: Array = r.get("required", []) + r.get("recommended", []) + r.get("harmful", {}).keys()
		for id: String in named:
			check(actions.has(id), where + "response action '%s' exists" % id)
		for id: String in r.get("required", []):
			check(not r.get("harmful", {}).has(id), where + "%s is not both required and harmful" % id)


func test_every_task_is_solvable_with_its_hint_query() -> void:
	var s = _session()
	for inc: Dictionary in s.incidents:
		for cp: Dictionary in inc.checkpoints:
			var r: Dictionary = s.run_query(cp.how)
			check(r.ok, "%s/%s hint runs: %s" % [inc.id, cp.id, r.error])
			var hit := false
			for id: String in r.row_ids:
				if cp.row_ids.has(id):
					hit = true
			check(hit, "%s/%s hint query shows a supporting row" % [inc.id, cp.id])


func test_entity_queries_run() -> void:
	var s = _session()
	for inc: Dictionary in s.incidents:
		for e: Dictionary in inc.alert.entities:
			var r: Dictionary = s.run_query(e.query)
			check(r.ok and r.total > 0, "%s entity %s returns rows" % [inc.id, e.value])


func test_alert_rows_exist() -> void:
	var s = _session()
	var lena: Dictionary = s.incidents[0].alert
	var r: Dictionary = s.run_query('SigninLogs | where TimeGenerated == "%s" and UserPrincipalName == "%s" | project Country, ResultType, DeviceName' % [lena.time, lena.user])
	check_eq(r.rows, [["PT", 0, lena.host]], "case 1 alert row is a successful PT sign-in from the alerted host")
	var rule: Dictionary = s.run_query('MailboxAuditLogs | where Operation == "New-InboxRule" and ClientIP == "198.51.100.150"')
	check_eq(rule.total, 1, "case 2's malicious rule comes from the attacker's IP")


func test_mail_and_comments_do_not_name_tables() -> void:
	# Context should be discovered, not handed over.
	var s = _session()
	var texts: Array = []
	for m: Dictionary in s.data.mail:
		texts.append(m.subject + " " + m.body)
	for inc: Dictionary in s.incidents:
		for c: Dictionary in inc.get("comments", []):
			texts.append(c.text)
	for t: String in texts:
		for name: String in s.tables:
			check(not t.contains(name), "no table name '%s' in: %s" % [name, t.left(40)])


# --- Arrivals and the clock ----------------------------------------------------------

func test_only_the_first_incident_is_open_at_shift_start() -> void:
	var s = _session()
	check_eq(s.arrived_indices(), [0], "only incident 1 at 02:31")
	s.start("standard", true)
	var arrived: Array = []
	s.incident_arrived.connect(func(id: String) -> void: arrived.append(id))
	var wait: float = (Session.seconds_of_day(s.incidents[1].arrives_at) - s.clock) / Session.TIME_SCALE
	s.advance(wait - 1.0)
	check(arrived.is_empty(), "not yet")
	s.advance(2.0)
	check_eq(arrived, [s.incidents[1].id], "incident 2 arrives on time")


func test_closing_early_skips_to_the_next_arrival() -> void:
	var s = _session()
	s.start("standard", false)  # relaxed: the clock never runs on its own
	var arrived: Array = []
	s.incident_arrived.connect(func(id: String) -> void: arrived.append(id))
	s.close_case("BenignPositive")
	check_eq(arrived, [s.incidents[1].id], "incident 2 arrives after closing incident 1")
	check_eq(s.clock, float(Session.seconds_of_day(s.incidents[1].arrives_at)), "clock jumped to its arrival")


# --- Evidence and scoring -------------------------------------------------------------

func test_pins_belong_to_the_active_incident() -> void:
	var s = _session()
	s.pin("m-01")
	s.close_case("BenignPositive")
	s.set_active(1)
	check(not s.is_pinned("m-01"), "incident 2 starts with no evidence")
	check(s.pin("m-07"), "pin to incident 2")
	check_eq(s.pinned_evidence(0).map(func(e): return e.id), ["m-01"], "incident 1 keeps its own pins")
	s.set_active(0)
	check(not s.pin("m-02"), "closed incidents take no more pins")


func test_perfect_runs_get_three_stars() -> void:
	var s = _session()
	for i in s.incidents.size():
		_pin_all_tasks(s, i)
		var d: Dictionary = s.close_case(s.incident(i).truth.classification, "", _required(s, i), i)
		check_eq(d.star_count, 3, "%s: three stars" % s.incident(i).id)
		check_eq(d.points, d.max_points, "%s: full points" % s.incident(i).id)
	var sum: Dictionary = s.shift_summary()
	check_eq(sum.stars, sum.max_stars, "perfect shift")


func test_one_pin_and_a_guess_is_not_clean() -> void:
	var s = _session()
	s.pin("m-01")
	var d: Dictionary = s.close_case("BenignPositive")
	check(not d.stars.clean, "one relevant pin is not enough for the clean star")
	check_eq(d.star_count, 1, "only the verdict star")


func test_noise_costs_points() -> void:
	var s = _session()
	_pin_all_tasks(s, 0)
	s.pin(s.incident(0).decoys[0].row_ids[0])
	var d: Dictionary = s.close_case("BenignPositive")
	check(not d.stars.clean, "no clean star")
	check_eq(d.points, d.max_points - Session.PENALTY_PER_NOISE_PIN, "noise penalty")


func test_overreaction_on_a_benign_case() -> void:
	var s = _session()
	_pin_all_tasks(s, 0)
	var d: Dictionary = s.close_case("BenignPositive", "", ["disable_account", "escalate"])
	check_eq(d.response_mistakes, 2, "two harmful actions")
	check(not d.stars.verdict, "right classification but wrong response: no right-call star")
	check_eq(d.points, d.max_points - 2 * Session.PENALTY_PER_RESPONSE_MISTAKE, "response penalty")


func test_true_positive_needs_containment() -> void:
	var s = _session()
	s.close_case("BenignPositive")
	_pin_all_tasks(s, 1)
	var d: Dictionary = s.close_case("TruePositive", "", ["reset_password"], 1)
	check(d.correct, "classification right")
	check_eq(d.response_mistakes, 2, "missed session revocation and rule removal")
	check(not d.stars.verdict, "no right-call star without full containment")
	var missed: Array = d.responses.filter(func(r): return not r.ok).map(func(r): return r.id)
	check_eq(missed, ["revoke_sessions", "remove_rule"], "the missing required actions are reported")


func test_no_action_is_right_for_the_benign_case() -> void:
	var s = _session()
	_pin_all_tasks(s, 0)
	var d: Dictionary = s.close_case("BenignPositive")
	check(d.no_action and d.none_needed, "no action, and none was needed")
	check_eq(d.response_mistakes, 0, "no mistakes")


# --- SLA ----------------------------------------------------------------------------

func test_sla_acknowledge_breach_costs_points() -> void:
	var s = _session()
	s.start("standard", true)
	s.advance((14 * 60) / Session.TIME_SCALE)  # alert 02:14:37 + 30 min = 02:44:37
	check(s.sla().ack_breached, "acknowledge deadline passed")
	s.assign()
	var d: Dictionary = s.close_case("BenignPositive")
	check(d.sla.ack_breached and not d.sla.resolve_breached, "only acknowledge breached")
	check_eq(d.points, Session.POINTS_VERDICT - Session.PENALTY_PER_SLA_BREACH, "one breach penalty")


func test_high_severity_has_a_tighter_sla() -> void:
	var s = _session()
	check(s.incidents[1].sla.acknowledge_minutes < s.incidents[0].sla.acknowledge_minutes, "faster acknowledgement for High")


func test_relaxed_mode_never_breaches() -> void:
	var s = _session()
	s.start("standard", false)
	var before: float = s.clock
	s.advance(100000)
	check_eq(s.clock, before, "clock paused")
	check_eq(s.close_case("BenignPositive").sla_breaches, 0, "no breaches")


func test_clock_formatting() -> void:
	check_eq(Session.format_clock(2 * 3600 + 31 * 60 + 5), "02:31:05", "clock")
	check_eq(Session.format_duration(754), "12:34", "minutes")
	check_eq(Session.format_duration(-65), "-1:05", "overdue")
	check_eq(Session.format_duration(3725), "1:02:05", "hours")


func test_username_rules() -> void:
	check_eq(Session.clean_username("Jane Doe"), "jane.doe", "space becomes a dot")
	check_eq(Session.clean_username("x"), "", "too short")
	check_eq(Session.clean_username("<script>"), "script", "symbols dropped")
	check_eq(Session.clean_username("a".repeat(40)).length(), 20, "capped at 20")
	check_eq(Session.initials_of("jane.doe"), "JD", "initials from two parts")
	check_eq(Session.initials_of("sam"), "SA", "initials from one part")


func test_focus_drains_and_coffee_restores() -> void:
	var s = _session()
	s.start("standard", true)
	check_eq(s.focus, 100.0, "fresh at the start")
	check(s.drink_coffee() != "", "no coffee when already alert")
	s.advance(60.0 * 60.0 / Session.TIME_SCALE)  # one game hour
	check(absf(s.focus - (100.0 - 60.0 * Session.FOCUS_DRAIN_PER_GAME_MINUTE)) < 0.5, "drains per game minute")
	var before: float = s.clock
	check_eq(s.drink_coffee(), "", "coffee when tired enough")
	check(s.focus > 80.0, "coffee restores focus")
	check_eq(s.clock - before, Session.COFFEE_MINUTES * 60.0, "coffee costs shift time")


func test_tired_time_runs_faster() -> void:
	var s = _session()
	s.start("standard", true)
	s.focus = 10.0
	check(s.is_tired(), "tired below the threshold")
	var before: float = s.clock
	s.advance(10.0)
	check_eq(s.clock - before, 10.0 * Session.TIME_SCALE * Session.TIRED_TIME_FACTOR, "time runs faster when tired")


func test_relaxed_mode_keeps_focus() -> void:
	var s = _session()
	s.start("standard", false)
	s.advance(10000.0)
	check_eq(s.focus, 100.0, "no drain when the clock is paused")
	check(not s.is_tired(), "never tired when relaxed")
