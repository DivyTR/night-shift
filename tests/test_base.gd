extends RefCounted
## Base class for test suites: collects failures instead of stopping at the first one.

var failures: Array[String] = []
var tree: SceneTree


func setup(t: SceneTree) -> void:
	tree = t


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func check_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual != expected:
		failures.append("%s: expected %s, got %s" % [msg, var_to_str(expected), var_to_str(actual)])
