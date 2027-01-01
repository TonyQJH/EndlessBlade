extends "res://tests/test_duel_integration.gd"

## Native voice + gesture review. Use --fixed-fps 60 --write-movie /tmp/duel.avi
## --script res://tests/render_exchanges.gd -- /tmp/duel-frames [ui|miss]
## Default: one uncut fresh-save gate fight. No posing, level overrides,
## chain selection or HP changes. Seed 30 gives three useful comparisons.
const Phase := EBTypes.CombatPhase
const Kind := EBTypes.AttackKind
var output: String
var frame_no := 0
var captured := {}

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
	game.combat._rng.seed = 30
	game._settings.muted = args.has("ui")
	root.add_child(game)
	await physics_frame
	if args.has("ui"):
		await _interface()
	elif args.has("miss"):
		for point in game.castle.interactables:
			if point.interact_id == "enc_dungeon_1":
				game.player.global_position = point.global_position + Vector3.BACK * 2.6
				game._begin_duel(point)
				await _miss()
				break
	else:
		await _gate()
	game.sfx.muted = true
	game.free()
	print("Exchanges: %d rendered frames, %d checks, %d failures" % [frame_no, checks, failed])
	quit(0 if failed == 0 else 1)

func _snap(key: String) -> void:
	if captured.has(key):
		return
	captured[key] = frame_no
	var error := root.get_texture().get_image().save_png(output.path_join(key + ".png"))
	_expect(error == OK, key)
	print("%04d  %.3f s  %s" % [frame_no, game.combat.battle_time, key])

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
		var move := book.moves.find_custom(func(m: Dictionary): return m.overreach != 0)
		book.strikes[move].pressed.emit()
		for i in 175:
			await RenderingServer.frame_post_draw
			frame_no += 1
			if book.preview.phase == book.preview.Phase.WINDUP and i == 9:
				_expect(not book.preview._opening.visible, "A loaded weapon never shows a stab")
			if book.preview._opening.visible and book.preview._opening.charge_ratio < 0.65:
				_snap(id + "-book")
				break
		_expect(book.preview._opening.visible, "Turntable shows " + id + " weak point")

