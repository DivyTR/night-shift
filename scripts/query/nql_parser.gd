class_name NqlParser
extends RefCounted
## Parses NQL text into a query plan (plain Dictionaries, easy to inspect and test).
##
## Grammar (v0):
##   query      := TABLE ( "|" operator )*
##   operator   := "where" expr
##               | "project" name ("," name)*
##               | ("take" | "limit") NUMBER
##               | ("order" | "sort") "by" name ("asc" | "desc")?
##               | "distinct" name ("," name)*
##               | "count"
##               | "summarize" "count" "(" ")" ("by" name ("," name)*)?
##   expr       := and_expr ("or" and_expr)*
##   and_expr   := unary ("and" unary)*
##   unary      := "not" unary | "(" expr ")" | comparison
##   comparison := name OP literal | name "in" "(" literal ("," literal)* ")"
##   OP         := == != =~ > < >= <= contains startswith
##
## Plan shape: {"table": String, "ops": [ {"kind": ..., ...}, ... ]}
## Expressions: {"type": "or"/"and", "left", "right"} | {"type": "not", "expr"}
##            | {"type": "cmp", "op", "column", "value"} | {"type": "in", "column", "values"}

const Lexer := preload("res://scripts/query/nql_lexer.gd")
const T := Lexer.T

const OPERATORS := ["where", "project", "take", "limit", "order", "sort", "distinct", "count", "summarize"]
const WORD_OPS := ["contains", "startswith"]

var _tokens: Array = []
var _i := 0


## Returns {"plan": Dictionary, "error": String}. error is "" on success.
static func parse(src: String) -> Dictionary:
	if src.strip_edges() == "":
		return {"plan": {}, "error": "The query is empty. Start with a table name, for example: SigninLogs | take 10"}
	var lexed: Dictionary = Lexer.tokenize(src)
	if lexed.error != "":
		return {"plan": {}, "error": lexed.error}
	var p := new()
	p._tokens = lexed.tokens
	return p._parse_query()


func _parse_query() -> Dictionary:
	var first: Dictionary = _peek()
	if first.type != T.IDENT:
		return _fail("A query starts with a table name", first)
	if (first.value as String).to_lower() in OPERATORS:
		return _fail("A query starts with a table name, not '%s'" % first.value, first)
	_advance()
	var plan := {"table": first.value, "ops": []}
	while _peek().type == T.PIPE:
		_advance()
		var op: Dictionary = _parse_operator()
		if op.has("error"):
			return {"plan": {}, "error": op.error}
		plan.ops.append(op)
	var tail: Dictionary = _peek()
	if tail.type != T.EOF:
		return _fail("Expected '|' or end of query", tail)
	return {"plan": plan, "error": ""}


func _parse_operator() -> Dictionary:
	var tok: Dictionary = _peek()
	if tok.type != T.IDENT:
		return _op_err("Expected an operator after '|' (where, project, take, order by, distinct, count, summarize)", tok)
	var word := (tok.value as String).to_lower()
	match word:
		"where":
			_advance()
			var expr: Dictionary = _parse_or()
			if expr.has("error"):
				return expr
			return {"kind": "where", "expr": expr}
		"project":
			_advance()
			var cols: Dictionary = _parse_name_list()
			if cols.has("error"):
				return cols
			return {"kind": "project", "columns": cols.names}
		"distinct":
			_advance()
			var dcols: Dictionary = _parse_name_list()
			if dcols.has("error"):
				return dcols
			return {"kind": "distinct", "columns": dcols.names}
		"take", "limit":
			_advance()
			var num: Dictionary = _peek()
			if num.type != T.NUMBER or typeof(num.value) != TYPE_INT or num.value < 0:
				return _op_err("'%s' needs a whole number, for example: take 20" % word, num)
			_advance()
			return {"kind": "take", "count": num.value}
		"order", "sort":
			_advance()
			var by: Dictionary = _peek()
			if by.type != T.IDENT or (by.value as String).to_lower() != "by":
				return _op_err("Expected 'by' after '%s', for example: order by TimeGenerated desc" % word, by)
			_advance()
			var col: Dictionary = _peek()
			if col.type != T.IDENT:
				return _op_err("Expected a column name after 'by'", col)
			_advance()
			var descending := true  # KQL's default sort order is descending.
			var dir: Dictionary = _peek()
			if dir.type == T.IDENT and (dir.value as String).to_lower() in ["asc", "desc"]:
				descending = (dir.value as String).to_lower() == "desc"
				_advance()
			return {"kind": "order", "column": col.value, "descending": descending}
		"count":
			_advance()
			return {"kind": "count"}
		"summarize":
			_advance()
			var fn: Dictionary = _peek()
			if fn.type != T.IDENT or (fn.value as String).to_lower() != "count":
				return _op_err("summarize supports count(), for example: summarize count() by Country", fn)
			_advance()
			if _peek().type != T.LPAREN:
				return _op_err("Expected '(' after count, as in count()", _peek())
			_advance()
			if _peek().type != T.RPAREN:
				return _op_err("count() takes nothing between the brackets", _peek())
			_advance()
			var by_cols: Array = []
			if _is_word(_peek(), "by"):
				_advance()
				var names: Dictionary = _parse_name_list()
				if names.has("error"):
					return names
				by_cols = names.names
			return {"kind": "summarize", "by": by_cols}
		_:
			return _op_err("Unknown operator '%s'. Available: where, project, take, order by, distinct, count, summarize" % tok.value, tok)


