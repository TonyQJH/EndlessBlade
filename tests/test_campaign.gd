extends "res://tests/test_duel_integration.gd"

## Input hand-off and escrow. No disk-backed slot, no editor-only calls.
## The long, input-only walk is in test_castle_cycle. Here force threshold
## hits so failed writes and cancelling on an exact frame are reproducible.
const K := EBTypes.CombatPhase
const S := EBTypes.EquipSlot
const Scene := preload("res://src/main.tscn")
const MapPage := preload("res://src/ui/itinerary.gd")
const Title := preload("res://src/ui/title_screen.gd")
const Wings := preload("res://src/world/castle_wings.gd")
var road: MapPage

func _run() -> void:
	game = Scene.instantiate()
	game.save_manager = saves
	game._settings.muted = true
	root.add_child(game)
	await physics_frame
	await process_frame
	await _begin_story()
	_rule_changes()
	_watch_cycle()
	await _level_change()
	await _gate_memory()
	await _crown()
	await _seals()
	await _ending()
	await _cycles()
	game.free()
	await process_frame
	print("Campaign: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))

func _begin_story() -> void:
	var flow := game.campaign
	_expect(game.start_at_title and flow.title and flow.busy() and not game._can_explore()
		and not game.hud.visible and saves.writes.is_empty(), "Real entry opens title, without creating an autosave")
	flow.title._open_slot(0)
	await process_frame
	for bad in ["", "   ", "[a]", "一二三四五六七八九十甲乙丙", "姓名\n"]:
		flow.title._editor.text = bad if not bad.ends_with("\n") else ""
		flow.title._commit(false)
		_expect(flow.title and saves.writes.is_empty(), "Invalid name rejected before creation: " + bad)
	flow.title._editor.text = "云归"
	saves.reject_write = true
	flow.title._commit(false)
	_expect(flow.title and not flow.film and not saves.has_slot(0), "Creation failure keeps the chosen form and title")
	saves.reject_write = false
	flow.title._editor.text = "云归"
	flow.title._commit(false)
	_expect(flow.film and not flow.title and saves.writes == [0] and saves.load_slot(0).slot_name == "云归",
		"Name committed before film")
	for i in 3:
		await process_frame
	flow.skip()
	_expect(flow.lesson and not flow.film and not game._can_explore(), "Skip film does not double skip first lesson")
	flow.skip()
	await process_frame
	_expect(game._can_explore() and game.hud.visible and saves.writes == [0, 0]
		and saves.load_slot(0).prologue_completed and "云归" in game.hud._p_meta_lbl.text, "First lesson and visible player name")
	var initial := game.progression.to_dict()
	for action in ["intro", "sacrifice", "training"]:
		await _road()
		if action == "training":
			road._choices.training.pressed.emit()
		else:
			road._choices.story.pressed.emit()
			road._choices["watch:" + action].pressed.emit()
		_expect(flow.busy() and not game._can_explore() and not game.hud.visible, "Replay takes over input: " + action)
		game._on_menu_toggled()
		await process_frame
		_expect(not flow.busy() and game.progression.to_dict() == initial and saves.writes.size() == 2, "No repeated payout: " + action)
	await _road()
	road._choices.title.pressed.emit()
	flow.title._commit(false)
	await process_frame
	_expect(not flow.busy() and not flow.lesson and not flow.film and saves.writes.size() == 2, "Continue completed slot without rewriting it")
	flow.show_title()
	flow.title._open_slot(0)
	flow.title._page_to(Title.Page.NAME)
	flow.title._editor.text = "守灯人"
	flow.title._commit(false)
	await physics_frame
	initial.slot_name = "守灯人"
	_expect(saves.load_slot(0).to_dict() == initial and game._can_explore(), "Rename preserves the entire character")

func _rule_changes() -> void:
	var hero := game.progression.get_effective_stats()
	hero.super_charge = 100.0
	var foe := EBEnemyCatalog.build_enemy("iron_guard")
	foe.max_hp = 1_000_000
	var c := EBCombatEngine.new(46)
	c.start_battle(hero, foe)
	_expect(c.activate_super() and c.super_charge == 0.0, "Spend full rage once")
	for i in 50:
		c.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	_expect(c.stats.damage_dealt > 0 and c.super_charge == 0.0 and not c.activate_super(), "Rush cannot pay for another rush")
	c.step(5.0)
	c._start_chain(foe.chains.front(), false)
	c.set_block(true)
	c.step(c.current_move.windup + c.current_move.active)
	c._apply_damage_to_player(6, EBTypes.Element.NONE, "direct_hit")
	c._gain_rage(130)
	_expect(c.stats.blocks == 1 and c.super_charge == 0 and c.super_spent(), "Normal defense and wounds cannot recharge either")
	c.transition_follow_up_enemy(foe)
	_expect(c.super_spent() and not c.activate_super(), "Relay shares its spent flag")
	c.restart_battle()
	_expect(not c.super_spent() and c.activate_super(), "A full restart restores the snapshot")
	for step: float in [1.0 / 30, 1.0 / 60, 1.0 / 120, 2.0]:
		c.start_battle(hero, foe)
		c._start_chain(foe.chains.front(), false)
		c.begin_magic_draw()
		var contact: float = (c.current_move.windup + c.current_move.active * c.IMPACT_FRACTION) / c.RUNE_RATE
		var remaining := contact - 0.0005
		while remaining > 0.000001:
			c.step(minf(remaining, step))
			remaining -= step
		_expect(c.magic_drawing and c.stats.damage_taken == 0 and is_equal_approx(c.battle_time, contact - 0.0005), "Telegraph slowed, input clock intact")
		c.step(0.002)
		_expect(not c.magic_drawing and c.stats.damage_taken > 0 and c.enemy_rate() == 1.0, "Hit interrupts draw")
		c.start_battle(hero, foe)
		c.begin_magic_draw()
		c.cast_spell(hero.spells[0].id)
		c.step(c.CAST_SPAN + 0.01)
		_expect(c.enemy_rate() == 1.0 and is_equal_approx(c.phase_timer, 0.84 - c.CAST_RATE * c.CAST_SPAN),
			"Release slowdown ends inside a long frame")

func _watch_cycle() -> void:
	var test := EBProgression.new()
	var names := {}
	for round_no in range(1, 6):
		test.bloodline = round_no
		for id in Wings.WATCHES:
			var enemy := Wings.watch(id, test)
			_expect(not names.has(enemy) or round_no > Wings.WATCHES[id].size(), "Every watch changes between early journeys")
			names[enemy] = true
	_expect(names.size() == 27, "All twenty-seven additional regular opponents have a castle watch")
	for id in EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids():
		var one := EBEnemyCatalog.build_enemy(id)
		var twenty := EBEnemyCatalog.build_enemy(id, 1, 0, 20)
		var fixed := EBEnemyCatalog.build_enemy(id, 1, 0, 20, null, one.level)
		var hp: int = twenty.max_hp
		EBEnemyCatalog.match_vitality(twenty, 20)
		_expect(hp > one.max_hp and twenty.max_hp == hp and fixed.max_hp == one.max_hp
			and (twenty.attack == one.attack or id == "archarin"), "Only world HP scales, once: " + id)

func _level_change() -> void:
	var encounter := _point("enc_entry_guard")
	var before: int = encounter.payload.enemy_def.max_hp
	var resistances: Array = game.castle.encounter_snapshot().zero_mech.enemy.resistances
	game.progression.level = 12
	game.castle.refresh_vitality()
	game._begin_duel(encounter)
	_expect(game.combat.enemy_max_hp > before and game.combat.enemy_max_hp == game.castle.encounter_snapshot().iron_guard.enemy.max_hp,
		"Level gained after map creation changes scout and actual battle equally")
	game.combat.super_charge = 100
	game._on_super_clicked()
	game._step_combat(0.03)
	_expect(game.hud._spent.visible and not game.hud._btn_super.is_ready, "Spent is readable in the HUD")
	game._end_combat_to_explore()
	await _rebuild()
	_expect(resistances == game.castle.encounter_snapshot().zero_mech.enemy.resistances, "Reload cannot reroll the machine")

func _rebuild() -> void:
	game.castle.build_castle(game.progression)
	game._restore_checkpoint()
	await physics_frame
	await process_frame

func _point(id: String) -> EBInteractable:
	for item in game.castle.interactables:
		if item.interact_id == id:
			return item
	return null

func _road() -> void:
	game.hud.armory_menu.open_menu(game.progression, game._settings, "journey")
	await process_frame
	await process_frame
	road = game.hud.armory_menu._other_page.get_child(0)
	_expect(road and road.is_visible_in_tree(), "Journey actions are reachable")

func _at(id: String) -> void:
	var it := _point(id)
	game.player.global_position = it.global_position + Vector3.BACK * 2.2
	game._on_interact(it)

func _gate_memory() -> void:
	var p := game.progression
	var flow := game.campaign
	# Stage the checkpoint as well as the actor. The first exploration
	# tick after a replay may legitimately save a change of room.
	p.castle_state.current_room = "throne_room"
	var before := p.to_dict()
	_expect(MapPage.chapters(p).keys() == ["intro", "sacrifice"], "Do not reveal the gate or the choice before reaching it")
	_at("enc_dark_knight")
	_start_execution()
	saves.reject_write = true
	game._step_combat(game._execution_left)
	_expect(p.to_dict() == before and game.hud._save_panel.visible and not flow.film,
		"No memories, open gates or receipts on a rejected victory")
	saves.reject_write = false
	game._on_save_result(true)
	_expect(flow.film and flow._story == "gatekeeper" and saves.load_slot(0).gatekeeper_known,
		"First reply is committed with the gate before the camera takes over")
	flow.skip()
	game.hud._victory_panel.hide()
	var earned := p.to_dict()
	var writes := saves.writes.size()
	await _road()
	road._choices.story.pressed.emit()
	_expect(road._choices.has("watch:gatekeeper") and not road._choices.has("watch:release"),
		"Only earned chapters appear")
	game.hud.armory_menu.journey_requested.emit("watch:release")
	_expect(not flow.busy() and road.is_visible_in_tree(), "A stale replay signal cannot spoil the ending")
	road._choices["watch:gatekeeper"].pressed.emit()
	_expect(flow.film and flow._story == "gatekeeper", "Replay from the itinerary")
	flow.skip()
	await process_frame
	_expect(game._can_explore() and p.to_dict() == earned and writes == saves.writes.size(),
		"No new gate opening, loot or save on replay")
	earned.erase("gatekeeper_known")
	earned.erase("return_seen")
	p.from_dict(earned)
	_expect(MapPage.chapters(p).has("gatekeeper") and not MapPage.chapters(p).has("return"),
		"Existing saves beyond the gate can review the reveal without seeing a future loss")
	p.advance_bloodline(false)
	p.enter_negative_bloodline()
	p.restart_bloodline_1()
	p.from_dict(p.to_dict())
	_expect(p.bloodline == 1 and MapPage.chapters(p).has("return") and MapPage.chapters(p).has("gatekeeper"),
		"Changing routes and restarting the castle do not erase either memory")
	p.start_new_game_plus()
	_expect(MapPage.chapters(p).keys() == ["intro", "sacrifice"], "A new campaign resets later bloodline scenes")
	# The following fixture independently stages all three royal thresholds.
	p.from_dict(before)

func _crown() -> void:
	var p := game.progression
	p.castle_state.defeated_rooms = ["enc_dungeon_1", "enc_dungeon_2", "enc_elevator_golem", "enc_dark_knight"]
	p.castle_state.current_room = "throne_room"
	await _rebuild()
	_at("enc_god_king")
	_expect(game.campaign.film and game.campaign._story == "king_rise", "Throne leap cutscene opens the royal duel")
	game.campaign.skip()
	var c := game.combat
	var before := p.to_dict()
	c._damage_enemy(ceili(c.enemy_max_hp * 0.36), EBTypes.Element.NONE, "slash")
	game._step_combat(0.01)
	saves.reject_write = true
	game._on_god_king_choice(true)
	_expect(p.to_dict() == before and c.phase == K.GOD_KING_CHOICE and game.hud._god_king_modal.visible,
		"Rejected oath keeps both branches available")
	saves.reject_write = false
	game._on_god_king_choice(false)
	game._step_combat(0.04)
	game._step_combat(0.75)
	c._damage_enemy(ceili(c.enemy_max_hp * 0.35), EBTypes.Element.NONE, "slash")
	game._step_combat(0.02)
	game._step_combat(0.85)
	var foe := game._active_enemy_rig
	_expect(game._court.active and foe.global_position == Wings.ARENA and foe._weapon_key == game._court.LAST_BLADE
		and c.enemy.weapon_profile.mesh_key == foe._weapon_key and game.castle.room_at(game.player.position) == "bell_court",
		"Final third physically moves both combatants and remounts the new blade")
	game._on_menu_toggled()
	game._on_restart_battle()
	_expect(not game._court.active and foe.position == _point("enc_god_king").position
		and game.castle.room_at(game.player.position) == "throne_room" and c.enemy_stage == 1
		and foe._weapon_key == c.enemy.weapon_profile.mesh_key, "Retry restores the original set, gear and boss")
	game._end_combat_to_explore()
	_expect(p.to_dict() == before, "No rooftop checkpoint or unintended reward")

func _seals() -> void:
	var p := game.progression
	p.castle_state.current_room = "altar_room"
	p.unlocked_store_items.wpn_endless_blade = true
	await _rebuild()
	_at("altar_endless_blade")
	_expect(game.hud._altar.visible and not game.hud._altar_action.visible and not p.open_seals(),
		"Unlocked recipe alone cannot open the gates")
	game.hud._altar.hide()
	p.castle_state.defeated_rooms.append_array(["enc_bell_high", "enc_cistern"])
	var before := p.to_dict()
	_at("altar_endless_blade")
	saves.reject_write = true
	game.hud._altar_action.pressed.emit()
	_expect(p.to_dict() == before and game.hud._altar.visible and _point("enc_deep_kuero").locked,
		"Rejected forging grants neither weapon nor access")
	saves.reject_write = false
	game.hud._altar_action.pressed.emit()
	_expect(game.campaign.film and game.campaign._story == "altar", "Altar plays blade-insertion cutscene")
	game.campaign.skip()
	_expect(p.has_endless_blade() and p.blade_forged and not p.open_seals() and not _point("enc_deep_kuero").locked
		and _point("enc_deep_zero_mech").locked, "The two-route recipe opens the first three gates once")
	for key: String in ["gortoel", "kuero", "ealoseum"]:
		var entry := _point("enc_deep_" + key)
		game.hud.show_scout_info(entry.payload.enemy_def, p)
		var guardian: Dictionary = EBEnemyCatalog.CUSTODIANS[key]
		_expect(guardian.tip in game.hud._scout_matchup.text and EBItemCatalog.get_item(guardian.item).name_zh in game.hud._scout_matchup.text,
			"Actual defense tip and first drop visible before accepting " + key)
		game.hud._scout_panel.hide()
		_at("enc_deep_" + key)
		var drop: String = game.combat.enemy.drop_item
		var saved := p.to_dict()
		_start_execution()
		saves.reject_write = true
		game._step_combat(game._execution_left)
		_expect(game.hud._save_panel.visible and p.to_dict() == saved and not p.owned_items.has(drop), "No unpaid seal " + key)
		saves.reject_write = false
		game._on_save_result(true)
		game._on_save_result(true)
		if key == "ealoseum":
			_expect(game.campaign.film and game.campaign._story == "vault_open", "Third seal unlocks rebirth chamber cutscene")
			game.campaign.skip()
		_expect(p.deathless_killed[key] and p.owned_items.count(drop) == 1 and saves.load_slot(0).to_dict() == p.to_dict(),
			"One saved seal and relic on retry " + key)
		game.hud._victory_panel.hide()
		_expect(p.sell_item(drop) and p.is_item_purchasable(drop)
			and p.claim_seal(game.combat.enemy, game.combat.compute_battle_rewards()).drop_item == "",
			"Sold relics return to shop, not the free drop pool")
	_expect(p.all_deathless_defeated() and not _point("enc_deep_zero_mech").locked, "Three independent seals unlock the machine")

func _ending() -> void:
	var p := game.progression
	await _rebuild()
	_at("enc_deep_zero_mech")
	_expect(game.campaign.film and game.campaign._story == "mech_drop", "Rebirth chamber opens with Zero Mech drop-in")
	game.campaign.skip()
	var c := game.combat
	var rolls: Array = c.enemy.resistances.duplicate()
	var before := p.to_dict()
	var count := saves.writes.size()
	for i in 3:
		c.player_hp = 317
		c.player_shield_hp = 2
		c.super_charge = 100.0
		c.activate_super()
		_start_execution()
		game._step_combat(game._execution_left)
		_expect(game.campaign.film and game.campaign._story == "mech_eject", "Pilot ejection bridges the two-stage boss fight")
		game.campaign.skip()
		_expect(game._relay and c.enemy.id == "archarin" and c.player_hp == 317 and c.player_shield_hp == 2
			and c.super_spent() and not c.activate_super() and p.to_dict() == before and saves.writes.size() == count,
			"Second fight keeps wounds, shield and spent super; no interim reward")
		if i == 0:
			game._on_menu_toggled()
			game._on_restart_battle()
			_expect(not game._relay and c.enemy.id == "zero_mech" and c.enemy.resistances == rolls
				and not c.super_spent() and game._active_enemy_rig._model_key == "robot_mech",
				"Retry resets the pair without rerolling or retaining the second rig")
		elif i == 1:
			c._apply_damage_to_player(c.player_hp, EBTypes.Element.NONE, "direct_hit")
			game._step_combat(0.01)
			game._step_combat(2.5)
			_expect(game._can_explore() and not game._relay and not p.names_restored and p.gold == before.gold
				and p.journal.losses == 1 and p.journal.wins == before.journal.wins and not _point("enc_deep_zero_mech").consumed,
				"A second-boss death records one loss, no win and no payout")
			before = p.to_dict()
			count = saves.writes.size()
			_at("enc_deep_zero_mech")
			game.campaign.skip()
			_expect(c.enemy.id == "zero_mech" and c.enemy.resistances == rolls, "Rechallenge begins at the same machine")
	_start_execution()
	saves.reject_write = true
	game._step_combat(game._execution_left)
	_expect(not p.names_restored and not game.campaign.film and before == p.to_dict() and game.hud._save_panel.visible,
		"Do not announce a release until the complete relay is on disk")
	saves.reject_write = false
	game._on_save_result(true)
	_expect(p.names_restored and game.campaign.film and saves.writes.size() == count + 1
		and saves.load_slot(0).names_restored and p.journal.wins == 4, "Completion, combined receipt and ending stored once")
	game.campaign.skip()
	game.hud._victory_panel.hide()

func _cycles() -> void:
	var p := game.progression
	p.equip_item("wpn_endless_blade")
	var original := p.to_dict()
	await _road()
	road._choices.shadow.pressed.emit()
	road._choices.cancel.pressed.emit()
	_expect(p.to_dict() == original, "Cancel preserves current run")
	road._choices.shadow.pressed.emit()
	road._choices.commit.pressed.emit()
	_expect(p.bloodline == -1 and not p.equip_item("wpn_steel_edge") and not p.sell_item("wpn_endless_blade"),
		"Negative choice keeps the original kit in escrow")
	for i in 9:
		p.advance_bloodline(true)
	_expect(p.bloodline == -10 and p.dark_gear_unlocked and p.is_item_purchasable("wpn_dark_xsc2"), "Tenth watch opens dark stock")
	await _road()
	road._choices["return"].pressed.emit()
	road._choices.commit.pressed.emit()
	_expect(p.bloodline == 1 and p.equipped[S.WEAPON] == "wpn_endless_blade" and p.names_restored, "Return equips the actual pre-loan blade")
	await _road()
	var before := p.to_dict()
	road._choices.plus.pressed.emit()
	saves.reject_write = true
	road._choices.commit.pressed.emit()
	_expect(p.to_dict() == before, "A rejected NG+ save restores equipment, gold and flags")
	saves.reject_write = false
	await _road()
	road._choices.plus.pressed.emit()
	road._choices.commit.pressed.emit()
	_expect(p.ng_plus_level == 1 and p.dark_gear_unlocked and not p.names_restored
		and p.owned_items.size() == 5 and p.gold == 0 and p.required_mastery_xp("wpn_oathborn") == 1000
		and p.level == before.level and p.slot_name == before.slot_name and saves.load_slot(0).to_dict() == p.to_dict(),
		"NG+ persists permanent progression and clears the old run")
