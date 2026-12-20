class_name CaseSession
extends RefCounted
## One night's shift: the shared dataset (tables, mail), the shift clock, and several
## incidents that arrive over time. For each incident it keeps assignment, pinned
## evidence, the player's playbook ticks and the final report. Holds no UI code, so it can
## be tested headless. Most per-incident methods default to the active incident (index -1).
##
## Flags carried over from earlier nights decide which conditional content is in tonight's
## shift ("if"/"unless" on incidents, mail and queue items), and closing an incident can
## set new flags through the incident's "carry" rules.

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
	{"id": "tune_rule", "label": "Ask for the detection rule to be tuned"},
]
const POINTS_VERDICT := 50
const POINTS_PER_TASK := 10
const PENALTY_PER_NOISE_PIN := 10
const PENALTY_PER_SLA_BREACH := 10
const PENALTY_PER_RESPONSE_MISTAKE := 10
const PENALTY_PER_HINT := 5  ## Less than a task is worth: a hint that leads to evidence pays.
const MAX_HINTS := 2  ## Per incident.
## Difficulty modes. Guided shows case-specific tasks that tick off live; Standard shows a
## generic playbook and reveals results only in the debrief; Expert shows no playbook.
const MODES := ["guided", "standard", "expert"]
const MODE_LABELS := {"guided": "Guided", "standard": "Standard", "expert": "Expert"}
## Game seconds per real second while the shift clock runs.
const TIME_SCALE := 4.0
## Fast-forward runs the clock this many times faster, any time during the shift, until
## you stop it: alerts keep coming in and their SLAs keep running. At 20x a Medium alert's
## 30-minute acknowledgement window lasts about 22 real seconds.
const FAST_FORWARD := 20.0
## Focus: drains as shift time passes, fastest in the small hours; coffee and snacks
## restore it but cost shift time. Each night starts from its own "start_focus": the week
## wears on you.
const FOCUS_DRAIN_PER_GAME_MINUTE := 0.57
## The body clock: [seconds since midnight, drain factor from then on]. Alertness is lowest
## in the small hours and bottoms out around 4 to 6 am (CDC/NIOSH shift-work guidance).
const BODY_CLOCK := [[0, 1.0], [7200, 1.3], [14400, 1.6], [21600, 1.2], [27000, 1.0]]
const FOCUS_DROWSY := 45.0  ## Below this your eyelids get heavy (a warning, nothing more).
const FOCUS_TIRED := 30.0  ## Below this you nod off now and then and lose minutes.
const NOD_OFF_MINUTES := 3.0
## At zero you fall asleep at the desk for 30-45 minutes and wake up groggy.
const SLEEP_MINUTES_MIN := 30.0
const SLEEP_MINUTES_MAX := 45.0
const FOCUS_AFTER_SLEEP := 40.0
const COFFEE_FOCUS := 40.0
const COFFEE_MINUTES := 3.0
const COFFEE_MAX_FOCUS := 85.0  ## Above this you're too buzzed for another cup.
const COFFEES_BEFORE_JITTERS := 3  ## Dev warned you: the next cup gives you the shakes.
const JITTER_MINUTES := 20.0
## The fridge: a slower fix than coffee. Each snack gives a little focus now and halves the
## drain for a while. Two per night.
const SNACKS := ["the cereal bar", "the banana"]
const SNACK_FOCUS := 15.0
const SNACK_MINUTES := 4.0
const SNACK_STEADY_MINUTES := 40.0
## Motion-sensor lights: they switch off when nobody has walked around the office for this
## long (sitting at a laptop doesn't count), and the dark makes you sleepier.
const DESK_RING_MINUTES := 5.0  ## How long the desk phone rings before the caller gives up.
const LIGHTS_TIMEOUT_MINUTES := 45.0
const DARK_DRAIN_FACTOR := 1.25
## Results shown to the player are capped.
const DISPLAY_ROW_LIMIT := 200

