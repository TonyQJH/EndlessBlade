extends SceneTree

## Standalone: godot --headless --fixed-fps 60 --script res://tests/test_duel_integration.gd
const Main := preload("res://src/main.gd")

class MemorySaves:
	extends EBSaveManager
	var writes: Array[int] = []
	var deletes: Array[int] = []

	func has_slot(slot_index: int) -> bool:
		return slot_index == 2

	func load_slot(_slot_index: int) -> EBProgression:
		var prog := EBProgression.new()
		prog.skill_points = 7
		return prog

	func save_slot(slot_index: int, _prog: EBProgression) -> bool:
		writes.append(slot_index)
		return true

	func delete_slot(slot_index: int) -> bool:
		deletes.append(slot_index)
		return true

var game: Main
var saves := MemorySaves.new()
var guard: EBInteractable
var failed := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _run() -> void:
	game = Main.new()
	game.save_manager = saves # Even _ready's first lookup must use the in-memory store.
	game._active_slot = 2
	game._settings["muted"] = true
	root.add_child(game)
	if game.hud == null or game.hud.armory_menu == null:
		push_error("Cannot test duel input: game HUD failed to initialize")
		game.free()
		quit(1)
		return
	game.set_physics_process(false) # Step combat explicitly; keep real GUI and visual frames.
	await process_frame
	_test_asset_bindings()
	_test_armory()
	_test_portals()
	_test_exploration()
	_test_dodges()
	_test_guard()
	await _test_trail_and_pause()
	_test_rune_and_qte()
	_test_choice()
	_test_execution()
	game.free()
	print("Duel integration: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _test_asset_bindings() -> void:
	for key in EBSfxSynth.CC0_SFX_PATHS:
		var clip := game.sfx._streams.get(key) as AudioStream
		_expect(clip != null and clip.resource_path == EBSfxSynth.CC0_SFX_PATHS[key] and clip.get_length() > 0.0,
			"Recorded cue loads without being replaced by a fallback: " + key)
	for path in EBSfxSynth.CC0_BGM_PATHS.values():
		var clip := load(path) as AudioStream
		_expect(clip != null and clip.get_length() > 0.0, "Playable music: " + path)
	var cues := {}
	for spell in range(EBTypes.SpellId.FIRE, EBTypes.SpellId.DARK + 1):
		var guide := game.rune_recognizer.guide_stroke(spell)
		var result := game.rune_recognizer.recognize(guide)
		_expect(result.matched and result.spell == spell, "The displayed stroke casts spell %d" % spell)
		var cue: AudioStream = game.sfx._streams[EBSfxSynth.SPELL_SFX[spell]]
		cues[cue] = true
	_expect(cues.size() == 8, "Each spell has a distinct audio cue")

func _test_armory() -> void:
	var menu := game.hud.armory_menu
	var prog := game.progression
	prog.gold = 5000
	game.hud.menu_toggled.emit()
	_expect(menu.visible and not game.player.exploration_enabled, "Opening equipment suspends exploration")
	menu._tab_btns["store"].pressed.emit()
	var rows: EBArmoryMenu.GearList = menu._store_lists[EBTypes.EquipSlot.WEAPON]
	rows.buttons["wpn_rusted_blade"].pressed.emit()
	_expect(not menu._store_buy.disabled and menu._store_preview._id == "wpn_rusted_blade", "Selected store model and purchase action agree")
	menu._store_buy.pressed.emit()
	_expect(prog.owned_items.has("wpn_rusted_blade") and prog.gold == 4740 and
		game.player_rig._weapon_key == "wooden_training_sword", "Buy only keeps the old weapon in hand")
	menu._store_equip.pressed.emit()
	_expect(prog.gold == 4740 and game.player_rig._weapon_key == "medieval_arming_sword", "Equipping an owned weapon never charges twice")
	rows.buttons["wpn_steel_edge"].pressed.emit()
	menu._store_equip.pressed.emit()
	var viewed := 0
	for slot in menu._store_tabs:
		menu._store_tabs[slot].pressed.emit()
		var list: EBArmoryMenu.GearList = menu._store_lists[slot]
		for id in list.buttons:
			list.buttons[id].pressed.emit()
			var preview := menu._store_preview
			if preview._id == id and preview._turntable.get_child_count() > 0:
				viewed += 1
			if slot == EBTypes.EquipSlot.ARMOR:
				var model := preview._turntable.get_child(0) as EBSkinnedRig
				# The captain's arms are shorter. Measure the pose relative to
				# each elbow, not an assumed hip height on a different mesh.
				var right := model._bone_local_xform("RightForeArm").origin.direction_to(model.socket_weapon_r.position)
				var left := model._bone_local_xform("LeftForeArm").origin.direction_to(model.socket_shield_l.position)
				_expect(model._model_key == EBItemCatalog.get_item(id).mesh_key and not model.is_processing() and
					right.dot(Vector3.DOWN) > 0.9 and left.dot(Vector3.DOWN) > 0.9 and
					model._weapon_holder_r.get_child_count() == 0 and model._shield_holder_l.get_child_count() == 0,
					id + ": armor inspection uses a resting mannequin without hidden gear")
	_expect(viewed == EBItemCatalog.all_items().size(), "All five tabs select a 3D preview for every item")
	menu._tab_btns["character"].pressed.emit()
	_expect(prog.gold == 3960 and game.player_rig._weapon_key == "longsword" and
		menu._char_preview._rig._weapon_key == game.player_rig._weapon_key and menu._owned_sell.disabled,
		"Buy and equip updates both rigs and protects the equipped item")
	menu._owned_lists[EBTypes.EquipSlot.WEAPON].buttons["wpn_rusted_blade"].pressed.emit()
	var refund := prog.sell_value("wpn_rusted_blade")
	_expect(not menu._owned_sell.disabled and str(refund) in menu._owned_sell.text, "The sale button quotes the actual refund")
	menu._owned_sell.pressed.emit()
	_expect(not prog.owned_items.has("wpn_rusted_blade") and prog.gold == 3960 + refund, "Sale credits the quoted amount")
	menu.closed.emit()
	_expect(not menu.visible and game.player.exploration_enabled and saves.writes == [2, 2, 2, 2],
		"Closing the armory restores exploration after one save per transaction")
	saves.writes.clear()

func _test_portals() -> void:
	var spawn := game.player.global_position
	var director := game.cam_director
	for it in game.castle.interactables:
		if it.kind != EBInteractable.Kind.PORTAL:
			continue
		game.player.global_position = it.global_position
		game.player.velocity = Vector3.FORWARD * 6
		director._process(1.0)
		game.hud.interact_tapped.emit(it.interact_id)
		director._process(1.0 / 60.0)
		var pivot := game.player.global_position + Vector3.UP * 1.78
		var eye := director.camera.global_position
		var ray := PhysicsRayQueryParameters3D.create(pivot, eye, 1, [game.player.get_rid()])
		_expect(game.player.global_position.is_equal_approx(it.payload.dest) and game.player.velocity.is_zero_approx()
			and eye.distance_to(pivot) < 4.5 and game.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),
			it.interact_id + ": first visible frame stays inside the destination room")
	game.player.global_position = spawn
	director._process(1.0)
	saves.writes.clear()

