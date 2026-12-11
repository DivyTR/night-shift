extends "res://tests/test_base.gd"
## Unit tests for the NQL lexer, parser and executor.

const Nql := preload("res://scripts/query/nql.gd")
const Parser := preload("res://scripts/query/nql_parser.gd")
const Lexer := preload("res://scripts/query/nql_lexer.gd")

var tables := {
	"Events": {
		"columns": ["Time", "User", "Country", "Result", "Ok"],
		"rows": [
			{"_id": "e1", "Time": "2026-12-10T01:00:00Z", "User": "ann", "Country": "GB", "Result": 0, "Ok": true},
			{"_id": "e2", "Time": "2026-12-10T02:00:00Z", "User": "bob", "Country": "PT", "Result": 50126, "Ok": false},
			{"_id": "e3", "Time": "2026-12-10T03:00:00Z", "User": "Ann", "Country": "PT", "Result": 0, "Ok": true},
			{"_id": "e4", "Time": "2026-12-09T23:00:00Z", "User": "cat", "Country": "GB", "Result": 0, "Ok": true},
		],
	},
}


func _ids(q: String) -> Array:
	var r: Dictionary = Nql.run(q, tables)
	check(r.ok, "query should run: %s -> %s" % [q, r.error])
	return r.row_ids


func _error(q: String) -> String:
	var r: Dictionary = Nql.run(q, tables)
	check(not r.ok, "query should fail: %s" % q)
	return r.error


func test_lexer_basic_tokens() -> void:
	var r: Dictionary = Lexer.tokenize('T | where A >= 10 and B == "x y" // comment')
	check_eq(r.error, "", "no lex error")
	var types: Array = r.tokens.map(func(t): return t.type)
	var T = Lexer.T
	check_eq(types, [T.IDENT, T.PIPE, T.IDENT, T.IDENT, T.OP, T.NUMBER, T.IDENT, T.IDENT, T.OP, T.STRING, T.EOF], "token types")


func test_lexer_errors() -> void:
	check(Lexer.tokenize('T | where A == "open').error.contains("no closing"), "unterminated string")
	check(Lexer.tokenize("T | where A = 1").error.contains("=="), "single = hints at ==")
	check(Lexer.tokenize("T | where A == 1 ; ").error.contains("Unexpected character"), "bad char")


func test_table_only_returns_all_rows() -> void:
	check_eq(_ids("Events"), ["e1", "e2", "e3", "e4"], "all rows")


func test_where_equality_is_case_sensitive() -> void:
	check_eq(_ids('Events | where User == "ann"'), ["e1"], "== is case-sensitive")
	check_eq(_ids('Events | where User =~ "ann"'), ["e1", "e3"], "=~ ignores case")
	check_eq(_ids('Events | where User != "ann"'), ["e2", "e3", "e4"], "!=")


func test_where_numbers_and_timestamps() -> void:
	check_eq(_ids("Events | where Result > 0"), ["e2"], "numeric >")
	check_eq(_ids('Events | where Result == "50126"'), ["e2"], "numeric text compares as number")
	check_eq(_ids('Events | where Time >= "2026-12-10T02:00:00Z"'), ["e2", "e3"], "ISO timestamps compare as text")


func test_where_text_operators() -> void:
	check_eq(_ids('Events | where User contains "AN"'), ["e1", "e3"], "contains ignores case")
	check_eq(_ids('Events | where Time startswith "2026-12-09"'), ["e4"], "startswith")
	check_eq(_ids('Events | where Country in ("PT", "XX")'), ["e2", "e3"], "in list")


func test_boolean_logic_and_precedence() -> void:
	# and binds tighter than or
	check_eq(_ids('Events | where Country == "GB" or Country == "PT" and Result > 0'), ["e1", "e2", "e4"], "precedence")
	check_eq(_ids('Events | where (Country == "GB" or Country == "PT") and Result > 0'), ["e2"], "parentheses")
	check_eq(_ids('Events | where not Country == "GB"'), ["e2", "e3"], "not")
	check_eq(_ids("Events | where Ok == false"), ["e2"], "boolean literal")


