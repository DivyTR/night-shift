extends "res://tests/test_base.gd"
## Validates the shipped nights (a "linter" for every incident, in every variant that
## carried-over flags can produce) and the shift rules: arrivals, evidence, scoring,
## response actions, SLA, outcome rules and the night summary.

const Session := preload("res://scripts/case/case_session.gd")
const Phone := preload("res://scripts/case/phone.gd")
const NIGHT1 := "res://data/shifts/night1.json"
const NIGHT2 := "res://data/shifts/night2.json"
const NIGHT3 := "res://data/shifts/night3.json"
const NIGHT4 := "res://data/shifts/night4.json"
const NIGHT5 := "res://data/shifts/night5.json"
const CAMPAIGN := "res://data/campaign.json"


func _session(path := NIGHT1, flags: Dictionary = {}) -> RefCounted:
	var s = Session.new()
	check_eq(s.load_from_file(path, flags), "", "shift loads: %s" % path)
	return s


## Every playable night, loaded with no flags and with each flag its content mentions,
## so that every conditional incident, mail and line is checked at least once.
func _variants() -> Array:
	var campaign: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CAMPAIGN))
	var out: Array = []
	for n: Dictionary in campaign.nights:
		if str(n.shift) == "":
			continue
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(n.shift))
		var names := {}
		_collect_flags(raw, names)
		out.append({"path": n.shift, "flags": {}})
		for f: String in names:
			out.append({"path": n.shift, "flags": {f: "test"}})
	return out


func _collect_flags(v: Variant, into: Dictionary) -> void:
	if v is Dictionary:
		for k: String in ["if", "unless", "if_any"]:
			if (v as Dictionary).has(k):
				for f in (v[k] if v[k] is Array else [v[k]]):
					into[f] = true
		for val: Variant in (v as Dictionary).values():
			_collect_flags(val, into)
	elif v is Array:
		for val: Variant in v:
			_collect_flags(val, into)


## Sessions for every variant, with the clock at the end of the shift so every row is in.
func _all_sessions() -> Array:
	var out: Array = []
	for variant: Dictionary in _variants():
		var s = _session(variant.path, variant.flags)
		s.clock = s.shift_end
		out.append(s)
	return out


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

func test_campaign_lists_five_nights() -> void:
	var campaign: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CAMPAIGN))
	check_eq(campaign.nights.size(), 5, "a week of five nights")
	var built: Array = campaign.nights.filter(func(n): return str(n.shift) != "")
	check(built.size() >= 2, "at least two nights are playable")
	for n: Dictionary in built:
		check(FileAccess.file_exists(n.shift), "%s exists" % n.shift)


func test_shift_files_are_consistent() -> void:
	for s in _all_sessions():
		var where := "%s %s: " % [s.data.id, s.flags.keys()]
		var seen := {}
		for name: String in s.tables:
			var t: Dictionary = s.tables[name]
			for row: Dictionary in t.rows:
				check(not seen.has(row._id), where + "row id %s is unique" % row._id)
				seen[row._id] = true
				for c: String in t.columns:
					check(row.has(c), where + "%s row %s has column %s" % [name, row._id, c])
		for m: Dictionary in s.data.mail:
			check(not seen.has(m.id), where + "mail id %s is unique" % m.id)
			seen[m.id] = true
			check(str(m.time) < str(s.data.shift_clock), where + "%s arrived before the shift" % m.id)
		check(s.incidents.size() >= 2, where + "at least two incidents")
		for inc: Dictionary in s.incidents:
			check(str(inc.arrives_at) < str(s.data.shift_end), where + "%s arrives before the day shift" % inc.id)


func test_every_incident_is_well_formed() -> void:
	var actions: Array = Session.RESPONSE_ACTIONS.map(func(a): return a.id)
	for s in _all_sessions():
		var ids := _all_ids(s)
		for inc: Dictionary in s.incidents:
			var where := "%s/%s: " % [s.data.id, inc.id]
			check(inc.truth.classification in Session.CLASSIFICATIONS, where + "known classification")
			for c: String in Session.CLASSIFICATIONS:
				check(inc.feedback.has(c), where + "feedback for %s" % c)
			check(inc.has("playbook") and inc.playbook.steps.size() > 0, where + "playbook")
			check(inc.has("sla"), where + "SLA policy")
			var task_rows := {}
			for cp: Dictionary in inc.checkpoints:
				for key: String in ["task", "finding", "why"]:
					check(str(cp.get(key, "")) != "", where + "%s has %s" % [cp.id, key])
				check(cp.has("how") or cp.has("how_mail"), where + "%s says how to find it" % cp.id)
				check(not (cp.row_ids as Array).is_empty(), where + "%s has evidence in this week" % cp.id)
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


func test_evidence_is_in_the_logs_when_the_incident_arrives() -> void:
	# Logs arrive as they happen, so a task can only need rows from before its alert.
	for s in _all_sessions():
		for inc: Dictionary in s.incidents:
			var arrive := str(inc.arrives_at)
			for cp: Dictionary in inc.checkpoints:
				var any_ready := false
				for id: String in cp.row_ids:
					var row: Dictionary = s._row_index[id].row
					if str(row.get("TimeGenerated", row.get("time", ""))) <= arrive:
						any_ready = true
				check(any_ready, "%s/%s/%s has evidence logged before the alert" % [s.data.id, inc.id, cp.id])


func test_every_task_is_solvable_with_its_hint_query() -> void:
	for s in _all_sessions():
		for inc: Dictionary in s.incidents:
			for cp: Dictionary in inc.checkpoints:
				if not cp.has("how"):
					check(cp.row_ids.any(func(id: String) -> bool: return id.begins_with("m-")),
						"%s/%s: a task without a query is found in Mail" % [inc.id, cp.id])
					continue
				var r: Dictionary = s.run_query(cp.how)
				check(r.ok, "%s/%s hint runs: %s" % [inc.id, cp.id, r.error])
				var hit := false
				for id: String in r.row_ids:
					if cp.row_ids.has(id):
						hit = true
				check(hit, "%s/%s hint query shows a supporting row" % [inc.id, cp.id])


