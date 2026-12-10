extends RefCounted
## Chat with the shift lead (Morgan Reyes, on call from home). Reacts to shift events:
## the start of the shift, a new High incident, and how each incident was closed.
## Pure logic (no UI) so it can be tested; the Chat app displays it.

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
	_lead("Hey %s, Morgan here. I'm on call from home tonight. Priya's handover is in your mail. Shout if anything High comes in." % session.analyst, [
		{"label": "Will do.", "answer": "Cheers. Coffee machine's moody, by the way: press twice."},
		{"label": "Anything I should know?", "answer": "Tom's phone is still noisy, ignore it unless something succeeds. Otherwise: read the handover, trust the logs, not your gut."},
	])


## The player picks quick reply n (0-based).
func reply(n: int) -> void:
	if n < 0 or n >= replies.size():
		return
	var r: Dictionary = replies[n]
	replies = []
	messages.append({"from": "me", "text": r.label, "time": session.clock})
	changed.emit()
	if str(r.get("answer", "")) != "":
		_lead(r.answer, [])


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


## Reacts to a closed incident. Lines depend on the outcome, including consequences
## of over-reacting or under-reacting.
func on_closed(report: Dictionary) -> void:
	var id: String = report.incident_id
	var picked: Array = report.responses.filter(func(r: Dictionary) -> bool: return r.picked).map(func(r: Dictionary) -> String: return r.id)
	var missed: Array = report.responses.filter(func(r: Dictionary) -> bool: return r.kind == "required" and not r.picked).map(func(r: Dictionary) -> String: return r.id)
	var text := ""
	match id:
		"ALR-10442":
			if picked.has("disable_account"):
				text = "Lena just messaged my personal phone from Lisbon: her account's disabled and she's presenting in five hours. Was that necessary? Re-enabling it."
			elif picked.has("reset_password") or picked.has("revoke_sessions"):
				text = "Lena's been kicked out of everything mid-trip. Her travel was approved; next time check that before resetting."
			elif picked.has("escalate"):
				text = "You paged me at 3 am for approved business travel? It's fine, but check travel and devices before you call."
			elif not report.correct:
				text = "You closed Lena's alert as %s? Her trip was approved and it was her own laptop. Worth a second look in the morning." % CaseSession.CLASSIFICATION_LABELS[report.chosen]
			else:
				text = "Saw ALR-10442 closed as legitimate travel. Nice and tidy."
		"ALR-10447":
			if not report.correct:
				text = "%s?! That rule came from a Frankfurt IP using a stolen session. I'm reopening it and containing now." % CaseSession.CLASSIFICATION_LABELS[report.chosen]
			elif missed.has("revoke_sessions"):
				text = "Password's reset, but Aisha's sessions are still live: the attacker's token still works. Revoking them myself."
			elif missed.has("remove_rule"):
				text = "The inbox rule is still there, hiding replies about the payment. Removing it now."
			elif missed.size() > 0:
				text = "Some containment steps are missing on Aisha's account. I'll finish them."
			elif picked.has("notify_users"):
				text = "Good containment on Aisha, and thanks for warning Mei: she was about to change Northgate's bank details. I'll call Finance first thing."
			else:
				text = "Good containment on Aisha. Did anyone warn Mei about that bank-details email? I'll call her first thing."
		_:
			text = "Saw %s closed. Thanks." % id
	_lead(text, [])


func _lead(text: String, quick: Array) -> void:
	messages.append({"from": "lead", "text": text, "time": session.clock})
	replies = quick
	unread += 1
	changed.emit()
	new_message.emit(text)
