extends "res://tests/test_journey_fx.gd"

## godot --fixed-fps 60 --disable-render-loop --resolution 1280x720 \
##   --script res://tests/render_journey_fx.gd -- /private/tmp/eb_journey [portal_well ...]
## Real engine frames from the same in-memory fixture as the headless checks.
## Optional 'sequence' saves all frames; by default only five beats per take.
var output: String
var all_frames := false
var film := Image.new()
var rows := 0
var frame_no := 0

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or not args[0].is_absolute_path() \
			or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		push_error("Expected the native renderer and -- /absolute/output [sequence] [ids]")
		quit(1)
		return
	output = args[0]
	args.remove_at(0)
	all_frames = args.has("sequence")
	if all_frames:
		args.remove_at(args.find("sequence"))
	root.unresizable = true
	root.add_child(game)
	await physics_frame
	await process_frame
	await process_frame
	for id: String in START:
		if not game.items.has(id) or not args.is_empty() and not args.has(id):
			continue
		var item := game.position_at(id)
		await process_frame
		await process_frame
		var fx := game.fx
		var marks: Array[float]
		if item.kind == Kind.PORTAL:
			fx.travel(item, game.player.global_position, item.payload.dest)
			var at := fx._approach
			var out := at + fx._ride
			marks = [at * 0.24, at * 0.85, at + fx._ride * 0.29, at + fx._ride * 0.72, out + fx._walk_off * 0.43]
		else:
			fx.collect(item)
			item.mark_consumed()
			match item.kind:
				Kind.CHEST: marks = [0.08, 0.36, 0.65, 0.98, 1.39]
				Kind.POTION: marks = [0.08, 0.26, 0.47, 0.69, 0.88]
				_: marks = [0.065, 0.19, 0.35, 0.57, 0.74]
		var beat := 0
		for frame in 390:
			await process_frame
			var elapsed := frame / 60.0
			var capture := beat < marks.size() and elapsed >= marks[beat]
			if all_frames or capture:
				_snap(id, beat if capture else -1)
			if capture:
				beat += 1
			if not fx.travelling and fx._loot.is_empty():
				break
		_expect(beat == marks.size(), id + ": photographed the full interaction")
		print(id, "  ", game.sfx.cues)
		rows += 1
		if rows == 4:
			_save_strip(id)
	if rows > 0:
		_save_strip("last")
	game.free()
	await process_frame
	quit(1 if failed else 0)

func _snap(id: String, beat: int) -> void:
	if not RenderingServer.render_loop_enabled:
		RenderingServer.force_draw(false, 1.0 / 60.0)
	var image := root.get_texture().get_image()
	if all_frames:
		var path := "take%05d.jpg" % frame_no
		_expect(image.save_jpg(output.path_join(path), 0.94) == OK, path)
		frame_no += 1
	if beat < 0:
		return
	var name := "%s-%d.png" % [id, beat]
	_expect(image.save_png(output.path_join(name)) == OK, name)
	var h := roundi(384.0 * image.get_height() / image.get_width())
	image.resize(384, h, Image.INTERPOLATE_LANCZOS)
	if film.is_empty():
		film = Image.create_empty(5 * 384, 4 * h, false, image.get_format())
	film.blit_rect(image, Rect2i(0, 0, 384, h), Vector2i(384 * beat, rows * h))

func _save_strip(label: String) -> void:
	if rows < 4:
		film.crop(film.get_width(), roundi(rows * film.get_height() / 4.0))
	_expect(film.save_png(output.path_join("strip-" + label + ".png")) == OK, label + ": saved contact strip")
	film = Image.new()
	rows = 0
