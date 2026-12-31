extends "res://tests/test_duel_integration.gd"

## Debug-only. Use the real viewport and the same isolated saves as integration.
const Phase := EBTypes.CombatPhase
const Voice := EBSfxSynth.DuelVoice
const Motion := EBEnemyCatalog.Motion
const DT := 1.0 / 60.0
var worst := 0.0

func _run() -> void:
	game = Main.new()
	game.save_manager = saves
	root.add_child(game)
	game.set_physics_process(false)
	await physics_frame
	await process_frame
	var voice := game.sfx.voice
	_expect(voice.clips.size() == 31 and Voice.TEXT.size() == 10, "Complete speech and reaction bank")
	for key in voice.clips:
		var clip := voice.clips[key] as AudioStreamOggVorbis
		_expect(clip != null and not clip.loop and clip.get_length() > 0.2 and clip.get_length() < 1.9,
			"One-shot recording: " + key)
	await _check_settings()
	await _check_dialogue()
	# No playback is needed while inspecting 35 rigs synchronously. Let
	# the audio thread release the last spoken takes during those checks.
	game.sfx.muted = true
	await _check_all_openings()
	game.free()
	await process_frame
	print("Exchanges: %d checks, %d failed; maximum tip clearance at a tapped joint %.1f mm" % [
		checks, failed, 1000 * worst])
	quit(0 if failed == 0 else 1)

func _check_settings() -> void:
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "options")
	await process_frame
	_tap(menu._setting_buttons.subtitles)
	menu._set_option("voice", 25)
	var saved := saves.load_slot(0)
	_expect(saved.preferences.voice == 25 and not saved.preferences.subtitles and not game.sfx.muted
		and is_equal_approx(game.sfx.voice.gain_db, linear_to_db(0.25)), "Independent voice level and subtitles round-trip")
	menu._set_option("voice", 100)
	menu._set_option("subtitles", true)
	menu.closed.emit()
	saves.writes.clear()

func _check_all_openings() -> void:
	var menu := game.hud.armory_menu
	var before := game.progression.to_dict()
	menu.open_menu(game.progression, game._settings, "codex", "iron_guard")
	await process_frame
	var book := menu._codex
	_tap(book.practice)
	await process_frame
	var roles := {}
	var spots := {}
	var fakes := 0
	for id in book.roster.buttons:
		book.select_enemy(id)
		book.launch.pressed.emit()
		var c := game.combat
		roles[game.sfx.voice.role] = true
		var opening := {}
		for chain in c.enemy.chains:
			for move: Dictionary in chain:
				if move.get("feint", false):
					fakes += 1
					_expect(move.kind == EBTypes.AttackKind.SLASH and not move.opening and move.windup * 0.85 > 0.40,
						id + ": a false step always ends before commitment")
				if move.opening and opening.is_empty():
					opening = move
		_expect(not opening.is_empty(), id + ": at least one interruptible signature")
		if not opening.is_empty():
			spots[opening.opening] = true
			_check_thrust(opening)
		game._end_combat_to_explore()
	_expect(roles.size() == Voice.CAST.size() and spots.size() == 4 and fakes == Motion.FEINT_CHAIN.size(),
		"All voice roles, four exposed joints and each authored feint reached")
	_expect(before == game.progression.to_dict() and saves.writes.is_empty(), "No practice progress")
	menu.closed.emit()