func test_entity_queries_run() -> void:
	for s in _all_sessions():
		for inc: Dictionary in s.incidents:
			for e: Dictionary in inc.alert.entities:
				var r: Dictionary = s.run_query(e.query)
				check(r.ok and r.total > 0, "%s entity %s returns rows" % [inc.id, e.value])


func test_outcome_rules_are_well_formed() -> void:
	# Morgan always has something to say, and every flag a later night asks about can be
	# set by an earlier night.
	var settable := {}
	for s in _all_sessions():
		for inc: Dictionary in s.incidents:
			var reactions: Array = inc.get("lead_reactions", [])
			check(not reactions.is_empty() and (reactions[-1].when as Dictionary).is_empty(),
				"%s: Morgan's reactions end with a default" % inc.id)
			for rule: Dictionary in inc.get("carry", []):
				settable[rule.set] = true
				check(str(rule.get("note", "")) != "", "%s: flag %s has a note for the review" % [inc.id, rule.set])
		# Things you learn on the phone set flags too.
		var talk: Array = s.data.get("desk_calls", []) + s.data.get("phone", [])
		for who: Dictionary in talk:
			for t: Dictionary in who.get("topics", []):
				if t.has("learn"):
					settable[t.learn.flag] = true
					check(str(t.learn.get("note", "")) != "", "learned flag %s has a note" % t.learn.flag)
	for variant: Dictionary in _variants():
		for f: String in variant.flags:
			check(settable.has(f), "flag '%s' used in %s is set by some incident" % [f, variant.path])


func test_alert_rows_exist() -> void:
	var s = _session()
	s.clock = s.shift_end
	var lena: Dictionary = s.incidents[0].alert
	var r: Dictionary = s.run_query('SigninLogs | where TimeGenerated == "%s" and UserPrincipalName == "%s" | project Country, ResultType, DeviceName' % [lena.time, lena.user])
	check_eq(r.rows, [["PT", 0, lena.host]], "Lena's alert row is a successful PT sign-in from the alerted host")
	var s2 = _session(NIGHT2)
	s2.clock = s2.shift_end
	var rule: Dictionary = s2.run_query('MailboxAuditLogs | where Operation == "New-InboxRule" and ClientIP == "198.51.100.150"')
	check_eq(rule.total, 1, "Aisha's malicious rule comes from the attacker's IP")


func test_mail_and_comments_do_not_name_tables() -> void:
	# Context should be discovered, not handed over.
	for s in _all_sessions():
		var texts: Array = []
		for m: Dictionary in s.data.mail:
			texts.append(m.subject + " " + m.body)
		for inc: Dictionary in s.incidents:
			for c: Dictionary in inc.get("comments", []):
				texts.append(c.text)
		for t: String in texts:
			for name: String in s.tables:
				check(not t.contains(name), "no table name '%s' in: %s" % [name, t.left(40)])


# --- Carried-over flags ---------------------------------------------------------------

func test_conditional_content_follows_flags() -> void:
	var plain = _session(NIGHT2)
	var tuned = _session(NIGHT2, {"geo_rule_tuned": "x"})
	var ids := func(s) -> Array: return s.incidents.map(func(i): return i.id)
	check(ids.call(plain).has("ALR-10474"), "the Iceland alert fires again if the rule wasn't tuned")
	check(not ids.call(tuned).has("ALR-10474"), "and not once it was tuned")
	var mail := func(s) -> Array: return s.data.mail.map(func(m): return m.id)
	check(mail.call(tuned).has("m-14") and not mail.call(plain).has("m-14"), "detection engineering confirms the tuning")
	check(mail.call(plain).has("m-11") and not mail.call(tuned).has("m-11"), "Priya's handover differs")
	check(not mail.call(plain).has("m-12"), "no complaint from Ravi unless Lena was locked out")
	check(mail.call(_session(NIGHT2, {"lena_locked_out": "x"})).has("m-12"), "Ravi complains if she was")


func test_closing_sets_flags_and_morgans_line() -> void:
	var s = _session()
	var d: Dictionary = s.close_case("BenignPositive", "", ["disable_account"])
	check(d.flags_set.has("lena_locked_out"), "locking Lena out is remembered")
	check(d.lead_line.contains("disabled"), "Morgan reacts to it: %s" % d.lead_line)
	var d2: Dictionary = s.close_case("FalsePositive", "", ["tune_rule"], 1)
	check(d2.flags_set.has("geo_rule_tuned") and not d2.flags_set.has("geo_rule_untuned"), "tuning is remembered")
	check(d2.lead_line.contains("tune"), "Morgan thanks you for the tuning request: %s" % d2.lead_line)


func test_outcome_conditions() -> void:
	var r := {"correct": true, "chosen": "TruePositive", "picked_actions": ["reset_password"],
		"missed_actions": ["revoke_sessions"]}
	check(Session.outcome_matches({}, r), "empty matches")
	check(Session.outcome_matches({"correct": true, "missed": "revoke_sessions"}, r), "all keys hold")
	check(not Session.outcome_matches({"correct": false}, r), "correct differs")
	check(Session.outcome_matches({"picked_any": ["escalate", "reset_password"]}, r), "picked_any")
	check(Session.outcome_matches({"not_picked": "escalate"}, r), "not_picked")
	check(not Session.outcome_matches({"chosen": "FalsePositive"}, r), "chosen differs")


# --- Arrivals, the clock and visible logs ------------------------------------------------

func test_only_the_first_incident_is_open_at_shift_start() -> void:
	var s = _session()
	check_eq(s.arrived_indices(), [0], "only Lena's alert at 02:31")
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


func test_logs_arrive_as_they_happen() -> void:
	var s = _session()
	var q := 'SigninLogs | where UserPrincipalName == "dev.chauhan@haldenrowe.example" and Country == "IS"'
	check_eq(s.run_query(q).total, 0, "at 02:31 Dev hasn't signed in from the new line yet")
	s.clock = float(Session.seconds_of_day(s.incidents[1].arrives_at))
	check(s.run_query(q).total >= 1, "by the time the alert arrives, his sign-in is in")
	check(s.run_query("ChangeRequests | count").ok, "tables without timestamps are always there")