func _cut(angle: float) -> void:
	var at := root.get_visible_rect().get_center()
	_touch(4, at, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 4
	drag.position = at + Vector2.from_angle(angle) * 180
	root.push_input(drag, true)
	_touch(4, drag.position, false)

func _gate() -> void:
	Input.action_press("move_forward")
	for i in 360:
		await RenderingServer.frame_post_draw
		frame_no += 1
		if game.hud._active_interact_id == "enc_entry_guard":
			break
	Input.action_release("move_forward")
	_expect(game.hud._active_interact_id == "enc_entry_guard", "Reach the gate on foot")
	var writes := saves.writes.size()
	_tap(game.hud._interact_ring_btn)
	var c := game.combat
	var held := false
	var previous := -1
	var since := 0
	var next := 0
	var marker := -1
	var claimed := 0
	var early := 0
	var right := true
	var cue := ""
	var first_bind := Vector3.ZERO
	var pressure := 0.0
	for i in 2400:
		await RenderingServer.frame_post_draw
		frame_no += 1
		if not game._in_combat:
			break
		if c.phase != previous:
			since = frame_no
			previous = c.phase
		var age := frame_no - since
		if held and c.move_resolved:
			_touch(1, game.hud.get_shield_rect().get_center(), false)
			held = false
		if game.hud.stab_visible():
			if c.phase not in [Phase.BREAK_WINDOW, Phase.ENEMY_RECOVERY]:
				early += 1
			if marker < 0:
				marker = frame_no
				_snap("mark-%d" % c.enemy_stage)
			if frame_no - marker == 14:
				_tap(game.hud._btn_stab)
				claimed = c.enemy_stage
				next = frame_no + 24
			continue
		marker = -1
		if game._impact_frozen:
			if claimed:
				_snap("contact-%d" % claimed)
				claimed = 0
			continue
		match c.phase:
			Phase.NEUTRAL:
				if game.player_rig._pose == "ready" and age == 18:
					_snap("ready")
			Phase.ENEMY_WINDUP:
				if c.current_move.kind == Kind.BASH and age == 20:
					_snap("guard-bash")
				if c.current_move.kind == Kind.STEPBACK_CHARGE and age == 22:
					_snap("step-back")
				if frame_no < next or c.phase_timer > 0.10:
					continue
				if c.chain_index == c.current_chain.size() - 1 and c.current_move.parryable:
					_cut(c.current_move.angle)
				elif not c.current_move.blockable or c.current_move.kind == Kind.STEPBACK_CHARGE:
					_tap(game.hud._btn_dodge_r)
				else:
					_touch(1, game.hud.get_shield_rect().get_center(), true)
					held = true
				next = frame_no + 10
			Phase.ENEMY_ACTIVE:
				if c.current_move.kind == Kind.STEPBACK_CHARGE and c.move_resolved:
					_snap("evade")
			Phase.CLASH_QTE:
				if age == 11:
					first_bind = game.player_rig.clash_contact()
					_snap("brace")
				if age == 24:
					_snap("bind")
				if c.clash_taps == 7 and frame_no == next:
					var delta := game.player_rig.clash_contact() - first_bind
					pressure = delta.dot(game.player.global_position.direction_to(game._active_enemy_rig.global_position))
					_snap("press")
				if age >= 12 and frame_no >= next:
					_tap(game.hud._btn_clash)
					next = frame_no + 9
			Phase.BREAK_WINDOW:
				if c.break_kind == EBTypes.BreakKind.CLASH and age == 1:
					_snap("push-off")
				if game.player_rig._pose == "push_off" and age == 7:
					_snap("release")
				if c.break_kind == EBTypes.BreakKind.PARRY and age == 17:
					_snap("parry-only")
				if age >= 25 and frame_no >= next:
					_cut(0.0 if right else PI)
					right = not right
					next = frame_no + 19
			Phase.PHASE_TRANSITION:
				var voice := game.sfx.voice
				if age == 30:
					_snap("answer-%d" % c.enemy_stage)
				if voice.playing and voice._cue != cue:
					cue = voice._cue
					print("%04d  voice %s at %.4fx  %s" % [frame_no, cue, voice.pitch_scale, voice.caption])
				if voice.caption and voice.focus > 0.9 and age > 60:
					_snap("voice-" + cue)
				if voice.answering and voice.focus < -0.9 and age > 114:
					_snap("reply")
			Phase.VICTORY:
				if game._execution_hit <= 0.0:
					_snap("finish")
				if game.player_rig._pose == "withdraw" and game._execution_left < 0.46:
					_snap("withdraw")
				if game._execution_left < 0.24:
					_snap("fall")
	_expect(early == 0 and not captured.has("mark-1") and captured.has("guard-bash") and captured.has("parry-only"),
		"Ordinary bash and the first parry break never offered a free stab")
	_expect(captured.has("bind") and captured.has("push-off") and captured.has("mark-2") and captured.has("contact-2")
		and captured.bind < captured["push-off"] and captured["push-off"] < captured["mark-2"]
		and captured["mark-2"] < captured["contact-2"], "The shoulder target follows the clash and push-off")
	_expect(captured.has("evade") and captured.has("mark-3") and captured.has("contact-3")
		and captured.evade < captured["mark-3"] and captured["mark-3"] < captured["contact-3"]
		and c.stats.stabs == 2, "The second stab follows the actual dodge, not the step back")
	_expect(captured.has("voice-gate") and captured.has("reply") and c.stats.damage_taken == 0, "Unhurt through both inserts")
	print("Gate bind advance: %.3f m" % pressure)
	_expect(pressure > 0.14 and captured.has("release") and captured.has("withdraw"),
		"Seven taps move both weapons forward before the shove; the killing cut ends in a withdrawal")
	_expect(c.phase == Phase.VICTORY and saves.writes.size() == writes + 1 and game.hud._victory_panel.visible,
		"Full unedited gate fight, one in-memory settlement")

func _miss() -> void:
	# Dodge the opening overhead blow but leave its circle untouched.
	var c := game.combat
	var marked_frames := 0
	for i in 2400:
		await RenderingServer.frame_post_draw
		frame_no += 1
		if not game._in_combat:
			break
		if not c.stats.dodges and c.phase == Phase.ENEMY_WINDUP:
			if c.phase_timer < 0.43:
				_snap("hammer-up")
			if c.phase_timer < 0.10 and c.dodge_timer <= 0.0:
				_tap(game.hud._btn_dodge_r)
		if game._slam_pending:
			_snap("hammer-evade")
		if game.hud.stab_visible():
			_snap("hammer-miss")
			marked_frames += 1
		elif marked_frames and c.chain_index == 0 and c.phase == Phase.ENEMY_RECOVERY:
			_snap("expired")
		if captured.has("hammer-miss") and c.phase == Phase.ENEMY_WINDUP and c.chain_index == 1:
			_snap("chain-resumes")
		if c.chain_index == 1 and c.stats.damage_taken > 0:
			_snap("punch")
		if game._in_execution and game._execution_left < 0.22:
			_snap("defeat")
	_expect(captured.has("expired") and marked_frames == roundi(EBEnemyCatalog.Motion.STAB_SPAN * 60)
		and captured.expired - captured["hammer-miss"] == marked_frames, "One continuous 60 Hz opening, no extra QTE time")
	_expect(captured.has("chain-resumes") and captured.has("punch") and c.stats.stabs == 0 and captured.has("defeat")
		and c.phase == Phase.DEFEAT and not game._in_combat, "Ignored opening resumes the same chain; unguarded player falls")