func _check_thrust(move: Dictionary) -> void:
	var foe := game._active_enemy_rig
	var hero := game.player_rig
	var c := game.combat
	var id: String = c.enemy.id
	# Isolate this tell without first taking a lethal blow from a high level
	# opponent. The strike and every touch still use the live duel.
	c._start_chain([move], false)
	game._step_combat(0.0)
	game.cam_director._process(1.0)
	for i in ceili(move.windup * 0.50 / DT):
		game._step_combat(DT)
		hero.advance_pose(DT)
		foe.advance_pose(DT)
		game._process(DT)
	var hud := game.hud
	var rect := hud._btn_stab.get_global_rect()
	var spot := c.stab_spot()
	var target := foe.stab_target(spot)
	var projected := game.cam_director.camera.unproject_position(target)
	_expect(hud.stab_visible() and rect.get_center().distance_to(projected) < 1.0 and spot == move.opening
		and hud._btn_shield.visible and hud._btn_dodge_l.visible and not game.cam_director.stab_focus,
		id + ": the mark follows a bone without hiding the defenses or moving the camera")
	if not hud.stab_visible():
		return
	var old := c.enemy_hp
	_touch(4, rect.position, true)
	_touch(4, rect.position, false)
	_expect(c.enemy_hp == old and c.stats.stabs == 0, id + ": corners are outside the hit circle")
	if id == "iron_golem":
		var drag := InputEventScreenDrag.new()
		drag.index = 5
		drag.position = projected + Vector2.UP * 140
		_touch(5, projected, true)
		root.push_input(drag, true)
		_touch(5, drag.position, false)
		_expect(c.stats.stabs == 0 and hero._pose == "swing", "An ordinary swipe can start on an optional marker")
	_tap(hud._btn_stab)
	_expect(c.stats.stabs == 1 and c.enemy_hp == old - 2 * c.player_attack and not hud.stab_visible()
		and c.phase == Phase.BREAK_WINDOW and foe._pose == "exposed", id + ": valid tap interrupts once")
	if c.stats.stabs == 0:
		return
	for i in 9:
		game._physics_process(DT)
		if game._impact_frozen:
			break
		hero.advance_pose(DT)
		foe.advance_pose(DT)
		game._process(DT)
	var edge := hero.get_blade_world_segment()
	var current := foe.stab_target(spot)
	var gap := current.distance_to(Geometry3D.get_closest_point_to_segment(current, edge[0], edge[1]))
	worst = maxf(worst, gap)
	_expect(game._impact_frozen and current.distance_to(target) < 0.01 and gap < 0.06
		and not game.vfx._active_fx.is_empty() and game.vfx._active_fx.back().origin.distance_to(target) < 0.01,
		"%s: held contact, joint moved %.3f m; blade miss %.3f m" % [id, current.distance_to(target), gap])

func _run_frames(n: int) -> void:
	for i in n:
		game._step_combat(DT)
		game.player_rig.advance_pose(DT)
		game._active_enemy_rig.advance_pose(DT)
		game.cam_director._process(DT)
		game.sfx._process(DT)

func _begin_insert() -> void:
	game.combat._damage_enemy(100, EBTypes.Element.NONE, "test")
	_run_frames(30)

func _check_dialogue() -> void:
	for point in game.castle.interactables:
		if point.interact_id == "enc_entry_guard":
			guard = point
	game.player.global_position = guard.global_position + Vector3.BACK * 2.6
	game._begin_duel(guard)
	var voice := game.sfx.voice
	var hud := game.hud
	game.sfx.set_levels(100, 0, 100)
	_begin_insert()
	_expect(voice.playing and voice.stream == voice.clips.gate and hud._subtitle.text == Voice.TEXT.gate
		and hud._speaker.text == game.combat.enemy.name_zh and game.cam_director.dialogue_focus > 0.0
		and game.sfx._duck_db < -4.0, "Foley can be muted without losing speech, framing or music ducking")
	game._on_menu_toggled()
	var timer := game.combat.phase_timer
	await process_frame
	game._step_combat(1.0)
	_expect(paused and voice.stream_paused and game.combat.phase_timer == timer, "Pause holds the voice and the scene together")
	hud.combat_resume_pressed.emit()
	_run_frames(76)
	_expect(voice.stream == voice.clips.reply and hud._speaker.text == "旅人"
		and hud._subtitle.text == Voice.TEXT.reply and game.cam_director.dialogue_focus < 0.0,
		"Reply reframes and names the second speaker")
	_run_frames(64)
	_expect(game.combat.phase == Phase.NEUTRAL and not hud._dialogue.visible
		and not voice.playing and game.cam_director.dialogue_focus == 0.0
		and game.sfx._duck_db == 0.0, "The exchange releases dialogue, music and camera before the next attack")
	game._on_menu_toggled()
	hud.restart_battle_pressed.emit()
	_begin_insert()
	var ff := hud._btn_ff.get_global_rect().get_center()
	_touch(6, ff, true)
	_run_frames(4)
	_touch(6, ff, false)
	_run_frames(4)
	_expect(not voice.playing and hud._subtitle.text == Voice.TEXT.gate,
		"Fast-forward stops a line and release does not start it twice")
	game._on_menu_toggled()
	hud.restart_battle_pressed.emit()
	game.sfx.set_levels(100, 100, 0)
	_begin_insert()
	_expect(not voice.playing and hud._dialogue.visible and game.sfx._duck_db == 0.0, "Silent speech retains subtitles at full music level")
	game._on_menu_toggled()
	hud.restart_battle_pressed.emit()
	game._settings.subtitles = false
	game.sfx.set_levels(100, 100, 100)
	_begin_insert()
	_expect(voice.playing and not hud._dialogue.visible, "Speech can play without text")
	game._on_menu_toggled()
	hud.retreat_battle_pressed.emit()
	_expect(not hud._dialogue.visible and not voice.playing and game.sfx._duck_db == 0.0
		and saves.writes.is_empty(), "Retreat cannot leak a line into exploration or touch a save")
