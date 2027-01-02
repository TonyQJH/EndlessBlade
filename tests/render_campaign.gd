extends "res://tests/test_campaign.gd"

## Native integration reel. Only the title through first control hand-off
## is a continuous new game. Subsequent shots use named staging positions
## and threshold hits, never the user's save or a replacement animation.
var output := ""
var frames := ""
var _first := -1
var _last := -1
var _still: Image
var _quick := false

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path() or DisplayServer.get_name() == "headless":
		push_error("Use Metal or GLES and -- /absolute/output [frames|quick]")
		quit(1)
		return
	output = args[0]
	_quick = args.has("quick")
	frames = output.path_join("frames") if args.has("frames") else ""
	if DirAccess.make_dir_recursive_absolute(frames if frames else output) != OK:
		quit(1)
		return
	if not RenderingServer.render_loop_enabled:
		process_frame.connect(func(): RenderingServer.force_draw.call_deferred(false, root.get_process_delta_time()))
		await process_frame
		await process_frame
	root.unresizable = true
	game = Scene.instantiate()
	game.save_manager = saves
	game.combat._rng.seed = 84
	root.add_child(game)
	await _advance(64 if not _quick else 12)
	var f := game.campaign
	_mark("title")
	_tap(f.title._choices[0])
	await _advance(42)
	_mark("slots")
	_tap(f.title._choices[0])
	await _advance(27)
	f.title._editor.text = "照夜"
	f.title._editor.caret_column = 2
	await _advance(38)
	_mark("name")
	f.title._commit(false)
	var seen := {}
	if not _quick:
		var length := 1.0
		for shot in f.film.SCRIPT.intro:
			length += shot[1]
		for frame in ceili(length / root.get_process_delta_time()):
			await _advance()
			if not f.film:
				break
			var key := f.film.shot
			if not seen.has(key) and f.film.shot_time >= 0.54 * f.film.duration:
				seen[key] = true
				_mark("intro-" + key)
	else:
		f.skip()
	await _advance(64)
	_expect(f.lesson != null, "Title leads into the Dark Knight lesson")
	_mark("lesson")
	f.skip()
	await _advance(10)
	if not _quick:
		f.play("sacrifice", true)
		var sac_seen := {}
		for frame in 1400:
			await _advance()
			if not f.film:
				break
			var key := f.film.shot
			if not sac_seen.has(key) and f.film.shot_time >= 0.54 * f.film.duration:
				sac_seen[key] = true
				_mark("sacrifice-" + key)
	await _advance(28)
	_mark("gate")
	_expect(game._can_explore() and game.progression.slot_name == "照夜", "Name and control returned")
	var menu := game.hud.armory_menu
	_tap(game.hud._btn_pause)
	await _advance(17)
	_tap(menu._tab_btns.journey)
	await _advance(36)
	_mark("chart")
	await _advance(66)
	_tap(menu._tab_btns.store)
	await _advance(35)
	_mark("shop")
	await _advance(34)
	menu.closed.emit()
	await _advance(5)
	_walk(Vector2(0.8, -1.0), false)
	await _advance(52, true)
	_mark("walk")
	_walk(Vector2(0.8, -1.0), true)
	await _advance(24, true)
	_walk(Vector2.ZERO, false)
	await _advance(24, true)
	await _pickup("gold_entry_1", "gold", Vector3(4.2, 0.1, -1.5))
	await _pickup("chest_entry_tree", "chest", Vector3(-3.55, 0.1, -2.25))
	_tap(game.hud._btn_pause)
	await _advance(25)
	_tap(menu._tab_btns.store)
	await _advance(29)
	var sword := EBItemCatalog.get_item("wpn_rusted_blade")
	var purse := game.progression.gold
	_tap(menu._store_lists[S.WEAPON].buttons[sword.id])
	await _advance(33)
	_mark("shop-before")
	_tap(menu._store_equip)
	await _advance(44)
	_expect(game.progression.equipped[S.WEAPON] == sword.id and game.progression.gold == purse - sword.cost,
		"Spend the actual price, equip and sound once")
	_mark("shop-equipped")
	menu.closed.emit()
	await _advance(18)
	await _ride("portal_well", Vector3(-4.4, 0.1, -10.14))
	await _pose_at(Vector3(-25.8, -4.9, -20.5), "cistern", PI * 0.5)
	await _advance(64)
	_mark("cistern")
	await _advance(35)
	if not _quick:
		await _crossed_blades()
	var p := game.progression
	p.castle_state.defeated_rooms = ["enc_entry_guard", "enc_balcony1", "enc_bell_low", "enc_bell_high", "enc_cistern",
		"enc_elevator_golem", "enc_dark_knight", "gate_entry", "gate_gallery", "gate_chime", "gate_belfry"]
	p.god_king_kills = 1
	p.gatekeeper_known = true
	game.castle.build_castle(p)
	await _advance(3)
	await _pose_at(Vector3(13.0, 0.10, -35.0), "bell_walk")
	_mark("gallery")
	_walk(Vector2.UP, true)
	await _advance(98, true)
	_mark("run")
	_walk(Vector2.ZERO, false)
	await _advance(28, true)
	await _ride("portal_elevator_up", Vector3(0, 4.6, -79.75))
	await _pose_at(Vector3(0, 12.7, -110.2), "throne_room")
	game._begin_duel(_point("enc_god_king"))
	game._skip_faceoff()
	await _advance(21)
	var c := game.combat
	c._damage_enemy(ceili(c.enemy_max_hp * 0.37), EBTypes.Element.NONE, "slash")
	await _advance(28)
	_mark("offer")
	game._on_god_king_choice(false)
	await _advance(51, true)
	_mark("refusal")
	c._damage_enemy(ceili(c.enemy_max_hp * 0.36), EBTypes.Element.NONE, "slash")
	await _advance(25, true)
	_mark("threshold")
	await _advance(56, true)
	_mark("roof")
	await _advance(65, true)
	_expect(game._court.active and game._active_enemy_rig.global_position == Wings.ARENA, "Roof and new sword")
	_mark("blade")
	game._end_combat_to_explore()
	await _pose_at(Vector3(-21, -4.9, -71.65), "altar_room")
	game._on_interact(_point("altar_endless_blade"))
	await _advance(40)
	_mark("altar")
	game.hud._altar_action.pressed.emit()
	if not _quick:
		var altar_seen := {}
		for frame in 800:
			await _advance()
			if not f.film:
				break
			var key := f.film.shot
			if not altar_seen.has(key) and f.film.shot_time >= 0.56 * f.film.duration:
				altar_seen[key] = true
				_mark("altar-" + key)
	else:
		f.skip()
		await _advance(12)
	_expect(p.has_endless_blade(), "Two-route forge works")
	await _pose_at(Vector3(-21.0, -4.9, -84.7), "choir")
	await _advance(22)
	_mark("choir")
	await _advance(29)
	await _pose_at(Vector3(1.5, -4.9, -101.2), "vault_zero_mech")
	await _advance(35)
	_mark("vault")
	await _advance(35)
	_tap(game.hud._btn_pause)
	await _advance(22)
	_tap(menu._tab_btns.trial)
	await _advance(65)
	_tap(menu._trial_page.fight)
	await _advance(86)
	_mark("trial")
	await _advance(90)
	game._end_combat_to_explore()
	game.sfx.muted = true
	game.free()
	await process_frame
	await process_frame
	print("Direct frames: %d-%d" % [_first, _last])
	print("Campaign capture: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))

func _crossed_blades() -> void:
	# The enemy has to fill the meter in a real exchange. No assigned
	# HP, charge, combo window or lingering slow motion.
	var foe := _point("enc_sluice")
	_walk(Vector2.UP, false)
	await _advance(26, true)
	_walk(Vector2.ZERO, false)
	await _advance(10, true)
	game._on_interact(foe)
	_expect(game._in_combat, "Walk into range of the diver")
	var c := game.combat
	var h := game.hud
	var next := 0
	var right := true
	var cast := false
	var spent := -1
	for frame in 2800:
		await _advance()
		if not game._in_combat:
			break
		if frame == 105:
			_mark("diver")
		if frame == spent + 62 and spent >= 0:
			_mark("spent")
		if frame < next or game._in_execution or game._impact_frozen:
			continue
		match c.phase:
			K.ENEMY_WINDUP:
				if not cast:
					_tap(h._btn_magic)
					var pen := InputEventScreenDrag.new()
					pen.index = 3
					var center := root.get_visible_rect().get_center()
					pen.position = center + Vector2(-138, -135)
					_touch(3, pen.position, true)
					for offset in [Vector2(138, -135), Vector2(138, 135)]:
						var start := pen.position
						for i in range(1, 10):
							pen.position = start.lerp(center + offset, i / 9.0)
							root.push_input(pen, true)
							await _advance()
					_mark("drawing")
					_touch(3, pen.position, false)
					await _advance(13)
					_mark("frost")
					cast = true
				elif c.phase_timer < 0.11:
					if c.current_move.parryable:
						game._on_combat_swipe(Vector2(920, 540), Vector2(920, 540) + Vector2.from_angle(c.current_move.angle) * 320.0)
					else:
						_tap(h._btn_dodge_l if c.current_move.dodge_safe == EBTypes.DodgeSide.LEFT else h._btn_dodge_r)
					next = frame + 8
			K.CLASH_QTE:
				_tap(h._btn_clash)
				next = frame + 6
			K.BREAK_WINDOW:
				if c.super_charge >= 100.0:
					_tap(h._btn_super)
					spent = frame
					next = frame + 19
				else:
					game._on_combat_swipe(Vector2(910, 518), Vector2(1140 if right else 680, 518))
					right = not right
					next = frame + 16
			K.NEUTRAL:
				if c.super_charge >= 100.0:
					_tap(h._btn_super)
					spent = frame
					next = frame + 19
	_expect(cast and c.stats.spells_cast == 1 and c.phase == K.VICTORY and h._victory_panel.visible,
		"Real cast, combat and payout at the sluice")
	_expect(c.stats.supers_used == 1 and c.super_charge == 0.0, "Spent once through the normal controls")
	await _advance(48)
	_mark("diver-receipt")
	h._victory_panel.hide()

func _walk(direction: Vector2, sprint: bool) -> void:
	for key: String in ["move_forward", "move_right", "sprint"]:
		Input.action_release(key)
	if direction.y < 0.0:
		Input.action_press("move_forward")
	if direction.x > 0.0:
		Input.action_press("move_right", direction.x)
	if sprint:
		Input.action_press("sprint")

func _pose_at(pos: Vector3, room: String, yaw := 0.0) -> void:
	game._stop_movement()
	game.player.global_position = pos
	game.player_rig.rotation.y = yaw + PI
	game.progression.castle_state.current_room = room
	game.cam_director.attach_player(game.player)
	game.cam_director.yaw = yaw
	game.cam_director._place_camera(0.0, true)
	await _advance(8, true)

func _pickup(id: String, key: String, pos: Vector3) -> void:
	await _pose_at(pos, "entry_gate")
	var obj := _point(id)
	game._on_interact(obj)
	await _advance(16, true)
	_mark(key + "-reach")
	await _advance(23, true)
	_mark(key)
	_expect(obj.consumed, "Pickup: " + id)
	await _advance(64, true)

func _ride(id: String, pos: Vector3) -> void:
	await _pose_at(pos, "entry_gate" if id == "portal_well" else "elevator_room")
	var obj := _point(id)
	var ride := game.campaign.journey
	game._on_interact(obj)
	_expect(ride.travelling, "Ride: " + id)
	var elapsed := 0.0
	for stage: float in [ride._approach * 0.80, ride._approach + ride._ride * 0.53, ride._approach + ride._ride + ride._walk_off * 0.55]:
		await _advance(roundi(60 * (stage - elapsed)), true)
		_mark(id + ("-board" if elapsed == 0 else "-ride" if elapsed < ride._approach else "-exit"))
		elapsed = stage
	for i in 360:
		if not ride.travelling:
			break
		await _advance()
	_expect(not ride.travelling and game._can_explore(), "Walk away: " + id)
	await _advance(30, true)
	_mark(id + "-end")

func _advance(count := 1, precise := false) -> void:
	for i in (mini(count, 5) if _quick and not precise else count):
		await process_frame
		await RenderingServer.frame_post_draw
		var tick := Engine.get_process_frames()
		if _first < 0:
			_first = tick
		elif tick != _last + 1:
			_expect(false, "Dropped presentation")
		_last = tick
		if frames:
			_still = root.get_texture().get_image()
			_expect(_still.save_jpg(frames.path_join("%06d.jpg" % tick), 0.965) == OK, "Save frame %d" % tick)

func _mark(key: String) -> void:
	var image := _still if frames else root.get_texture().get_image()
	_expect(image.save_png(output.path_join(key + ".png")) == OK, key)
	print("%04d  %s" % [_last, key])