func test_day_shift_takes_over_at_0830() -> void:
	var s = _session()
	s.start("standard", true)
	var ended: Array = []
	s.shift_ended.connect(func() -> void: ended.append(true))
	s.advance((s.shift_end - s.clock) / Session.TIME_SCALE + 1.0)
	check_eq(ended.size(), 1, "the shift ends at 08:30")
	s.finish_shift()
	var sum: Dictionary = s.night_summary()
	check_eq(sum.unfinished, 2, "both incidents handed over unfinished")
	check_eq(sum.points, 0, "unfinished work scores nothing")
	check(sum.incidents[1].flags_set.has("geo_rule_untuned"), "leaving the Iceland alert open still carries over")


# --- Evidence and scoring -------------------------------------------------------------

func test_pins_belong_to_the_active_incident() -> void:
	var s = _session()
	s.pin("m-01")
	s.close_case("BenignPositive")
	s.set_active(1)
	check(not s.is_pinned("m-01"), "incident 2 starts with no evidence")
	check(s.pin("m-08"), "pin to incident 2")
	check_eq(s.pinned_evidence(0).map(func(e): return e.id), ["m-01"], "incident 1 keeps its own pins")
	s.set_active(0)
	check(not s.pin("m-02"), "closed incidents take no more pins")


func test_perfect_nights_get_every_star() -> void:
	for path: String in [NIGHT1, NIGHT2, NIGHT3]:
		var s = _session(path)
		for i in s.incidents.size():
			_pin_all_tasks(s, i)
			var d: Dictionary = s.close_case(s.incident(i).truth.classification, "", _required(s, i), i)
			check_eq(d.star_count, 3, "%s: three stars" % s.incident(i).id)
			check_eq(d.points, d.max_points, "%s: full points" % s.incident(i).id)
		var sum: Dictionary = s.night_summary()
		check_eq(sum.stars, sum.max_stars, "perfect night: %s" % path)
		check_eq(sum.score, 1.0, "full score")
		check(not sum.missed_attack, "no attack missed")


func test_missing_the_attack_is_flagged() -> void:
	var s = _session(NIGHT2)
	for i in s.incidents.size():
		var guess: String = "BenignPositive" if s.incident(i).id == "ALR-10471" else s.incident(i).truth.classification
		s.close_case(guess, "", [], i)
	var sum: Dictionary = s.night_summary()
	check(sum.missed_attack, "closing Aisha's compromise as benign misses an attack")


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
	var s = _session(NIGHT2)
	var i: int = s.index_of("ALR-10471")
	_pin_all_tasks(s, i)
	var d: Dictionary = s.close_case("TruePositive", "", ["reset_password"], i)
	check(d.correct, "classification right")
	check_eq(d.response_mistakes, 2, "missed session revocation and rule removal")
	check(not d.stars.verdict, "no right-call star without full containment")
	var missed: Array = d.responses.filter(func(r): return not r.ok).map(func(r): return r.id)
	check_eq(missed, ["revoke_sessions", "remove_rule"], "the missing required actions are reported")
	check(d.flags_set.has("aisha_token_live"), "the live stolen session carries over")
	check(d.lead_line.contains("sessions are still live"), "Morgan points it out: %s" % d.lead_line)


func test_no_action_is_right_for_the_benign_case() -> void:
	var s = _session()
	_pin_all_tasks(s, 0)
	var d: Dictionary = s.close_case("BenignPositive")
	check(d.no_action and d.none_needed, "no action, and none was needed")
	check_eq(d.response_mistakes, 0, "no mistakes")


func test_false_positive_case_wants_tuning_not_containment() -> void:
	var s = _session()
	s.close_case("BenignPositive")
	_pin_all_tasks(s, 1)
	var bp: Dictionary = s.close_case("BenignPositive", "", ["tune_rule"], 1)
	check(not bp.correct, "the Iceland alert is not a Benign Positive")
	var s2 = _session()
	s2.close_case("BenignPositive")
	_pin_all_tasks(s2, 1)
	var fp: Dictionary = s2.close_case("FalsePositive", "", ["tune_rule"], 1)
	check(fp.correct and fp.response_mistakes == 0, "False Positive with a tuning request is right")
	check(fp.responses.any(func(r): return r.id == "tune_rule" and r.kind == "recommended" and r.picked), "tuning is a good call")


func test_night_three_ransomware_alert_is_the_archive_job() -> void:
	var s = _session(NIGHT3)
	var i: int = s.index_of("ALR-10488")
	check_eq(s.incident(i).alert.severity, "High", "it comes in as a High")
	check_eq(s.incident(i).truth.classification, "BenignPositive", "but it's the approved archive job")
	_pin_all_tasks(s, i)
	var d: Dictionary = s.close_case("BenignPositive", "", ["isolate_host"], i)
	check_eq(d.response_mistakes, 1, "isolating the file server is an over-reaction")
	check(d.flags_set.has("fs01_isolated"), "and it's remembered")
	check(d.lead_line.contains("Dispatch is down"), "Morgan reports the damage: %s" % d.lead_line)


func test_night_three_jon_needs_isolating() -> void:
	var s = _session(NIGHT3)
	var i: int = s.index_of("ALR-10491")
	check_eq(s.incident(i).alert.severity, "Medium", "the real attack comes in quieter than the false alarm")
	_pin_all_tasks(s, i)
	var missed: Dictionary = s.close_case("TruePositive", "", ["reset_password"], i)
	check_eq(missed.response_mistakes, 1, "without isolating the laptop, the response is incomplete")
	check(missed.flags_set.has("jon_foothold_live"), "the foothold stays live")
	var s2 = _session(NIGHT3)
	_pin_all_tasks(s2, i)
	var tuned: Dictionary = s2.close_case("TruePositive", "", ["isolate_host", "tune_rule"], i)
	check(tuned.responses.any(func(r): return r.id == "tune_rule" and r.kind == "harmful"),
		"asking to tune the rule that caught a real attack is a mistake")
	check(tuned.flags_set.has("jon_contained"), "the laptop was contained")


func test_endpoint_logs_arrive_on_night_three() -> void:
	check(not _session(NIGHT1).tables.has("DeviceEvents"), "no endpoint logs on night 1")
	check(not _session(NIGHT2).tables.has("DeviceEvents"), "or night 2")
	var s = _session(NIGHT3)
	check(s.tables.has("DeviceEvents"), "IT connects them on Friday, in time for night 3")
	check(s.data.mail.any(func(m): return m.id == "m-17"), "and says so in Mail")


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


