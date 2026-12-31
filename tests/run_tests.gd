extends SceneTree

## Headless CLI unit test runner:
##   godot --headless --path /Users/jinhuqi/Documents/GitHub/EndlessBlade --script res://tests/run_tests.gd

class Runner:
	extends RefCounted
	var passed: int = 0
	var failed: int = 0

	func expect(cond: bool, msg: String) -> void:
		if cond:
			passed += 1
		else:
			failed += 1
			push_error("ASSERTION FAILED: " + msg)
			printerr("FAIL: " + msg)

func _initialize() -> void:
	var runner := Runner.new()
	TestGesturesAndRunes.run(runner)
	TestCombatEngine.run(runner)
	TestProgressionAndSave.run(runner)

	print("=========================================")
	print("EndlessBlade Headless Tests: %d passed, %d failed" % [runner.passed, runner.failed])
	print("=========================================")
	quit(0 if runner.failed == 0 else 1)