signal pins_changed
signal assigned(incident_id: String)
signal incident_arrived(incident_id: String)
signal active_changed
signal focus_changed
signal shift_ended  ## The day shift took over with work still open (timed mode only).
signal lights_changed(on: bool)  ## The office's motion-sensor lights went off or came back on.
signal stage_fired(incident_id: String, stage: Dictionary)  ## An attacker's next step went ahead.
signal contained(incident_id: String)  ## Response actions were taken before closing.
signal desk_phone(call_id: String, state: String)  ## A desk call started "ringing", was "answered" or "missed".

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
var snacks := 0
var jitters_until := -1.0  ## Shift clock until which your hands shake.
var steady_until := -1.0  ## Shift clock until which a snack slows the drain.
var last_motion := 0.0  ## Shift clock when you last walked around the office.
var night_flags: Dictionary = {}  ## Learned tonight outside an incident (a phone call): flag -> note.
var _desk: Dictionary = {}
var _stages: Dictionary = {}  # "INCIDENT:stage" -> "fired" | "stopped"  # desk call id -> {"state": "ringing"|"answered"|"missed", "since": clock}
var _lights_were_on := true
var flags: Dictionary = {}  ## Carried over from earlier nights: name -> note.
var shift_end := 0.0  ## Game seconds since midnight when the day shift takes over.
var ended := false
var paused := false  ## The pause menu is open: the clock stops.
var fast_forward := false  ## The clock runs FAST_FORWARD times faster until you stop it.
var rng := RandomNumberGenerator.new()

var _row_index: Dictionary = {}  # id -> {"table": String, "row": Dictionary}
var _state: Array = []  # per incident: {assigned_at, closed_at, pins, playbook_checks, report, arrived}


## Returns "" on success, otherwise a readable error.
func load_from_file(path: String, p_flags: Dictionary = {}) -> String:
	if not FileAccess.file_exists(path):
		return "Shift file not found: %s" % path
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return "Shift file is not valid JSON: %s" % path
	return load_from_dict(parsed, p_flags)


## Loads a shift. `p_flags` are the flags carried over from earlier nights; they select
## tonight's conditional incidents, mail and queue items.
func load_from_dict(shift: Dictionary, p_flags: Dictionary = {}) -> String:
	for key: String in ["id", "tables", "incidents", "shift_clock"]:
		if not shift.has(key):
			return "Shift file is missing '%s'" % key
	for inc: Dictionary in shift.incidents:
		for key: String in ["id", "arrives_at", "alert", "truth", "checkpoints", "feedback", "responses"]:
			if not inc.has(key):
				return "Incident %s is missing '%s'" % [inc.get("id", "?"), key]
	flags = p_flags.duplicate()
	data = shift.duplicate()
	for key: String in ["incidents", "mail", "queue"]:
		data[key] = (shift.get(key, []) as Array).filter(included)
	data.incidents = (data.incidents as Array).map(func(inc: Dictionary) -> Dictionary: return inc.duplicate(true))
	incidents = data.incidents
	tables = {}
	_row_index = {}
	for name: String in shift.tables:
		var t: Dictionary = shift.tables[name]
		var rows: Array = []
		for row: Dictionary in t.rows:
			if row.has("_when") and not included(row._when):
				continue  # Only in weeks where earlier nights went a certain way.
			# JSON numbers arrive as floats; turn whole numbers back into ints so 50126 shows as 50126.
			var clean := {}
			for k: String in row:
				if k == "_when":
					continue
				var v: Variant = row[k]
				if typeof(v) == TYPE_FLOAT and v == floorf(v):
					v = int(v)
				clean[k] = v
			rows.append(clean)
			if clean.has("_id"):
				_row_index[clean._id] = {"table": name, "row": clean}
		tables[name] = {"columns": t.columns, "rows": rows, "description": t.get("description", ""),
			"summary_columns": t.get("summary_columns", (t.columns as Array).slice(0, 4))}
	for m: Dictionary in data.mail:
		_row_index[m.id] = {"table": "Mail", "row": m}
	# Evidence can point at rows or mail that only some weeks have (a handover written two
	# ways, say): keep the ones in this week.
	for inc: Dictionary in incidents:
		for item: Dictionary in (inc.checkpoints as Array) + (inc.get("decoys", []) as Array):
			item.row_ids = (item.row_ids as Array).filter(func(id: String) -> bool: return _row_index.has(id))
	query_history.clear()
	clock = float(seconds_of_day(shift.shift_clock))
	shift_end = float(seconds_of_day(shift.shift_end)) if shift.has("shift_end") else clock + 6 * 3600.0
	ended = false
	_state = []
	for inc: Dictionary in incidents:
		_state.append({"assigned_at": -1.0, "closed_at": -1.0, "pins": [], "playbook_checks": {},
			"report": {}, "hints": [], "contained": [], "arrived": float(seconds_of_day(inc.arrives_at)) <= clock})
	_stages = {}
	active = 0
	focus = float(shift.get("start_focus", 100.0))
	coffees = 0
	snacks = 0
	jitters_until = -1.0
	steady_until = -1.0
	last_motion = clock
	_lights_were_on = true
	night_flags = {}
	_desk = {}
	return ""


