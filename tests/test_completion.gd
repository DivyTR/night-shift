extends "res://tests/test_base.gd"
## Tests for query autocomplete suggestions.

const Completion := preload("res://scripts/query/nql_completion.gd")

var tables := {
	"SigninLogs": {"columns": ["TimeGenerated", "UserPrincipalName", "IPAddress", "Country", "ResultDescription"]},
	"Devices": {"columns": ["DeviceId", "DeviceName", "Owner"]},
}


func _texts(text: String) -> Array:
	return Completion.suggest(text, tables).map(func(s): return s.text)


func test_tables_at_start() -> void:
	check_eq(_texts(""), ["SigninLogs", "Devices"], "all tables when empty")
	check_eq(_texts("dev"), ["Devices"], "prefix match ignores case")
	check_eq(_texts("logs"), ["SigninLogs"], "substring match")


func test_operators_after_pipe() -> void:
	check(_texts("SigninLogs | ").has("where"), "operators after pipe")
	check_eq(_texts("SigninLogs | wh"), ["where"], "operator prefix")
	check_eq(_texts("SigninLogs | ord"), ["order by"], "order by")


func test_columns_in_where() -> void:
	check_eq(_texts("SigninLogs | where user"), ["UserPrincipalName"], "user -> UserPrincipalName")
	check_eq(_texts("signinlogs | where princ"), ["UserPrincipalName"], "substring, lower-case table")
	check(_texts("SigninLogs | where ").has("Country"), "all columns after where")
	check(not _texts("SigninLogs | where ").has("and"), "no keywords straight after where")
	check(_texts('SigninLogs | where Country == "PT" ').has("and"), "keywords after a condition")


func test_prefix_matches_come_first() -> void:
	# "ip" is a prefix of IPAddress and a substring of UserPrincipalName and ResultDescription.
	check_eq(_texts("SigninLogs | project ip"), ["IPAddress", "UserPrincipalName", "ResultDescription"], "prefix before substring")


func test_columns_follow_the_table() -> void:
	check_eq(_texts("Devices | project own"), ["Owner"], "Devices columns")
	check_eq(_texts("Devices | project user"), [], "no SigninLogs columns for Devices")
	check_eq(_texts("Nope | project user"), [], "unknown table: no columns")


func test_order_by() -> void:
	check_eq(_texts("SigninLogs | order "), ["by"], "by after order")
	check(_texts("SigninLogs | order by ").has("TimeGenerated"), "columns after order by")
	check(_texts("SigninLogs | order by TimeGenerated ").has("desc"), "direction after column")


func test_no_suggestions_inside_text() -> void:
	check_eq(_texts('SigninLogs | where Country == "us'), [], "inside quotes")
	check(not _texts('SigninLogs | where City == "a|b" | ').is_empty(), "pipe inside quotes is not a pipe... after closing")


func test_exact_match_is_not_suggested() -> void:
	check_eq(_texts("SigninLogs | where Country"), [], "already complete")


func test_summarize_suggestions() -> void:
	var tables := {"SigninLogs": {"columns": ["Country", "City"], "rows": []}}
	var texts := func(t: String) -> Array: return Completion.suggest(t, tables).map(func(x): return x.text)
	check(texts.call("SigninLogs | summ").has("summarize"), "summarize is an operator")
	check(texts.call("SigninLogs | summarize ").has("count()"), "then count()")
	check(texts.call("SigninLogs | summarize count() ").has("by"), "then by")
	check(texts.call("SigninLogs | summarize count() by ").has("Country"), "then columns")
