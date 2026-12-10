class_name CaseSession
extends RefCounted
## One playthrough of one case: loads the case file, runs the player's queries,
## remembers which evidence rows the player has seen, and scores the final decision.
## Holds no UI code, so it can be tested headless.

const Nql := preload("res://scripts/query/nql.gd")

const CLASSIFICATIONS := ["TruePositive", "BenignPositive", "FalsePositive"]
const CLASSIFICATION_LABELS := {
	"TruePositive": "True Positive",
	"BenignPositive": "Benign Positive",
	"FalsePositive": "False Positive",
}
const SCORE_CORRECT_CLASSIFICATION := 60
const SCORE_PER_EVIDENCE := 10
## Results shown to the player are capped; evidence only counts if it was actually displayed.
const DISPLAY_ROW_LIMIT := 200

var data: Dictionary = {}
var tables: Dictionary = {}
var seen_row_ids: Dictionary = {}  # row id -> true
var query_history: Array[String] = []
var closed := false


## Returns "" on success, otherwise a readable error.
func load_from_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "Case file not found: %s" % path
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return "Case file is not valid JSON: %s" % path
	return load_from_dict(parsed)


func load_from_dict(case_data: Dictionary) -> String:
	for key: String in ["id", "title", "alert", "tables", "truth", "evidence", "feedback"]:
		if not case_data.has(key):
			return "Case file is missing '%s'" % key
	data = case_data
	tables = {}
	for name: String in data.tables:
		var t: Dictionary = data.tables[name]
		# JSON numbers arrive as floats; turn whole numbers back into ints so 50126 shows as 50126.
		var rows: Array = []
		for row: Dictionary in t.rows:
			var clean := {}
			for k: String in row:
				var v: Variant = row[k]
				if typeof(v) == TYPE_FLOAT and v == floorf(v):
					v = int(v)
				clean[k] = v
			rows.append(clean)
		tables[name] = {"columns": t.columns, "rows": rows, "description": t.get("description", "")}
	seen_row_ids.clear()
	query_history.clear()
	closed = false
	return ""


## Runs a query, records the evidence rows the player was shown, and returns the result.
## Adds "truncated": true when more rows matched than are displayed.
func run_query(query: String) -> Dictionary:
	var result: Dictionary = Nql.run(query, tables)
	query_history.append(query)
	if result.ok:
		result["truncated"] = result.rows.size() > DISPLAY_ROW_LIMIT
		if result.truncated:
			result.rows = result.rows.slice(0, DISPLAY_ROW_LIMIT)
			result.row_ids = result.row_ids.slice(0, DISPLAY_ROW_LIMIT)
		for id: String in result.row_ids:
			seen_row_ids[id] = true
	return result


## Each item: the case's evidence entry plus "found": bool.
func evidence_status() -> Array:
	var out: Array = []
	for ev: Dictionary in data.evidence:
		var item := ev.duplicate()
		item["found"] = false
		for id: String in ev.row_ids:
			if seen_row_ids.has(id):
				item.found = true
				break
		out.append(item)
	return out


## Closes the case and returns the debrief.
func close_case(classification: String) -> Dictionary:
	assert(classification in CLASSIFICATIONS, "Unknown classification: %s" % classification)
	closed = true
	var truth: String = data.truth.classification
	var correct := classification == truth
	var evidence := evidence_status()
	var found := 0
	for ev: Dictionary in evidence:
		if ev.found:
			found += 1
	var score := (SCORE_CORRECT_CLASSIFICATION if correct else 0) + found * SCORE_PER_EVIDENCE
	var max_score := SCORE_CORRECT_CLASSIFICATION + evidence.size() * SCORE_PER_EVIDENCE
	return {
		"chosen": classification,
		"truth": truth,
		"correct": correct,
		"feedback": data.feedback.get(classification, ""),
		"summary": data.truth.summary,
		"timeline": data.truth.get("timeline", []),
		"evidence": evidence,
		"evidence_found": found,
		"score": score,
		"max_score": max_score,
		"queries_run": query_history.size(),
	}