func _test_exploration() -> void:
	_expect(game.progression.skill_points == 7, "Startup reads the selected slot")
	var gold: EBInteractable
	for it in game.castle.interactables:
		if it.kind == EBInteractable.Kind.ENEMY and guard == null:
			guard = it
		if it.kind == EBInteractable.Kind.GOLD_BAG and gold == null:
			gold = it
	game.player.global_position = gold.global_position
	game.hud.show_scout_info(guard.payload["enemy_def"])
	game.hud.menu_toggled.emit()
	game.hud.interact_tapped.emit(gold.interact_id)
	_try_character_changes()
	_expect(not gold.consumed and not game.hud.armory_menu.visible and not game.player.exploration_enabled, "Scout blocks underlying exploration")
	game.hud._scout_panel.hide()
	game.hud.interact_tapped.emit(gold.interact_id)
	_expect(gold.consumed and saves.writes == [2], "Loot saves only to the selected slot")
	game.player.global_position = guard.global_position + Vector3(0, 0, 2)
	game.hud.armory_menu.show()
	game.hud.interact_tapped.emit(guard.interact_id)
	_expect(not game._in_combat and game.input_router.mode == EBInputRouter.Mode.MENU, "Armory blocks duel interaction")
	game.hud.armory_menu.hide()
	game.player_rig.set_locomotion(1.0)
	game.hud.interact_tapped.emit(guard.interact_id)
	_expect(game._in_combat and game.player_rig._pose == "idle", "Entering a duel stops running")
	_try_character_changes()

