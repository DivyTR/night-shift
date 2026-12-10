class_name CaseSession
extends RefCounted
## One shift: the shared dataset (tables, mail), the shift clock, and several incidents
## that arrive over time. For each incident it keeps assignment, pinned evidence, the
## player's playbook ticks and the final report. Holds no UI code, so it can be tested
## headless. Most per-incident methods default to the active incident (index -1).

const Nql := preload("res://scripts/query/nql.gd")

const CLASSIFICATIONS := ["TruePositive", "BenignPositive", "FalsePositive"]
const CLASSIFICATION_LABELS := {
	"TruePositive": "True Positive",
	"BenignPositive": "Benign Positive",
	"FalsePositive": "False Positive",
}
## Response actions offered when closing an incident, in display order.
const RESPONSE_ACTIONS := [
	{"id": "reset_password", "label": "Reset the user's password"},
	{"id": "revoke_sessions", "label": "Revoke the user's sessions and tokens"},
	{"id": "remove_rule", "label": "Remove the suspicious mailbox rule"},
	{"id": "block_sender", "label": "Block the sender's domain and link"},
	{"id": "notify_users", "label": "Warn the affected users"},
	{"id": "disable_account", "label": "Disable the user's account"},
	{"id": "isolate_host", "label": "Isolate the user's device"},
	{"id": "escalate", "label": "Escalate to the shift lead"},
]
const POINTS_VERDICT := 50
const POINTS_PER_TASK := 10
const PENALTY_PER_NOISE_PIN := 10
const PENALTY_PER_SLA_BREACH := 10
const PENALTY_PER_RESPONSE_MISTAKE := 10
## Difficulty modes. Guided shows case-specific tasks that tick off live; Standard shows a
## generic playbook and reveals results only in the debrief; Expert shows no playbook.
const MODES := ["guided", "standard", "expert"]
const MODE_LABELS := {"guided": "Guided", "standard": "Standard", "expert": "Expert"}
## Game seconds per real second while the shift clock runs.
const TIME_SCALE := 4.0
## Focus: drains as shift time passes; coffee restores it but costs shift time.
const FOCUS_DRAIN_PER_GAME_MINUTE := 0.9
const FOCUS_TIRED := 25.0  ## Below this, time passes faster (you're slower).
const TIRED_TIME_FACTOR := 1.5
const COFFEE_FOCUS := 45.0
const COFFEE_MINUTES := 3.0
const COFFEE_MAX_FOCUS := 85.0  ## Above this you're too buzzed for another cup.
## Results shown to the player are capped.
const DISPLAY_ROW_LIMIT := 200

signal pins_changed
signal assigned(incident_id: String)
signal incident_arrived(incident_id: String)
signal active_changed
signal focus_changed

var data: Dictionary = {}
var tables: Dictionary = {}
var incidents: Array = []
var query_history: Array[String] = []
var mode := "standard"
var timed := true  ## false = relaxed: the clock is paused and SLAs are not tracked.
var clock := 0.0  ## Game time, in seconds since midnight UTC on the shift day.
var active := 0  ## Index of the incident being worked on; new pins go to it.
var analyst := "analyst"  ## The player's username, chosen at sign-in.
var focus := 100.0  ## 0-100; see FOCUS_* constants.
var coffees := 0

var _row_index: Dictionary = {}  # id -> {"table": String, "row": Dictionary}
var _state: Array = []  # per incident: {assigned_at, closed_at, pins, playbook_checks, report, arrived}


## Returns "" on success, otherwise a readable error.
func load_from_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "Shift file not found: %s" % path
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return "Shift file is not valid JSON: %s" % path
	return load_from_dict(parsed)


