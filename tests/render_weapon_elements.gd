extends "res://tests/test_element_exchange.gd"

## Full-speed Metal replay of the same inputs, optionally with --write-movie.
var output := ""

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or not args[0].is_absolute_path() \
			or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		push_error("Expected native renderer and -- /absolute/capture/directory")
		quit(1)
		return
	output = args[0]
	recording = true
	await super._run()

func _frame() -> void:
	await RenderingServer.frame_post_draw

func _snap(label: String) -> void:
	super._snap(label)
	if root.get_texture().get_image().save_png(output.path_join(label + ".png")) != OK:
		push_error("Failed to capture " + label)
		failed += 1
	print("%04d  %s  HP %d : %d" % [Engine.get_frames_drawn(), label, game.combat.player_hp, game.combat.enemy_hp])
