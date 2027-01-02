extends "res://tests/test_title_screen.gd"

## godot --path . --resolution 1280x720 --fixed-fps 60 --disable-vsync \
##   --disable-render-loop --audio-driver Dummy --script res://tests/render_prologue.gd \
##   -- /private/tmp/eb-kin-shots [fresh|title|intro|gatekeeper|return|pledge|crown|release] [frames] [coverage] [starter]
var output: String
var frames: String
var first_tick := -1
var last_tick := -1
var coverage := false

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or not args[0].is_absolute_path() \
			or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		push_error("Use a native viewport and -- /absolute/output [chapter ...]")
		quit(1)
		return
	output = args[0]
	var selection := args.slice(1)
	coverage = selection.has("coverage")
	selection.erase("coverage")
	var starter := selection.has("starter")
	selection.erase("starter")
	if selection.has("frames"):
		selection.remove_at(selection.find("frames"))
		frames = output.path_join("frames")
		if DirAccess.make_dir_recursive_absolute(frames) != OK:
			quit(1)
			return
	root.unresizable = true
	if not RenderingServer.render_loop_enabled:
		process_frame.connect(func(): RenderingServer.force_draw.call_deferred(false, root.get_process_delta_time()))
		await process_frame
		await process_frame
	var fresh := selection.size() == 1 and selection.has("fresh")
	_boot(false, "fresh" if fresh else ("starter" if starter else "tour"))
	var before := game.progression.to_dict()
	if fresh:
		_open()
		await _frame(85)
		_mark("first")
		_key(KEY_ENTER)
		await _frame(61)
		_mark("empty")
		_tap(title._choices[0])
		await _frame(42)
		_mark("new")
		title.dismiss()
		title.queue_free()
	elif selection.is_empty() or "title" in selection:
		await _title_tour()
	for chapter in Film.SCRIPT:
		if selection.is_empty() or chapter in selection:
			await _shoot(chapter)
	_expect(game.progression.to_dict() == before and saves.writes == 0, "No player or save changes")
	await game.sfx.drain_for_close()
	game.free()
	await process_frame
	await process_frame
	if frames:
		print("Direct frames: %d-%d" % [first_tick, last_tick])
	print("Title capture: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)

func _frame(count := 1) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
		if not frames:
			continue
		var tick := Engine.get_process_frames()
		if first_tick < 0:
			first_tick = tick
		elif tick != last_tick + 1:
			_expect(false, "Missing frame %d -> %d" % [last_tick, tick])
		last_tick = tick
		if root.get_texture().get_image().save_jpg(frames.path_join("%06d.jpg" % tick), 0.965) != OK:
			_expect(false, "Write frame %d" % tick)
			quit(1)

func _mark(key: String) -> void:
	print("%04d  %s" % [Engine.get_process_frames(), key])
	_expect(root.get_texture().get_image().save_png(output.path_join(key + ".png")) == OK, key)

func _title_tour() -> void:
	_open()
	await _frame(144)
	_mark("title")
	_tap(title._choices[1])
	await _frame(90)
	_mark("slots")
	_tap(title._choices[1])
	await _frame(32)
	title._editor.text = "平"
	await _frame(13)
	title._editor.text = "平生"
	title._editor.caret_column = title._editor.text.length()
	await _frame(43)
	_mark("name")
	_key(KEY_ESCAPE)
	await _frame(24)
	_tap(title._choices[0])
	await _frame(68)
	_mark("journey")
	_tap(title._choices[2])
	await _frame(58)
	_mark("rename")
	_key(KEY_ESCAPE)
	_key(KEY_DOWN)
	await _frame(48)
	_tap(title._choices[1])
	_expect(picks == [[0, "照夜", true]], "Confirm replay")
	title.dismiss()
	title.queue_free()

func _shoot(chapter: String) -> void:
	var film := Film.new()
	game.add_child(film)
	film.setup(game, chapter)
	var seen := {}
	var details := {}
	print("%04d  %s-start" % [Engine.get_process_frames() + 1, chapter])
	for i in 3600:
		await _frame()
		if not film.is_processing():
			break
		var id: String = film.shot
		if id not in seen and film.shot_time >= film.duration * 0.56:
			seen[id] = true
			_mark(chapter + "-" + id)
		if coverage or id in ["crest", "throne", "sentinel", "blade", "execute", "years", "gate", "leap", "hologram", "insert_blade", "doors_open", "drop_in", "wreck", "emerge", "pods_die", "epilogue_card"]:
			var phases := [0.12, 0.29, 0.42, 0.69, 0.83, 0.94] if coverage else [0.12, 0.83]
			for phase: float in phases:
				var suffix := {0.12: "in", 0.83: "out"}.get(phase, "%02d" % roundi(100.0 * phase)) as String
				var key := chapter + "-" + id + "-" + suffix
				if not details.has(key) and film.shot_time >= film.duration * phase:
					details[key] = true
					_mark(key)
	_expect(not film.is_processing() and seen.size() == Film.SCRIPT[chapter].size(), chapter + " plays through")
	print("%04d  %s-end" % [Engine.get_process_frames(), chapter])
	film.queue_free()
