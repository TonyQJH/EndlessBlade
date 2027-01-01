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
	_expect(Voice.REPLIES.size() == 2 and Voice.TEXT.size() == 10 and Voice.INDEX.data.size() == 42,
		"Traveller replies, dramatic captions and individual performances")
	for key in Voice.REPLIES:
		var clip := Voice.REPLIES[key] as AudioStreamOggVorbis
		_expect(clip != null and not clip.loop and clip.get_length() > 0.2 and clip.get_length() < 1.9,
			"One-shot recording: " + key)
	await _check_settings()
	await _check_dialogue()
	# No playback is needed while inspecting the rigs synchronously. Let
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
	var calls := {}
	var endings := {}
	var spots := {}
	var fakes := 0
	for id in book.roster.buttons:
		book.select_enemy(id)
		var signature := -1
		var target := 0
		for i in book.selected.chains.size():
			for move: Dictionary in book.selected.chains[i]:
				if move.get("feint", false):
					fakes += 1
					_expect(move.kind == EBTypes.AttackKind.SLASH and move.windup * 0.85 > 0.40,
						id + ": a false step always ends before commitment")
				if move.overreach and (signature < 0 or (id == "iron_golem" and i == 1)):
					signature = i
					target = move.overreach
		_expect(signature >= 0, id + ": at least one committed strike")
		if signature < 0:
			continue
		book._select_chain(signature)
		book.launch.pressed.emit()
		var voice := game.sfx.voice
		roles[voice.role] = true
		calls[hash(voice.takes.call.data)] = true
		endings[hash(voice.takes.fall.data)] = true
		_expect(voice.takes.size() == 10 and voice.takes.call.resource_name == id + "/call"
			and voice.takes.inhale.get_length() < game._duel_role.duration * 0.25
			and hash(voice.takes.attack.data) != hash(voice.takes.attack2.data)
			and hash(voice.takes.hurt.data) != hash(voice.takes.hurt2.data),
			id + ": actor-specific entrance, alternate efforts, struggle and last breath")
		for clip: AudioStreamWAV in voice.takes.values():
			var cue := clip.resource_name.get_slice("/", 1)
			var envelope: Array = voice._envelope[cue]
			_expect(clip.format == AudioStreamWAV.FORMAT_16_BITS and clip.mix_rate == 24000
				and not clip.stereo and clip.get_length() > 0.2 and clip.get_length() < 3.5
				and envelope.max() == 100 and absf(0.04 * envelope.size() - clip.get_length()) < 0.0401
				and not clip.data.decode_s16(0) and not clip.data.decode_s16(clip.data.size() - 2),
				"Complete vocal, tapered and aligned to the acting envelope: " + clip.resource_name)
		spots[target] = true
		_check_thrust(target)
		game._end_combat_to_explore()
	_expect(calls.size() == 42 and endings.size() == 42, "No two fighters use the same call or fall recording")
	_expect(roles.size() == Voice.CAST.size() and spots.size() == 4 and fakes == Motion.FEINT_CHAIN.size(),
		"All voice roles, four exposed joints and each authored feint reached")
	_expect(before == game.progression.to_dict() and saves.writes.is_empty(), "No practice progress")
	menu.closed.emit()

func _evade_to_mark() -> bool:
	# Play the actual selected chain. No forced wounds, moves or breaks.
	var c := game.combat
	for tick in 510 + ceili(c.arrival_left / DT):
		game._physics_process(DT)
		game.player_rig.advance_pose(DT)
		game._active_enemy_rig.advance_pose(DT)
		game.cam_director._process(DT)
		game._process(DT)
		if game.hud.stab_visible():
			return c.phase in [Phase.BREAK_WINDOW, Phase.ENEMY_RECOVERY] and c.stats.dodges > 0 and not c.stats.damage_taken
		if c.phase == Phase.ENEMY_WINDUP and c.phase_timer <= 0.11 and not c.dodge_timer:
			var right: bool = c.current_move.dodge_safe == EBTypes.DodgeSide.RIGHT
			_tap(game.hud._btn_dodge_r if right else game.hud._btn_dodge_l)
	return false

func _check_thrust(expected: int) -> void:
	var foe := game._active_enemy_rig
	var hero := game.player_rig
	var c := game.combat
	var id: String = c.enemy.id
	var hud := game.hud
	_expect(_evade_to_mark(), id + ": no mark before a successful evasion and recovery")
	if not hud.stab_visible():
		return
	if id == "iron_guard":
		var start := hud._btn_stab.get_global_rect().get_center()
		var drag := InputEventScreenDrag.new()
		drag.index = 5
		drag.position = start + Vector2.UP * 140
		_touch(5, start, true)
		root.push_input(drag, true)
		_touch(5, drag.position, false)
		_expect(c.stats.stabs == 0 and hero._pose == "swing" and not c.stab_spot() and c.tap_stab() == 0,
			"A swipe from the mark takes an ordinary counter instead of two rewards")
		game._on_menu_toggled()
		hud.restart_battle_pressed.emit()
		_expect(_evade_to_mark(), "The same setup can earn the mark again after retry")
	for frame in 12:
		_run_frames(1)
		game._process(DT)
	var rect := hud._btn_stab.get_global_rect()
	var spot := c.stab_spot()
	var target := foe.stab_target(spot)
	var projected := game.cam_director.camera.unproject_position(target)
	_expect(hud.stab_visible() and rect.get_center().distance_to(projected) < 1.0 and spot == expected
		and hud._btn_shield.visible and hud._btn_dodge_l.visible,
		id + ": the optional mark follows a bone without hiding the defenses")
	if not hud.stab_visible():
		return
	var old := c.enemy_hp
	_touch(4, rect.position, true)
	_touch(4, rect.position, false)
	_expect(c.enemy_hp == old and c.stats.stabs == 0, id + ": corners are outside the hit circle")
	if id == "iron_guard":
		# Replay a screen-space move larger than the radius during one
		# short touch, keeping the same live joint and opportunity clock.
		var away := projected + Vector2.RIGHT * 105
		_touch(4, away, true)
		hud.track_stab(away, c.opening_ratio())
		_touch(4, away, false)
		_expect(c.stats.stabs == 0, "An old finger cannot claim a circle moving under it")
		game._project_stab()
		_touch(4, projected, true)
		hud.track_stab(away, c.opening_ratio())
		_touch(4, projected, false)
		_expect(c.stats.stabs == 1, "A touch inside the circle can lift after the camera moves")
	else:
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
	_expect(voice.playing and voice.stream == voice.takes.second and hud._subtitle.text == Voice.TEXT.gate
		and hud._speaker.text == game.combat.enemy.name_zh and game.cam_director.dialogue_focus > 0.0
		and game.sfx._duck_db < -4.0, "Foley can be muted without losing speech, framing or music ducking")
	game._on_menu_toggled()
	var timer := game.combat.phase_timer
	await process_frame
	game._step_combat(1.0)
	_expect(paused and voice.stream_paused and game.combat.phase_timer == timer, "Pause holds the voice and the scene together")
	hud.combat_resume_pressed.emit()
	_run_frames(76)
	_expect(voice.stream == Voice.REPLIES.reply and hud._speaker.text == "旅人"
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
