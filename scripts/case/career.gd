extends RefCounted
## The week on nights: which night is next, strikes, flags carried over between nights,
## and how the week ends (fired, or promoted to Tier 2). Holds the campaign definition
## (data/campaign.json) and the player's saved progress (user://career.json, which the
## web build keeps in the browser). No UI code, so it can be tested headless.

const CaseSession := preload("res://scripts/case/case_session.gd")
const Commendations := preload("res://scripts/case/commendations.gd")

const CAMPAIGN_PATH := "res://data/campaign.json"
const DEFAULT_SAVE := "user://career.json"
const SAVE_VERSION := 1
## The strike that ends your time on the team.
const STRIKES_TO_FIRE := 2
## A night passes with at least this share of its points, unless a real attack was missed.
const PASS_SCORE := 0.5
const GRADE_EXCELLENT := 0.85
const GRADE_GOOD := 0.65

var campaign: Dictionary = {}
var nights: Array = []
var save_path := DEFAULT_SAVE

# Saved progress.
var week_started := false  ## Settings below are fixed once the week starts.
var username := ""
var mode := "standard"
var timed := true
var current := 0  ## Index of the next night to play.
var strikes := 0
var results: Array = []  ## One entry per night played, in order.
var flags: Dictionary = {}  ## Carried over between nights: name -> note.
var status := "active"  ## active | fired | promoted
## Earned on any week (kept when a new week starts): id -> night number it was earned on.
var commendations: Dictionary = {}
var clues: Dictionary = {}  ## Case board: clue id -> night number it was found on (this week).


func _init(path := DEFAULT_SAVE) -> void:
	save_path = path


## Returns "" on success, otherwise a readable error.
func load_campaign(path := CAMPAIGN_PATH) -> String:
	if not FileAccess.file_exists(path):
		return "Campaign file not found: %s" % path
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY or not (parsed as Dictionary).has("nights"):
		return "Campaign file is not valid: %s" % path
	campaign = parsed
	nights = campaign.nights
	return ""


## Loads saved progress. A missing, unreadable or outdated save starts a fresh week.
func load_save() -> void:
	_reset_progress()
	if not FileAccess.file_exists(save_path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(save_path)) != OK:
		return
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY or int((parsed as Dictionary).get("version", 0)) != SAVE_VERSION:
		return
	var d: Dictionary = parsed
	week_started = bool(d.get("week_started", false))
	username = str(d.get("username", ""))
	mode = str(d.get("mode", "standard")) if str(d.get("mode", "")) in CaseSession.MODES else "standard"
	timed = bool(d.get("timed", true))
	current = clampi(int(d.get("current", 0)), 0, nights.size())
	strikes = maxi(int(d.get("strikes", 0)), 0)
	results = d.get("results", [])
	flags = d.get("flags", {})
	status = str(d.get("status", "active"))
	commendations = d.get("commendations", {})
	clues = d.get("clues", {})


func save() -> bool:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		push_warning("Could not save progress to %s" % save_path)
		return false
	f.store_string(JSON.stringify(to_dict(), " "))
	f.close()
	return true


func to_dict() -> Dictionary:
	return {"version": SAVE_VERSION, "week_started": week_started, "username": username, "mode": mode,
		"timed": timed, "current": current, "strikes": strikes, "results": results, "flags": flags,
		"status": status, "commendations": commendations, "clues": clues}


## Every clue in the campaign, with "earned" (and "night") for the ones found this week.
func clue_list() -> Array:
	var out: Array = []
	for c: Dictionary in campaign.get("clues", []):
		var item := c.duplicate()
		item["earned"] = clues.has(c.id)
		item["found_on"] = int(clues.get(c.id, 0))
		out.append(item)
	return out


## Clues found tonight: a clue comes from a task backed by evidence ("from":
## "ALR-x/cp_y") or from something you learned or caused ("from": "flag:name").
func _earn_clues(number: int, summary: Dictionary) -> Array:
	var found: Array = []
	for c: Dictionary in campaign.get("clues", []):
		if clues.has(c.id):
			continue
		var src := str(c.get("from", ""))
		var got := false
		if src.begins_with("flag:"):
			got = flags.has(src.substr(5))
		else:
			var inc_id := src.get_slice("/", 0)
			var task_id := src.get_slice("/", 1)
			for r: Dictionary in summary.get("incidents", []):
				if r.get("incident_id", "") == inc_id:
					got = (r.get("tasks", []) as Array).any(func(t: Dictionary) -> bool: return t.id == task_id and t.done)
		if got:
			clues[c.id] = number
			found.append(c.id)
	return found


func has_week() -> bool:
	return week_started


