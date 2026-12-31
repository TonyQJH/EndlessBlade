extends SceneTree

## Standalone: godot --headless --fixed-fps 60 --script res://tests/test_duel_integration.gd
const Main := preload("res://src/main.gd")

class MemorySaves:
	extends EBSaveManager
	var writes: Array[int] = []
	var deletes: Array[int] = []
	var slots := {}
	var reject_write := false

	func has_slot(slot_index: int) -> bool:
		return slot_index == 2 or slots.has(slot_index)

	func load_slot(slot_index: int) -> EBProgression:
		var prog := EBProgression.new()
		prog.skill_points = 7
		if slots.has(slot_index):
			prog.from_dict(slots[slot_index])
		return prog

	func save_slot(slot_index: int, prog: EBProgression) -> bool:
		if reject_write:
			return false
		writes.append(slot_index)
		slots[slot_index] = prog.to_dict()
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
	_test_staging()
	await _test_armory()
	_test_portals()
	_test_exploration()
	_test_dodges()
	_test_guard()
	await _test_trail_and_pause()
	_test_rune_and_qte()
	_test_choice()
	_test_cutscene_and_impact()
	_test_execution()
	await _test_profiles()
	await _test_stat_flow()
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
	var ranks := {}
	var normal_ranks := {}
	var origins := {}
	var bonus_count := 0
	var font := game.hud._p_hp_lbl.get_theme_default_font()
	var supported := font.get_font_name() == "Citadel UI SC"
	for item in EBItemCatalog.all_items().values():
		for ch in str(item.name_zh):
			supported = supported and font.has_char(ch.unicode_at(0))
		origins[item.unlock] = int(origins.get(item.unlock, 0)) + 1
		for key in item.bonuses:
			if EBProgression.BONUS_RATES.has(key):
				bonus_count += 1
				break
		for spell in item.spells:
			var pair := Vector2i(spell.id, spell.level)
			ranks[pair] = true
			if item.unlock in ["starter", "store"]:
				normal_ranks[pair] = true
	_expect(supported, "The game uses the bundled font and has glyphs for every item name")
	_expect(bonus_count == 13, "Drop bonuses are bound on thirteen catalog items")
	print("Catalog: ", origins, "; spell/rank pairs: ", ranks.size(), " total, ", normal_ranks.size(), " starter/store")