func load_from_dict(shift: Dictionary) -> String:
	for key: String in ["id", "tables", "incidents", "shift_clock"]:
		if not shift.has(key):
			return "Shift file is missing '%s'" % key
	for inc: Dictionary in shift.incidents:
		for key: String in ["id", "arrives_at", "alert", "truth", "checkpoints", "feedback", "responses"]:
			if not inc.has(key):
				return "Incident %s is missing '%s'" % [inc.get("id", "?"), key]
	data = shift
	incidents = shift.incidents
	tables = {}
	_row_index = {}
	for name: String in shift.tables:
		var t: Dictionary = shift.tables[name]
		var rows: Array = []
		for row: Dictionary in t.rows:
			# JSON numbers arrive as floats; turn whole numbers back into ints so 50126 shows as 50126.
			var clean := {}
			for k: String in row:
				var v: Variant = row[k]
				if typeof(v) == TYPE_FLOAT and v == floorf(v):
					v = int(v)
				clean[k] = v
			rows.append(clean)
			if clean.has("_id"):
				_row_index[clean._id] = {"table": name, "row": clean}
		tables[name] = {"columns": t.columns, "rows": rows, "description": t.get("description", ""),
			"summary_columns": t.get("summary_columns", (t.columns as Array).slice(0, 4))}
	for m: Dictionary in shift.get("mail", []):
		_row_index[m.id] = {"table": "Mail", "row": m}
	query_history.clear()
	clock = float(seconds_of_day(shift.shift_clock))
	_state = []
	for inc: Dictionary in incidents:
		_state.append({"assigned_at": -1.0, "closed_at": -1.0, "pins": [], "playbook_checks": {},
			"report": {}, "arrived": float(seconds_of_day(inc.arrives_at)) <= clock})
	active = 0
	return ""


## Sets difficulty, clock mode and the player's username at the start of the shift.
func start(p_mode: String, p_timed: bool, p_name := "") -> void:
	assert(p_mode in MODES, "Unknown mode: %s" % p_mode)
	mode = p_mode
	timed = p_timed
	var clean := clean_username(p_name)
	analyst = clean if clean != "" else str(data.get("analyst", "analyst"))


## Username rules: letters, digits, dot, dash, underscore; 2-20 characters; lower case.
## Returns "" if nothing usable is left.
static func clean_username(raw: String) -> String:
	var out := ""
	for c in raw.strip_edges().to_lower().replace(" ", "."):
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c in [".", "-", "_"]:
			out += c
	out = out.left(20)
	return out if out.length() >= 2 else ""


## Initials for an avatar: "jane.doe" -> "JD", "sam" -> "SA".
static func initials_of(name: String) -> String:
	var parts := name.replace("-", ".").replace("_", ".").split(".", false)
	if parts.size() >= 2:
		return (parts[0].left(1) + parts[1].left(1)).to_upper()
	return name.left(2).to_upper()


func analyst_email() -> String:
	return "%s@haldenrowe.example" % analyst


## Advances the shift clock by a real-time delta (no-op when relaxed).
## When tired, game time passes faster: you get less done per real second.
func advance(real_seconds: float) -> void:
	if timed and not all_closed():
		var game_seconds := real_seconds * TIME_SCALE * (TIRED_TIME_FACTOR if is_tired() else 1.0)
		_pass_time(game_seconds)


func _pass_time(game_seconds: float) -> void:
	clock += game_seconds
	var before := focus
	focus = maxf(0.0, focus - game_seconds / 60.0 * FOCUS_DRAIN_PER_GAME_MINUTE)
	if int(before) != int(focus):
		focus_changed.emit()
	_check_arrivals()


func is_tired() -> bool:
	return timed and focus < FOCUS_TIRED


## Drinks a coffee if you're not already buzzing. Costs COFFEE_MINUTES of shift time
## (only when the clock is running). Returns "" on success or a reason it didn't happen.
func drink_coffee() -> String:
	if focus > COFFEE_MAX_FOCUS:
		return "You're buzzing already. Maybe later."
	if timed and not all_closed():
		_pass_time(COFFEE_MINUTES * 60.0)
	focus = minf(100.0, focus + COFFEE_FOCUS)
	coffees += 1
	focus_changed.emit()
	return ""


