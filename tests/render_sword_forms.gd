extends "res://tests/test_sword_forms.gd"

## godot --path . --fixed-fps 60 --write-movie /tmp/forms.avi \
##   --log-file /tmp/forms.log --script res://tests/render_sword_forms.gd -- /tmp/forms
const Visibility := preload("res://tests/test_guard_readability.gd")
var output := ""

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or not args[0].is_absolute_path() \
			or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		push_error("Need a native renderer and an absolute output directory")
		quit(1)
		return
	output = args[0]
	native = true
	await super._run()

func _frame() -> void:
	await RenderingServer.frame_post_draw

func _mark(label: String) -> void:
	super._mark(label)
	var key := opponent.trim_suffix("_paladin") + "-" + label
	var camera := game.cam_director.camera
	var size := root.get_visible_rect().size
	if label.begins_with("tell"):
		var outline := Visibility.shield_outline(game.player_rig, camera)
		var points := Visibility.edge_visibility(game.player_rig, game._active_enemy_rig, camera, size, outline)
		_expect(points.x >= 3, "%s: only %d/5 samples visible above the held guard" % [key, points.x])
	if label in ["start", "contact", "recoil", "fall", "ground"]:
		for actor: EBSkinnedRig in [game.player_rig, game._active_enemy_rig]:
			var neck := actor.to_global(actor._bone_local_xform("Head").origin)
			var at := camera.unproject_position(neck) / size
			_expect(camera.is_position_in_frustum(neck) and Rect2(0.035, 0.09, 0.93, 0.82).has_point(at),
				"%s: %s head outside the visible action at %s" % [key, actor._model_key, at])
	if root.get_texture().get_image().save_png(output.path_join(key + ".png")) != OK:
		failed += 1
		push_error("Could not save " + key)
	print("%04d  %s" % [Engine.get_frames_drawn(), key])
