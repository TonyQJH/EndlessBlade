extends SceneTree

## A short vertical slice of the current playground, not a story test.
## No warps, damage injection, phase edits, currency grants or real saves.
## Run with --headless --fixed-fps 60 --script res://tests/test_play_loop.gd
const Main := preload("res://src/main.gd")
const MemorySaves := preload("res://tests/test_duel_integration.gd").MemorySaves
const Phase := EBTypes.CombatPhase
var saves := MemorySaves.new()
var game: Main
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)
	return ok

func _start() -> void:
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = true
	game.combat._rng.seed = 204
	root.add_child(game)
	for i in 8:
		await process_frame

func _touch(pos: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 1
	event.pressed = down
	event.position = pos
	root.push_input(event, true)

func _tap(control: Control) -> void:
	var pos := control.get_global_rect().get_center()
	_touch(pos, true)
	_touch(pos, false)

func _swipe(dir: int) -> void:
	var center := root.get_visible_rect().get_center()
	var vector := Vector2.from_angle(EBTypes.dir_to_angle(dir)) * 150.0
	_touch(center - vector, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.relative = vector * 2.0
	drag.position = center + vector
	root.push_input(drag, true)
	_touch(center + vector, false)

func _walk_until(destination: String) -> void:
	Input.action_press("move_forward")
	for i in 360:
		await process_frame
		if game.hud._active_interact_id == destination or game.progression.castle_state.current_room == destination:
			break
	Input.action_release("move_forward")
	for i in 10:
		await process_frame

func _duel() -> void:
	var c := game.combat
	var cooldown := 0
	var combo := 0
	var blocking := false
	var stages := {}
	for frame in 3600:
		await process_frame
		if not game._in_combat:
			break
		stages[c.enemy_stage] = true
		if blocking and c.move_resolved:
			_touch(game.hud.get_shield_rect().get_center(), false)
			blocking = false
		cooldown = maxi(0, cooldown - 1)
		if cooldown > 0 or game._impact_frozen:
			continue
		match c.phase:
			Phase.ENEMY_WINDUP:
				if c.phase_timer > 0.10 or blocking:
					continue
				if c.stats.blocks == 0 and c.current_move.blockable:
					_touch(game.hud.get_shield_rect().get_center(), true)
					blocking = true
				elif c.current_move.parryable:
					_swipe(c.current_move.dir)
				else:
					_tap(game.hud._btn_dodge_l)
				cooldown = 8
			Phase.CLASH_QTE:
				_tap(game.hud._btn_clash)
				cooldown = 6
			Phase.STAB_QTE:
				if game.hud.stab_visible():
					_tap(game.hud._btn_stab)
					cooldown = 17
			Phase.BREAK_WINDOW:
				_swipe([EBTypes.Dir8.RIGHT, EBTypes.Dir8.LEFT, EBTypes.Dir8.RIGHT][combo % 3])
				combo += 1
				cooldown = 21
	if blocking:
		_touch(game.hud.get_shield_rect().get_center(), false)
	_check(stages.size() == 3, "Ordinary play reached both transitions: " + str(stages))
	_check(c.stats.blocks > 0 and c.stats.parries > 0, "A real shield press and a directional swipe both resolved")
	_check(c.stats.damage_dealt == c.enemy_max_hp, "Credited damage equals the defeated guard's HP")

func _run() -> void:
	await _start()
	await _walk_until("enc_entry_guard")
	if not _check(game.hud._active_interact_id == "enc_entry_guard", "Approaching on foot offers a duel"):
		_finish()
		return
	_tap(game.hud._interact_ring_btn)
	if not _check(game._in_combat, "The projected interaction target starts the encounter"):
		_finish()
		return
	var start_gold := game.progression.gold
	await _duel()
	if not _check(game.hud._victory_panel.visible, "Normal play reaches the reward panel within 60 simulated seconds"):
		_finish()
		return
	_check(game.progression.gold > start_gold and game.progression.char_xp > 0 and saves.writes == [0],
		"Victory commits exactly once with real earnings")
	for i in 4:
		await process_frame
	var actions := game.hud._victory_panel.find_children("*", "Button", true, false)
	_tap(actions[0])
	var menu := game.hud.armory_menu
	for i in 3:
		await process_frame
	_tap(menu._tab_btns.store)
	for i in 4:
		await process_frame
	if not _check(menu.visible and menu._selected_store_id == "wpn_rusted_blade" and not menu._store_equip.disabled,
			"The reward shortcut and store tab lead to an affordable sword"):
		_finish()
		return
	var earned := game.progression.gold
	_tap(menu._store_equip)
	_check(game.progression.gold == earned - EBItemCatalog.get_item("wpn_rusted_blade").cost
		and game.player_rig._weapon_key == "medieval_arming_sword", "A touch buys and equips using only starting and earned gold")
	for button in menu._frame.find_children("*", "Button", true, false):
		if button.text == "返回城堡":
			_tap(button)
			break
	await _walk_until("courtyard")
	_check(game.progression.castle_state.current_room == "courtyard" and game.player.global_position.z < -14.0,
		"Walk through the raised gate to establish the courtyard checkpoint")
	var ledger := game.progression.to_dict()
	game.free()
	await process_frame
	await _start()
	_check(game.castle.room_at(game.player.global_position) == "courtyard" and game.progression.to_dict() == ledger,
		"A cold main-scene start restores the room and settled profile")
	_check(not game.castle.enemy_rigs.enc_entry_guard.visible and game.player_rig._weapon_key == "medieval_arming_sword"
		and not game.castle.gates.gate_entry.visible, "Defeated guard, weapon and gate survive re-entry")
	_finish()

func _finish() -> void:
	game.free()
	print("Walk / duel / shop / reload: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)