func test_severity_sets_the_sla() -> void:
	var s = _session(NIGHT2)
	var by_sev := {}
	for inc: Dictionary in s.incidents:
		by_sev[inc.alert.severity] = int(inc.sla.acknowledge_minutes)
	check(by_sev.High < by_sev.Medium and by_sev.Medium < by_sev.Low, "High is fastest, Low slowest: %s" % by_sev)


func test_relaxed_mode_never_breaches() -> void:
	var s = _session()
	s.start("standard", false)
	var before: float = s.clock
	s.advance(100000)
	check_eq(s.clock, before, "clock paused")
	check(not s.ended, "the day shift never arrives in relaxed mode")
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
	check_eq(s.focus, float(s.data.start_focus), "each night starts from its own focus")
	s.focus = 90.0
	check(s.drink_coffee() != "", "no coffee when already alert")
	var start: float = s.clock
	s.advance(40.0 * 60.0 / Session.TIME_SCALE)  # one game hour from 02:31, walking about
	s.motion()  # midway, so the lights stay on
	s.advance(20.0 * 60.0 / Session.TIME_SCALE)
	var expected: float = 90.0 - 60.0 * Session.FOCUS_DRAIN_PER_GAME_MINUTE * Session.BODY_CLOCK[1][1]  # 02:31-03:31
	check(absf(s.focus - expected) < 0.5, "drains per game minute, by the body clock: %.1f" % s.focus)
	var before: float = s.clock
	check_eq(s.drink_coffee(), "", "coffee when tired enough")
	check(absf(s.focus - (expected + Session.COFFEE_FOCUS)) < 3.0, "coffee restores focus")
	check_eq(s.clock - before, Session.COFFEE_MINUTES * 60.0, "coffee costs shift time")
	check(start < before, "time passed")


func test_body_clock_is_lowest_before_dawn() -> void:
	var s = _session()
	check(s.drain_rate(5 * 3600) > s.drain_rate(3 * 3600), "4 to 6 am drains faster than 3 am")
	check(s.drain_rate(3 * 3600) > s.drain_rate(1 * 3600), "and 3 am faster than 1 am")
	check(s.drain_rate(8 * 3600) < s.drain_rate(5 * 3600), "it eases off towards morning")


func test_falling_asleep_at_zero() -> void:
	var s = _session()
	s.start("standard", true)
	s.focus = 5.0
	check_eq(s.fall_asleep(), 0.0, "you don't fall asleep with focus left")
	s.focus = 0.0
	var before: float = s.clock
	var m: float = s.fall_asleep()
	check(m >= Session.SLEEP_MINUTES_MIN and m <= Session.SLEEP_MINUTES_MAX, "at zero you sleep %.0f minutes" % m)
	check(absf(s.clock - before - m * 60.0) < 0.01, "and the clock moves on")
	check_eq(s.focus, Session.FOCUS_AFTER_SLEEP, "you wake up groggy")
	check(s.sla(0).ack_breached, "long enough to breach an SLA")


func test_fast_forward_is_up_to_you() -> void:
	var s = _session()
	s.start("standard", true)
	check(s.can_fast_forward(), "you can fast-forward any time the clock runs, even with work open")
	_pin_all_tasks(s, 0)
	var closed_at: float = s.clock
	s.close_case("BenignPositive", "", [], 0)
	check_eq(s.clock, closed_at, "closing doesn't jump the clock")
	var arrival := float(Session.seconds_of_day(s.incidents[1].arrives_at))
	s.focus = 90.0
	s.fast_forward = true
	s.advance(1.0)
	check_eq(s.clock - closed_at, Session.TIME_SCALE * Session.FAST_FORWARD, "the clock runs fast")
	var steps := 0
	while not s.is_arrived(1) and steps < 2000:
		s.advance(0.25)
		steps += 1
	check(s.is_arrived(1) and s.fast_forward, "an alert comes in, and fast-forward keeps going: that's on you")
	s.advance(31.0 * 60.0 / (Session.TIME_SCALE * Session.FAST_FORWARD))
	check(s.sla(1).ack_breached, "forget it for half an hour of shift time and the SLA is gone")
	check(s.focus < 90.0 - 40.0 * Session.FOCUS_DRAIN_PER_GAME_MINUTE, "and the time still tired you: %.1f" % s.focus)
	s.fast_forward = false
	var t: float = s.clock
	s.advance(1.0)
	check_eq(s.clock - t, Session.TIME_SCALE, "normal speed again")
	check(arrival > closed_at, "sanity")

func test_nodding_off_when_tired() -> void:
	var s = _session()
	s.start("standard", true)
	s.focus = 35.0
	check(not s.nod_off(), "you don't nod off at 35%")
	s.focus = 25.0
	var before: float = s.clock
	check(s.nod_off(), "you can below 30%")
	check_eq(s.clock - before, Session.NOD_OFF_MINUTES * 60.0, "and minutes go by")
	var relaxed = _session()
	relaxed.start("standard", false)
	relaxed.focus = 5.0
	check(not relaxed.nod_off(), "never with the clock relaxed")


func test_a_fourth_coffee_gives_you_the_shakes() -> void:
	var s = _session()
	s.start("standard", true)
	for i in Session.COFFEES_BEFORE_JITTERS:
		s.focus = 20.0
		check_eq(s.drink_coffee(), "", "coffee %d" % (i + 1))
	check(not s.is_jittery(), "three is fine")
	s.focus = 20.0
	s.drink_coffee()
	check(s.is_jittery(), "four shakes your hands")
	s.advance(Session.JITTER_MINUTES * 60.0 / Session.TIME_SCALE + 1.0)
	check(not s.is_jittery(), "for a while")


func test_snacks_steady_you() -> void:
	var s = _session()
	s.start("standard", true)
	s.focus = 50.0
	var before: float = s.clock
	check_eq(s.eat_snack(), "", "a snack from the fridge")
	check_eq(s.clock - before, Session.SNACK_MINUTES * 60.0, "takes a few minutes")
	check(s.is_steady() and absf(s.focus - (50.0 + Session.SNACK_FOCUS)) < 5.0, "a little focus (less the minutes it took), and steadier")
	var t: float = s.clock + 60.0
	var steady_rate: float = s.drain_rate(t)
	s.steady_until = -1.0
	check(absf(s.drain_rate(t) - steady_rate * 2.0) < 0.001, "the drain is halved while steady")
	check_eq(s.eat_snack(), "", "a second snack")
	check(s.eat_snack() != "", "but only two a night")