func _test_staging() -> void:
	var distinct := {}
	var styles := {}
	var shots := {}
	var shoulders := {}
	var director := game.cam_director
	var spawn := game.player.global_position
	var budget := 0
	for it in game.castle.interactables:
		budget += int(it.payload.get("gold", 0))
		if it.kind != EBInteractable.Kind.ENEMY:
			continue
		var rig: EBSkinnedRig = game.castle.enemy_rigs[it.interact_id]
		distinct[it.payload.enemy_id] = true
		styles[rig.archetype] = true
		budget += int(it.payload.enemy_def.gold_reward)
		var approach := Vector3.LEFT if it.interact_id.begins_with("enc_balcony") else Vector3.BACK
		var gap := EBCameraDirector.measure_spacing(game.player_rig, rig)
		var enemy: Dictionary = it.payload.enemy_def
		var spot := director.duel_position(rig.position + approach * 3.0, rig.position, rig.rig_height, gap, enemy)
		game.player.global_position = spot
		director.enter_duel(spot, rig.position, rig.rig_height, rig._weapon_length, enemy)
		director._process(1.0)
		var start := director.camera.global_transform
		var away := rig.position.direction_to(spot)
		var offset := start.origin - spot
		var lateral := offset.dot(Vector3.UP.cross(away))
		# Local metres, independent of the room's world position and yaw.
		shots[Vector3(lateral, offset.y, offset.dot(away)).snapped(Vector3.ONE * 0.2)] = true
		shoulders[signf(lateral)] = true
		var crown := rig.position + Vector3.UP * rig.rig_height
		var high := director.camera.unproject_position(crown) / root.get_visible_rect().size
		_expect(high.y > 0.09 and high.y < 0.54 and high.x > 0.1 and high.x < 0.9,
			"%s: opponent below top strip at %s" % [it.interact_id, high])
		if rig.archetype == EBTypes.EnemyArchetype.GIANT_TITAN:
			_expect(offset.y < 1.15 and -start.basis.z.y > 0.12, it.interact_id + ": low eye looking up at the giant")
		director.break_focus = true
		director._process(1.0)
		_expect(director.camera.global_position.distance_to(start.origin) > 0.20 and director.camera.is_position_in_frustum(crown),
			it.interact_id + ": opening moves in, keeping the head in view")
		director.break_focus = false
		director._process(1.0)
		_expect(director.camera.global_transform.is_equal_approx(start), it.interact_id + ": recovers the same sightline for the next tell")
		if rig.archetype != EBTypes.EnemyArchetype.GIANT_TITAN:
			director.set_clash_zoom(true)
			director._process(1.0)
			var head := rig.position + Vector3.UP * (rig.rig_height * 0.93)
			_expect(director.camera.is_position_in_frustum(head) and director.camera.unproject_position(head).y
				> root.get_visible_rect().size.y * 0.08, it.interact_id + ": clash keeps the opponent's head below the health strip")
			director.set_clash_zoom(false)
			director._process(1.0)
		director.enter_mid_battle_cutscene(rig.position, rig.rig_height)
		var visible := true
		var clearance := INF
		var chest := rig.position + Vector3.UP * rig.rig_height * 0.64
		for frame in 90:
			director._process(1.0 / 60.0)
			var eye := director.camera.global_position
			var point := Geometry2D.get_closest_point_to_segment(Vector2(spot.x, spot.z),
				Vector2(chest.x, chest.z), Vector2(eye.x, eye.z))
			clearance = minf(clearance, point.distance_to(Vector2(spot.x, spot.z)))
			visible = visible and director.camera.is_position_in_frustum(chest)
		_expect(visible and clearance > 0.55, "%s: phase camera passes beside player, clearance %.2f" % [it.interact_id, clearance])
	_expect(distinct.size() == 10 and styles.size() == 5, "Ten fixed encounters exercise ten different profiles and all five attack families")
	_expect(shots.size() == distinct.size() and shoulders.size() == 2, "Distinct fight-relative angles across the two shoulders")
	print("World: ", game.castle.interactables.size(), " interactions, ", distinct.size(), " enemies, ",
		styles.size(), " combat families; sum of fixed first-run gold sources (not a route): ", budget)
	game.player.global_position = spawn
	director.return_to_explore()
	director.attach_player(game.player)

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
	var original := prog.to_dict()
	menu._mode_buttons["try"].pressed.emit()
	_expect(menu._char_preview.visible and menu._char_preview._rig._weapon_key == "medieval_arming_sword"
		and game.player_rig._weapon_key == "wooden_training_sword" and prog.to_dict() == original
		and saves.writes.is_empty(), "Trying unowned equipment changes only the private model")
	menu._mode_buttons.current.pressed.emit()
	_expect(menu._char_preview._rig._weapon_key == game.player_rig._weapon_key, "Current loadout side of the comparison uses the real equipped item")
	menu._mode_buttons.item.pressed.emit()
	await process_frame
	await process_frame
	var view := menu._store_preview
	var center := view.get_global_rect().get_center()
	var yaw := view._turntable.rotation.y
	_touch(3, center, true)
	_touch(4, center, true)
	_touch(4, center, false)
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = center + Vector2(88, 0)
	drag.relative = Vector2(88, 0)
	root.push_input(drag, true)
	_touch(3, drag.position, false)
	_expect(absf(view._turntable.rotation.y - yaw) > 0.2 and view._touch_id == -1, "The owning finger rotates a shop item; a second finger cannot release it")
	var first := rows.buttons.wpn_steel_edge.get_global_rect().get_center()
	_touch(5, first, true)
	for step in 5:
		var pan := InputEventScreenDrag.new()
		pan.index = 5
		pan.position = first - Vector2(0, (step + 1) * 41)
		pan.relative = Vector2(0, -41)
		root.push_input(pan, true)
	_touch(5, first - Vector2(0, 205), false)
	await process_frame
	_expect(rows.scroll_vertical > 30 and menu._selected_store_id == "wpn_rusted_blade",
		"Touch list must move without buying/selecting a row: y=%d selected=%s" % [rows.scroll_vertical, menu._selected_store_id])
	rows.scroll_vertical = 0
	await process_frame
	_tap(rows.buttons.wpn_steel_edge)
	_expect(menu._selected_store_id == "wpn_steel_edge" and saves.writes.is_empty(), "A deliberate finger tap after a drag selects without buying")
	_tap(rows.buttons.wpn_rusted_blade)
	menu._filter_buttons[1].pressed.emit()
	_expect(not rows.buttons["wpn_oathborn"].visible and not rows.buttons["wpn_endless_blade"].visible
		and rows.buttons["wpn_rusted_blade"].visible, "Affordable means available, not owned and actually within budget")
	menu._store_buy.pressed.emit()
	_expect(prog.owned_items.has("wpn_rusted_blade") and prog.gold == 4740 and
		game.player_rig._weapon_key == "wooden_training_sword" and menu._selected_store_id == "wpn_rusted_blade"
		and not menu._store_buy.visible, "Buy only keeps the old weapon and never replaces the selection with another purchase")
	menu._store_equip.pressed.emit()
	_expect(prog.gold == 4740 and game.player_rig._weapon_key == "medieval_arming_sword", "Equipping an owned weapon never charges twice")
	rows.buttons["wpn_steel_edge"].pressed.emit()
	menu._store_equip.pressed.emit()
	var after_purchase := prog.to_dict()
	var viewed := 0
	var matching := 0
	var cells := {}
	for slot in menu._store_tabs:
		menu._store_tabs[slot].pressed.emit()
		var list: EBArmoryMenu.GearList = menu._store_lists[slot]
		for id in list.buttons:
			list.buttons[id].pressed.emit()
			var preview := menu._store_preview
			if preview._id == id and preview._turntable.get_child_count() > 0:
				viewed += 1
			var image := EBArmoryMenu.Art.icon(id)
			if image and image.atlas and Rect2(Vector2.ZERO, image.atlas.get_size()).encloses(image.region):
				cells[image.region] = true
			var predicted := prog.preview_stats(id)
			var matches: bool = menu._readout.title.text == EBItemCatalog.get_item(id).name_zh
			for key in menu._readout.rows:
				matches = matches and menu._readout.rows[key][2].text == str(predicted[key])
			if matches:
				matching += 1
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
	_expect(cells.size() == viewed, "Every piece has a distinct and in-bounds baked thumbnail cell")
	_expect(matching == viewed and prog.to_dict() == after_purchase, "Each 3D preview shows full hypothetical stats without modifying the profile")
	_expect(menu._mode_buttons["try"].disabled, "Rings use a stone preview rather than pretending to replace a visible body mesh")
	menu._store_tabs[EBTypes.EquipSlot.WEAPON].pressed.emit()
	rows.buttons.wpn_endless_blade.pressed.emit()
	_expect(menu._store_buy.disabled and menu._store_equip.disabled and "解锁" in menu._quote.text, "Locked items show their requirement, not an offer")
	menu._mode_buttons["try"].pressed.emit()
	_expect(menu._char_preview._rig._weapon_key == "moonlight_greatsword" and prog.to_dict() == after_purchase, "Even locked gear is safe to inspect")
	menu._mode_buttons.item.pressed.emit()
	menu._store_tabs[EBTypes.EquipSlot.ARMOR].pressed.emit()
	menu._filter_buttons[1].pressed.emit()
	_expect(menu._selected_store_id == "" and menu._empty.visible and not menu._store_actions.visible, "No stale quote or product in an empty filter")
	menu._filter_buttons[0].pressed.emit()
	menu._tab_btns["character"].pressed.emit()
	_expect(prog.gold == 3960 and game.player_rig._weapon_key == "longsword" and
		menu._char_preview._rig._weapon_key == game.player_rig._weapon_key and menu._owned_sell.disabled,
		"Buy and equip updates both rigs and protects the equipped item")
	menu._owned_lists[EBTypes.EquipSlot.WEAPON].buttons["wpn_rusted_blade"].pressed.emit()
	var refund := prog.sell_value("wpn_rusted_blade")
	_expect(not menu._owned_sell.disabled and str(refund) in menu._owned_sell.text, "The sale button quotes the actual refund")
	menu._owned_sell.pressed.emit()
	_expect(prog.gold == 3960 and prog.owned_items.has("wpn_rusted_blade") and saves.writes.size() == 3, "Arming a sale does not mutate the save")
	menu._owned_lists[EBTypes.EquipSlot.WEAPON].buttons.wpn_steel_edge.pressed.emit()
	menu._owned_lists[EBTypes.EquipSlot.WEAPON].buttons.wpn_rusted_blade.pressed.emit()
	menu._owned_sell.pressed.emit()
	_expect(prog.gold == 3960 and "确认" in menu._owned_sell.text, "Selection changes disarm a pending sale")
	menu._owned_sell.pressed.emit()
	_expect(not prog.owned_items.has("wpn_rusted_blade") and prog.gold == 3960 + refund, "Sale credits the quoted amount")
	menu.closed.emit()
	_expect(not menu.visible and game.player.exploration_enabled and saves.writes == [2, 2, 2, 2],
		"Closing the armory restores exploration after one save per transaction")
	saves.writes.clear()

