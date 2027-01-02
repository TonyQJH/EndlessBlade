extends "res://tests/render_campaign.gd"

## Native viewer's lens + UI. Choose the arena and the phrase, then
## respond through touch events. No pose overrides, hit or phase edits.
## --script res://tests/render_giant_duels.gd -- /absolute/path [frames]
const TAKES := [
	["bridge", "enc_bridge_titan", 0, ["evade", "turn", "evade"]],
	["cells", "enc_dungeon_1", 1, ["guard", "evade", "turn"]],
	["tower", "enc_elevator_golem", 0, ["evade", "guard", "turn"]],
	["engine", "zero_mech", 0, ["evade", "turn", "guard", "evade"]],
]
var _marks := {}

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path() or DisplayServer.get_name() == "headless":
		push_error("Capture requires a native viewport and an absolute path")
		quit(1)
		return
	output = args[0]
	frames = output.path_join("frames") if args.has("frames") else ""
	if DirAccess.make_dir_recursive_absolute(frames if frames else output) != OK:
		quit(1)
		return
	if not RenderingServer.render_loop_enabled:
		process_frame.connect(func(): RenderingServer.force_draw.call_deferred(false, root.get_process_delta_time()))
		await process_frame
		await process_frame
	root.unresizable = true
	game = Main.new()
	game.save_manager = saves
	game.combat._rng.seed = 104
	game._settings.muted = frames.is_empty()
	root.add_child(game)
	game.progression.slot_name = "照夜"
	var kit := game.progression.equipped.duplicate()
	kit[S.WEAPON] = "wpn_steel_edge"
	kit[S.SHIELD] = "shd_iron_guard"
	kit[S.ARMOR] = "arm_iron"
	kit[S.HELM] = "hlm_warden"
	game.player_rig.apply_player_loadout(kit)
	await _advance(8)
	for take in TAKES:
		var id: String = take[1]
		if id.begins_with("enc_"):
			var point := _point(id)
			await _pose_at(point.global_position + Vector3(0, 0.05, 2.6), game.castle.room_at(point.global_position))
			game._begin_duel(point)
			var c := game.combat
			c.enemy = c.enemy.duplicate(true)
			c.enemy.chains = [c.enemy.chains[take[2]]]
		else:
			var duel := Main.PracticeDuel.new()
			var enemy := EBEnemyCatalog.build_enemy(id)
			duel.configure(game.progression, enemy, {"level": enemy.level, "chain_index": take[2],
				"stage": 2, "stepback": true, "kit": kit})
			game._enter_isolated(duel, duel.kit)
		_expect(game._in_combat, "Stage " + id)
		if not game._in_combat:
			break
		if take[0] != "bridge":
			game._skip_faceoff()
			game.cam_director.snap_duel_entry()
		await _advance()
		_mark(take[0] + "-start")
		await _respond(take[0], take[3])
		_mark(take[0] + "-end")
		game._end_combat_to_explore()
	if not failed:
		await _menus()
	game.sfx.muted = true
	await game.sfx.drain_for_close()
	game.free()
	await process_frame
	await process_frame
	print("Direct frames: %d-%d" % [_first, _last])
	print("Giant capture: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))

func _menus() -> void:
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "options")
	await _advance(14)
	_mark("assist")
	# Independent finished profile to inspect the longest list of scenes.
	var completed := EBProgression.new()
	completed.slot_name = "照夜"
	completed.prologue_completed = true
	completed.gatekeeper_known = true
	completed.king_met = true
	completed.return_seen = true
	completed.pledged = true
	completed.god_king_kills = 1
	completed.altar_seen = true
	completed.vault_opened = true
	completed.mech_seen = true
	completed.bloodline = 3
	completed.names_restored = true
	menu.open_menu(completed, game._settings, "journey")
	await _advance(9)
	var road := menu._other_page.get_child(0)
	_tap(road._choices.story)
	await _advance(8)
	_expect(road._choices.has("watch:release"), "Open unlocked chapters with a tap")
	_mark("memories")

func _once(key: String) -> void:
	if not _marks.has(key):
		_marks[key] = _last
		_mark(key)

func _turn(move: Dictionary) -> void:
	var p := root.get_visible_rect().get_center() + Vector2(70, 100)
	var e := InputEventScreenDrag.new()
	e.index = 7
	e.position = p - 36.0 * Vector2.from_angle(move.angle + 0.24)
	_touch(7, p, true)
	root.push_input(e, true)
	_touch(7, e.position, false)

func _respond(name: String, inputs: Array) -> void:
	var c := game.combat
	var h := game.hud
	var foe := game._active_enemy_rig
	var sent := -1
	var held := false
	var through := -1
	for i in 760:
		await _advance()
		if not game._in_combat:
			break
		var index := c.chain_index
		var key := name + "-%d-" % index
		if held and c.move_resolved:
			_touch(4, h.get_shield_rect().get_center(), false)
			held = false
		if c.phase == K.ENEMY_WINDUP:
			var move := c.current_move
			if c.phase_timer <= 0.34:
				_once(key + "draw")
			if not h.feedback._parry.is_zero_approx():
				_once(key + "cue")
			if sent != index and index < inputs.size():
				var action: String = inputs[index]
				if action == "turn" and c.phase_timer <= 0.20:
					_turn(move)
					sent = index
				elif action == "guard" and c.phase_timer <= 0.27:
					_touch(4, h.get_shield_rect().get_center(), true)
					held = true
					sent = index
				elif action == "evade" and c.phase_timer <= 0.083:
					_tap(h._btn_dodge_l if move.dodge_safe == EBTypes.DodgeSide.LEFT else h._btn_dodge_r)
					sent = index
		if game._impact_frozen and foe._pose == "deflected":
			_once(key + "bind")
		if c.phase == K.ENEMY_ACTIVE:
			if c.move_resolved:
				_once(key + "hit")
			elif foe._pose_time >= foe._impact_time() * 0.47:
				_once(key + "travel")
			if foe._pose_time >= foe._impact_time() * foe.SLAM_LANDING:
				_once(key + "exit")
		if c.stats.dodges + c.stats.parries + c.stats.blocks == inputs.size():
			if through < 0:
				through = i
			elif i >= through + 26:
				break
	_expect(c.stats.dodges == inputs.count("evade") and c.stats.parries == inputs.count("turn")
		and c.stats.blocks == inputs.count("guard"), name + ": every input resolved once")
	print(name, ": ", c.stats.dodges, " evades, ", c.stats.parries, " parries, ", c.stats.blocks, " blocks")