func test_motion_sensor_lights() -> void:
	var s = _session()
	s.start("standard", true)
	check(s.lights_on(), "lights on at the start")
	var changes: Array = []
	s.lights_changed.connect(func(on: bool) -> void: changes.append(on))
	var t: float = s.clock + 60.0
	var lit_rate: float = s.drain_rate(t)
	s.advance((Session.LIGHTS_TIMEOUT_MINUTES + 1.0) * 60.0 / Session.TIME_SCALE)
	check(not s.lights_on() and changes == [false], "they switch off when nobody walks around")
	s.motion()
	check(s.lights_on() and changes == [false, true], "walking turns them back on")
	s.last_motion = -99999.0
	check(absf(s.drain_rate(t) - lit_rate * Session.DARK_DRAIN_FACTOR) < 0.001, "the dark drains focus faster")
	var relaxed = _session()
	relaxed.start("standard", false)
	relaxed.last_motion = -99999.0
	check(relaxed.lights_on(), "never with the clock relaxed")


func test_relaxed_mode_keeps_focus() -> void:
	var s = _session()
	s.start("standard", false)
	var start: float = s.focus
	s.advance(10000.0)
	_pin_all_tasks(s, 0)
	s.close_case("BenignPositive", "", [], 0)  # The clock skips ahead to the next alert.
	check_eq(s.focus, start, "no drain when the clock is relaxed, even when it skips ahead")
	check(not s.is_tired(), "never tired when relaxed")


func test_sounds_are_generated() -> void:
	const Audio := preload("res://scripts/audio/audio.gd")
	for name: String in Audio.EFFECTS.keys() + ["amb_office", "amb_street"]:
		var w: AudioStreamWAV = Audio._stream(name)
		check(w != null and w.data.size() > 100, "%s has samples" % name)
		var peak := 0
		for i in range(0, w.data.size(), 2):
			peak = maxi(peak, absi(w.data.decode_s16(i)))
		check(peak < 32767, "%s doesn't clip (peak %d)" % [name, peak])
	check(Audio._stream("amb_office").loop_mode == AudioStreamWAV.LOOP_FORWARD, "ambience loops")
	# Buses added at runtime are silent on the web, so they must be in the project's layout.
	var layout := FileAccess.get_file_as_string("res://default_bus_layout.tres")
	for bus: String in Audio.BUSES:
		check(layout.contains('name = &"%s"' % bus), "%s is declared in default_bus_layout.tres" % bus)


func test_threat_intel_from_night_three() -> void:
	check(not _session(NIGHT2).has_intel(), "no threat intel before night 3")
	var s = _session(NIGHT3)
	check(s.has_intel(), "the licence comes through for night 3")
	s.clock = s.shift_end
	var c2: Dictionary = s.intel_lookup("198.51.100.77")
	check(c2.found and c2.entry.verdict == "Malicious", "the attacker's server is known bad")
	check(c2.hits.any(func(h): return h.table == "DeviceEvents"), "and it shows where it appears in the logs")
	var lure: Dictionary = s.intel_lookup(" Agenda@Dublin-Logistics-Summit.example ")
	check(lure.found and lure.note.contains("domain"), "an email address falls back to its domain")
	check_eq(s.intel_lookup("10.20.0.15").entry.verdict, "Internal", "private addresses are internal")
	check(not s.intel_lookup("example.org").found, "unknown indicators are unknown, not safe")


# --- Hints --------------------------------------------------------------------------

func test_hints_escalate_and_cost_points() -> void:
	var s = _session(NIGHT3)
	s.start("standard", false)  # Relaxed: no SLA, so only the hints cost points.
	s.clock = s.shift_end - 60.0
	s._check_arrivals()
	var i: int = s.index_of("ALR-10491")
	check(s.can_hint(i), "Morgan gives hints on an open incident")
	var first: Dictionary = s.take_hint(i)
	check(first.text.contains("find the command behind the alert") and first.text.contains("DeviceEvents"),
		"the first says which task and where to look: %s" % first.text)
	check_eq(first.query, "", "but not the search")
	var second: Dictionary = s.take_hint(i)
	check_eq(second.query, s.incident(i).checkpoints[0].how, "the second gives the search")
	check(not s.can_hint(i) and s.take_hint(i).is_empty(), "two per incident, no more")
	_pin_all_tasks(s, i)
	var d: Dictionary = s.close_case("TruePositive", "", ["isolate_host"], i)
	check_eq(d.hints, 2, "the report counts them")
	check_eq(d.points, d.max_points - 2 * Session.PENALTY_PER_HINT, "each costs %d points" % Session.PENALTY_PER_HINT)
	check_eq(s.night_summary().hints, 2, "and so does the night")
	check(not s.can_hint(i), "no hints on a closed incident")


func test_hints_follow_the_evidence() -> void:
	var s = _session(NIGHT2)
	var i: int = s.index_of("ALR-10469")
	s.set_active(i)
	s.pin(s.incident(i).checkpoints[0].row_ids[0])
	check(s.take_hint(i).text.contains("mail"), "the next task's evidence is in Mail, and Morgan says so")
	var second: Dictionary = s.take_hint(i)
	check(second.text.contains("INC-5521") and second.query == "", "then names the email: %s" % second.text)
	var done = _session(NIGHT1)
	_pin_all_tasks(done, 0)
	var h: Dictionary = done.take_hint(0)
	check(h.task == "" and h.text.contains("make the call"), "with every task backed, Morgan says so and nothing more")
	var alone = _session(NIGHT1)
	alone.data["lead_on_call"] = false
	check(not alone.can_hint(0), "no hints when Morgan is off")


# --- Phone --------------------------------------------------------------------------

func _phone(s) -> RefCounted:
	var p = Phone.new()
	p.setup(s)
	return p


