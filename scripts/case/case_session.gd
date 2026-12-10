class_name CaseSession
extends RefCounted
## One playthrough of one case: loads the case file, runs the player's queries, keeps the
## evidence the player pins, tracks the investigation tasks, and scores the final decision.
## Holds no UI code, so it can be tested headless.

const Nql := preload("res://scripts/query/nql.gd")

const CLASSIFICATIONS := ["TruePositive", "BenignPositive", "FalsePositive"]
const CLASSIFICATION_LABELS := {
	"TruePositive": "True Positive",
	"BenignPositive": "Benign Positive",
	"FalsePositive": "False Positive",
}
const POINTS_VERDICT := 50
const POINTS_PER_TASK := 10
const PENALTY_PER_NOISE_PIN := 10
const PENALTY_PER_SLA_BREACH := 10
## Difficulty modes. Guided shows case-specific tasks that tick off live; Standard shows a
## generic playbook and reveals results only in the debrief; Expert shows no playbook.
const MODES := ["guided", "standard", "expert"]
const MODE_LABELS := {"guided": "Guided", "standard": "Standard", "expert": "Expert"}
## Game seconds per real second while the shift clock runs.
const TIME_SCALE := 4.0
## Results shown to the player are capped.
const DISPLAY_ROW_LIMIT := 200

signal pins_changed
signal assigned

var data: Dictionary = {}
var tables: Dictionary = {}
var query_history: Array[String] = []
var closed := false
var mode := "standard"
var timed := true  ## false = relaxed: the clock is paused and SLAs are not tracked.
var clock := 0.0  ## Game time, in seconds since midnight UTC on the shift day.
var assigned_at := -1.0
var closed_at := -1.0
var playbook_checks: Dictionary = {}  ## step id -> true; the player's own notes, not scored.

var _row_index: Dictionary = {}  # row id -> {"table": String, "row": Dictionary}
var _pinned: Array[String] = []  # row ids, in the order they were pinned


## Returns "" on success, otherwise a readable error.
func load_from_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "Case file not found: %s" % path
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return "Case file is not valid JSON: %s" % path
	return load_from_dict(parsed)


func load_from_dict(case_data: Dictionary) -> String:
	for key: String in ["id", "title", "alert", "tables", "truth", "checkpoints", "feedback"]:
		if not case_data.has(key):
			return "Case file is missing '%s'" % key
	data = case_data
	tables = {}
	_row_index = {}
	for name: String in data.tables:
		var t: Dictionary = data.tables[name]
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
	# Mail messages can be pinned as evidence too.
	for m: Dictionary in data.get("mail", []):
		_row_index[m.id] = {"table": "Mail", "row": m}
	query_history.clear()
	_pinned.clear()
	playbook_checks.clear()
	closed = false
	assigned_at = -1.0
	closed_at = -1.0
	clock = float(seconds_of_day(data.get("shift_clock", "")))
	return ""


## Sets difficulty and clock mode at the start of the shift.
func start(p_mode: String, p_timed: bool) -> void:
	assert(p_mode in MODES, "Unknown mode: %s" % p_mode)
	mode = p_mode
	timed = p_timed


## Advances the shift clock by a real-time delta (no-op when relaxed or closed).
func advance(real_seconds: float) -> void:
	if timed and not closed:
		clock += real_seconds * TIME_SCALE


func assign() -> void:
	if assigned_at < 0.0:
		assigned_at = clock
		assigned.emit()


func is_assigned() -> bool:
	return assigned_at >= 0.0


func toggle_playbook_step(step_id: String) -> void:
	if playbook_checks.has(step_id):
		playbook_checks.erase(step_id)
	else:
		playbook_checks[step_id] = true


## SLA state at the current clock. Times are game seconds since midnight.
## "remaining" is negative once a deadline has passed without the action.
func sla() -> Dictionary:
	var policy: Dictionary = data.get("sla", {"acknowledge_minutes": 30, "resolve_minutes": 120})
	var created := float(seconds_of_day(data.alert.time))
	var ack_due := created + float(policy.acknowledge_minutes) * 60.0
	var resolve_due := created + float(policy.resolve_minutes) * 60.0
	var ack_time := assigned_at if assigned_at >= 0.0 else clock
	var resolve_time := closed_at if closed_at >= 0.0 else clock
	return {
		"tracked": timed,
		"created": created,
		"ack_due": ack_due,
		"resolve_due": resolve_due,
		"acknowledged": assigned_at >= 0.0,
		"resolved": closed_at >= 0.0,
		"ack_remaining": ack_due - ack_time,
		"resolve_remaining": resolve_due - resolve_time,
		"ack_breached": timed and ack_time > ack_due,
		"resolve_breached": timed and resolve_time > resolve_due,
		"policy": policy,
	}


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

