extends "res://tests/test_live_modes.gd"

## Native counterpart of the menu/arena test. Never read a real character.
var output := ""

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or not args[0].is_absolute_path() \
			or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		push_error("Expected native renderer and -- /absolute/path")
		quit(1)
		return
	output = args[0]
	await super._run()

func _view(label: String) -> void:
	var in_menu := game.hud.armory_menu.visible
	if in_menu:
		var motion := InputEventMouseMotion.new()
		motion.position = Vector2(2, 2)
		root.push_input(motion, true)
	# Let the model reveal and nav marker settle, never advance a live fight.
	for i in (12 if in_menu else 3):
		await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(output.path_join(label + ".png")) != OK:
		push_error("Failed capture: " + label)
		failed += 1
