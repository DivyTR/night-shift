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
## Results shown to the player are capped.
const DISPLAY_ROW_LIMIT := 200

signal pins_changed

var data: Dictionary = {}
var tables: Dictionary = {}
var query_history: Array[String] = []
var closed := false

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
	query_history.clear()
	_pinned.clear()
	closed = false
	return ""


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
## evidence), clean (at least one pin and no known noise pinned).
func close_case(classification: String, comment: String = "") -> Dictionary:
	assert(classification in CLASSIFICATIONS, "Unknown classification: %s" % classification)
	closed = true
	var truth: String = data.truth.classification
	var correct := classification == truth
	var tasks := task_status()
	var done := tasks.filter(func(t: Dictionary) -> bool: return t.done).size()
	var noise := noise_pins()
	var noise_count := 0
	for n: Dictionary in noise:
		noise_count += n.row_ids.size()

	var points := (POINTS_VERDICT if correct else 0) + done * POINTS_PER_TASK - noise_count * PENALTY_PER_NOISE_PIN
	points = maxi(points, 0)
	var stars := {
		"verdict": correct,
		"thorough": done == tasks.size(),
		"clean": not _pinned.is_empty() and noise_count == 0,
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
	}