func _check_arrivals() -> void:
	for i in incidents.size():
		if not _state[i].arrived and float(seconds_of_day(incidents[i].arrives_at)) <= clock:
			_state[i].arrived = true
			incident_arrived.emit(incidents[i].id)


# --- Incidents -----------------------------------------------------------------------

func _idx(i: int) -> int:
	return active if i < 0 else i


func incident(i := -1) -> Dictionary:
	return incidents[_idx(i)]


func index_of(incident_id: String) -> int:
	for i in incidents.size():
		if incidents[i].id == incident_id:
			return i
	return -1


func is_arrived(i := -1) -> bool:
	return _state[_idx(i)].arrived


func is_closed(i := -1) -> bool:
	return _state[_idx(i)].closed_at >= 0.0


func arrived_indices() -> Array:
	var out: Array = []
	for i in incidents.size():
		if _state[i].arrived:
			out.append(i)
	return out


func open_count() -> int:
	return arrived_indices().filter(func(i: int) -> bool: return not is_closed(i)).size()


func all_closed() -> bool:
	for i in incidents.size():
		if not is_closed(i):
			return false
	return true


func set_active(i: int) -> void:
	if i != active:
		active = i
		active_changed.emit()


func report(i := -1) -> Dictionary:
	return _state[_idx(i)].report


# --- Queries -------------------------------------------------------------------------

## Runs a query and returns the result. Adds "truncated": true when more rows matched
## than are displayed.
func run_query(query: String) -> Dictionary:
	var result: Dictionary = Nql.run(query, tables)
	query_history.append(query)
	if result.ok:
		result["truncated"] = result.rows.size() > DISPLAY_ROW_LIMIT
		if result.truncated:
			result.rows = result.rows.slice(0, DISPLAY_ROW_LIMIT)
			result.row_ids = result.row_ids.slice(0, DISPLAY_ROW_LIMIT)
	return result


# --- Evidence ----------------------------------------------------------------------

## Pins a row or email to the active incident. False if unknown, already pinned or closed.
func pin(row_id: String) -> bool:
	var st: Dictionary = _state[active]
	if not _row_index.has(row_id) or st.pins.has(row_id) or is_closed():
		return false
	st.pins.append(row_id)
	pins_changed.emit()
	return true


func unpin(row_id: String) -> void:
	var st: Dictionary = _state[active]
	if st.pins.has(row_id):
		st.pins.erase(row_id)
		pins_changed.emit()


func is_pinned(row_id: String) -> bool:
	return _state[active].pins.has(row_id)


## Pinned evidence in pin order: [{"id", "table", "row"}].
func pinned_evidence(i := -1) -> Array:
	var out: Array = []
	for id: String in _state[_idx(i)].pins:
		var entry: Dictionary = _row_index[id]
		out.append({"id": id, "table": entry.table, "row": entry.row})
	return out


## Short text fields describing a pinned item, for evidence lists.
func evidence_summary(entry: Dictionary) -> Array:
	if entry.table == "Mail":
		var t: String = str(entry.row.get("time", "")).replace("T", " ").replace("Z", "")
		return [t, entry.row.get("from", ""), entry.row.get("subject", "")]
	var out: Array = []
	for col: String in tables[entry.table].summary_columns:
		out.append(str(entry.row.get(col, "")))
	return out


## Each investigation task plus "done": bool (some pinned item supports it).
func task_status(i := -1) -> Array:
	var pins: Array = _state[_idx(i)].pins
	var out: Array = []
	for cp: Dictionary in incident(i).checkpoints:
		var item := cp.duplicate()
		item["done"] = false
		for id: String in cp.row_ids:
			if pins.has(id):
				item.done = true
				break
		out.append(item)
	return out


## Decoys the player pinned: [{"label", "why", "row_ids": pinned ids}].
func noise_pins(i := -1) -> Array:
	var pins: Array = _state[_idx(i)].pins
	var out: Array = []
	for decoy: Dictionary in incident(i).get("decoys", []):
		var hit: Array = decoy.row_ids.filter(func(id: String) -> bool: return pins.has(id))
		if not hit.is_empty():
			out.append({"label": decoy.label, "why": decoy.why, "row_ids": hit})
	return out


