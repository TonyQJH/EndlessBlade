extends "res://tests/test_duel_integration.gd"

## godot --headless --fixed-fps 60 --script res://tests/test_duel_interrupts.gd
const Phase := EBTypes.CombatPhase
const Side := EBTypes.DodgeSide
const DT := 1.0 / 60.0
var center: Vector2

func _run() -> void:
	game = Main.new()
	game.save_manager = saves # Inherited MemorySaves, before _ready's first lookup.
	game._active_slot = 2
	game._settings.muted = true
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	center = root.get_visible_rect().get_center()
	if game.castle and game.hud:
		for it in game.castle.interactables:
			if it.interact_id == "enc_entry_guard":
				game.player.global_position = it.global_position + Vector3.BACK * 2.0
				game._begin_duel(it)
				break
	_expect(game._in_combat and game.progression.skill_points == 7, "Start the guard duel with the in-memory character")
	if failed == 0:
		_test_dodge_switches()
		_test_late_heal()
		_test_rush_buffer()
		_test_quick_swipes()
		_test_early_defenses()
		_test_clash_fingers()
		await _test_frozen_space()
	game.free()
	print("Duel interrupts: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _windup(clash := false) -> void:
	var c := game.combat
	if c.battle_time > 0.0:
		game._on_menu_toggled()
		game._on_restart_battle()
	var move := EBEnemyCatalog.make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, 0.5)
	move.clash_chance = 1.0 if clash else 0.0
	move.stab_chance = 0.0
	c.enemy.chains = [[move]]
	c.player_spells = [{"id": EBTypes.SpellId.HEAL, "level": 1}]
	c.magic_charge = 100.0
	c.player_hp = c.player_max_hp - 80
	game._step_combat(c.phase_timer)
	game._step_combat(c.phase_timer - 0.10)

func _impact() -> void:
	var c := game.combat
	var to_hit: float = c.phase_timer + c.current_move.active * EBCombatEngine.IMPACT_FRACTION
	if c.magic_drawing:
		var before := c.player_hp
		game._step_combat(to_hit)
		_expect(c.magic_drawing and c.player_hp == before and not c.move_resolved
			and is_equal_approx(game._active_enemy_rig.cutscene_speed, 0.8),
			"Rune focus delays both the weapon and damage without making the hero immune")
		game._step_combat(to_hit * 0.25)
	else:
		game._step_combat(to_hit)

