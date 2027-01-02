extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://tests/test_title_screen.gd
const Main := preload("res://src/main.gd")
const Title := preload("res://src/ui/title_screen.gd")
const Film := preload("res://src/world/prologue.gd")

class ReadOnly extends EBSaveManager:
	var writes := 0

	func save_slot(_i: int, _p: EBProgression) -> bool:
		writes += 1
		return false

	func remember_slot(_i: int) -> bool:
		writes += 1
		return false

	func delete_slot(_i: int) -> bool:
		writes += 1
		return false

var game: Main
var title: Title
var saves: ReadOnly
var tmp: DirAccess
var picks := []
var checks := 0
var failed := 0
var _pending_mix: Array[WeakRef] = []

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		push_error(label)

func _boot(muted: bool, fixture := "test") -> void:
	tmp = DirAccess.create_temp("eb-title")
	assert(tmp and not tmp.get_current_dir().is_empty())
	var disk := EBSaveManager.new(tmp.get_current_dir())
	var profile := EBProgression.new()
	profile.slot_name = "守砚" if fixture == "test" else "照夜"
	profile.level = 12
	profile.castle_state.current_room = "long_bridge"
	profile.castle_state.defeated_rooms = ["enc_entry_guard", "gate_entry", "enc_courtyard", "gate_courtyard"]
	profile.prologue_completed = true
	if fixture == "tour":
		for id in ["arm_iron", "hlm_scout_visor", "wpn_steel_edge", "shd_steel_kite"]:
			profile.owned_items.append(id)
			profile.equipped[EBItemCatalog.get_item(id).slot] = id
	if fixture != "fresh":
		_expect(disk.save_slot(0, profile), "Seed an old character outside user://")
	if fixture == "test":
		_corrupt(disk.slot_path(2))
	saves = ReadOnly.new(tmp.get_current_dir())
	game = Main.new()
	game._settings.muted = muted
	game.save_manager = saves
	root.add_child(game)
	game.set_physics_process(false)
	game.hud.hide()
	game.player.exploration_enabled = false
	game.input_router.set_mode(EBInputRouter.Mode.MENU)

func _corrupt(path: String) -> void:
	var broken := FileAccess.open(path, FileAccess.WRITE)
	broken.store_string("{")
	broken.close()

func _open() -> void:
	title = Title.new()
	game.add_child(title)
	title.chosen.connect(func(slot: int, hero_name: String, replay: bool): picks.append([slot, hero_name, replay]))
	title.setup(game)

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.keycode = code
		root.push_input(event, true)

func _touch(at: Vector2, down: bool, finger := 1) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = down
	root.push_input(event, true)

func _tap(button: Control) -> void:
	var at := button.get_global_rect().get_center()
	_touch(at, true)
	_touch(at, false)

func _click(button: Control) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)