## Starts the week with the player's sign-in choices. They stay fixed until a new week.
func begin_week(p_username: String, p_mode: String, p_timed: bool) -> void:
	_reset_progress()
	week_started = true
	username = p_username
	mode = p_mode
	timed = p_timed
	save()


## Wipes the week. The username is kept to pre-fill the next sign-in.
func new_week() -> void:
	var keep := username
	_reset_progress()
	username = keep
	save()


## Clears the week's progress. Commendations are kept: they last beyond a week.
func _reset_progress() -> void:
	week_started = false
	mode = "standard"
	timed = true
	current = 0
	strikes = 0
	results = []
	flags = {}
	clues = {}
	status = "active"


func night(i := -1) -> Dictionary:
	var idx := current if i < 0 else i
	return nights[idx] if idx >= 0 and idx < nights.size() else {}


## The saved result of night i, or {} if it hasn't been played.
func result_for(i: int) -> Dictionary:
	for r: Dictionary in results:
		if int(r.night) == i:
			return r
	return {}


func is_built(i: int) -> bool:
	return str(night(i).get("shift", "")) != ""


## The review for a practice replay: judged like a real night, but nothing changes or saves.
func practice_outcome(night_index: int, summary: Dictionary) -> Dictionary:
	var out := evaluate(summary)
	out.merge({"night": night(night_index), "strike": not out.passed, "strikes": strikes, "fired": false,
		"promoted": false, "flags_set": {}, "next_playable": false, "waiting": false, "new_commendations": [],
		"practice": true})
	return out


## Whether night i (default: the next one) can be played now.
func is_playable(i := -1) -> bool:
	var idx := current if i < 0 else i
	return status == "active" and idx < nights.size() and str(night(idx).get("shift", "")) != ""


## The week is still on, but the next night hasn't been built yet.
func waiting_for_content() -> bool:
	return status == "active" and current < nights.size() and not is_playable()


## Judges a night from CaseSession.night_summary().
static func evaluate(summary: Dictionary) -> Dictionary:
	var score: float = summary.score
	var missed: bool = summary.missed_attack
	var wrong: int = (summary.incidents as Array).filter(func(r: Dictionary) -> bool: return not r.correct).size()
	var left_open: int = (summary.incidents as Array).filter(func(r: Dictionary) -> bool: return r.get("unfinished", false)).size()
	var all_open: bool = left_open > 0 and left_open == (summary.incidents as Array).size()
	var passed := not missed and score >= PASS_SCORE
	var grade := "strike"
	var reason := ""
	if all_open:
		reason = "Nothing was closed: the day shift found every incident still open."
	elif missed:
		reason = "A real attack was closed as harmless or left open."
	elif score < PASS_SCORE:
		reason = "%d%% of the night's points; the bar is %d%%." % [roundi(score * 100.0), roundi(PASS_SCORE * 100.0)]
		if wrong == 0:
			reason += " Every call was right, but too little evidence was pinned to back them up."
	elif score >= GRADE_EXCELLENT:
		grade = "excellent"
	elif score >= GRADE_GOOD:
		grade = "good"
	else:
		grade = "pass"
	return {"passed": passed, "score": score, "grade": grade, "reason": reason, "missed_attack": missed,
		"wrong_calls": wrong, "all_open": all_open}