## Pins a source row as evidence. Returns false if the id is unknown or already pinned.
func pin(row_id: String) -> bool:
	if not _row_index.has(row_id) or _pinned.has(row_id):
		return false
	_pinned.append(row_id)
	pins_changed.emit()
	return true


func unpin(row_id: String) -> void:
	if _pinned.has(row_id):
		_pinned.erase(row_id)
		pins_changed.emit()


func is_pinned(row_id: String) -> bool:
	return _pinned.has(row_id)


## Pinned evidence in pin order: [{"id", "table", "row"}].
func pinned_evidence() -> Array:
	var out: Array = []
	for id: String in _pinned:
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


## Each investigation task plus "done": bool (some pinned row supports it).
func task_status() -> Array:
	var out: Array = []
	for cp: Dictionary in data.checkpoints:
		var item := cp.duplicate()
		item["done"] = false
		for id: String in cp.row_ids:
			if _pinned.has(id):
				item.done = true
				break
		out.append(item)
	return out


## Decoys the player pinned: [{"label", "why", "row_ids": pinned ids}].
func noise_pins() -> Array:
	var out: Array = []
	for decoy: Dictionary in data.get("decoys", []):
		var hit: Array = []
		for id: String in decoy.row_ids:
			if _pinned.has(id):
				hit.append(id)
		if not hit.is_empty():
			out.append({"label": decoy.label, "why": decoy.why, "row_ids": hit})
	return out


# --- Closing -----------------------------------------------------------------------

## Closes the case and returns the debrief.
## Stars: right call (correct classification), thorough (every task backed by pinned
## evidence), clean (no known noise pinned, and at least half the tasks backed by evidence).
func close_case(classification: String, comment: String = "") -> Dictionary:
	assert(classification in CLASSIFICATIONS, "Unknown classification: %s" % classification)
	if assigned_at < 0.0:
		assigned_at = clock  # Closing an unassigned incident assigns it to you first.
	closed_at = clock
	closed = true
	var sla_state := sla()
	var breaches := (1 if sla_state.ack_breached else 0) + (1 if sla_state.resolve_breached else 0)
	var truth: String = data.truth.classification
	var correct := classification == truth
	var tasks := task_status()
	var done := tasks.filter(func(t: Dictionary) -> bool: return t.done).size()
	var noise := noise_pins()
	var noise_count := 0
	for n: Dictionary in noise:
		noise_count += n.row_ids.size()

	var points := (POINTS_VERDICT if correct else 0) + done * POINTS_PER_TASK \
			- noise_count * PENALTY_PER_NOISE_PIN - breaches * PENALTY_PER_SLA_BREACH
	points = maxi(points, 0)
	var stars := {
		"verdict": correct,
		"thorough": done == tasks.size(),
		# Clean = careful, not minimal: no noise, and evidence for at least half the tasks
		# (otherwise pinning one item and guessing would earn it).
		"clean": noise_count == 0 and done * 2 >= tasks.size() and done > 0,
	}
	var star_count := 0
	for k: String in stars:
		if stars[k]:
			star_count += 1
	return {
		"chosen": classification,
		"truth": truth,
		"correct": correct,
		"comment": comment,
		"feedback": data.feedback.get(classification, ""),
		"summary": data.truth.summary,
		"timeline": data.truth.get("timeline", []),
		"tasks": tasks,
		"tasks_done": done,
		"noise": noise,
		"noise_count": noise_count,
		"pins": _pinned.size(),
		"points": points,
		"max_points": POINTS_VERDICT + tasks.size() * POINTS_PER_TASK,
		"stars": stars,
		"star_count": star_count,
		"queries_run": query_history.size(),
		"sla": sla_state,
		"sla_breaches": breaches,
		"mode": mode,
	}