func test_project_order_take() -> void:
	var r: Dictionary = Nql.run("Events | order by Time asc | project User, Time | take 2", tables)
	check(r.ok, r.error)
	check_eq(r.columns, ["User", "Time"], "projected columns")
	check_eq(r.rows, [["cat", "2026-12-09T23:00:00Z"], ["ann", "2026-12-10T01:00:00Z"]], "ordered and taken")
	check_eq(_ids("Events | order by Time | take 1"), ["e3"], "order by defaults to descending")


func test_distinct_and_count() -> void:
	var d: Dictionary = Nql.run("Events | distinct Country | order by Country asc", tables)
	check_eq(d.rows, [["GB"], ["PT"]], "distinct values")
	check_eq(d.row_ids, [], "distinct rows are not source records")
	var c: Dictionary = Nql.run('Events | where Country == "PT" | count', tables)
	check_eq(c.rows, [[2]], "count")
	check_eq(c.columns, ["Count"], "count column")


func test_names_are_case_insensitive() -> void:
	check_eq(_ids('events | where user == "bob"'), ["e2"], "lower-case table and column")
	check_eq(_ids('EVENTS | where COUNTRY in ("GB") | order by time asc | take 1'), ["e4"], "upper-case names")
	var r: Dictionary = Nql.run("events | project user, country | distinct COUNTRY", tables)
	check(r.ok, r.error)
	check_eq(r.columns, ["Country"], "results use the official column name")


func test_helpful_errors() -> void:
	check(_error("Nope").contains("Available tables"), "unknown table lists tables")
	check(_error("Events | project Missing").contains("Available columns"), "unknown column lists columns")
	check(_error("Events | where Us == 1").contains("Did you mean 'User'?"), "prefix suggestion")
	check(_error("Events | where try == 1").contains("Did you mean 'Country'?"), "substring suggestion")
	check(_error("Events | wher User == 1").contains("Unknown operator"), "unknown operator")
	check(_error("Events | where User == ann").contains("quotes"), "unquoted text hint")
	check(_error("Events | take -1").contains("whole number"), "take needs whole number")
	check(_error("Events | order Time").contains("'by'"), "order needs by")
	check(_error("").contains("empty"), "empty query")
	check(_error("where User == 1").contains("table name"), "must start with table")
	check(_error("Events | project User |").contains("operator"), "trailing pipe")


func test_parser_plan_shape() -> void:
	var p: Dictionary = Parser.parse('Events | where A == 1 and not B contains "x" | take 5')
	check_eq(p.error, "", "parses")
	check_eq(p.plan.table, "Events", "table")
	check_eq(p.plan.ops.size(), 2, "two operators")
	check_eq(p.plan.ops[0].expr.type, "and", "and at top")
	check_eq(p.plan.ops[0].expr.right.type, "not", "not on right")
	check_eq(p.plan.ops[1], {"kind": "take", "count": 5}, "take")


func test_summarize_counts_by_group() -> void:
	var tables := {"T": {"columns": ["City", "User"], "rows": [
		{"City": "Leeds", "User": "a", "_id": "r1"}, {"City": "York", "User": "b", "_id": "r2"},
		{"City": "Leeds", "User": "c", "_id": "r3"}]}}
	var r: Dictionary = Nql.run("T | summarize count() by City", tables)
	check(r.ok, "summarize runs: %s" % r.error)
	check_eq(r.columns, ["City", "count_"], "group column then count_")
	check_eq(r.rows, [["Leeds", 2], ["York", 1]], "one row per city, in order of first appearance")
	check_eq(r.row_ids, [], "summarised rows can't be pinned")
	var sorted: Dictionary = Nql.run("t | summarize count() by city | order by count_ asc", tables)
	check_eq(sorted.rows[0], ["York", 1], "names ignore case, and count_ can be sorted")
	check_eq(Nql.run("T | summarize count()", tables).rows, [[3]], "without by: one total")
	var bad: Dictionary = Nql.run("T | summarize sum(City)", tables)
	check(not bad.ok and bad.error.contains("count()"), "only count() is supported, and the error says so")
	check(not Nql.run("T | summarize count() by Nope", tables).ok, "unknown group column")