## Records the night just played: verdict, strike, carried-over flags, commendations, then
## moves on to the next night and saves. Returns the outcome for the review screen.
## ctx: {"timed": bool, "coffees": int} from the night's session.
func record_night(night_index: int, summary: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	assert(night_index == current, "Recording night %d, but night %d is next" % [night_index, current])
	var verdict := evaluate(summary)
	var n := night(night_index)
	var flags_before := flags.duplicate()
	var strike: bool = not verdict.passed
	if strike:
		strikes += 1
	var new_flags := {}
	for r: Dictionary in summary.incidents:
		for f: String in r.get("flags_cleared", []):
			flags.erase(f)
			new_flags.erase(f)
		var set_flags: Dictionary = r.get("flags_set", {})
		for f: String in set_flags:
			flags[f] = set_flags[f]
			new_flags[f] = set_flags[f]
	var learned: Dictionary = summary.get("learned", {})
	for f: String in learned:
		flags[f] = learned[f]
		new_flags[f] = learned[f]
	var closed: Array = []
	for r: Dictionary in summary.incidents:
		closed.append({"id": r.incident_id, "title": r.title, "rule": r.get("rule", r.title),
			"severity": r.get("severity", ""), "created": r.get("created", ""), "chosen": r.chosen,
			"truth": r.truth, "correct": r.correct, "comment": r.get("comment", ""), "points": r.points,
			"max_points": r.max_points, "star_count": r.star_count, "unfinished": r.get("unfinished", false),
			"response_mistakes": r.get("response_mistakes", 0), "sla_breaches": r.get("sla_breaches", 0),
			"hints": r.get("hints", 0)})
	results.append({"night": night_index, "id": n.get("id", ""), "number": n.get("number", night_index + 1),
		"date": n.get("date", ""), "title": n.get("title", ""), "passed": verdict.passed, "strike": strike,
		"grade": verdict.grade, "reason": verdict.reason, "score": verdict.score, "points": summary.points,
		"max_points": summary.max_points, "stars": summary.stars, "max_stars": summary.max_stars,
		"sla_breaches": summary.sla_breaches, "response_mistakes": summary.response_mistakes,
		"unfinished": summary.unfinished, "hints": summary.get("hints", 0), "incidents": closed, "flags_set": new_flags,
		"flags_before": flags_before})
	current = night_index + 1
	if strikes >= STRIKES_TO_FIRE:
		status = "fired"
	elif current >= nights.size():
		status = "promoted" if verdict.passed else "finished"  # The last night has to go well.
	var new_clues := _earn_clues(int(n.get("number", night_index + 1)), summary)
	var context := ctx.duplicate()
	context["promoted"] = status == "promoted"
	var new_commendations: Array = []
	for id: String in Commendations.earned(summary, context):
		if not commendations.has(id):
			commendations[id] = int(n.get("number", night_index + 1))
			new_commendations.append(id)
	save()
	var out := verdict.duplicate()
	out.merge({"night": n, "strike": strike, "strikes": strikes, "fired": status == "fired",
		"promoted": status == "promoted", "finished": status == "finished", "flags_set": new_flags, "next_playable": is_playable(),
		"waiting": waiting_for_content(), "new_commendations": new_commendations, "new_clues": new_clues,
		"case": summary.get("case", {})})
	return out


## The incidents you closed on the previous night, as closed items for tonight's queue.
func previous_closures(night_index: int) -> Array:
	var out: Array = []
	for res: Dictionary in results:
		if int(res.night) != night_index - 1:
			continue
		for r: Dictionary in res.incidents:
			out.append({"id": r.id, "title": r.rule, "severity": r.severity, "status": "Closed",
				"owner": username, "created": r.created,
				"classification": "Unfinished" if r.unfinished else r.chosen,
				"note": "Handed over to the day shift unfinished." if r.unfinished
					else (r.comment if str(r.comment) != "" else "Closed without a comment.")})
	return out


## Morgan's opening line in the end-of-shift review.
static func review_line(outcome: Dictionary, name: String) -> String:
	if outcome.get("practice", false):
		if outcome.passed:
			return "Practice run, %s: that would have been a pass. Nothing goes on your record either way." % name
		return "Practice run, %s: that would have been a strike. %s Better here than for real." % [name, str(outcome.reason)]
	if outcome.fired:
		return "I'm sorry, %s. That's strike %d. I went to bat for you, but HR has made the call: that was your last shift with us." % [name, int(outcome.strikes)]
	if outcome.get("finished", false):
		return "You made it through all five nights, %s, but last night the attacker got what they came for. I can't put you forward for Tier 2 this time. Run the week again and show me." % name
	if outcome.promoted:
		var case: Dictionary = outcome.get("case", {})
		if int(case.get("of", 0)) > 0 and int(case.get("right", 0)) == int(case.of):
			return "Five nights, and you didn't just survive them: you worked out who was behind it all. I put you forward for Tier 2 and it's approved. Congratulations, %s." % name
		return "Five nights, and you're still standing. I put you forward for Tier 2 and it's approved. Congratulations, %s." % name
	if not outcome.passed:
		var left := STRIKES_TO_FIRE - int(outcome.strikes)
		var warn := "One more and it's out of my hands." if left == 1 else "%d more and it's out of my hands." % left
		if outcome.get("all_open", false):
			return "We need to talk, %s. You didn't close a single incident: the day shift found everything still open%s. That's a strike. %s" % [
				name, ", a real attack included" if outcome.missed_attack else "", warn]
		if outcome.missed_attack:
			return "We need to talk, %s. A real attack got closed as harmless tonight. On nights, that's the one thing we can't have. That's a strike. %s" % [name, warn]
		if int(outcome.get("wrong_calls", 1)) == 0:
			return "Every call was right tonight, %s, but there's almost no evidence behind them. In the morning your notes have to stand up on their own. That's a strike. %s" % [name, warn]
		return "We need to talk, %s. Too many wrong calls and loose ends tonight. That's a strike. %s" % [name, warn]
	match outcome.grade:
		"excellent":
			return "Excellent night, %s. That's exactly what I want to see on nights." % name
		"good":
			return "Good night's work, %s. A few things to tighten, but I'm happy." % name
	return "You got through it, %s, just. Read the debriefs: there are points on the table." % name
