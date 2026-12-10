class_name NqlLexer
extends RefCounted
## Turns NQL query text into tokens.
## A token is a Dictionary: {"type": T, "value": Variant, "pos": int} (pos is 0-based).

enum T { IDENT, STRING, NUMBER, PIPE, COMMA, LPAREN, RPAREN, OP, EOF }

const TYPE_NAMES := {
	T.IDENT: "name",
	T.STRING: "text in quotes",
	T.NUMBER: "number",
	T.PIPE: "|",
	T.COMMA: ",",
	T.LPAREN: "(",
	T.RPAREN: ")",
	T.OP: "operator",
	T.EOF: "end of query",
}

const TWO_CHAR_OPS := ["==", "!=", ">=", "<=", "=~"]
const ONE_CHAR_OPS := [">", "<"]


## Returns {"tokens": Array, "error": String}. error is "" on success.
static func tokenize(src: String) -> Dictionary:
	var tokens: Array = []
	var i := 0
	var n := src.length()
	while i < n:
		var c := src[i]
		if c == " " or c == "\t" or c == "\n" or c == "\r":
			i += 1
			continue
		# Line comments: // ...
		if c == "/" and i + 1 < n and src[i + 1] == "/":
			while i < n and src[i] != "\n":
				i += 1
			continue
		var start := i
		if c == "|":
			tokens.append(_tok(T.PIPE, "|", start))
			i += 1
		elif c == ",":
			tokens.append(_tok(T.COMMA, ",", start))
			i += 1
		elif c == "(":
			tokens.append(_tok(T.LPAREN, "(", start))
			i += 1
		elif c == ")":
			tokens.append(_tok(T.RPAREN, ")", start))
			i += 1
		elif c == "\"" or c == "'":
			var quote := c
			i += 1
			var text := ""
			var closed := false
			while i < n:
				var ch := src[i]
				if ch == "\\" and i + 1 < n:
					text += src[i + 1]
					i += 2
					continue
				if ch == quote:
					closed = true
					i += 1
					break
				text += ch
				i += 1
			if not closed:
				return _err("Text starting at column %d has no closing %s" % [start + 1, quote])
			tokens.append(_tok(T.STRING, text, start))
		elif _is_digit(c) or (c == "-" and i + 1 < n and _is_digit(src[i + 1])):
			i += 1
			while i < n and (_is_digit(src[i]) or src[i] == "."):
				i += 1
			var num_text := src.substr(start, i - start)
			if not num_text.is_valid_float():
				return _err("'%s' at column %d is not a valid number" % [num_text, start + 1])
			var value: Variant = num_text.to_int() if num_text.is_valid_int() else num_text.to_float()
			tokens.append(_tok(T.NUMBER, value, start))
		elif _is_ident_start(c):
			i += 1
			while i < n and _is_ident_char(src[i]):
				i += 1
			tokens.append(_tok(T.IDENT, src.substr(start, i - start), start))
		elif i + 1 < n and src.substr(i, 2) in TWO_CHAR_OPS:
			tokens.append(_tok(T.OP, src.substr(i, 2), start))
			i += 2
		elif c in ONE_CHAR_OPS:
			tokens.append(_tok(T.OP, c, start))
			i += 1
		elif c == "=":
			return _err("Single '=' at column %d: use '==' to compare" % [start + 1])
		else:
			return _err("Unexpected character '%s' at column %d" % [c, start + 1])
	tokens.append(_tok(T.EOF, "", n))
	return {"tokens": tokens, "error": ""}


static func _tok(type: int, value: Variant, pos: int) -> Dictionary:
	return {"type": type, "value": value, "pos": pos}


static func _err(msg: String) -> Dictionary:
	return {"tokens": [], "error": msg}


static func _is_digit(c: String) -> bool:
	return c >= "0" and c <= "9"


static func _is_ident_start(c: String) -> bool:
	return (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or c == "_"


static func _is_ident_char(c: String) -> bool:
	return _is_ident_start(c) or _is_digit(c)
