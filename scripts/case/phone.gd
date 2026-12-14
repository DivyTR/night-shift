extends RefCounted
## Phone calls to staff, made from the Chat app. Tonight's phone book comes from the shift
## data ("phone"): who picks up and when ("later" changes a status at a given time), their
## voicemail greeting, and what they can tell you. Topics follow the same rules as Dev's in
## the office: "if"/"unless" flags from earlier nights, "after" an incident has come in.
## Calls take shift time while the clock runs. Pure logic (no UI); the Chat app shows it.

const CaseSession := preload("res://scripts/case/case_session.gd")

signal changed

const RING_MINUTES := 1.0  ## Getting through, or listening to a voicemail greeting.
const QUESTION_MINUTES := 1.0  ## Each question asked.

var session: CaseSession
var on_call := ""  ## The contact id of whoever is on the line, or "".
var calls := 0
var _transcripts: Dictionary = {}  # id -> [{"from": "me"|"them"|"note", "text": String, "time": float}]
var _asked: Dictionary = {}  # id -> topic labels already asked tonight


func setup(s: CaseSession) -> void:
	session = s


## Tonight's phone book as it stands now: [{"id", "name", "role", "status", "answers"}].
func contacts() -> Array:
	var out: Array = []
	for p: Dictionary in session.data.get("phone", []):
		if session.included(p):
			out.append(_now(p))
	return out


func contact(id: String) -> Dictionary:
	var p := _entry(id)
	return {} if p.is_empty() else _now(p)


## Rings someone: they pick up with a greeting, or you get their voicemail. Takes
## RING_MINUTES. Ends any call in progress first. True if they answered.
func dial(id: String) -> bool:
	var p := _entry(id)
	if p.is_empty():
		return false
	hang_up()
	calls += 1
	session.spend_minutes(RING_MINUTES)
	var answered: bool = _now(p).answers
	if answered:
		on_call = id
		_say(id, "them", str(p.get("greeting", "Hello?")))
	else:
		_say(id, "note", "No answer. Voicemail:")
		_say(id, "them", str(p.voicemail))
	changed.emit()
	return answered


## What you can ask whoever is on the line now, minus what you've already asked: [{"label", "text"}].
func topics() -> Array:
	if on_call == "":
		return []
	var asked: Array = _asked.get(on_call, [])
	return (_entry(on_call).get("topics", []) as Array).filter(func(t: Dictionary) -> bool:
		return session.line_on(t) and not asked.has(t.label))


## Asks topic n (an index into topics()). Takes QUESTION_MINUTES.
func ask(n: int) -> void:
	var list := topics()
	if n < 0 or n >= list.size():
		return
	var t: Dictionary = list[n]
	var id := on_call
	if not _asked.has(id):
		_asked[id] = []
	(_asked[id] as Array).append(t.label)
	_say(id, "me", t.label)
	session.spend_minutes(QUESTION_MINUTES)
	_say(id, "them", t.text)
	if t.has("learn"):
		session.learn(str(t.learn.flag), str(t.learn.note))
	changed.emit()


## A call to your desk phone went unanswered: its voicemail goes on the caller's page.
func add_voicemail(id: String, text: String) -> void:
	_say(id, "note", "Missed call on your desk phone. Voicemail:")
	_say(id, "them", text)
	changed.emit()


func hang_up() -> void:
	if on_call == "":
		return
	_say(on_call, "note", "Call ended.")
	on_call = ""
	changed.emit()


## Everything said with this person tonight, oldest first.
func transcript(id: String) -> Array:
	return _transcripts.get(id, [])


func _entry(id: String) -> Dictionary:
	for p: Dictionary in session.data.get("phone", []):
		if p.id == id and session.included(p):
			return p
	return {}


## A phone book entry at the current shift time: "later" changes apply once due.
func _now(p: Dictionary) -> Dictionary:
	var c := {"id": p.id, "name": p.name, "role": p.role, "status": p.status, "answers": bool(p.get("answers", false))}
	for change: Dictionary in p.get("later", []):
		if session.clock >= float(CaseSession.seconds_of_day(change.from)):
			c.status = change.status
			c.answers = bool(change.get("answers", c.answers))
	return c


func _say(id: String, from: String, text: String) -> void:
	if not _transcripts.has(id):
		_transcripts[id] = []
	(_transcripts[id] as Array).append({"from": from, "text": text.replace("{name}", session.analyst), "time": session.clock})