func _drag(index: int, pos: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = pos
	root.push_input(event, true)

func _swipe(direction: Vector2) -> void:
	var end := center + direction * 160
	_touch(4, center, true)
	_drag(4, end)
	_touch(4, end, false)

func _test_dodge_switches() -> void:
	var c := game.combat
	_windup()
	var shield := game.hud.get_shield_rect().get_center()
	_tap(game.hud._btn_dodge_l)
	_expect(not c.dodge_held and c.dodge_side == Side.LEFT and c.dodge_timer > 0, "Lifting retains the short dodge")
	_touch(2, shield, true)
	_expect(c.is_blocking and c.dodge_side == Side.NONE and c.dodge_timer == 0, "Guard replaces the evade window")
	_impact()
	_expect(c.stats.blocks == 1 and c.stats.dodges == 0 and c.player_shield_hp < c.player_shield_max, "The shield pays for the hit")
	_touch(2, shield, false)

	_windup()
	_tap(game.hud._btn_dodge_r)
	_tap(game.hud._btn_magic)
	_expect(c.magic_drawing and c.dodge_side == Side.NONE and c.dodge_timer == 0, "Drawing replaces the evade window")
	_impact()
	_expect(c.stats.damage_taken > 0 and c.stats.dodges == 0 and not c.magic_drawing and c.magic_charge == 100,
		"An undefended strike interrupts drawing without spending the spell")

func _draw_heal(cancel: bool) -> void:
	var end := center + Vector2(80, -80)
	_touch(3, center + Vector2(-80, -80), true)
	_drag(3, center + Vector2(-80, 80))
	_drag(3, center + Vector2(80, 80))
	if cancel:
		_drag(3, end) # Already recognizable: cancellation must suppress a valid U.
		var event := InputEventScreenTouch.new()
		event.index = 3
		event.position = end
		event.canceled = true
		root.push_input(event, true)
	else:
		_touch(3, end, false) # Only the lift supplies the fourth point.

func _test_late_heal() -> void:
	_windup()
	var c := game.combat
	_tap(game.hud._btn_dodge_l)
	_impact()
	var remaining := c.phase_timer
	var hp := c.player_hp
	_expect(c.phase == Phase.ENEMY_ACTIVE and remaining > 0 and c.move_resolved and c.stats.dodges == 1,
		"The released dodge wins at impact, before the active frames end")
	_tap(game.hud._btn_magic)
	_draw_heal(true)
	_expect(c.magic_drawing and game.hud._rune_stroke.is_empty() and c.stats.spells_cast == 0 and c.magic_charge == 100 and c.player_hp == hp,
		"System cancellation clears the stroke and leaves the charge ready to retry")
	_draw_heal(false)
	_expect(c.stats.spells_cast == 1 and c.magic_charge == 0 and c.player_hp > hp and not game.hud._rune_pad.visible,
		"Down, two drags and lift cast exactly one heal")
	_expect(c.phase == Phase.ENEMY_ACTIVE and c.move_resolved and is_equal_approx(c.phase_timer, remaining),
		"Healing cannot rewind or skip an already resolved swing")
	game._step_combat(remaining + c.current_move.recovery + EBCombatEngine.CAST_SPAN * (1.0 - EBCombatEngine.CAST_RATE))
	_expect(c.phase == Phase.BREAK_WINDOW and c.break_kind == EBTypes.BreakKind.DODGE, "The final dodge still earns its opening")

func _test_rush_buffer() -> void:
	game._on_menu_toggled()
	game._on_restart_battle()
	var c := game.combat
	var speed := Engine.time_scale
	var move := EBEnemyCatalog.make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.SLASH, 0.52)
	c.enemy.chains = [[move, move, move]]
	game._step_combat(c.phase_timer)
	for i in 3:
		game._step_combat(c.phase_timer - 0.08)
		_tap(game.hud._btn_dodge_l)
		_impact()
		_expect(c.rush_pending() == (i == 2), "Don't drop a later kick or heavy finisher to start a rush")
		if i < 2:
			game._step_combat(c.phase_timer + c.current_move.recovery)
	var before := c.enemy_hp
	_swipe(Vector2.LEFT)
	_expect(not game._buffered_cut.is_empty() and c.enemy_hp == before and not c.stats.scratch_hits,
		"The last evade can take a counter early, without a scratch or a blocked swipe")
	game._physics_process(c.phase_timer)
	game._physics_process(DT)
	_expect(c.rush_dodges == 3 and c.combo_tracker.history == [EBTypes.Dir8.LEFT]
		and not game._pending_cut.is_empty() and c.enemy_hp == before - c.player_attack,
		"The first playable tick accepts exactly one full-speed counter")
	var left := c.counter_seconds()
	game._on_menu_toggled()
	game._step_combat(1.0)
	_expect(paused and left == c.counter_seconds() and Engine.time_scale == speed, "Pause keeps both local clocks still")
	game._on_combat_resume()
	game._on_menu_toggled()
	game._on_restart_battle()
	_expect(c.focus_rate() == 1.0 and game._active_enemy_rig.cutscene_speed == 1.0 and game.vfx.motion_rate == 1.0
		and not game.sfx.rush_focus and not game.hud.feedback._edge.visible and game._pending_cut.is_empty()
		and c.enemy_hp == before and not game.cam_director.rush_focus and Engine.time_scale == speed,
		"Restart in a rush releases the camera, audio, effect, enemy and input clocks")