func _try_character_changes() -> void:
	var writes := saves.writes.size()
	var menu := game.hud.armory_menu
	var prog := game.progression
	var gold := prog.gold
	var owned := prog.owned_items.duplicate()
	var equipped := prog.equipped.duplicate()
	# Even delayed signals from previously visible buttons must be harmless.
	menu.buy_requested.emit("wpn_rusted_blade", true)
	menu.equip_requested.emit("wpn_oathborn")
	menu.sell_requested.emit("wpn_steel_edge")
	menu.master_now_requested.emit("shd_wooden")
	_expect(not menu.visible and prog.gold == gold and prog.owned_items == owned and
		prog.equipped == equipped and not prog.is_mastered("shd_wooden"), "No trade, equip or mastery outside the armory")
	menu.save_slot_changed.emit(0)
	menu.restart_bl1_requested.emit()
	menu.reset_character_requested.emit()
	_expect(game._active_slot == 2 and saves.deletes.is_empty() and saves.writes.size() == writes, "Inactive character commands cannot change saves")

func _touch(index: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = down
	root.push_input(e, true)

func _tap(control: Control) -> void:
	var pos := control.get_global_rect().get_center()
	_touch(0, pos, true)
	_touch(0, pos, false)

func _mouse(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = pos
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)

func _test_dodges() -> void:
	var left := game.hud._btn_dodge_l.get_global_rect().get_center()
	var right := game.hud._btn_dodge_r.get_global_rect().get_center()
	_touch(4, left, true)
	_expect(game.combat.dodge_side == EBTypes.DodgeSide.LEFT and game.player_rig._pose == "dodge_l", "Left icon drives a left dodge")
	_touch(6, right, true)
	_touch(4, left, false)
	_expect(game.combat.dodge_side == EBTypes.DodgeSide.RIGHT and game.combat.dodge_held, "Releasing the old side preserves the second finger")
	for frame in 27:
		game._step_combat(1.0 / 60.0)
		game.player_rig._process(1.0 / 60.0)
	_expect(game.combat.dodge_timer > 0.0 and game.player_rig._pose == "dodge_r" and
		game.player_rig._cur_pivot_offset.x < -0.2, "Held dodge remains visibly off centre after a tap would end")
	_expect(is_equal_approx(game.player_rig._pose_duration, EBCombatEngine.DODGE_WINDOW_HOLD_MAX),
		"Held dodge extends the pose only up to the configured cap")
	for frame in 9:
		game._step_combat(1.0 / 60.0)
		game.player_rig._process(1.0 / 60.0)
	_expect(game.combat.dodge_side == EBTypes.DodgeSide.NONE and game.player_rig._pose == "idle",
		"Animation and invulnerability expire together")
	_touch(6, right, false)
	game._on_menu_toggled()
	game.hud.restart_battle_pressed.emit()

func _test_guard() -> void:
	var c := game.hud.get_shield_rect().get_center()
	var end := c + Vector2(240, -20)
	_touch(7, c, true)
	_touch(3, c, true)
	_touch(3, c, false)
	_expect(game.input_router._shield_finger == 7 and game.combat.is_blocking, "Only the touch that raised the shield owns it")
	var drag := InputEventScreenDrag.new()
	drag.index = 7
	drag.position = end
	root.push_input(drag, true)
	_expect(not game.combat.is_blocking and game.input_router._swipe_finger == 7, "Sliding off transfers the captured touch to a swipe")
	_touch(7, end, false)
	game._on_shield_hold(false)
	_expect(game.player_rig._pose == "swing", "Shield release preserves the slash")
	_mouse(c, true)
	_expect(game.input_router._shield_finger == -2 and game.combat.is_blocking, "Mouse ownership is distinct from no touch")
	var motion := InputEventMouseMotion.new()
	motion.position = end
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	_mouse(end, false)
	_expect(not game.combat.is_blocking and game.player_rig._pose == "swing", "Mouse slide also slashes")

	var move := EBEnemyCatalog.make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.STEPBACK_CHARGE,
			0.6, 0.22, 0.2, 1.0, EBTypes.DodgeSide.EITHER, {"blockable": true, "element": EBTypes.Element.NONE})
	game.combat.enemy["chains"] = [[move]]
	game.combat.events.append({"type": "stepback_started"})
	game._step_combat(0.9)
	_expect(game._active_enemy_rig._pose == "stepback", "Windup preserves stepback charge")
	game._step_combat(0.61)
	game._on_shield_hold(true)
	game._step_combat(0.13)
	_expect(game.player_rig._pose == "block_hit", "A real impact plays shield recoil")
	game.player_rig._process(0.26)
	game._process(0.26)
	_expect(game.player_rig._pose == "block", "Held shield returns after recoil")

