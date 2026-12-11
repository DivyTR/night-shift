class_name NqlExecutor
extends RefCounted
## Runs a parsed NQL plan against in-memory tables.
##
## Tables: {name: {"columns": Array[String], "rows": Array[Dictionary]}}
## Each source row may carry a hidden "_id" key; ids travel with rows so the game can tell
## which pieces of evidence the player has actually looked at.
##
## Result: {"ok": bool, "error": String, "columns": Array, "rows": Array[Array],
##          "row_ids": Array[String], "total": int}
## "total" is the row count before any display cap; row_ids is empty after count/distinct,
## because those produce new rows that are not source records.

const ID_KEY := "_id"


static func execute(plan: Dictionary, tables: Dictionary) -> Dictionary:
	# Table and column names are matched case-insensitively; results use the official spelling.
	var table_name := _resolve_table(plan.table, tables)
	if table_name == "":
		return _error(_unknown_table_msg(plan.table, tables))
	var table: Dictionary = tables[table_name]
	var columns: Array = (table.columns as Array).duplicate()
	var rows: Array = table.rows  # Array of Dictionary; never mutated below.
	var derived := false  # true once rows no longer map to source records.

	for op: Dictionary in plan.ops:
		match op.kind:
			"where":
				var resolved := _resolve_expr(op.expr, columns)
				if resolved.error != "":
					return _error(resolved.error)
				var expr: Dictionary = resolved.expr
				var kept: Array = []
				for row: Dictionary in rows:
					if _eval(expr, row):
						kept.append(row)
				rows = kept
			"project":
				var r := _resolve_columns(op.columns, columns, "project")
				if r.error != "":
					return _error(r.error)
				columns = r.names
			"take":
				rows = rows.slice(0, op.count)
			"order":
				var r := _resolve_columns([op.column], columns, "order by")
				if r.error != "":
					return _error(r.error)
				var col: String = r.names[0]
				var desc: bool = op.descending
				rows = rows.duplicate()
				rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					var c := _compare(a.get(col), b.get(col))
					return c > 0 if desc else c < 0)
			"distinct":
				var r := _resolve_columns(op.columns, columns, "distinct")
				if r.error != "":
					return _error(r.error)
				columns = r.names
				var seen := {}
				var unique: Array = []
				for row: Dictionary in rows:
					var key_parts: Array = []
					for c: String in columns:
						key_parts.append(var_to_str(row.get(c)))
					var key := "\u001f".join(PackedStringArray(key_parts))
					if not seen.has(key):
						seen[key] = true
						var out := {}
						for c: String in columns:
							out[c] = row.get(c)
						unique.append(out)
				rows = unique
				derived = true
			"count":
				rows = [{"Count": rows.size()}]
				columns = ["Count"]
				derived = true
			"summarize":
				# summarize count() by A, B: one row per distinct (A, B) with how many rows had it,
				# in order of first appearance (as KQL does; sort with order by count_).
				var r := _resolve_columns(op.by, columns, "summarize")
				if r.error != "":
					return _error(r.error)
				var groups := {}
				var order: Array = []
				for row: Dictionary in rows:
					var key_parts: Array = []
					for c: String in r.names:
						key_parts.append(var_to_str(row.get(c)))
					var key := "\u001f".join(PackedStringArray(key_parts))
					if not groups.has(key):
						var g := {}
						for c: String in r.names:
							g[c] = row.get(c)
						g["count_"] = 0
						groups[key] = g
						order.append(key)
					groups[key]["count_"] += 1
				rows = order.map(func(k: String) -> Dictionary: return groups[k])
				columns = (r.names as Array) + ["count_"]
				derived = true
			_:
				return _error("Internal error: unknown operator '%s'" % op.kind)

	var out_rows: Array = []
	var row_ids: Array = []
	for row: Dictionary in rows:
		var values: Array = []
		for c: String in columns:
			values.append(row.get(c))
		out_rows.append(values)
		if not derived and row.has(ID_KEY):
			row_ids.append(row[ID_KEY])
	return {"ok": true, "error": "", "columns": columns, "rows": out_rows, "row_ids": row_ids, "total": out_rows.size()}