func _test_portals() -> void:
	var spawn := game.player.global_position
	var director := game.cam_director
	var blocked := 0
	for it in game.castle.interactables:
		if it.kind == EBInteractable.Kind.PORTAL and it.locked:
			game.player.global_position = it.global_position
			game.hud.interact_tapped.emit(it.interact_id)
			if game.player.global_position == it.global_position:
				blocked += 1
	_expect(blocked == 3 and saves.writes.is_empty(), "Stone exit and both lift exits refuse early input without saving")
	for it in game.castle.interactables:
		if it.interact_id in ["enc_dungeon_1", "enc_dungeon_2", "enc_elevator_golem"]:
			it.mark_consumed()
	game.castle.sync_locks()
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
	game.progression.castle_state.current_room = "entry_gate"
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
	var points := prog.skill_points
	var owned := prog.owned_items.duplicate()
	var equipped := prog.equipped.duplicate()
	# Even delayed signals from previously visible buttons must be harmless.
	menu.buy_requested.emit("wpn_rusted_blade", true)
	menu.equip_requested.emit("wpn_oathborn")
	menu.sell_requested.emit("wpn_steel_edge")
	menu.master_now_requested.emit("shd_wooden")
	menu.stat_allocation_requested.emit({"health": 1})
	menu.stat_upgrade_requested.emit("magic")
	_expect(prog.skill_points == points, "A delayed allocation cannot spend points through another overlay or a duel")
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
		# The second neutral interval is shorter than the duel introduction.
		# Move to the real pre-impact instant, not 1.3 s past an arbitrary phase.
		_expect(game.combat.phase == EBTypes.CombatPhase.NEUTRAL, "Both repetitions start in neutral")
		game._step_combat(game.combat.phase_timer)
		_expect(game.combat.phase == EBTypes.CombatPhase.ENEMY_WINDUP, "Reaching the neutral boundary starts a fresh windup")
		game._step_combat(game.combat.phase_timer - 0.10)
		game._on_combat_swipe(Vector2.ZERO, Vector2(200, 0))
		game._step_combat(0.01)
		_expect(game.hud._btn_clash.visible and game.player_rig._pose == "clash", "Parry enters clash")
		game.combat.super_charge = 100
		game.hud.super_pressed.emit()
		game.hud.magic_pressed.emit()
		_expect(game.combat.phase == EBTypes.CombatPhase.CLASH_QTE and not game.combat.magic_drawing and
			game.combat.super_charge == 100, "Hidden commands cannot bypass a clash or cover it with another overlay")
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
			game.cam_director._process(1.0)
			game._project_stab()
			var target := game.hud._btn_stab.get_global_rect()
			var hp := game.combat.enemy_hp
			game._on_combat_tap(Vector2.ZERO)
			game._on_combat_tap(target.position + Vector2(3, 3))
			_expect(game.combat.enemy_hp == hp and game.combat.stab_targets_left == 2, "Outside a circular weak spot, including its bounding-box corners, taps do nothing")
			_tap(game.hud._btn_stab)
			_expect(game.combat.stab_targets_left == 1 and game.combat.enemy_hp < hp
				and target.get_center().distance_to(game.hud._btn_stab.get_global_rect().get_center()) > 10.0,
				"A real touch hits the moving target once and switches shoulders")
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