## Whether a piece of conditional content is in tonight's shift: {"if": flag} needs the
## flag, {"unless": flag} needs it absent. Items without either are always in.
func included(item: Variant) -> bool:
	if typeof(item) != TYPE_DICTIONARY:
		return true
	var d: Dictionary = item
	for f: String in _flag_list(d.get("if", [])):
		if not flags.has(f):
			return false
	for f: String in _flag_list(d.get("unless", [])):
		if flags.has(f):
			return false
	if d.has("if_any") and not _flag_list(d.if_any).any(func(f: String) -> bool: return flags.has(f)):
		return false
	return true


## "if"/"unless" take one flag or a list (all of them / none of them); "if_any" a list.
static func _flag_list(v: Variant) -> Array:
	if v is Array:
		return v
	return [] if str(v) == "" else [str(v)]


## A response action's label tonight: a shift can rename one ("escalate" goes to the
## on-call manager when the shift lead is off).
func action_label(id: String) -> String:
	var custom: Dictionary = data.get("action_labels", {})
	if custom.has(id):
		return str(custom[id])
	for a: Dictionary in RESPONSE_ACTIONS:
		if a.id == id:
			return a.label
	return id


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


## Advances the shift clock by a real-time delta (no-op when relaxed), FAST_FORWARD times
## faster while fast-forwarding.
func advance(real_seconds: float) -> void:
	if timed and not ended and not paused and not all_closed():
		_pass_time(real_seconds * TIME_SCALE * (FAST_FORWARD if fast_forward else 1.0))
	if fast_forward and not can_fast_forward():
		fast_forward = false


## Fast-forward is available whenever the shift clock is running.
func can_fast_forward() -> bool:
	return timed and not ended and not all_closed()


func _pass_time(game_seconds: float) -> void:
	var start := clock
	clock += game_seconds
	if timed:
		var before := focus
		focus = maxf(0.0, focus - _drain(start, clock))
		if int(before) != int(focus):
			focus_changed.emit()
		_check_lights()
	_check_arrivals()
	_check_desk_calls()
	_check_stages(clock)
	if timed and not ended and clock >= shift_end:
		ended = true
		shift_ended.emit()


## Focus lost per game minute at shift time t (seconds since midnight).
func drain_rate(t: float) -> float:
	var f := 1.0
	for entry: Array in BODY_CLOCK:
		if fmod(t, 86400.0) >= float(entry[0]):
			f = float(entry[1])
	if t < steady_until:
		f *= 0.5
	if timed and t - last_motion >= LIGHTS_TIMEOUT_MINUTES * 60.0:
		f *= DARK_DRAIN_FACTOR
	return FOCUS_DRAIN_PER_GAME_MINUTE * f


## Whether the office lights are on: someone walked around recently (always, when relaxed).
func lights_on() -> bool:
	return not timed or clock - last_motion < LIGHTS_TIMEOUT_MINUTES * 60.0


## You walked around the office: the lights come (back) on.
func motion() -> void:
	last_motion = clock
	_check_lights()


func _check_lights() -> void:
	var on := lights_on()
	if on != _lights_were_on:
		_lights_were_on = on
		lights_changed.emit(on)