func _test_trail_and_pause() -> void:
	game._on_combat_swipe(Vector2.ZERO, Vector2(200, 0))
	game._step_combat(0.001)
	_expect(game.player_trail._samples.is_empty(), "Physics does not sample the old blade pose")
	await process_frame
	var samples := game.player_trail._samples
	var blade := game.player_rig.get_blade_world_segment()
	_expect(samples.size() == 1 and samples[0]["tip"].is_equal_approx(blade[1]), "Ribbon samples the current rendered socket exactly once")
	game._on_combat_swipe(Vector2.ZERO, Vector2(-200, 0))
	_expect(samples.is_empty(), "New swings never bridge to old samples")
	await process_frame
	var time := game.player_rig._pose_time
	var battle_time := game.combat.battle_time
	game.combat.super_charge = 100.0
	_tap(game.hud._btn_pause)
	_expect(paused and game.hud._combat_pause_modal.can_process(), "Only pause UI remains interactive")
	_try_character_changes()
	game.hud.super_pressed.emit()
	game.hud.dodge_right_down.emit()
	_touch(5, game.hud.get_shield_rect().get_center(), true)
	game._step_combat(2.0)
	await process_frame
	_expect(game.player_rig._pose_time == time and game.combat.battle_time == battle_time and samples.size() == 1, "Pause freezes rigs, combat and trails")
	_expect(game.combat.super_charge == 100.0 and not game.combat.dodge_held and not game.combat.is_blocking, "Paused HUD actions are ignored")
	var resume := game.hud._combat_pause_modal.find_children("*", "Button", true, false)[0] as Button
	_tap(resume)
	_expect(not paused, "Touch can resume the paused tree")
	if not paused:
		_tap(game.hud._btn_pause)
	var key := InputEventAction.new()
	key.action = "pause_menu"
	key.pressed = true
	root.push_input(key, true)
	_expect(not paused and game.input_router.mode == EBInputRouter.Mode.COMBAT, "Keyboard can resume a paused tree")
	_touch(5, game.hud.get_shield_rect().get_center(), false)
	game._on_menu_toggled()
	game.hud.restart_battle_pressed.emit()
	_expect(game.player_trail._samples.is_empty() and game.enemy_trail._samples.is_empty() and not game.enemy_trail.emitting, "Restart clears both ribbons")