func _test_cutscene_and_impact() -> void:
	game._on_menu_toggled()
	game.hud.restart_battle_pressed.emit()
	game.combat._damage_enemy(ceili(game.combat.enemy_max_hp * 0.4), EBTypes.Element.NONE, "slash")
	game._step_combat(0.01)
	var before := game.combat.phase_timer
	var pos := game.hud._btn_ff.get_global_rect().get_center()
	_touch(6, pos, true)
	_expect(is_equal_approx(before, game.combat.phase_timer), "Pressing fast-forward never jumps a fixed amount")
	game._step_combat(0.1)
	_expect(is_equal_approx(before - game.combat.phase_timer, 0.35), "Holding accelerates only the cut-in at 3.5x")
	_touch(6, pos, false)
	game._step_combat(0.1)
	_expect(is_equal_approx(before - game.combat.phase_timer, 0.45), "Releasing returns to real time")
	game._step_combat(game.combat.phase_timer + 0.01)
	game.combat._enter_break(EBTypes.BreakKind.PARRY)
	game._on_combat_swipe(Vector2.ZERO, Vector2(200, 0))
	game._step_combat(0.01)
	for i in 7:
		game._physics_process(1.0 / 60.0)
	_expect(game._impact_frozen and not game.player_rig.can_process() and not game.enemy_trail.can_process()
		and not game.cam_director.can_process() and not game.vfx.can_process(), "Impact holds both models, camera, effects and ribbons")
	game._on_menu_toggled()
	game.hud.restart_battle_pressed.emit()
	_expect(not game._impact_frozen and game.player_rig.can_process() and game.vfx._active_fx.is_empty(), "Restart during hit stop releases the renderers and clears stale bursts")
	game.combat.enemy_hp = 1
	game.combat.player_spells = [{"id": EBTypes.SpellId.ICE, "level": 1}]
	game.combat.cast_spell(EBTypes.SpellId.ICE)
	game._step_combat(0.01)
	_expect(game._in_execution and game._active_enemy_rig._pose == "death" and game.vfx._active_fx.any(
		func(fx: Dictionary): return fx.spell_id == EBTypes.SpellId.ICE), "A lethal spell retains its own effect before the final pose")
	game._on_menu_toggled()
	game.hud.restart_battle_pressed.emit()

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
	var prog := game.progression
	prog.owned_items.append("wpn_broad_mace")
	prog.equip_item("wpn_broad_mace")
	game.player_rig.apply_player_loadout(prog.equipped)
	prog.item_xp.wpn_broad_mace = prog.required_mastery_xp("wpn_broad_mace") - 3
	var balance := prog.gold
	game._begin_duel(guard)
	_start_execution()
	game._step_combat(1.6)
	_expect(guard.consumed and saves.writes == [2, 2], "Only the completed execution saves a victory")
	_expect(game.hud._victory_panel.visible and game.hud._victory_body.text.ends_with(str(game.progression.skill_points)), "Rewards use actual skill points")
	_expect(("+" + str(prog.gold - balance) + " G") in game.hud._victory_loot.text and
		prog.gold - balance > int(game.combat.enemy.gold_reward), "The receipt shows actual gold after multipliers")
	_expect(game.hud._victory_items.get_child_count() == 5 and game.hud._reward_item == "wpn_broad_mace"
		and "+3 " in game.hud._victory_items.get_child(0).get_child(3).text, "Mastery rows show only the absorbed share and select newly mastered gear")
	_try_character_changes()