func _parse_name_list() -> Dictionary:
	var names: Array = []
	while true:
		var t: Dictionary = _peek()
		if t.type != T.IDENT:
			return _op_err("Expected a column name", t)
		names.append(t.value)
		_advance()
		if _peek().type == T.COMMA:
			_advance()
		else:
			break
	return {"names": names}


func _parse_or() -> Dictionary:
	var left: Dictionary = _parse_and()
	if left.has("error"):
		return left
	while _is_word(_peek(), "or"):
		_advance()
		var right: Dictionary = _parse_and()
		if right.has("error"):
			return right
		left = {"type": "or", "left": left, "right": right}
	return left


func _parse_and() -> Dictionary:
	var left: Dictionary = _parse_unary()
	if left.has("error"):
		return left
	while _is_word(_peek(), "and"):
		_advance()
		var right: Dictionary = _parse_unary()
		if right.has("error"):
			return right
		left = {"type": "and", "left": left, "right": right}
	return left


func _parse_unary() -> Dictionary:
	var t: Dictionary = _peek()
	if _is_word(t, "not"):
		_advance()
		var inner: Dictionary = _parse_unary()
		if inner.has("error"):
			return inner
		return {"type": "not", "expr": inner}
	if t.type == T.LPAREN:
		_advance()
		var e: Dictionary = _parse_or()
		if e.has("error"):
			return e
		if _peek().type != T.RPAREN:
			return _op_err("Expected ')'", _peek())
		_advance()
		return e
	return _parse_comparison()


func _parse_comparison() -> Dictionary:
	var col: Dictionary = _peek()
	if col.type != T.IDENT:
		return _op_err("Expected a column name in the condition", col)
	_advance()
	var op_tok: Dictionary = _peek()
	var op := ""
	if op_tok.type == T.OP:
		op = op_tok.value
	elif op_tok.type == T.IDENT and (op_tok.value as String).to_lower() in WORD_OPS:
		op = (op_tok.value as String).to_lower()
	elif _is_word(op_tok, "in"):
		_advance()
		return _parse_in_list(col.value)
	else:
		return _op_err("Expected a comparison after '%s' (==, !=, =~, >, <, >=, <=, contains, startswith, in)" % col.value, op_tok)
	_advance()
	var lit: Dictionary = _parse_literal()
	if lit.has("error"):
		return lit
	return {"type": "cmp", "op": op, "column": col.value, "value": lit.value}


func _parse_in_list(column: String) -> Dictionary:
	if _peek().type != T.LPAREN:
		return _op_err("Expected '(' after 'in', for example: Country in (\"GB\", \"PT\")", _peek())
	_advance()
	var values: Array = []
	while true:
		var lit: Dictionary = _parse_literal()
		if lit.has("error"):
			return lit
		values.append(lit.value)
		if _peek().type == T.COMMA:
			_advance()
		else:
			break
	if _peek().type != T.RPAREN:
		return _op_err("Expected ')' to close the 'in' list", _peek())
	_advance()
	return {"type": "in", "column": column, "values": values}


func _parse_literal() -> Dictionary:
	var t: Dictionary = _peek()
	if t.type == T.STRING or t.type == T.NUMBER:
		_advance()
		return {"value": t.value}
	if t.type == T.IDENT and (t.value as String).to_lower() in ["true", "false"]:
		_advance()
		return {"value": (t.value as String).to_lower() == "true"}
	if t.type == T.IDENT:
		return _op_err("Expected a value; put text in quotes, for example \"%s\"" % t.value, t)
	return _op_err("Expected a value (text in quotes, a number, true or false)", t)


func _peek() -> Dictionary:
	return _tokens[_i]


func _advance() -> void:
	if _i < _tokens.size() - 1:
		_i += 1


static func _is_word(t: Dictionary, word: String) -> bool:
	return t.type == T.IDENT and (t.value as String).to_lower() == word


static func _describe(t: Dictionary) -> String:
	if t.type == T.EOF:
		return "end of query"
	return "'%s'" % str(t.value)


static func _op_err(msg: String, t: Dictionary) -> Dictionary:
	return {"error": "%s (found %s at column %d)" % [msg, _describe(t), t.pos + 1]}


static func _fail(msg: String, t: Dictionary) -> Dictionary:
	return {"plan": {}, "error": _op_err(msg, t).error}
