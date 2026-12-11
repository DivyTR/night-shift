extends RefCounted
## Chat with the shift lead (Morgan Reyes, on call from home). Reacts to shift events:
## the start of the shift, a new High incident, and how each incident was closed. What
## Morgan says comes from the shift data ("lead_intro", each incident's "lead_reactions"),
## so it can depend on earlier nights. Pure logic (no UI); the Chat app displays it.

const CaseSession := preload("res://scripts/case/case_session.gd")

signal changed
signal new_message(text: String)

const LEAD := "Morgan Reyes"

var session: CaseSession
var messages: Array = []  # {"from": "lead"|"me", "text": String, "time": float}
var replies: Array = []  # current quick replies: {"label": String, "answer": String}
var unread := 0


func setup(s: CaseSession) -> void:
	session = s
	session.incident_arrived.connect(_on_arrived)


func on_shift_start() -> void:
	var intro: Dictionary = session.data.get("lead_intro", {})
	var lines: Array = (intro.get("lines", []) as Array).filter(session.included)
	if lines.is_empty():
		lines = [{"text": "Hey {name}, Morgan here, on call from home tonight. Shout if anything High comes in."}]
	for i in lines.size():
		var quick: Array = intro.get("replies", []) if i == lines.size() - 1 else []
		_lead(_fill(lines[i].text), quick)


func _fill(text: Variant) -> String:
	return str(text).replace("{name}", session.analyst)


## The player picks quick reply n (0-based).
func reply(n: int) -> void:
	if n < 0 or n >= replies.size():
		return
	var r: Dictionary = replies[n]
	replies = []
	messages.append({"from": "me", "text": r.label, "time": session.clock})
	changed.emit()
	if str(r.get("answer", "")) != "":
		_lead(_fill(r.answer), [])


func mark_read() -> void:
	if unread > 0:
		unread = 0
		changed.emit()


func _on_arrived(incident_id: String) -> void:
	var inc := session.incident(session.index_of(incident_id))
	if inc.alert.severity != "High":
		return
	var who := str(inc.alert.user).get_slice("@", 0)
	_lead("Just got paged: a High on %s. You on it?" % who, [
		{"label": "On it.", "answer": "Thanks. Put what you find and what you did in the closing note."},
		{"label": "Can you take it?", "answer": "I'm at home, you're the eyes tonight. Follow the playbook, and if it's real, contain first."},
	])


## Reacts to a closed incident with the line its outcome picked (see
## CaseSession._apply_outcome_rules), including consequences of over- or under-reacting.
func on_closed(report: Dictionary) -> void:
	var text: String = str(report.get("lead_line", ""))
	if text == "":
		text = "Saw %s closed. Thanks." % report.incident_id
	_lead(text, [])


func _lead(text: String, quick: Array) -> void:
	messages.append({"from": "lead", "text": text, "time": session.clock})
	replies = quick
	unread += 1
	changed.emit()
	new_message.emit(text)