func _test_profiles() -> void:
	var menu := game.hud.armory_menu
	game.hud.reward_gear_requested.emit(game.hud._reward_item)
	_expect(not game.hud.is_dialog_open() and menu.visible and menu._selected_owned_id == "wpn_broad_mace",
		"Victory links directly to the relevant inventory item after settlement")
	menu._tab_btns.options.pressed.emit()
	menu._setting_buttons.large_dodge.pressed.emit()
	_expect(game.hud._btn_dodge_r.size.x == 208 and saves.slots[2].preferences.large_dodge,
		"Larger dodge targets change hit geometry and persist in the active slot")
	var other := EBProgression.new()
	other.castle_state.current_room = "dungeon_cells"
	saves.slots[0] = other.to_dict()
	menu.save_slot_changed.emit(0)
	_expect(game.player.global_position.is_equal_approx(game.castle.CHECKPOINTS.dungeon_cells)
		and game.hud._btn_dodge_l.size.x == 150 and game._active_slot == 0, "Switching restores the saved room and its controls")
	game.player.global_position.y = -12.0
	game._track_checkpoint()
	_expect(game.player.global_position.is_equal_approx(game.castle.CHECKPOINTS.dungeon_cells), "Out-of-bounds recovery uses the last safe room")
	menu.save_slot_changed.emit(2)
	await physics_frame
	_expect(game.hud._btn_dodge_r.size.x == 208 and game.progression.is_mastered("wpn_broad_mace")
		and game.player.global_position.is_equal_approx(game.castle.CHECKPOINTS.entry_gate),
		"Returning to the first profile restores its own gains, room and controls")
	menu.closed.emit()