## Focus lost between two shift times, a game minute at a time.
func _drain(t0: float, t1: float) -> float:
	var total := 0.0
	var t := t0
	while t < t1:
		var step := minf(60.0, t1 - t)
		total += step / 60.0 * drain_rate(t + step * 0.5)
		t += step
	return total


func is_drowsy() -> bool:
	return timed and focus < FOCUS_DROWSY


## You nod off for NOD_OFF_MINUTES: the clock jumps on. Only when you're tired and the clock
## is running. True if it happened.
func nod_off() -> bool:
	if not timed or ended or all_closed() or focus >= FOCUS_TIRED:
		return false
	_pass_time(NOD_OFF_MINUTES * 60.0)
	return true


## Out of focus: you fall asleep at the desk for SLEEP_MINUTES_MIN-MAX (or `minutes`),
## long enough for a new alert's SLA to run out, and wake at FOCUS_AFTER_SLEEP. Returns
## the minutes slept, or 0 if you weren't at zero.
func fall_asleep(minutes := -1.0) -> float:
	if not timed or ended or all_closed() or focus > 0.0:
		return 0.0
	var m := minutes if minutes > 0.0 else rng.randf_range(SLEEP_MINUTES_MIN, SLEEP_MINUTES_MAX)
	_pass_time(m * 60.0)
	fast_forward = false  # You wake with a start.
	focus = FOCUS_AFTER_SLEEP
	focus_changed.emit()
	return m


func is_tired() -> bool:
	return timed and focus < FOCUS_TIRED


## Drinks a coffee if you're not already buzzing. Costs COFFEE_MINUTES of shift time
## (only when the clock is running). Returns "" on success or a reason it didn't happen.
func drink_coffee() -> String:
	if focus > COFFEE_MAX_FOCUS:
		return "You're buzzing already. Maybe later."
	spend_minutes(COFFEE_MINUTES)
	focus = minf(100.0, focus + COFFEE_FOCUS)
	coffees += 1
	if coffees > COFFEES_BEFORE_JITTERS:
		jitters_until = clock + JITTER_MINUTES * 60.0
	focus_changed.emit()
	return ""


## Your hands shake from too much coffee (only with the clock running).
func is_jittery() -> bool:
	return timed and clock < jitters_until


## A snack is keeping you steady: focus drains at half speed.
func is_steady() -> bool:
	return timed and clock < steady_until


## What's left in the fridge for you, or "".
func next_snack() -> String:
	return SNACKS[snacks] if snacks < SNACKS.size() else ""


## Eats the next snack: +SNACK_FOCUS now, half-speed drain for SNACK_STEADY_MINUTES. Costs
## SNACK_MINUTES of shift time. Returns "" on success or why not.
func eat_snack() -> String:
	if next_snack() == "":
		return "Nothing left for you. The yoghurt isn't yours."
	spend_minutes(SNACK_MINUTES)
	snacks += 1
	focus = minf(100.0, focus + SNACK_FOCUS)
	steady_until = clock + SNACK_STEADY_MINUTES * 60.0
	focus_changed.emit()
	return ""


## Spends shift time on something that takes a while (a coffee, a phone call), when the
## clock is running and there's still work open.
func spend_minutes(minutes: float) -> void:
	if timed and not ended and not all_closed():
		_pass_time(minutes * 60.0)


## Whether a line of shift data applies now: its flags match ("if"/"unless") and, with
## "after", that incident has come in. Used for Dev's lines and the phone book.
func line_on(item: Dictionary) -> bool:
	if not included(item):
		return false
	if item.has("after"):
		var i := index_of(item.after)
		return i >= 0 and is_arrived(i)
	if item.has("after_call"):
		return _desk.has(item.after_call)
	if item.has("call_missed"):
		return desk_call_state(item.call_missed) == "missed"
	return true


# --- The attacker's clock ----------------------------------------------------------