# --- Assignment, playbook, SLA ------------------------------------------------------

func assign(i := -1) -> void:
	var st: Dictionary = _state[_idx(i)]
	if st.assigned_at < 0.0:
		st.assigned_at = clock
		assigned.emit(incident(i).id)


func is_assigned(i := -1) -> bool:
	return _state[_idx(i)].assigned_at >= 0.0


func assigned_at(i := -1) -> float:
	return _state[_idx(i)].assigned_at


func playbook_checks(i := -1) -> Dictionary:
	return _state[_idx(i)].playbook_checks


func toggle_playbook_step(step_id: String, i := -1) -> void:
	var checks: Dictionary = _state[_idx(i)].playbook_checks
	if checks.has(step_id):
		checks.erase(step_id)
	else:
		checks[step_id] = true


## SLA state at the current clock. Times are game seconds since midnight.
## "remaining" is negative once a deadline has passed without the action.
func sla(i := -1) -> Dictionary:
	var inc := incident(i)
	var st: Dictionary = _state[_idx(i)]
	var policy: Dictionary = inc.get("sla", {"acknowledge_minutes": 30, "resolve_minutes": 120})
	var created := float(seconds_of_day(inc.alert.time))
	var ack_due := created + float(policy.acknowledge_minutes) * 60.0
	var resolve_due := created + float(policy.resolve_minutes) * 60.0
	var ack_time: float = st.assigned_at if st.assigned_at >= 0.0 else clock
	var resolve_time: float = st.closed_at if st.closed_at >= 0.0 else clock
	return {
		"tracked": timed,
		"created": created,
		"ack_due": ack_due,
		"resolve_due": resolve_due,
		"acknowledged": st.assigned_at >= 0.0,
		"resolved": st.closed_at >= 0.0,
		"ack_remaining": ack_due - ack_time,
		"resolve_remaining": resolve_due - resolve_time,
		"ack_breached": timed and ack_time > ack_due,
		"resolve_breached": timed and resolve_time > resolve_due,
		"policy": policy,
	}


# --- Closing -----------------------------------------------------------------------

## Closes an incident and returns its debrief.
## actions: chosen response action ids (empty = no action).
## Stars: right call (correct classification AND no response mistakes), thorough (every
## task evidenced), clean (no noise pinned, and at least half the tasks evidenced).
func close_case(classification: String, comment := "", actions: Array = [], i := -1) -> Dictionary:
	assert(classification in CLASSIFICATIONS, "Unknown classification: %s" % classification)
	var idx := _idx(i)
	var inc := incident(idx)
	var st: Dictionary = _state[idx]
	if st.assigned_at < 0.0:
		st.assigned_at = clock  # Closing an unassigned incident assigns it to you first.
	st.closed_at = clock
	var sla_state := sla(idx)
	var breaches := (1 if sla_state.ack_breached else 0) + (1 if sla_state.resolve_breached else 0)
	var correct: bool = classification == inc.truth.classification
	var tasks := task_status(idx)
	var done := tasks.filter(func(t: Dictionary) -> bool: return t.done).size()
	var noise := noise_pins(idx)
	var noise_count := 0
	for n: Dictionary in noise:
		noise_count += n.row_ids.size()
	var resp := _assess_responses(inc.responses, actions)

	var points: int = (POINTS_VERDICT if correct else 0) + done * POINTS_PER_TASK \
			- noise_count * PENALTY_PER_NOISE_PIN - breaches * PENALTY_PER_SLA_BREACH \
			- resp.mistakes * PENALTY_PER_RESPONSE_MISTAKE
	points = maxi(points, 0)
	var stars := {
		"verdict": correct and resp.mistakes == 0,
		"thorough": done == tasks.size(),
		# Clean = careful, not minimal: no noise, and evidence for at least half the tasks.
		"clean": noise_count == 0 and done * 2 >= tasks.size() and done > 0,
	}
	var star_count := 0
	for k: String in stars:
		if stars[k]:
			star_count += 1
	st.report = {
		"incident_id": inc.id,
		"title": inc.get("title", inc.alert.rule),
		"chosen": classification,
		"truth": inc.truth.classification,
		"correct": correct,
		"comment": comment,
		"feedback": inc.feedback.get(classification, ""),
		"summary": inc.truth.summary,
		"timeline": inc.truth.get("timeline", []),
		"techniques": inc.truth.get("techniques", []),
		"tasks": tasks,
		"tasks_done": done,
		"noise": noise,
		"noise_count": noise_count,
		"pins": st.pins.size(),
		"responses": resp.items,
		"response_mistakes": resp.mistakes,
		"no_action": actions.is_empty(),
		"none_needed": inc.responses.get("none_needed", false),
		"points": points,
		"max_points": POINTS_VERDICT + tasks.size() * POINTS_PER_TASK,
		"stars": stars,
		"star_count": star_count,
		"queries_run": query_history.size(),
		"sla": sla_state,
		"sla_breaches": breaches,
		"mode": mode,
	}
	# If nothing else is open, skip ahead to the next incident instead of waiting for it.
	if open_count() == 0 and not all_closed():
		var next := INF
		for j in incidents.size():
			if not _state[j].arrived:
				next = minf(next, float(seconds_of_day(incidents[j].arrives_at)))
		if next < INF:
			clock = maxf(clock, next)
			_check_arrivals()
	return st.report


