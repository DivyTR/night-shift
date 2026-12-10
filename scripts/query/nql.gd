class_name Nql
extends RefCounted
## Entry point for the Night Shift Query Language (NQL), a small KQL-inspired language.
## It borrows KQL's pipe style but does not claim compatibility with it.

const Parser := preload("res://scripts/query/nql_parser.gd")
const Executor := preload("res://scripts/query/nql_executor.gd")


## Parses and runs a query. Same result shape as NqlExecutor.execute().
static func run(query: String, tables: Dictionary) -> Dictionary:
	var parsed: Dictionary = Parser.parse(query)
	if parsed.error != "":
		return Executor._error(parsed.error)
	return Executor.execute(parsed.plan, tables)
