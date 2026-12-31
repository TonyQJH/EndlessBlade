extends "res://tests/test_duel_integration.gd"

## Native voice + gesture review. Use --fixed-fps 60 --write-movie /tmp/duel.avi
## --script res://tests/render_exchanges.gd -- /tmp/duel-frames [ui]
## Stage just the approach, enemy chain and (in the last two shots) HP.
## Every subsequent defense, interrupt and counter is a viewport touch.
const Phase := EBTypes.CombatPhase
var output: String
var frame_no := 0

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or not args[0].is_absolute_path():
		push_error("Expected a native renderer and an absolute capture directory")
		quit(1)
		return
	output = args[0]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = args.has("ui")
	root.add_child(game)
	await physics_frame
	if args.has("ui"):
		await _interface()
	else:
		for id in ["iron_guard", "assassin", "iron_golem"]:
			for point in game.castle.interactables:
				if point.kind == EBInteractable.Kind.ENEMY and point.payload.enemy_id == id:
					await _exchange(point)
					break
	_expect(saves.writes.is_empty(), "The capture never writes a save")
	game.free()
	print("Exchanges: %d rendered frames, %d checks, %d failures" % [frame_no, checks, failed])
	quit(0 if failed == 0 else 1)

func _snap(key: String) -> void:
	var error := root.get_texture().get_image().save_png(output.path_join(key + ".png"))
	_expect(error == OK, key)
	print("%04d  %s" % [frame_no, key])

func _interface() -> void:
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "options")
	for i in 5:
		await RenderingServer.frame_post_draw
		frame_no += 1
	_snap("voice-settings")
	menu._tab_btns.codex.pressed.emit()
	await process_frame
	var book := menu._codex
	for id in ["assassin", "iron_golem"]:
		book.select_enemy(id, true)
		if id == "iron_golem":
			book._select_chain(1)
		var move := book.moves.find_custom(func(m: Dictionary): return m.get("opening", 0) != 0)
		book.strikes[move].pressed.emit()
		for i in 80:
			await RenderingServer.frame_post_draw
			frame_no += 1
			if book.preview._opening.visible and book.preview._opening.charge_ratio < 0.65:
				_snap(id + "-book")
				break
		_expect(book.preview._opening.visible, "Turntable shows " + id + " weak point")

func _cut(direction: float) -> void:
	var at := root.get_visible_rect().get_center()
	_touch(4, at, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 4
	drag.position = at + Vector2(180 * direction, 0)
	root.push_input(drag, true)
	_touch(4, drag.position, false)

func _exchange(point: EBInteractable) -> void:
	var id: String = point.payload.enemy_id
	var c := game.combat
	game.player.global_position = point.global_position + Vector3.BACK * 2.6
	game._begin_duel(point)
	if not game._in_combat:
		_expect(false, "No duel: " + id)
		return
	c._rng.seed = 3507
	c.enemy.chains = [c.enemy.chains[0 if id == "assassin" else 1]]
	if id != "iron_guard":
		c.enemy_stage = 2
		c.stage2_triggered = true
		c.enemy_hp = floori(c.enemy_max_hp / 3.0) + 50
	game.cam_director.duel_stage = c.enemy_stage
	game.cam_director._process(1.0)
	var held := false
	var cuts := 0
	var next_cut := 0
	var contact := false
	var inserted := false
	var pictured := false
	var reply := false
	var cue := ""
	var finish := -1
	print("%04d  %s start" % [frame_no, id])
	for frame in 600:
		await RenderingServer.frame_post_draw
		frame_no += 1
		if held and c.move_resolved:
			_touch(1, game.hud.get_shield_rect().get_center(), false)
			held = false
		if c.phase == Phase.ENEMY_WINDUP and not inserted:
			if c.opening_ratio() > 0.0 and c.opening_ratio() < 0.53:
				_snap(id + "-opening")
				_tap(game.hud._btn_stab)
				_expect(c.stats.stabs == 1, id + " accepts a touch inside the moving circle")
			elif c.phase_timer < 0.17 and not held and not c.current_move.get("opening", 0):
				if id == "assassin":
					if c.dodge_timer <= 0:
						_tap(game.hud._btn_dodge_l if c.current_move.dodge_safe == EBTypes.DodgeSide.LEFT else game.hud._btn_dodge_r)
				else:
					_touch(1, game.hud.get_shield_rect().get_center(), true)
					held = true
		if c.phase == Phase.BREAK_WINDOW:
			if game._impact_frozen and not contact:
				_snap(id + "-contact")
				contact = true
				next_cut = frame + 21
			elif contact and frame >= next_cut and not game._impact_frozen:
				if not cuts:
					_snap(id + "-stagger")
				_cut(1.0 if cuts % 2 == 0 else -1.0)
				cuts += 1
				next_cut = frame + 17
		if c.phase == Phase.PHASE_TRANSITION:
			inserted = true
			if game._interlude_beat < 0:
				continue
			var voice := game.sfx.voice
			if voice.playing and voice._cue != cue:
				cue = voice._cue
				print("%04d  voice %s at %.4fx  %s" % [frame_no, cue, voice.pitch_scale, voice.caption])
			var progress := 1.0 - c.phase_timer / game._interlude_length
			if not pictured and progress >= (0.63 if id == "iron_golem" else 0.48):
				_snap(id + "-voice")
				pictured = true
				_expect(game.sfx.voice.playing, id + " voice is playing")
				_expect(game.hud._dialogue.visible == (id != "iron_golem"), id + " captions for speech only")
			if not reply and game.sfx.voice.answering and progress > 0.79:
				_snap(id + "-reply")
				reply = true
		elif inserted:
			if finish < 0:
				finish = frame + 18
			if frame >= finish:
				break
	_expect(pictured and contact and c.stats.stabs == 1 and c.stats.damage_taken == 0
		and (id != "iron_guard" or reply) and c.phase == Phase.NEUTRAL, id + " completes the spoken insert")
	game._end_combat_to_explore()