## An incident's "stages" are the attacker's next steps: each goes ahead at its time ("at")
## unless every action in its "stopped_by" was taken before then (Contain now, or when
## closing). Its log rows ("_stage": "ALR-x:id") appear only if it went ahead. A
## "critical" stage that goes ahead is a breach: the night counts it as a missed attack.
func _check_stages(until: float) -> void:
	for i in incidents.size():
		if not _state[i].arrived:
			continue
		for st: Dictionary in incidents[i].get("stages", []):
			var key := "%s:%s" % [incidents[i].id, st.id]
			if _stages.has(key) or float(seconds_of_day(st.at)) > until:
				continue
			if st.has("needs") and _stages.get("%s:%s" % [incidents[i].id, st.needs], "") != "fired":
				_stages[key] = "stopped"  # The step it builds on never happened.
			elif contained_by(i, st.get("stopped_by", []), float(seconds_of_day(st.at))):
				_stages[key] = "stopped"
			else:
				_stages[key] = "fired"
				stage_fired.emit(incidents[i].id, st)


func stage_fired_named(key: String) -> bool:
	return _stages.get(key, "") == "fired"


## Whether every one of `actions` was taken on incident i by game time `at`.
func contained_by(i: int, actions: Array, at: float) -> bool:
	for a: String in actions:
		if not (_state[i].contained as Array).any(func(c: Dictionary) -> bool: return c.action == a and float(c.at) <= at):
			return false
	return true


## Takes response actions now, before closing: they count from this moment against the
## attacker's next steps, and are ticked for you when you close.
func contain_now(actions: Array, i := -1) -> void:
	var idx := _idx(i)
	for a: String in actions:
		if not taken_actions(idx).has(a):
			(_state[idx].contained as Array).append({"action": a, "at": clock})
	contained.emit(incident(idx).id)


func taken_actions(i := -1) -> Array:
	return (_state[_idx(i)].contained as Array).map(func(c: Dictionary) -> String: return c.action)


## The incident's stages so far: [{"id", "text", "critical", "state": "fired"|"stopped"|"",
## "blocked"}]. A step not yet due ("") is "blocked" when it can no longer happen: everything
## that stops it was already done (actions can't be undone), or the step it needs is blocked.
func stage_status(i := -1) -> Array:
	var idx := _idx(i)
	var out: Array = []
	var by_id := {}
	for st: Dictionary in incidents[idx].get("stages", []):
		var state: String = _stages.get("%s:%s" % [incidents[idx].id, st.id], "")
		var blocked := state == "stopped"
		if state == "":
			var stoppers: Array = st.get("stopped_by", [])
			var needed: Dictionary = by_id.get(str(st.get("needs", "")), {})
			blocked = (not stoppers.is_empty() and contained_by(idx, stoppers, float(seconds_of_day(st.at)))) \
				or bool(needed.get("blocked", false))
		var item := {"id": st.id, "text": st.get("text", ""), "critical": st.get("critical", false),
			"state": state, "blocked": blocked}
		by_id[st.id] = item
		out.append(item)
	return out


func breached(i := -1) -> bool:
	return stage_status(i).any(func(s: Dictionary) -> bool: return s.critical and s.state == "fired")


# --- The desk phone ----------------------------------------------------------------

## Tonight's calls to the SOC desk phone (shift data "desk_calls"): who rings when, what
## they say if you answer, and their voicemail if you don't.
func desk_calls() -> Array:
	return (data.get("desk_calls", []) as Array).filter(included)


## Rings a call once its time comes; a call left ringing DESK_RING_MINUTES is missed. If the
## whole ringing time passed while you were away (asleep, say), it was simply missed.
func _check_desk_calls() -> void:
	for c: Dictionary in desk_calls():
		var at := float(seconds_of_day(c.at))
		if not _desk.has(c.id):
			if clock < at:
				continue
			var missed := clock - at >= float(c.get("ring_minutes", DESK_RING_MINUTES)) * 60.0
			_desk[c.id] = {"state": "missed" if missed else "ringing", "since": at}
			desk_phone.emit(c.id, _desk[c.id].state)
		elif _desk[c.id].state == "ringing" and clock - float(_desk[c.id].since) >= float(c.get("ring_minutes", DESK_RING_MINUTES)) * 60.0:
			_desk[c.id].state = "missed"
			desk_phone.emit(c.id, "missed")


## The call ringing now, or {}.
func ringing_call() -> Dictionary:
	for c: Dictionary in desk_calls():
		if _desk.has(c.id) and _desk[c.id].state == "ringing":
			return c
	return {}