func _test_stat_flow() -> void:
	# Cross a cycle boundary, which used to bypass the entire reward screen.
	var prog := game.progression
	var hud := game.hud
	var menu := hud.armory_menu
	var before := prog.skill_points
	var level := prog.level
	var mastered := prog.mastered_items.size()
	game.castle.open_gate("gate_throne_inner", true)
	game.castle.sync_locks()
	for it in game.castle.interactables:
		if it.interact_id == "enc_god_king":
			game.player.global_position = it.global_position + Vector3.BACK * 2.0
			game._begin_duel(it)
	_start_execution()
	game._step_combat(1.6)
	await process_frame
	await process_frame
	var earned := prog.mastered_items.size() - mastered
	var bonus := (prog.level - level) * 2
	_expect(earned > 0 and bonus > 0 and prog.bloodline == 2 and prog.skill_points == before + earned + bonus,
		"First mastery and multi-level gains carry into the new cycle exactly once")
	_expect(hud._victory_stats.is_visible_in_tree() and ("精通 +%d" % earned) in hud._victory_body.text
		and ("升级 +%d" % bonus) in hud._victory_body.text, "Reward lists mastery, level grants and available points separately")
	var writes := saves.writes.size()
	_tap(hud._victory_stats)
	await process_frame
	_expect(menu.visible and menu._stats != null and game.input_router.mode == EBInputRouter.Mode.MENU,
		"A touch goes from the receipt to allocation without unpausing exploration")
	if not menu._stats:
		return
	var settled := prog.to_dict()
	saves.reject_write = true
	_tap(menu._stats.plus.health)
	_tap(menu._stats.confirm)
	saves.reject_write = false
	_expect(prog.to_dict() == settled and "保存失败" in menu._stats._hint.text, "A failed write rolls the whole allocation back")
	await process_frame
	for key in ["health", "attack", "shield", "magic"]:
		_tap(menu._stats.plus[key])
	var preview := prog.preview_allocations({"health": 1, "attack": 1, "shield": 1, "magic": 1})
	_expect(saves.writes.size() == writes and prog.to_dict() == settled and "→" in menu._stats.vitals.text,
		"Draft changes only the projected values")
	_tap(menu._stats.confirm)
	_expect(saves.writes.size() == writes + 1 and saves.writes.back() == 2 and prog.skill_points == settled.skill_points - 4
		and saves.load_slot(2).get_effective_stats() == preview, "One tap commits four points in one write to the active slot")
	menu.closed.emit()
	await process_frame
	_tap(hud._explore_stats)
	await process_frame
	_expect(menu.visible and menu._stats != null and menu._stats.confirm.disabled, "Explore shortcut opens an empty draft")
	menu.save_slot_changed.emit(0)
	menu.save_slot_changed.emit(2)
	menu.closed.emit()
	await physics_frame
	for it in game.castle.interactables:
		if it.interact_id == "enc_entry_guard":
			game.player.global_position = it.global_position + Vector3.BACK * 2.0
			game._begin_duel(it)
	var c := game.combat
	_expect(game._in_combat and c.player_hp == preview.hp and c.player_max_hp == preview.max_hp
		and c.player_attack == preview.attack and c.player_shield_hp == preview.shield and c.player_magic_stat == preview.magic,
		"After a reload the next duel uses the exact HP, attack, guard and magic shown in the draft")
	game._end_combat_to_explore()
	game._on_menu_toggled()
	prog = game.progression
	game._on_buy_item("hlm_iron_pot", false)
	menu.inspect_owned("hlm_iron_pot")
	menu._filter_buttons[1].pressed.emit()
	await process_frame
	var cost := prog.instant_master_cost("hlm_iron_pot")
	var ledger := prog.to_dict()
	_tap(menu._owned_master)
	_expect(prog.to_dict() == ledger and "确认" in menu._owned_master.text, "Paid mastery first quotes the precise price")
	saves.reject_write = true
	_tap(menu._owned_master)
	saves.reject_write = false
	_expect(prog.to_dict() == ledger and "保存失败" in menu._quote.text, "A failed mastery write restores gold, XP and points")
	await process_frame
	_tap(menu._owned_master)
	_tap(menu._owned_master)
	var gain := prog.skill_points - int(ledger.skill_points)
	_expect(prog.is_mastered("hlm_iron_pot") and prog.gold == ledger.gold - cost and gain == 1 + 2 * (prog.level - ledger.level)
		and menu._owned_master.disabled and ("获得 %d 属性点" % gain) in menu._quote.text and saves.slots[2] == prog.to_dict(),
		"Confirming paid mastery preserves the selected item and reports the whole point grant")
	menu.closed.emit()