func test_phone_books_are_well_formed() -> void:
	for path: String in [NIGHT1, NIGHT2, NIGHT3]:
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var incident_ids: Array = raw.incidents.map(func(i): return i.id)
		check(raw.get("phone", []).size() >= 3, "%s has a phone book" % path)
		var ids := {}
		for c: Dictionary in raw.get("phone", []):
			var where := "%s/%s: " % [raw.id, c.get("id", "?")]
			check(not ids.has(c.id), where + "unique id")
			ids[c.id] = true
			for key: String in ["name", "role", "status", "voicemail"]:
				check(str(c.get(key, "")) != "", where + "has a %s" % key)
			var picks_up: bool = c.get("answers", false) or (c.get("later", []) as Array).any(func(l): return l.get("answers", false))
			if picks_up:
				check(str(c.get("greeting", "")) != "" and not (c.get("topics", []) as Array).is_empty(),
					where + "someone who picks up has something to say")
			for t: Dictionary in c.get("topics", []):
				check(str(t.get("label", "")) != "" and str(t.get("text", "")) != "", where + "each topic has a question and an answer")
				if t.has("after"):
					check(incident_ids.has(t.after), where + "'%s' waits for a real incident (%s)" % [t.label, t.after])


func test_phone_calls_take_time() -> void:
	var s = _session(NIGHT1)
	s.start("standard", true)
	var p = _phone(s)
	check_eq(p.contacts().map(func(c): return c.id), ["owen", "ellie", "lena", "priya"], "night 1's phone book")
	var before: float = s.clock
	check(not p.dial("lena"), "Lena's asleep")
	check(p.transcript("lena")[-1].text.contains("Lisbon"), "but her voicemail says where she is")
	check_eq(s.clock - before, Phone.RING_MINUTES * 60.0, "a call takes shift time")
	check(p.dial("owen") and p.on_call == "owen", "Owen's on call and picks up")
	var labels: Array = p.topics().map(func(t): return t.label)
	check(not labels.any(func(l): return l.contains("registered")), "nothing about the new line before its alert: %s" % [labels])
	p.ask(0)
	check(p.transcript("owen")[-1].text.contains("CHG-2196"), "he mentions tonight's change")
	check_eq(p.topics().size(), labels.size() - 1, "a question isn't offered twice")
	p.hang_up()
	check(p.on_call == "" and p.topics().is_empty(), "hung up, nothing to ask")


func test_phone_book_follows_the_clock_and_flags() -> void:
	var s = _session(NIGHT2)
	s.start("standard", false)
	var p = _phone(s)
	check(not p.contact("nadia").answers, "Nadia isn't in at half two")
	s.clock = float(Session.seconds_of_day("2026-12-11T04:40:00Z"))
	s._check_arrivals()
	check(p.contact("nadia").answers and p.contact("nadia").status == "At her desk", "she is by twenty to five")
	check(p.dial("nadia"), "and picks up")
	check(p.topics().any(func(t): return t.label.contains("working from")), "the location question, once her alert is in")
	var before: float = s.clock
	p.ask(0)
	check_eq(s.clock, before, "with the clock relaxed, calls take no time")
	var tuned = _session(NIGHT2, {"geo_rule_tuned": "tuned"})
	tuned.clock = s.clock
	tuned._check_arrivals()
	var p2 = _phone(tuned)
	p2.dial("nadia")
	check(not p2.topics().any(func(t): return t.label.contains("working from")), "no alert, no question, when the rule was tuned")


# --- Dev's night in the office -----------------------------------------------------

func test_dev_works_and_wanders() -> void:
	const DevNpc := preload("res://scripts/room/dev_npc.gd")
	var dev = DevNpc.new()
	dev.rng.seed = 7
	check(dev.seated() and dev.present(), "Dev starts the night at his desk")
	dev.update(200.0, 2.6 * 3600.0, true)
	check(dev.seated(), "he doesn't move while you're talking to him")
	dev.update(80.0, 2.6 * 3600.0, false)
	check(dev.walking(), "after a while he gets up")
	var steps := 0
	while dev.walking() and steps < 2000:
		dev.update(0.1, 2.6 * 3600.0, false)
		steps += 1
	check(dev.state in ["coffee", "window", "away"], "and goes somewhere: %s" % dev.state)
	var trucks = DevNpc.new()
	trucks.update(80.0, 3.95 * 3600.0, false)
	steps = 0
	while trucks.walking() and steps < 2000:
		trucks.update(0.1, 3.95 * 3600.0, false)
		steps += 1
	check(trucks.state == "away" and not trucks.present(), "around 4 am he goes down for the trucks")
	trucks.update(100.0, 4.2 * 3600.0, false)
	steps = 0
	while trucks.walking() and steps < 4000:
		trucks.update(0.1, 4.2 * 3600.0, false)
		steps += 1
	check(trucks.seated(), "and comes back to his desk")


func test_conditions_take_lists() -> void:
	var s = _session(NIGHT1, {"a": "x", "b": "x"})
	check(s.included({"if": ["a", "b"]}), "if: all of a list")
	check(not s.included({"if": ["a", "c"]}), "if: all of them, or not at all")
	check(not s.included({"unless": ["c", "b"]}), "unless: none of a list")
	check(s.included({"if_any": ["c", "a"]}) and not s.included({"if_any": ["c", "d"]}), "if_any: one is enough")
	check(s.included({"if": "a", "unless": "c"}), "single flags still work")


func test_a_shift_can_rename_an_action() -> void:
	var s = _session(NIGHT1)
	check_eq(s.action_label("escalate"), "Escalate to the shift lead", "default label")
	s.data["action_labels"] = {"escalate": "Escalate to the on-call manager"}
	check_eq(s.action_label("escalate"), "Escalate to the on-call manager", "tonight's label")



# --- The desk phone ----------------------------------------------------------------

func _with_call(s, at := "2026-12-10T02:40:00Z") -> Dictionary:
	var call := {"id": "test_call", "at": at, "caller": "Ellie Ward", "contact": "ellie",
		"greeting": "Dispatch here.", "voicemail": "Ring me back.",
		"topics": [{"label": "What's up?", "text": "Someone asked for the door code.",
			"learn": {"flag": "door_code_call_known", "note": "Ellie told you about the door-code call."}}]}
	s.data["desk_calls"] = [call]
	return call