## Picks up the ringing call; returns it ({} if nothing is ringing).
func answer_desk_phone() -> Dictionary:
	var c := ringing_call()
	if c.is_empty():
		return {}
	_desk[c.id].state = "answered"
	desk_phone.emit(c.id, "answered")
	return c


## "", "ringing", "answered" or "missed".
func desk_call_state(id: String) -> String:
	return str(_desk[id].state) if _desk.has(id) else ""


## Something you found out tonight that later nights should know about.
func learn(flag: String, note: String) -> void:
	night_flags[flag] = note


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
	var result: Dictionary = Nql.run(query, visible_tables())
	query_history.append(query)
	if result.ok:
		result["truncated"] = result.rows.size() > DISPLAY_ROW_LIMIT
		if result.truncated:
			result.rows = result.rows.slice(0, DISPLAY_ROW_LIMIT)
			result.row_ids = result.row_ids.slice(0, DISPLAY_ROW_LIMIT)
	return result


## The shift clock as an ISO timestamp, comparable with TimeGenerated values.
func now_iso() -> String:
	return "%sT%sZ" % [str(data.shift_clock).left(10), format_clock(clock)]


## The tables as the SIEM sees them now: rows logged after the shift clock aren't in yet.
## Tables without TimeGenerated (devices, travel, changes) are always complete.
func visible_tables() -> Dictionary:
	var now := now_iso()
	var out := {}
	for name: String in tables:
		var t: Dictionary = tables[name]
		if not (t.columns as Array).has("TimeGenerated"):
			out[name] = t
			continue
		var copy := t.duplicate()
		copy.rows = (t.rows as Array).filter(func(r: Dictionary) -> bool:
			return str(r.TimeGenerated) <= now and (not r.has("_stage") or stage_fired_named(r._stage)))
		out[name] = copy
	return out


# --- Threat intel -------------------------------------------------------------------

func has_intel() -> bool:
	return data.has("intel")


## Looks an indicator up (IP, domain, email address or file name) and counts where it shows
## up in the logs so far. {"value", "found", "entry", "note", "hits": [{table, column, count}]}.
func intel_lookup(raw: String) -> Dictionary:
	var value := raw.strip_edges().trim_prefix("\"").trim_suffix("\"").to_lower()
	var intel: Dictionary = data.get("intel", {})
	var entry: Dictionary = intel.get(value, {})
	var note := ""
	if entry.is_empty() and value.contains("@"):
		var domain := value.get_slice("@", 1)
		entry = intel.get(domain, {})
		if not entry.is_empty():
			note = "Showing what's known about the email address's domain, %s." % domain
	if entry.is_empty() and _is_private_ip(value):
		entry = {"type": "IP address", "verdict": "Internal", "first_seen": "", "feeds": 0, "tags": ["private range"],
			"summary": "A private address on Halden & Rowe's own network. It can't be reached from the internet."}
	var hits: Array = []
	if value != "":
		var visible := visible_tables()
		for name: String in visible:
			var t: Dictionary = visible[name]
			for col: String in t.columns:
				var n := 0
				for row: Dictionary in t.rows:
					if str(row.get(col, "")).to_lower().contains(value):
						n += 1
				if n > 0:
					hits.append({"table": name, "column": col, "count": n})
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.count > b.count)
	return {"value": value, "found": not entry.is_empty(), "entry": entry, "note": note, "hits": hits}


static func _is_private_ip(v: String) -> bool:
	var parts := v.split(".")
	if parts.size() != 4:
		return false
	for part: String in parts:
		if not part.is_valid_int():
			return false
	var a := parts[0].to_int()
	var b := parts[1].to_int()
	return a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31)


# --- Hints from the shift lead -----------------------------------------------------

## Whether the shift lead is around to give hints tonight (shift data "lead_on_call").
func lead_on_call() -> bool:
	return bool(data.get("lead_on_call", true))


func hints_used(i := -1) -> int:
	return (_state[_idx(i)].hints as Array).size()