## Compares chosen actions with the incident's expectations.
## Mistakes = required actions missed + harmful actions taken.
func _assess_responses(expected: Dictionary, chosen: Array) -> Dictionary:
	var required: Array = expected.get("required", [])
	var recommended: Array = expected.get("recommended", [])
	var harmful: Dictionary = expected.get("harmful", {})
	var why: Dictionary = expected.get("why", {})
	var items: Array = []
	var mistakes := 0
	for a: Dictionary in RESPONSE_ACTIONS:
		var id: String = a.id
		var picked := chosen.has(id)
		var kind := "neutral"
		var reason := ""
		var ok := true
		if required.has(id):
			kind = "required"
			reason = why.get(id, "")
			ok = picked
		elif harmful.has(id):
			kind = "harmful"
			reason = harmful[id]
			ok = not picked
		elif recommended.has(id):
			kind = "recommended"
			reason = why.get(id, "")
		if not ok:
			mistakes += 1
		if picked or kind in ["required", "recommended"]:
			items.append({"id": id, "label": a.label, "picked": picked, "kind": kind, "ok": ok, "why": reason})
	return {"items": items, "mistakes": mistakes}


## One line per incident for the end-of-shift report.
func shift_summary() -> Dictionary:
	var rows: Array = []
	var stars := 0
	var points := 0
	var max_points := 0
	for i in incidents.size():
		var r: Dictionary = _state[i].report
		if r.is_empty():
			continue
		rows.append(r)
		stars += r.star_count
		points += r.points
		max_points += r.max_points
	return {"incidents": rows, "stars": stars, "max_stars": incidents.size() * 3,
		"points": points, "max_points": max_points}


static func seconds_of_day(iso: String) -> int:
	var t := iso.find("T")
	if t == -1:
		return 0
	var hms := iso.substr(t + 1, 8).split(":")
	if hms.size() < 3:
		return 0
	return hms[0].to_int() * 3600 + hms[1].to_int() * 60 + hms[2].to_int()


static func format_clock(seconds: float) -> String:
	var t := int(seconds) % 86400
	return "%02d:%02d:%02d" % [t / 3600, (t / 60) % 60, t % 60]


## "12:05" style countdown for a number of seconds (negative shows as "-12:05").
static func format_duration(seconds: float) -> String:
	var neg := seconds < 0.0
	var s := int(absf(seconds))
	var text := "%d:%02d" % [s / 60, s % 60] if s < 3600 else "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return ("-" if neg else "") + text
