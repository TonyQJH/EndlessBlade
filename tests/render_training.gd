extends "res://tests/test_training.gd"

## Native, save-free captures. Pass --resolution WIDTHxHEIGHT and
## --disable-render-loop --script res://tests/render_training.gd -- /absolute/output
var output := ""

func _tick() -> void:
	super()
	# Only the selected frames are drawn. Age short-lived glints and text
	# between them, so an old shield impact cannot follow us into a parry.
	for node in [panel.feedback, panel.shield, panel.arena._flash, panel._player, panel._enemy]:
		if node.is_processing():
			node._process(DT)

func _shot(key: String) -> void:
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	_check(image.save_png(output.path_join(key + ".png")) == OK, key)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path() or DisplayServer.get_name() == "headless" \
			or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		push_error("Use a native viewport and -- /absolute/output")
		quit(1)
		return
	output = args[0]
	root.unresizable = true
	if not RenderingServer.render_loop_enabled:
		process_frame.connect(func(): RenderingServer.force_draw.call_deferred(false, DT))
		await process_frame
		await process_frame
	await _mount()
	var guard := panel.shield.get_global_rect().get_center()
	_open(Step.GUARD)
	await _shot("guard")
	_touch(guard, true)
	_wait(func(): return lesson.battle.stats.blocks == 1, "Block physical cut")
	_touch(guard, false)
	_open(Step.FIRE)
	# A window losing focus is supposed to cancel held contacts. Keep
	# each hold inside a single simulation segment, not across a draw.
	await _shot("fire")
	_touch(guard, true)
	_wait(func(): return lesson.battle.stats.blocks == 2 and lesson.battle.stats.elemental_taken > 0, "Burn through guard")
	_touch(guard, false)
	await _shot("leak")
	_open(Step.DODGE)
	_advance(0.28)
	await _shot("dodge")
	_tap(panel.right)
	_open(Step.PARRY)
	_advance(0.63)
	await _shot("parry")
	_slash(Vector2.LEFT)
	_advance(0.28)
	_slash(Vector2.RIGHT)
	_advance(0.25)
	_slash(Vector2.LEFT)
	_advance(0.16)
	await _shot("counter")
	_advance(0.12)
	_slash(Vector2.RIGHT)
	_wait(func(): return lesson.step == Step.GEAR, "Three hits")
	_tap(panel.choices.shd_ember_ward)
	_advance(0.29)
	await _shot("gear")
	_tap(panel.confirm)
	_touch(guard, true)
	_wait(func(): return lesson.battle.stats.elemental_blocked > 0, "Guard with the ward")
	_touch(guard, false)
	await _shot("ward")
	_wait(func(): return not receipts.is_empty(), "Completed")
	_check(receipts == [true], "Full touch rehearsal")
	_intact()
	game.free()
	await process_frame
	print("Training capture %s: %d checks, %d failed" % [root.size, checks, failed])
	quit(1 if failed else 0)