## True if the player can ask for a hint on incident i: the lead is on call, the incident
## is open, and it has had fewer than MAX_HINTS.
func can_hint(i := -1) -> bool:
	var idx := _idx(i)
	return lead_on_call() and is_arrived(idx) and not is_closed(idx) and hints_used(idx) < MAX_HINTS


## Gives the next hint on incident i; each costs PENALTY_PER_HINT when it's closed. The
## first says where to look for the first task with no evidence yet, the second gives the
## exact search (or the email) for it. Never hints at the verdict. Returns {"text",
## "query" (may be ""), "task" (task id, or "" if every task already has evidence)}, or {}.
func take_hint(i := -1) -> Dictionary:
	var idx := _idx(i)
	if not can_hint(idx):
		return {}
	var todo: Dictionary = {}
	for t: Dictionary in task_status(idx):
		if not t.done:
			todo = t
			break
	var out := {"text": "", "query": "", "task": str(todo.get("id", ""))}
	var how := str(todo.get("how", ""))
	var mail := str(todo.get("how_mail", "")).trim_prefix("Mail: ")
	if todo.is_empty():
		out.text = "You've already got what I'd look for. Read your evidence back, then make the call."
	elif hints_used(idx) == 0:
		var task := str(todo.task)
		task = task.left(1).to_lower() + task.substr(1)
		var where := "It's in your mail, not the logs." if how == "" else "Have a look in %s." % how.get_slice(" ", 0)
		out.text = "I'd start here: %s. %s" % [task, where]
	elif how != "":
		out.text = "Try this search:"
		out.query = how
	else:
		out.text = "It's in your mail: %s" % mail
	(_state[idx].hints as Array).append(out)
	return out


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
	for a: String in taken_actions(idx):
		if not actions.has(a):
			actions = actions + [a]  # Taken earlier with Contain now.
	for a: String in actions:
		if not taken_actions(idx).has(a):
			(st.contained as Array).append({"action": a, "at": clock})
	var resp := _assess_responses(inc.responses, actions)
	var hints := hints_used(idx)

	var points: int = (POINTS_VERDICT if correct else 0) + done * POINTS_PER_TASK \
			- noise_count * PENALTY_PER_NOISE_PIN - breaches * PENALTY_PER_SLA_BREACH \
			- resp.mistakes * PENALTY_PER_RESPONSE_MISTAKE - hints * PENALTY_PER_HINT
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
		"rule": inc.alert.rule,
		"severity": inc.alert.severity,
		"created": inc.alert.time,
		"unfinished": false,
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
		"picked_actions": actions.duplicate(),
		"missed_actions": (inc.responses.get("required", []) as Array).filter(func(a: String) -> bool: return not actions.has(a)),
		"no_action": actions.is_empty(),
		"none_needed": inc.responses.get("none_needed", false),
		"points": points,
		"max_points": POINTS_VERDICT + tasks.size() * POINTS_PER_TASK,
		"stars": stars,
		"star_count": star_count,
		"queries_run": query_history.size(),
		"sla": sla_state,
		"sla_breaches": breaches,
		"hints": hints,
		"stages": stage_status(idx),
		"mode": mode,
	}
	_apply_outcome_rules(inc, st.report)
	# Relaxed clock: with nothing open, skip ahead to the next incident (the clock is paused,
	# so it would never come). With the clock running you wait, or fast-forward.
	if not timed and open_count() == 0 and not all_closed():
		var next := INF
		for j in incidents.size():
			if not _state[j].arrived:
				next = minf(next, float(seconds_of_day(incidents[j].arrives_at)))
		if next < INF and next > clock:
			_pass_time(next - clock)  # The wait still tires you.
	return st.report


