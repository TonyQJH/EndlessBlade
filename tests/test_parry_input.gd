extends "res://tests/test_duel_integration.gd"

## Live timing, real pointer capture, no writes beyond the memory fixture.
const P := EBTypes.CombatPhase
const D := EBTypes.Dir8
const Slot := EBTypes.EquipSlot
var emitted := 0

func _run() -> void:
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = true
	root.add_child(game)
	await physics_frame
	await process_frame
	game.input_router.combat_swipe.connect(func(_a: Vector2, _b: Vector2): emitted += 1)
	var profile := game.progression.to_dict()
	_enter("feral_troll")
	await _assisted()
	game._end_combat_to_explore()
	_expect(game.input_router.duel == null and game.progression.to_dict() == profile and saves.writes.is_empty(),
		"Practice leaves no live pointer, damage or save")
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "options")
	await process_frame
	await process_frame
	_tap(menu._setting_buttons.parry_assist)
	var restored := saves.load_slot(0)
	_expect(not game._settings.parry_assist and restored.preferences.get("parry_assist") == false,
		"Opt out from settings; the choice survives save/load")
	_enter("iron_golem")
	await _strict()
	game._end_combat_to_explore()
	game.free()
	await process_frame
	print("Parry input: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))

func _enter(id: String) -> void:
	var duel := Main.PracticeDuel.new()
	var foe := EBEnemyCatalog.build_enemy(id)
	duel.configure(game.progression, foe, {"level": foe.level, "stage": 1, "chain_index": 0,
		"stepback": false, "kit": {Slot.WEAPON: "wpn_steel_edge"}})
	game._enter_isolated(duel, duel.kit)
	game._skip_faceoff()
	emitted = 0

func _until(index: int, lead: float) -> bool:
	var c := game.combat
	for i in ceili(6.0 / game.get_process_delta_time()):
		await process_frame
		if c.phase == P.ENEMY_WINDUP and c.chain_index == index and c.phase_timer <= lead:
			return true
	_expect(false, "Expected draw %d at %.2f s" % [index, lead])
	return false

func _drag(from: Vector2, delta: Vector2, mouse := false) -> void:
	var tip := from + delta
	if mouse:
		_mouse(from, true)
		var e := InputEventMouseMotion.new()
		e.position = tip
		e.relative = delta
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(e, true)
		_mouse(tip, false)
	else:
		_touch(2, from, true)
		var e := InputEventScreenDrag.new()
		e.index = 2
		e.position = tip
		root.push_input(e, true)
		_touch(2, tip, false)

func _assisted() -> void:
	var c := game.combat
	var hud := game.hud
	var center := root.get_visible_rect().get_center()
	if not await _until(0, 0.45):
		return
	_drag(center, Vector2.RIGHT * 32.0)
	_expect(c.parry_assist and emitted == 0 and not c.parry_open() and hud.feedback._parry == Vector2.ZERO,
		"An early short drag does not spend the stroke or attack")
	if not await _until(0, 0.30):
		return
	_expect(c.current_move.dir == D.RIGHT and c.parry_open() and hud.feedback._parry.x > 60.0,
		"The cue follows the live sweep before the old window")
	_drag(center, Vector2.UP * 38)
	_drag(center, Vector2.LEFT * 24)
	_expect(emitted == 0, "No wrong-axis flick or tap jitter")
	_drag(center, Vector2(-24, 23), true)
	_expect(c.stats.parries == 1 and emitted == 1 and c.stats.clean_parries == 0
		and c.phase == P.ENEMY_RECOVERY, "One early mouse parry, no repeated attack on release")
	var crossed := false
	for i in ceili(0.36 / game.get_process_delta_time()):
		await process_frame
		if game._impact_frozen:
			var foe := game._active_enemy_rig
			var bind := game.player_rig.clash_contact()
			crossed = foe.binding_blades() and game.player_rig.binding_blades() and \
				bind.distance_to(Geometry3D.get_closest_point_to_segment(bind, foe.socket_weapon_r.global_position,
					foe.blade_tip.global_position)) < 0.025
			break
	_expect(crossed and game.hud.feedback._parry == Vector2.ZERO, "Both weapons meet as the parry prompt clears")
	if not await _until(1, 0.25):
		return
	var rect := hud.get_shield_rect()
	_drag(Vector2(rect.end.x - 12.0, rect.get_center().y), Vector2.RIGHT * 33.0)
	_expect(c.stats.parries == 2 and not c.is_blocking and emitted == 2,
		"Sliding a thumb 33 px off the shield catches the reverse sweep")
	if not await _until(2, 0.10):
		return
	_drag(center, Vector2.DOWN * 36)
	_expect(not c.parry_open() and hud.feedback._parry == Vector2.ZERO and emitted == 2
		and "只能闪避" in hud._e_stun_lbl.text, "Red overhead is never a parry")
	_tap(hud._btn_dodge_l)
	var stone := false
	for i in ceili(1.0 / game.get_process_delta_time()):
		await process_frame
		stone = stone or game._slam_pending
		if stone and not game._slam_pending:
			break
	_expect(stone and c.stats.dodges == 1 and c.stats.parries == 2 and c.stats.damage_taken == 0,
		"Two deflections, one dodge and exactly one overhead landing")

func _strict() -> void:
	if not await _until(0, 0.29):
		return
	var c := game.combat
	var center := root.get_visible_rect().get_center()
	_expect(not c.parry_assist and not c.parry_open() and game.hud.feedback._parry == Vector2.ZERO,
		"The next session uses the strict setting")
	if not await _until(0, 0.11):
		return
	_drag(center, Vector2.RIGHT * 36)
	_expect(emitted == 0 and c.can_parry(PI) and not c.can_parry(PI * 0.25)
		and game.hud.feedback._parry == Vector2.ZERO, "Strict angle, length and no assist overlay")
	_drag(center, Vector2.LEFT * 75)
	_expect(emitted == 1 and c.stats.parries == 1, "A deliberate reverse swipe still works")
	if not await _until(1, 0.08):
		return
	_tap(game.hud._btn_dodge_l)
	var floor_cue := false
	for i in ceili(0.62 / game.get_process_delta_time()):
		await process_frame
		floor_cue = floor_cue or game._slam_pending
	_expect(c.stats.dodges == 1 and not floor_cue and c.stats.damage_taken == 0,
		"Ducking a sweep has no delayed slam or second hit")
