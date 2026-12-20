extends SceneTree
## Minimal headless test runner (no addon needed).
## Usage: godot --headless --path . -s res://tests/run_tests.gd
## Runs every method starting with "test_" in every tests/test_*.gd file.
## Exits with code 1 if any test fails. TEST_ONLY=text runs only the tests whose name contains it.

const TEST_DIR := "res://tests"


func _init() -> void:
	# Wait one frame so the scene tree is ready for UI tests.
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var files: Array[String] = []
	for f in DirAccess.get_files_at(TEST_DIR):
		if f.begins_with("test_") and f.ends_with(".gd"):
			files.append(f)
	files.sort()
	var passed := 0
	var failed := 0
	var only := OS.get_environment("TEST_ONLY")
	for f in files:
		var script: GDScript = load(TEST_DIR.path_join(f))
		# A file with a parse error must fail loudly, not be skipped.
		if script == null or not script.can_instantiate():
			failed += 1
			print("  FAIL  %s (could not load: parse error?)" % f)
			continue
		for m in script.get_script_method_list():
			var name: String = m.name
			if not name.begins_with("test_") or (only != "" and not name.contains(only)):
				continue
			var suite: Object = script.new()
			if suite.has_method("setup"):
				suite.setup(self)
			# await works for both plain tests and tests that await frames.
			await suite.call(name)
			var failures: Array = suite.failures
			if failures.is_empty():
				passed += 1
				print("  PASS  %s::%s" % [f, name])
			else:
				failed += 1
				print("  FAIL  %s::%s" % [f, name])
				for msg in failures:
					print("        - %s" % msg)
			if suite.has_method("teardown"):
				suite.teardown()
	print("\n%d passed, %d failed" % [passed, failed])
	preload("res://scripts/audio/audio.gd").shutdown()
	await process_frame  # let the audio server drop its last playbacks
	quit(1 if failed > 0 else 0)