## Ends the night: every incident not closed by now is handed over to the day shift
## unfinished. It scores nothing, and counts as a wrong call. Safe to call twice.
func finish_shift() -> void:
	_check_stages(shift_end)  # The attacker doesn't stop when you go home.
	for i in incidents.size():
		if is_closed(i):
			continue
		var inc := incident(i)
		var st: Dictionary = _state[i]
		st.closed_at = clock
		var tasks := task_status(i)
		st.report = {
			"incident_id": inc.id,
			"title": inc.get("title", inc.alert.rule),
			"rule": inc.alert.rule,
			"severity": inc.alert.severity,
			"created": inc.alert.time,
			"unfinished": true,
			"chosen": "",
			"truth": inc.truth.classification,
			"correct": false,
			"comment": "",
			"points": 0,
			"max_points": POINTS_VERDICT + tasks.size() * POINTS_PER_TASK,
			"stars": {"verdict": false, "thorough": false, "clean": false},
			"star_count": 0,
			"sla_breaches": 0,
			"response_mistakes": 0,
			"hints": hints_used(i),
			"picked_actions": [],
			"missed_actions": inc.responses.get("required", []),
		}
		_apply_outcome_rules(inc, st.report)
		if st.report.lead_line == "":
			st.report.lead_line = "%s was left open for the day shift." % inc.id


## Morgan's reaction and the flags to carry over, from the incident's rules. The first
## matching "lead_reactions" entry gives the line; every matching "carry" rule sets a flag.
func _apply_outcome_rules(inc: Dictionary, report: Dictionary) -> void:
	report["lead_line"] = ""
	if not report.unfinished:
		for r: Dictionary in inc.get("lead_reactions", []):
			if outcome_matches(r.get("when", {}), report):
				report.lead_line = str(r.text).replace("{chosen}", CLASSIFICATION_LABELS.get(report.chosen, report.chosen)) \
					.replace("{name}", analyst)
				break
	var set_flags := {}
	var cleared: Array = []
	for rule: Dictionary in inc.get("carry", []):
		if outcome_matches(rule.get("when", {}), report):
			set_flags[rule.set] = rule.get("note", "")
			cleared.append_array(rule.get("clear", []))
	report["flags_set"] = set_flags
	report["flags_cleared"] = cleared


## Whether a closed incident's outcome matches a rule's "when". Every key must hold:
## correct (bool), chosen (classification), picked / not_picked (action id),
## picked_any (action ids), missed (a required action not taken). {} always matches.
static func outcome_matches(when: Dictionary, report: Dictionary) -> bool:
	var picked: Array = report.get("picked_actions", [])
	var missed: Array = report.get("missed_actions", [])
	for key: String in when:
		var v: Variant = when[key]
		var ok := true
		match key:
			"correct":
				ok = bool(v) == bool(report.correct)
			"chosen":
				ok = str(v) == str(report.chosen)
			"picked":
				ok = picked.has(v)
			"not_picked":
				ok = not picked.has(v)
			"picked_any":
				ok = (v as Array).any(func(a: String) -> bool: return picked.has(a))
			"missed":
				ok = missed.has(v)
			_:
				push_error("Unknown outcome condition: %s" % key)
				ok = false
		if not ok:
			return false
	return true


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
			items.append({"id": id, "label": action_label(id), "picked": picked, "kind": kind, "ok": ok, "why": reason})
	return {"items": items, "mistakes": mistakes}


## The night's totals for the end-of-shift review. Call after every incident is closed
## (or finish_shift()). "missed_attack": a True Positive closed as anything else or left open.
func night_summary() -> Dictionary:
	var rows: Array = []
	var totals := {"stars": 0, "points": 0, "max_points": 0, "sla_breaches": 0, "response_mistakes": 0,
		"unfinished": 0, "hints": 0}
	var missed_attack := false
	for i in incidents.size():
		var r: Dictionary = _state[i].report
		if r.is_empty():
			continue
		rows.append(r)
		totals.stars += r.star_count
		totals.points += r.points
		totals.max_points += r.max_points
		totals.sla_breaches += r.get("sla_breaches", 0)
		totals.response_mistakes += r.get("response_mistakes", 0)
		totals.hints += r.get("hints", 0)
		if r.get("unfinished", false):
			totals.unfinished += 1
		r["stages"] = stage_status(i)
		r["breach"] = breached(i)
		if (r.truth == "TruePositive" and not r.correct) or r.breach:
			missed_attack = true
	var out := totals.duplicate()
	out.merge({"incidents": rows, "max_stars": incidents.size() * 3, "missed_attack": missed_attack,
		"learned": night_flags.duplicate(),
		"score": float(totals.points) / float(totals.max_points) if totals.max_points > 0 else 0.0})
	return out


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