func test_the_desk_phone_rings_and_gives_up() -> void:
	var s = _session()
	s.start("standard", true)
	_with_call(s)
	var events: Array = []
	s.desk_phone.connect(func(id: String, state: String) -> void: events.append(state))
	check(s.ringing_call().is_empty(), "quiet before its time")
	s.advance(10.0 * 60.0 / Session.TIME_SCALE)  # 02:31 -> 02:41
	check_eq(s.ringing_call().get("id", ""), "test_call", "it rings at 02:40")
	check(s.line_on({"after_call": "test_call"}), "lines can wait for a call")
	s.advance(6.0 * 60.0 / Session.TIME_SCALE)
	check(s.ringing_call().is_empty() and s.desk_call_state("test_call") == "missed", "unanswered, it's missed")
	check_eq(events, ["ringing", "missed"], "and says so")


func test_answering_the_desk_phone_and_learning() -> void:
	var s = _session()
	s.start("standard", true)
	_with_call(s)
	s.advance(10.0 * 60.0 / Session.TIME_SCALE)
	var c: Dictionary = s.answer_desk_phone()
	check(c.id == "test_call" and s.desk_call_state("test_call") == "answered", "picked up")
	check(s.answer_desk_phone().is_empty(), "nothing else ringing")
	s.learn("door_code_call_known", "Ellie told you.")
	check(s.night_summary().learned.has("door_code_call_known"), "what you learn goes into the night's summary")
	var slept = _session()
	slept.start("standard", true)
	_with_call(slept)
	slept.focus = 0.0
	slept.fall_asleep(40.0)
	check_eq(slept.desk_call_state("test_call"), "missed", "sleep through a call and it's simply missed")



# --- Night 4: alone ----------------------------------------------------------------

func test_night_four_morgan_is_off() -> void:
	var s = _session(NIGHT4)
	check(not s.lead_on_call(), "Morgan is off sick")
	check(not s.can_hint(0), "so there are no hints")
	check(s.action_label("escalate").contains("Ravi"), "escalation goes to Ravi")
	check_eq(s.desk_calls().size(), 1, "Ellie rings the desk phone")
	check_eq(s.focus, 80.0, "the week is wearing on you")


func test_night_four_the_spray_hides_behind_tom() -> void:
	var s = _session(NIGHT4)
	var i: int = s.index_of("ALR-10505")
	check_eq(s.incident(i).alert.user, "tom.bryce@haldenrowe.example", "the alert is about Tom again")
	check(s.incident(i).comments[0].text.contains("ALR-10469"), "and the SIEM says it looks like last week's phone")
	check_eq(s.incident(i).truth.classification, "TruePositive", "but it's a password spray")
	_pin_all_tasks(s, i)
	var lazy: Dictionary = s.close_case("BenignPositive", "", [], i)
	check(not lazy.correct and lazy.flags_set.has("spray_missed"), "calling it Tom's phone misses an attack")
	var s2 = _session(NIGHT4)
	_pin_all_tasks(s2, i)
	var d: Dictionary = s2.close_case("TruePositive", "", ["reset_password", "revoke_sessions", "remove_rule", "escalate"], i)
	check(d.correct and d.response_mistakes == 0 and d.flags_set.has("ravi_informed"), "contained and escalated")
	var s3 = _session(NIGHT4)
	_pin_all_tasks(s3, i)
	var forgot: Dictionary = s3.close_case("TruePositive", "", ["reset_password", "revoke_sessions", "escalate"], i)
	check(forgot.response_mistakes == 1 and forgot.flags_set.has("clara_forwarding_live"), "the forwarding rule matters")


func test_night_four_the_vendor_is_expected() -> void:
	var s = _session(NIGHT4)
	var i: int = s.index_of("ALR-10502")
	check(s.is_arrived(i), "open at the start of the shift")
	_pin_all_tasks(s, i)
	var woke: Dictionary = s.close_case("BenignPositive", "", ["escalate"], i)
	check(woke.response_mistakes == 1 and woke.flags_set.has("ravi_woken_for_nothing"), "waking Ravi for planned work is a mistake")
	var s2 = _session(NIGHT4)
	_pin_all_tasks(s2, i)
	var iso: Dictionary = s2.close_case("BenignPositive", "", ["isolate_host"], i)
	check(iso.flags_set.has("portal_upgrade_broken"), "isolating the server mid-upgrade breaks it")


func test_night_four_depends_on_night_three() -> void:
	var clean = _session(NIGHT4)
	check_eq(clean.incidents.size(), 2, "a clean week: two incidents")
	check(not clean.tables.SigninLogs.rows.any(func(r): return r.IPAddress == "198.51.100.77"), "and no sign of Jon's session")
	check(clean.tables.EmailEvents.rows.any(func(r): return r.DeliveryAction == "Blocked" and r.AttachmentName == "Speaker_Travel_DLS.docm"),
		"the blocked domain's second lure bounces")
	var loose = _session(NIGHT4, {"jon_token_live": "x", "summit_domain_open": "x"})
	check_eq(loose.incidents.size(), 4, "loose ends from night 3 come back")
	check(loose.index_of("ALR-10508") >= 0 and loose.index_of("ALR-10506") >= 0, "Jon's stolen session and a second lure")
	var missed = _session(NIGHT4, {"jon_compromise_missed": "x"})
	check(missed.index_of("ALR-10508") >= 0, "missing Jon's compromise leaves his session live too")


func test_night_three_unrevoked_sessions_are_remembered() -> void:
	var s = _session(NIGHT3)
	var i: int = s.index_of("ALR-10491")
	_pin_all_tasks(s, i)
	var d: Dictionary = s.close_case("TruePositive", "", ["isolate_host"], i)
	check(d.flags_set.has("jon_token_live"), "Jon's sessions weren't revoked: night 4 remembers")
	var s2 = _session(NIGHT3)
	_pin_all_tasks(s2, i)
	var d2: Dictionary = s2.close_case("TruePositive", "", ["isolate_host", "revoke_sessions"], i)
	check(not d2.flags_set.has("jon_token_live"), "revoked: nothing to come back")



# --- The attacker's clock ----------------------------------------------------------

