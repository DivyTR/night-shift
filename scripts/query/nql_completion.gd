class_name NqlCompletion
extends RefCounted
## Context-aware suggestions for the NQL query box.
## Given the text before the caret, works out what the player is typing (a table, an
## operator, a column, a keyword) and returns matching suggestions, best first.

const OPERATORS := ["where", "project", "order by", "take", "distinct", "count", "summarize"]
const WHERE_WORDS := ["and", "or", "not", "contains", "startswith", "in"]
const ORDER_WORDS := ["asc", "desc"]

## Each suggestion: {"kind": "table"|"operator"|"column"|"keyword", "text": String}.
static func suggest(text_before_caret: String, tables: Dictionary) -> Array:
	if _inside_string(text_before_caret):
		return []
	var prefix := _trailing_word(text_before_caret)
	var before := text_before_caret.substr(0, text_before_caret.length() - prefix.length())
	var pipe := before.rfind("|")
	var out: Array = []

	if pipe == -1:
		# Still on the first word: suggest tables.
		if before.strip_edges() == "":
			for t: String in tables.keys():
				out.append({"kind": "table", "text": t})
		return _filter(out, prefix)

	var segment := before.substr(pipe + 1).strip_edges()
	if segment == "":
		for op: String in OPERATORS:
			out.append({"kind": "operator", "text": op})
		return _filter(out, prefix)

	var columns := _columns_for(before, tables)
	var words := segment.split(" ", false)
	var op := words[0].to_lower()
	match op:
		"where":
			for c: String in columns:
				out.append({"kind": "column", "text": c})
			# Keywords only make sense after a column or value, not straight after "where".
			if words.size() > 1:
				for w: String in WHERE_WORDS:
					out.append({"kind": "keyword", "text": w})
		"project", "distinct":
			for c: String in columns:
				out.append({"kind": "column", "text": c})
		"summarize":
			if words.size() == 1:
				out.append({"kind": "keyword", "text": "count()"})
			elif words.size() == 2:
				out.append({"kind": "keyword", "text": "by"})
			else:
				for c: String in columns:
					out.append({"kind": "column", "text": c})
		"order", "sort":
			if words.size() == 1:
				out.append({"kind": "keyword", "text": "by"})
			else:
				for c: String in columns:
					out.append({"kind": "column", "text": c})
				if words.size() > 2:
					for w: String in ORDER_WORDS:
						out.append({"kind": "keyword", "text": w})
		_:
			# An operator being typed straight after "|", e.g. "| wh".
			if words.size() == 0:
				for o: String in OPERATORS:
					out.append({"kind": "operator", "text": o})
	return _filter(out, prefix)


## Keeps suggestions that start with the prefix first, then ones that contain it
## (so "user" finds UserPrincipalName and "princ" finds it too). Case is ignored.
## An exact, complete match is dropped: there is nothing left to complete.
static func _filter(items: Array, prefix: String) -> Array:
	if prefix == "":
		return items
	var p := prefix.to_lower()
	var starts: Array = []
	var contains: Array = []
	for item: Dictionary in items:
		var t := (item.text as String).to_lower()
		if t == p:
			continue
		if t.begins_with(p):
			starts.append(item)
		elif t.contains(p):
			contains.append(item)
	return starts + contains


## Columns of the table named at the start of the query (case-insensitive).
static func _columns_for(text: String, tables: Dictionary) -> Array:
	var first := text.strip_edges().split("|", true, 1)[0].strip_edges()
	for t: String in tables.keys():
		if t.to_lower() == first.to_lower():
			return tables[t].columns
	return []


static func _trailing_word(text: String) -> String:
	var i := text.length()
	while i > 0:
		var c := text[i - 1]
		if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "_":
			i -= 1
		else:
			break
	return text.substr(i)


static func _inside_string(text: String) -> bool:
	var quote := ""
	var i := 0
	while i < text.length():
		var c := text[i]
		if quote != "":
			if c == "\\":
				i += 2
				continue
			if c == quote:
				quote = ""
		elif c == "\"" or c == "'":
			quote = c
		i += 1
	return quote != ""