static func _eval(expr: Dictionary, row: Dictionary) -> bool:
	match expr.type:
		"and":
			return _eval(expr.left, row) and _eval(expr.right, row)
		"or":
			return _eval(expr.left, row) or _eval(expr.right, row)
		"not":
			return not _eval(expr.expr, row)
		"in":
			var v: Variant = row.get(expr.column)
			for candidate: Variant in expr.values:
				if _compare(v, candidate) == 0:
					return true
			return false
		"cmp":
			var a: Variant = row.get(expr.column)
			var b: Variant = expr.value
			match expr.op:
				"==":
					return _compare(a, b) == 0
				"!=":
					return _compare(a, b) != 0
				"=~":
					return str(a).to_lower() == str(b).to_lower()
				">":
					return _compare(a, b) > 0
				"<":
					return _compare(a, b) < 0
				">=":
					return _compare(a, b) >= 0
				"<=":
					return _compare(a, b) <= 0
				"contains":
					return str(a).to_lower().contains(str(b).to_lower())
				"startswith":
					return str(a).to_lower().begins_with(str(b).to_lower())
	return false


## Three-way compare. Numbers compare as numbers (numeric text counts as a number),
## booleans as booleans, everything else as text (case-sensitive, like KQL's ==).
## ISO-8601 timestamps therefore compare correctly as text.
static func _compare(a: Variant, b: Variant) -> int:
	if a == null or b == null:
		if a == null and b == null:
			return 0
		return -1 if a == null else 1
	if typeof(a) == TYPE_BOOL or typeof(b) == TYPE_BOOL:
		var sa := str(a).to_lower()
		var sb := str(b).to_lower()
		return 0 if sa == sb else (-1 if sa < sb else 1)
	var na: Variant = _as_number(a)
	var nb: Variant = _as_number(b)
	if na != null and nb != null:
		return 0 if na == nb else (-1 if na < nb else 1)
	var ta := str(a)
	var tb := str(b)
	return 0 if ta == tb else (-1 if ta < tb else 1)


static func _as_number(v: Variant) -> Variant:
	match typeof(v):
		TYPE_INT, TYPE_FLOAT:
			return float(v)
		TYPE_STRING:
			var s: String = v
			if s.is_valid_float():
				return s.to_float()
	return null


static func _resolve_table(name: String, tables: Dictionary) -> String:
	if tables.has(name):
		return name
	for t: String in tables.keys():
		if t.to_lower() == name.to_lower():
			return t
	return ""


## Maps the names the player typed to the official column names.
## Returns {"names": Array, "error": String}.
static func _resolve_columns(wanted: Array, available: Array, where_used: String) -> Dictionary:
	var names: Array = []
	for c: String in wanted:
		var found := ""
		for a: String in available:
			if a.to_lower() == c.to_lower():
				found = a
				break
		if found == "":
			return {"names": [], "error": _unknown_column_msg(c, available, where_used)}
		names.append(found)
	return {"names": names, "error": ""}


## Returns {"expr": Dictionary, "error": String}: a copy of expr with official column names.
static func _resolve_expr(expr: Dictionary, available: Array) -> Dictionary:
	match expr.type:
		"and", "or":
			var l := _resolve_expr(expr.left, available)
			if l.error != "":
				return l
			var r := _resolve_expr(expr.right, available)
			if r.error != "":
				return r
			return {"expr": {"type": expr.type, "left": l.expr, "right": r.expr}, "error": ""}
		"not":
			var inner := _resolve_expr(expr.expr, available)
			if inner.error != "":
				return inner
			return {"expr": {"type": "not", "expr": inner.expr}, "error": ""}
		"cmp", "in":
			var c := _resolve_columns([expr.column], available, "where")
			if c.error != "":
				return {"expr": {}, "error": c.error}
			var copy := expr.duplicate()
			copy.column = c.names[0]
			return {"expr": copy, "error": ""}
	return {"expr": expr, "error": ""}


static func _unknown_column_msg(c: String, available: Array, where_used: String) -> String:
	# Prefer columns that start with what was typed ("user" -> UserPrincipalName),
	# then fall back to columns that contain it.
	var typed := c.to_lower()
	var close: Array = available.filter(func(a: String) -> bool: return a.to_lower().begins_with(typed))
	if close.is_empty():
		close = available.filter(func(a: String) -> bool:
			return a.to_lower().contains(typed) or typed.contains(a.to_lower()))
	if close.size() == 1:
		return "Unknown column '%s' in %s. Did you mean '%s'?" % [c, where_used, close[0]]
	if close.size() > 1:
		return "Unknown column '%s' in %s. Did you mean one of: %s?" % [c, where_used, ", ".join(PackedStringArray(close))]
	return "Unknown column '%s' in %s. Available columns: %s" % [c, where_used, ", ".join(PackedStringArray(available))]


static func _unknown_table_msg(name: String, tables: Dictionary) -> String:
	return "Unknown table '%s'. Available tables: %s" % [name, ", ".join(PackedStringArray(tables.keys()))]


static func _error(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "columns": [], "rows": [], "row_ids": [], "total": 0}