func _test_quick_swipes() -> void:
	_windup()
	var c := game.combat
	_swipe(Vector2.UP)
	var hp := c.enemy_hp
	_swipe(Vector2.DOWN)
	_expect(hp < c.enemy_max_hp and c.enemy_hp == hp and c.stats.scratch_hits == 1, "Two same-frame cuts deal just one scratch")
	_swipe(Vector2.RIGHT)
	_expect(c.stats.parries == 1 and c.break_kind == EBTypes.BreakKind.PARRY and c.enemy_hp == hp,
		"An aligned swipe overrides the in-flight scratch in the same frame")
	_bind("Scratch to parry")

func _bind(label: String) -> void:
	var hero := game.player_rig
	var foe := game._active_enemy_rig
	var lost_at := 0
	for tick in ceili(Main.PARRY_CONTACT / DT):
		game._physics_process(DT)
		hero.advance_pose(DT)
		foe.advance_pose(DT)
		game._process(DT)
		if not lost_at and hero._pose != "parry":
			lost_at = tick + 1
	_expect(not lost_at and game._impact_frozen and hero.binding_blades() and foe.binding_blades() and game.vfx._flash.visible,
		"%s: expected a held bind; parry lost on tick %d, contact poses %s/%s, frozen=%s, flash=%s" %
		[label, lost_at, hero._pose, foe._pose, game._impact_frozen, game.vfx._flash.visible])

func _thaw() -> void:
	game._physics_process(game._hit_stop_timer)
	game._physics_process(DT)

func _test_early_defenses() -> void:
	for dodge in [false, true]:
		_windup()
		_swipe(Vector2.RIGHT)
		var pose := "dodge_r" if dodge else "block"
		var button := game.hud._btn_dodge_r if dodge else game.hud._btn_shield
		var pos := button.get_global_rect().get_center()
		_touch(2, pos, true)
		_expect(game.player_rig._pose == "parry" and not game._impact_frozen, pose + " must not replace the approaching bind")
		_bind(pose)
		_thaw()
		_expect(not game._impact_frozen and game.player_rig._pose == pose, pose + " takes over on the first unfrozen tick")
		_touch(2, pos, false)

func _test_clash_fingers() -> void:
	_windup(true)
	var end := center + Vector2.RIGHT * 160
	_touch(4, center, true)
	_drag(4, end)
	game._physics_process(DT)
	var ground := center + Vector2.LEFT * 250
	_expect(game.combat.phase == Phase.CLASH_QTE and game.combat.clash_taps == 0 and not game.hud._btn_clash.get_global_rect().has_point(ground),
		"A held parry starts a clash without contributing a tap")
	_touch(7, ground, true)
	_touch(7, ground, false)
	_expect(game.combat.clash_taps == 1, "A second finger can tap outside the clash reticle")
	_touch(4, end, false)
	_expect(game.combat.clash_taps == 1, "Lifting the original parry finger never counts twice")

func _space(down: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.keycode = KEY_SPACE
	key.pressed = down
	Input.parse_input_event(key)
	Input.flush_buffered_events()

func _test_frozen_space() -> void:
	_windup()
	_swipe(Vector2.RIGHT)
	_bind("Keyboard")
	var hp := game.combat.enemy_hp
	_swipe(Vector2.LEFT)
	_expect(not game._buffered_cut.is_empty() and game.combat.enemy_hp == hp, "Hit stop stores a counter without dealing damage")
	_space(true)
	game._physics_process(DT)
	_expect(game._impact_frozen and game.combat.is_blocking and game._buffered_cut.is_empty() and game.player_rig.binding_blades(),
		"Space cancels the queued counter during hit stop without breaking contact")
	await process_frame # Expire the key-down edge before the actors resume.
	_thaw()
	_expect(not game._impact_frozen and game.player_rig._pose == "block" and game.combat.enemy_hp == hp,
		"Only the guard survives thaw; no delayed counter lands")
	_space(false)
	game._physics_process(DT)
	_expect(not game.combat.is_blocking, "Space-up releases the guard")
