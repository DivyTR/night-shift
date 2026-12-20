extends RefCounted
## Commendations: small achievements earned on real (not practice) nights. They're kept
## across weeks and shown on the rota and in Morgan's review. Each rule reads one night's
## summary (CaseSession.night_summary()) plus a little context.

const CONTAINMENT := ["isolate_host", "disable_account", "reset_password", "revoke_sessions"]

const LIST := [
	{"id": "clean_sweep", "name": "Clean sweep", "mark": "CS",
	 "desc": "Every star on a night, without asking for a hint."},
	{"id": "steady_hand", "name": "Steady hand", "mark": "SH",
	 "desc": "A night of right calls with no response mistakes: nothing over the top, nothing missing."},
	{"id": "on_the_clock", "name": "On the clock", "mark": "OC",
	 "desc": "A night with the clock running and no SLA breaches."},
	{"id": "signal", "name": "Signal over noise", "mark": "SN",
	 "desc": "A night with evidence on every incident and no noise pinned."},
	{"id": "first_responder", "name": "First responder", "mark": "FR",
	 "desc": "Called a real attack and took every containment step it needed."},
	{"id": "cool_head", "name": "Cool head", "mark": "CH",
	 "desc": "Closed a High-severity false alarm without containing anything."},
	{"id": "by_the_book", "name": "By the book", "mark": "BB",
	 "desc": "Asked for a misfiring detection rule to be tuned."},
	{"id": "caffeine", "name": "Caffeine-powered", "mark": "4C",
	 "desc": "Four coffees in one night."},
	{"id": "case_closed", "name": "Case closed", "mark": "CC",
	 "desc": "Worked out how the week's attacks fit together."},
	{"id": "tier_two", "name": "Tier 2", "mark": "T2",
	 "desc": "Promoted at the end of the week."},
]


static func info(id: String) -> Dictionary:
	for c: Dictionary in LIST:
		if c.id == id:
			return c
	return {}


## The commendations this night earns. ctx: {"timed": bool, "coffees": int, "promoted": bool}.
static func earned(summary: Dictionary, ctx: Dictionary = {}) -> Array:
	var out: Array = []
	var incs: Array = summary.get("incidents", [])
	if incs.is_empty():
		return out
	var finished := incs.all(func(r: Dictionary) -> bool: return not r.get("unfinished", false))
	var all_right := incs.all(func(r: Dictionary) -> bool: return r.correct)
	if int(summary.stars) == int(summary.max_stars) and int(summary.get("hints", 0)) == 0:
		out.append("clean_sweep")
	if finished and all_right and int(summary.response_mistakes) == 0:
		out.append("steady_hand")
	if finished and bool(ctx.get("timed", false)) and int(summary.sla_breaches) == 0:
		out.append("on_the_clock")
	if finished and incs.all(func(r: Dictionary) -> bool:
			return int(r.get("tasks_done", 0)) > 0 and int(r.get("noise_count", 0)) == 0):
		out.append("signal")
	for r: Dictionary in incs:
		var picked: Array = r.get("picked_actions", [])
		if r.truth == "TruePositive" and r.correct and (r.get("missed_actions", []) as Array).is_empty() \
				and not out.has("first_responder"):
			out.append("first_responder")
		if r.get("severity", "") == "High" and r.truth != "TruePositive" and r.correct \
				and not picked.any(func(a: String) -> bool: return CONTAINMENT.has(a)) and not out.has("cool_head"):
			out.append("cool_head")
		if r.truth == "FalsePositive" and r.correct and picked.has("tune_rule") and not out.has("by_the_book"):
			out.append("by_the_book")
	if int(ctx.get("coffees", 0)) >= 4:
		out.append("caffeine")
	var case: Dictionary = summary.get("case", {})
	if int(case.get("of", 0)) > 0 and int(case.get("right", 0)) == int(case.of):
		out.append("case_closed")
	if bool(ctx.get("promoted", false)):
		out.append("tier_two")
	return out