func _run() -> void:
	_boot(true)
	await process_frame
	var original := game.progression.to_dict()
	var camera := game.cam_director.camera
	var pose := camera.global_transform
	var hero := game.player.global_transform
	saves.last_load_error = "existing error"
	saves.recovered_backup = true
	_open()
	await process_frame
	_expect(title._slots[0].name == "守砚" and "长桥" in title._slots[0].info and not title._slots[1].taken
		and not title._slots[2].error.is_empty(), "Three previews, including a broken primary")
	_expect(saves.last_load_error == "existing error" and saves.recovered_backup, "Restore save-manager diagnostic flags")
	_expect(camera != root.get_camera_3d() and not game.player_rig.visible, "Use a private portrait double")
	var safe := Title.Stage.safe_rect(root, Vector2(2400, 1080), Rect2(140, 0, 2200, 1010))
	_expect(safe.position.x > 0 and safe.end.y < root.get_visible_rect().end.y, "Scale asymmetric phone insets")
	_click(title._choices[1])
	_expect(title._page == Title.Page.SLOTS and title._choices[2].disabled, "Mouse opens the slot list")
	_tap(title._choices[2])
	_expect(picks.is_empty() and title._page == Title.Page.SLOTS, "Broken slot is inert")
	_touch(title._choices[0].get_global_rect().get_center(), true)
	_touch(title._choices[1].get_global_rect().get_center(), false)
	_expect(title._page == Title.Page.SLOTS, "Dragging between slots does not select either")
	_tap(title._choices[1])
	_expect(title._page == Title.Page.NAME and title._editor.has_focus() and
		title._editor.get_theme_font("font").allow_system_fallback, "Native input, focus and font fallback")
	for bad in ["", "  ", "　", "1234567890123", "\t甲", "甲\n", "[b]", "<i>", "\u200b", "甲\u202e乙"]:
		_expect(Title.normalized_name(bad).is_empty(), "Reject invalid name: " + bad.c_escape())
	title._editor.text = "[markup]"
	_key(KEY_ENTER)
	_expect(picks.is_empty() and not title._warning.text.is_empty(), "Submit stays on an invalid name")
	title._editor.text = "　 金虎  "
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	_expect(picks == [[1, "金虎", false]], "Trim once and block duplicate accepts")
	title.show_error("保存失败")
	_expect(title._editor.text == "　 金虎  " and title._warning.text == "保存失败", "Retry without losing text")
	_tap(title._choices[0])
	_expect(picks.size() == 2 and picks.back() == [1, "金虎", false], "Retry after a failed write")
	title.show_error("保存失败")
	_key(KEY_ESCAPE)
	_tap(title._choices[0])
	_expect(title._page == Title.Page.JOURNEY and picks.size() == 2, "Selecting an old slot is only a preview")
	_tap(title._choices[2])
	_expect(title._editor.text == "守砚", "Prepopulate old name")
	title._editor.text = "甲乙丙丁戊己庚辛壬癸子丑"
	_click(title._choices[0])
	_expect(picks.back() == [0, title._editor.text, false], "Twelve code points may be renamed")
	title.show_error("保存失败")
	_key(KEY_ESCAPE)
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_expect(picks.back() == [0, "守砚", true], "Replay uses the persisted name, not canceled edits")
	title.dismiss()
	title.dismiss()
	_expect(not title.visible and root.get_camera_3d() == camera and camera.global_transform == pose
		and game.player_rig.visible and game.cam_director.is_processing(), "Synchronous title release")
	title.free()
	_test_other_slots()
	_test_films()
	_expect(game.progression.to_dict() == original and game.player.global_transform == hero and saves.writes == 0
		and FileAccess.get_file_as_string(saves.slot_path(2)) == "{", "No live character, position, or disk mutation")
	game.free()
	await process_frame
	# Headless fixed-fps can finish a whole skip sequence before the
	# dummy mixer consumes its stop commands. Observe weak handles only.
	var deadline := Time.get_ticks_msec() + 240
	while Time.get_ticks_msec() < deadline and _pending_mix.any(func(ref: WeakRef): return ref.get_ref() != null):
		await process_frame
	_expect(_pending_mix.all(func(ref: WeakRef): return ref.get_ref() == null), "Mixer released every short knock")
	print("Title and prologue: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)

func _test_other_slots() -> void:
	var disk := EBSaveManager.new(tmp.get_current_dir())
	var p := disk.load_slot(0)
	p.level = 20
	_expect(disk.save_slot(0, p), "Rotate a backup")
	_corrupt(disk.slot_path(0))
	game._active_slot = 2
	_open()
	_key(KEY_ENTER)
	_expect(title._page == Title.Page.SLOTS and title._cursor != 2 and title._choices[2].disabled,
		"A broken preferred character never offers Continue")
	_expect("备份" in title._slots[0].info and "12" in title._slots[0].info and
		FileAccess.get_file_as_string(saves.slot_path(0)) == "{", "Preview backup without repairing the primary")
	_tap(title._choices[1])
	_expect(title._editor.text == "", "Never prefill a new slot from a different character")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_expect(title._page == Title.Page.HOME and game.input_router.mode == EBInputRouter.Mode.MENU
		and not game.hud.is_any_overlay_open(), "Back cannot pause or open the hidden armory")
	title.dismiss()
	title.free()
	game._active_slot = 0

func _test_films() -> void:
	game.castle.step_torches(0.1, game.player.global_position)
	var lights := {}
	for node in game.castle.get_children():
		if node is Light3D:
			lights[node] = [node.visible, node.light_color, node.light_energy]
	var camera := root.get_camera_3d()
	var lens := [camera.global_transform, camera.fov, camera.attributes]
	var player := [game.player.global_transform, game.player_rig.transform, game.player_rig._weapon_key]
	var guard: EBSkinnedRig = game.castle.enemy_rigs.enc_entry_guard
	_expect(not guard.visible, "A replay starts after the guard was defeated")
	for method in ["intro", "sacrifice", "gatekeeper", "king_rise", "return", "pledge", "crown", "altar", "vault_open", "mech_drop", "mech_eject", "release", "space", "escape", "touch", "mouse", "api", "unmount"]:
		var chapter: String = method if Film.SCRIPT.has(method) else "intro"
		var film := Film.new()
		game.add_child(film)
		var result := {"calls": 0}
		film.finished.connect(func():
			result.calls += 1
			_expect(not film._sound.voice.playing and not film._sound._players.any(func(p): return p.playing)
				and not film._stage.visible, method + ": stop private sounds and hide doubles before signal")
			_expect(root.get_camera_3d() == camera and game.cam_director.is_processing()
				and [camera.global_transform, camera.fov, camera.attributes] == lens, method + ": restored eye before signal")
			_expect(game.player_rig.visible and not guard.visible and
				[game.player.global_transform, game.player_rig.transform, game.player_rig._weapon_key] == player,
				method + ": restored actors before signal")
			var clean := true
			for node in lights:
				clean = clean and lights[node] == [node.visible, node.light_color, node.light_energy]
			_expect(clean, method + ": restore all original light states before signal")
		)
		film.setup(game, chapter)
		_expect(root.get_camera_3d() != camera and not game.player_rig.visible and not guard.visible,
			method + ": start staging without changing encounter state")
		if method == "unmount":
			film._process(8.13)
			film.free()
			_expect(result.calls == 0 and root.get_camera_3d() == camera and game.player_rig.visible
				and game.cam_director.is_processing(), "External teardown mid-cutscene silently restores the world")
			continue
		if Film.SCRIPT.has(method):
			var seen := {}
			var named := false
			var seconds := 0.0
			for tick in 675:
				seen[film.shot] = true
				named = named or game.progression.slot_name in film._speaker.text or game.progression.slot_name in film._words.text
				if not tick and method == "intro":
					var tablets := film._props.tablets
					_expect(tablets.size() == 2 and _engraving(tablets[0]) == game.progression.slot_name
						and "第" in _engraving(tablets[1]), "Bloodline tablets engraved with player name")
				if not tick and method == "crown":
					_expect(film._props.console != null and film._props.hologram != null, "Throne console and 3D hologram built")
				if not tick and method == "altar":
					_expect(film._props.obelisk_blade != null and film._props.vault_gates.size() == 3, "Obelisk blade and three vault gates built")
				if not tick and method == "release":
					_expect(film._props.pod_fluids.size() == 7, "Seven rebirth stasis pods built")
				film._process(0.08)
				seconds += 0.08
				if result.calls:
					break
			_expect(seen.size() == Film.SCRIPT[method].size() and named, method + ": every shot and player name")
			_expect(result.calls == 1, method + ": natural completion")
			if method == "intro":
				_expect(seconds >= 14.0 and seconds < 18.0 and seen.has_all(["crest", "throne", "oath", "sentinel"]),
					"Opening length and throne standoff coverage")
			if method == "sacrifice":
				_expect(seconds >= 17.5 and seconds < 21.5 and seen.has_all(["disarm", "blade", "execute", "years", "gate"]),
					"First ancestor sacrifice and twenty-years title card")
			if method == "crown":
				_expect(seconds >= 16.5 and seconds < 20.0 and seen.has_all(["console", "hologram", "vision", "heir_next"]),
					"Sci-fi hologram twist coverage")
		else:
			film._process(_time_of("intro", "oath") + 0.65)
			_expect(film.shot == "oath", "Reach a moving shot before skipping")
			match method:
				"space": _key(KEY_SPACE)
				"escape": _key(KEY_ESCAPE)
				"touch":
					_touch(Vector2(64, 64), true)
					_touch(Vector2(64, 64), false)
					_expect(result.calls == 0, "Tapping the film is not a skip")
					_tap(film._skip)
				"mouse": _click(film._skip)
				"api": film.skip()
			_expect(result.calls == 1, method + ": skip")
		film.skip()
		_expect(result.calls == 1 and not film.is_processing() and not film._layer.visible, method + ": no late finish")
		film.free()
	_test_fast_replay(camera)

func _engraving(tablet: Node3D) -> String:
	for part in tablet.get_children():
		if part is Label3D:
			return part.text.replace("\n", "")
	return ""

func _time_of(chapter: String, key: String) -> float:
	var seconds := 0.0
	for take in Film.SCRIPT[chapter]:
		if take[0] == key:
			break
		seconds += take[1]
	return seconds

func _test_fast_replay(camera: Camera3D) -> void:
	var settings := game._settings.duplicate()
	var voice_state := [game.sfx.voice.taunt, game.sfx.voice.role, game.sfx.voice.stream]
	game._settings.subtitles = false
	game._settings.muted = false
	game._settings.effects = 25
	game.sfx.muted = false
	for chapter in ["intro", "sacrifice", "gatekeeper", "king_rise", "return", "pledge", "crown", "altar", "vault_open", "mech_drop", "mech_eject", "release", "intro"]:
		var film := Film.new()
		game.add_child(film)
		var result := {"calls": 0}
		film.finished.connect(func(): result.calls += 1)
		film.setup(game, chapter)
		if chapter == "intro":
			film._process(_time_of("intro", "oath") + 0.34)
			var tap := film._sound._players[0]
			_expect(tap.stream != null and is_equal_approx(tap.volume_db, linear_to_db(0.25) - 6.0),
				"The blade draw obeys the effects slider, with no stale earlier cue")
			if tap.has_stream_playback():
				_pending_mix.append(weakref(tap.get_stream_playback()))
			_expect(not film._words.text.is_empty(), "Essential speech survives dialogue captions off")
			game._settings.effects = 0
			film._process(0.18)
			_expect(not tap.playing and film._sound._next == 1, "Zero effects also silences an active cue")
			game._settings.effects = 25
		else:
			film._process(_time_of(chapter, Film.SCRIPT[chapter][-1][0]) + 0.4)
			_expect(film.shot == Film.SCRIPT[chapter][-1][0], chapter + ": seek across cuts in a single tick")
		film.skip()
		film.skip()
		film._process(90.0)
		_expect(result.calls == 1 and root.get_camera_3d() == camera and not film._sound.voice.playing
			and not film._sound._players.any(func(p): return p.playing or p.stream != null),
			chapter + ": repeated API skip leaves no sound or late signal")
		film.free()
	_expect(voice_state == [game.sfx.voice.taunt, game.sfx.voice.role, game.sfx.voice.stream],
		"Replays leave the gameplay voice assignment alone")
	game._settings = settings
	game.sfx.muted = settings.muted