func _test_rune_and_qte() -> void:
	game.combat.magic_charge = 100.0
	game.combat.player_spells = [{"id": EBTypes.SpellId.HEAL, "level": 1}]
	game.hud.magic_pressed.emit()
	_touch(1, Vector2(400, 400), true)
	_tap(game.hud._btn_pause)
	_expect(paused, "The drawing layer does not trap the pause button")
	game.hud.rune_stroke_completed.emit(PackedVector2Array())
	game.hud.combat_resume_pressed.emit()
	_touch(1, Vector2(400, 400), false)
	_expect(game.combat.magic_drawing and game.hud._rune_stroke.is_empty() and game.input_router.mode == EBInputRouter.Mode.RUNE_DRAW, "Resume discards an unfinished rune and restores drawing mode")
	_tap(game.hud._btn_dodge_l)
	_expect(not game.combat.magic_drawing and not game.hud._rune_pad.visible and game.input_router.mode == EBInputRouter.Mode.COMBAT, "Engine cancellation also closes the rune overlay")
	game.hud.magic_pressed.emit()
	var shield := game.hud.get_shield_rect().get_center()
	_touch(8, shield, true)
	_expect(game.combat.is_blocking and game.input_router._shield_finger == 8 and not game.combat.magic_drawing, "Shield takes ownership when it interrupts a rune")
	_touch(8, shield, false)
	_expect(not game.combat.is_blocking and game.input_router._shield_finger == -1, "The interrupting shield still receives its release")
	game.hud.magic_pressed.emit()
	game._on_menu_toggled()
	game.hud.restart_battle_pressed.emit()
	_expect(not game.combat.magic_drawing and not game.hud._rune_pad.visible, "Restart removes rune input")

	var slash := EBEnemyCatalog.make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH,
			0.5, 0.22, 0.2, 1.0, EBTypes.DodgeSide.EITHER, {"clash_chance": 1.0})
	game.combat.enemy["chains"] = [[slash]]
	for win in [true, false]:
		game._step_combat(0.9)
		game._step_combat(0.4)
		game._on_combat_swipe(Vector2.ZERO, Vector2(200, 0))
		game._step_combat(0.01)
		_expect(game.hud._btn_clash.visible and game.player_rig._pose == "clash", "Parry enters clash")
		game._on_menu_toggled()
		game.hud.clash_tapped.emit()
		game._on_combat_tap(Vector2.ZERO)
		_expect(game.combat.clash_taps == 0, "Paused QTE taps cannot advance combat")
		game.hud.combat_resume_pressed.emit()
		if win:
			for _i in range(EBCombatEngine.CLASH_TAPS_NEEDED):
				game.hud.clash_tapped.emit()
		game._step_combat(0.01 if win else 2.7)
		_expect(game.cam_director.mode == EBCameraDirector.CamMode.DUEL and game.player_rig._pose != "clash" and game._active_enemy_rig._pose != "clash", "Clash win and loss both restore poses and camera")
		if win:
			game._step_combat(1.9)
			_expect(game._active_enemy_rig._pose == "staggered", "Stab timeout enters break")
			game._step_combat(2.5)
			_expect(game._active_enemy_rig._pose == "idle", "Break end releases stagger")

func _test_choice() -> void:
	game.combat.enemy["has_three_phases"] = true
	game.combat._damage_enemy(ceili(game.combat.enemy_max_hp * 0.4), EBTypes.Element.NONE, "slash")
	game._step_combat(0.01)
	game._on_menu_toggled()
	_expect(game.hud._god_king_modal.visible and not paused, "A choice cannot be bypassed via pause")
	game.hud.god_king_choice.emit(false)
	game._step_combat(0.8)
	_expect(not game.hud.is_any_overlay_open() and game._active_enemy_rig._pose == "idle", "Refusal releases the kneeling pose and overlay")

func _start_execution() -> void:
	game.combat.enemy_hp = 1
	game.combat._enter_break(EBTypes.BreakKind.PARRY)
	game._on_combat_swipe(Vector2.ZERO, Vector2(200, 0))
	game._step_combat(0.01)
	_expect(game._in_execution and game._active_enemy_rig._pose == "death", "Lethal hit cannot overwrite death with a later hit reaction")

func _test_execution() -> void:
	_start_execution()
	game._on_menu_toggled()
	game._step_combat(2.0)
	_expect(game._in_execution and saves.writes == [2], "Pause also freezes pending rewards")
	game.hud.restart_battle_pressed.emit()
	game._step_combat(1.6)
	_expect(not game._in_execution and not game.hud._cutscene_root.visible and not guard.consumed, "Restart cancels execution")
	_start_execution()
	game._on_menu_toggled()
	game.hud.retreat_battle_pressed.emit()
	game._step_combat(2.0)
	_expect(not paused and not game._in_combat and game.player_rig._pose == "idle" and saves.writes == [2], "Retreat discards execution without settlement")
	game._begin_duel(guard)
	_start_execution()
	game._step_combat(1.6)
	_expect(guard.consumed and saves.writes == [2, 2], "Only the completed execution saves a victory")
	_expect(game.hud._victory_panel.visible and game.hud._victory_body.text.ends_with(str(game.progression.skill_points)), "Rewards use actual skill points")
	_try_character_changes()