func _staged(s) -> void:
	s.incidents[0]["stages"] = [
		{"id": "s1", "at": "2026-12-10T02:45:00Z", "stopped_by": ["isolate_host"], "text": "Recon."},
		{"id": "s2", "at": "2026-12-10T03:00:00Z", "stopped_by": ["isolate_host", "reset_password"], "text": "Encrypt.",
		 "critical": true}]
	s.tables.SigninLogs.rows.append({"_id": "si-999", "TimeGenerated": "2026-12-10T02:45:00Z", "_stage": "ALR-10442:s1"})


func _visible(s, id: String) -> bool:
	return (s.visible_tables().SigninLogs.rows as Array).any(func(r): return r._id == id)


func test_the_attacker_moves_on_unless_contained() -> void:
	var s = _session()
	s.start("standard", true)
	_staged(s)
	var fired: Array = []
	s.stage_fired.connect(func(id: String, st: Dictionary) -> void: fired.append(st.id))
	s.clock = float(Session.seconds_of_day("2026-12-10T02:44:00Z"))
	check(not _visible(s, "si-999"), "the next step's rows aren't there before it happens")
	s.advance(2.0 * 60.0 / Session.TIME_SCALE)
	check(fired == ["s1"] and _visible(s, "si-999"), "uncontained, the attacker moves on, and it shows in the logs")
	s.contain_now(["isolate_host", "reset_password"], 0)
	check_eq(s.taken_actions(0), ["isolate_host", "reset_password"], "Contain now records the actions")
	s.advance(20.0 * 60.0 / Session.TIME_SCALE)
	check(fired == ["s1"] and not s.breached(0), "contained in time: the critical step never happens")
	_pin_all_tasks(s, 0)
	var d: Dictionary = s.close_case("BenignPositive", "", [], 0)
	check(d.picked_actions.has("isolate_host"), "actions taken earlier count when you close")


func test_closing_without_containment_lets_the_attacker_finish() -> void:
	var s = _session()
	s.start("standard", true)
	_staged(s)
	s.close_case("TruePositive", "", [], 0)
	s.close_case("FalsePositive", "", [], 1)
	s.finish_shift()
	check(s.breached(0), "after you've gone, the critical step goes ahead")
	check(s.night_summary().missed_attack, "and a breach counts as a missed attack")


# --- Night 5 -----------------------------------------------------------------------------

func _night5(flags: Dictionary = {}) -> RefCounted:
	var s = _session(NIGHT5, flags)
	s.start("standard", true)
	return s


func _arrive(s, at: String) -> void:
	s.clock = float(Session.seconds_of_day(at))
	s.advance(1.0)


func _stage_states(s, i: int) -> Dictionary:
	var out := {}
	for st: Dictionary in s.stage_status(i):
		out[st.id] = st.state
	return out


func test_the_server_room_door_depends_on_the_phone_call() -> void:
	var held = _night5({"door_code_reported": 4})
	var i: int = held.index_of("ALR-10529")
	check_eq(held.incident(i).alert.severity, "Low", "with the code changed, only wrong codes")
	check(not (held.visible_tables().DeviceEvents.rows as Array).any(func(r): return r.get("RemoteIP", "") == "10.20.0.199"),
		"and nothing plugged in")
	var opened = _night5()
	i = opened.index_of("ALR-10529")
	check_eq(opened.incident(i).alert.severity, "Medium", "without it, the door opens")
	check((opened.visible_tables().DeviceEvents.rows as Array).any(func(r): return r.get("RemoteIP", "") == "10.20.0.199"),
		"and a device turns up on the server network")
	check(opened.incident(i).responses.required.has("isolate_host"), "which has to be isolated")


func test_the_fake_hotfix_runs_on_the_attackers_clock() -> void:
	var s = _night5()
	var i: int = s.index_of("ALR-10531")
	check_eq(s.action_label("isolate_host"), "Isolate the affected devices", "tonight's isolate label")
	_arrive(s, "2026-12-14T02:41:30Z")
	check(s.is_arrived(i), "the alert is in")
	var fired: Array = []
	s.stage_fired.connect(func(_id: String, st: Dictionary) -> void: fired.append(st.id))
	_arrive(s, "2026-12-14T03:06:00Z")
	check_eq(fired, ["lateral"], "at 03:05 they reach the file server")
	check(not (s.stage_status(i) as Array).any(func(st): return st.blocked), "nothing in the way yet")
	s.contain_now(["isolate_host"], i)
	var ahead: Array = (s.stage_status(i) as Array).filter(func(st): return st.state == "")
	check(ahead.size() == 4 and ahead.all(func(st): return st.blocked), "once isolated, the steps ahead can't happen")
	s.finish_shift()
	check_eq(_stage_states(s, i), {"lateral": "fired", "staging": "stopped", "exfil": "stopped", "backups": "stopped",
		"encrypt": "stopped"}, "isolated after the first step: the rest never happens")
	check(not s.breached(i), "no breach")
	# Left alone, it runs to the end.
	var slow = _night5()
	_arrive(slow, "2026-12-14T02:41:30Z")
	slow.finish_shift()
	check(slow.breached(slow.index_of("ALR-10531")), "uncontained, the file server is encrypted")
	check(slow.night_summary().missed_attack, "which counts as a missed attack")


func test_the_case_board_and_case_file_point_at_real_things() -> void:
	var campaign: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CAMPAIGN))
	var tasks := {}
	for n: Dictionary in campaign.nights:
		if str(n.shift) == "":
			continue
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(n.shift))
		for inc: Dictionary in raw.incidents:
			for cp: Dictionary in inc.checkpoints:
				tasks["%s/%s" % [inc.id, cp.id]] = int(n.number)
	check(campaign.get("clues", []).size() >= 8, "a week's worth of clues")
	for c: Dictionary in campaign.clues:
		var src := str(c.from)
		if src.begins_with("flag:"):
			continue
		check(tasks.has(src), "clue %s comes from a real task: %s" % [c.id, src])
		check_eq(tasks.get(src, 0), int(c.night), "clue %s is found on the night it says" % c.id)
	var s = _night5()
	var cf: Dictionary = s.data.get("case_file", {})
	check(cf.get("questions", []).size() == 3, "the last night has a three-question case file")
	for q: Dictionary in cf.get("questions", []):
		check(int(q.answer) >= 0 and int(q.answer) < q.options.size() and str(q.explain) != "", "%s is answerable" % q.id)
