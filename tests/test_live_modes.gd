extends "res://tests/test_play_loop.gd"

## Actual menu, scout, preview and isolated trial. All saves are in memory.
const Slot := EBTypes.EquipSlot
const El := EBTypes.Element

func _run() -> void:
	await _start()
	var original := game.progression.to_dict()
	var world := game.castle.encounter_snapshot()
	var rng := game.combat._rng.state
	var spawn := game.player.global_position
	game.set_physics_process(false)
	_visible_choice()
	game.player.global_position = spawn
	game.cam_director.attach_player(game.player)
	await _inspect_armor()
	await _pages()
	game.set_physics_process(true)
	await _trial()
	_check(game.progression.to_dict() == original and game.castle.encounter_snapshot() == world
		and game.combat._rng.state == rng and saves.writes.is_empty(), "Preview, victory and retreat never touch the campaign")
	_check(game.player.global_position.distance_to(spawn) < 0.02 and game.player_rig._weapon_key == "wooden_training_sword"
		and game.hud.trial_round == 0 and game._can_explore(), "Return with the same controls, location and gear")
	if not failed:
		await _earn_first_entry()
	game.sfx.muted = true
	game.free()
	await process_frame
	print("Live modes: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _view(_name: String) -> void:
	for i in 3:
		await process_frame

func _earn_first_entry() -> void:
	var hud := game.hud
	await _walk_until("enc_entry_guard")
	if not _check(hud._active_interact_id == "enc_entry_guard", "Exploration controls work after leaving the trial"):
		return
	_tap(hud._interact_ring_btn)
	await _duel()
	await _view("victory")
	var journal := saves.load_slot(0).journal
	if not _check(hud._victory_panel.visible and "新战绩" in hud._notice_text.text and hud._notice.visible
		and journal.get("wins") == 1 and journal.get("losses") == 0 and saves.writes == [0],
		"An actual castle victory writes and announces the first record once"):
		return
	_check(not hud._notice.get_global_rect().intersects(hud._victory_panel.get_global_rect())
		and "物理 %d" % journal.physical_dealt in hud._victory_damage.text, "The banner leaves the receipt legible")
	_tap(hud._victory_panel.find_children("*", "Button", true, false)[0])
	await process_frame
	var menu := hud.armory_menu
	_check(menu.is_visible_in_tree() and not hud._notice.visible and hud._notice_left == 0.0,
		"Leaving the receipt clears its achievement banner before it can cover the tabs")
	_tap(menu._tab_btns.journal)
	for i in 125:
		await process_frame
	await _view("journal-earned")
	var page := menu._other_page.get_child(0)
	_check(page._entries[0].earned and page._entries[0].progress == 1 and saves.writes == [0],
		"Inspecting the earned milestone does not write it twice")

func _visible_choice() -> void:
	var well: EBInteractable
	var entry: EBInteractable
	for it in game.castle.interactables:
		if it.interact_id == "portal_well":
			well = it
		if it.interact_id == "enc_entry_guard":
			entry = it
	var pos := Vector3(-3.1, 0, -11.2)
	game.player.global_position = pos
	var camera := game.cam_director.camera
	camera.global_position = pos + Vector3.UP * 1.55
	camera.look_at(entry.marker_world_pos())
	game._update_explore_hud()
	_check(well.is_in_range(pos) and entry.is_in_range(pos) and not camera.is_position_in_frustum(well.marker_world_pos())
		and well.distance_to_player(pos) < entry.distance_to_player(pos), "Overlap at the well with a nearer portal behind the player")
	_check(game._find_nearest_in_range() == entry and game.hud._active_interact_id == entry.interact_id,
		"The visible ring and the keyboard choose the guard, not a blind one-way jump")
	camera.look_at(well.marker_world_pos())
	game._update_explore_hud()
	_check(game._find_nearest_in_range() == well and "单程" in game.hud._interact_lbl.text,
		"Turning back to the well warns about one-way travel")

func _inspect_armor() -> void:
	var hud := game.hud
	var menu := hud.armory_menu
	hud.show_scout_info(game.castle.encounter_snapshot().inferno_paladin.enemy, game.progression)
	await _view("scout")
	_check(hud._scout_gear.visible and hud.scout_item == "shd_ember_ward" and "缺少烈焰抗性" in hud._scout_matchup.text
		and "32–39" in hud._scout_matchup.text and hud._scout_portrait.texture != null,
		"No resistance: suggest the least costly unlocked ward")
	_tap(hud._scout_gear)
	await _view("ward-shop")
	_check(menu._active_tab == "store" and menu._selected_store_id == "shd_ember_ward"
		and menu._store_buy.disabled and "未举盾" in menu._readout.effects.text
		and "32–39 → 0" in menu._readout.baseline.text, "Scout opens an accurate read-only loadout preview")
	menu.preview_alternative("shd_tempest")
	_check("仅预览" in menu._quote.text and menu._store_equip.disabled, "An inaccessible channel is not a live offer")
	_tap(menu._tab_btns.codex)
	await process_frame
	var book := menu._codex
	_check(book._outside_castle("frost_paladin") == "试炼第 13 站" and book._placed.kuero.locked
		and book._outside_castle("archarin") == "机房连战 · 第二战",
		"Distinguish a trial station, sealed encounter and second half of a relay")
	book.select_enemy("inferno_paladin", true)
	_tap(book.practice)
	await _view("normal-kit")
	_check("穿盾 32" in book.setup_panel.defense.text, "Trial predicts the unwarded fire attack")
	_tap(book.setup_panel.counter)
	await _view("counter-kit")
	_check(book.setup_panel.loadout()[Slot.SHIELD] == "shd_ember_ward"
		and book.setup_panel.loadout()[Slot.WEAPON] == "wpn_frostbite"
		and "寒冰 30" in book.setup_panel.offense.text and "抵消 32" in book.setup_panel.defense.text,
		"Counter kit borrows real items, covering both sides of the exchange")
	book.setup_panel.level.value = 20
	_check("抵消 53" in book.setup_panel.defense.text, "Recompute after changing the practice level")
	book.select_enemy("assassin")
	_check("剧毒" in book.strikes[0].accessibility_name and "物理" in book.strikes[2].accessibility_name,
		"A poisoned sword and a physical kick have different hints")

func _pages() -> void:
	var menu := game.hud.armory_menu
	_tap(menu._tab_btns.guide)
	await _view("guide")
	var guide := menu._other_page.get_child(0)
	for topic in ["元素与抗性", "画符与戒指", "反击与连招", "旅途与整备"]:
		_tap(guide._buttons[topic])
		await _view(topic)
		_check(guide._page.get_child(0).text == topic and menu.get_global_rect().grow(1).encloses(guide._page.get_global_rect()),
			"Guide content reachable without clipping: " + topic)
	_tap(menu._tab_btns.journal)
	await _view("journal-empty")
	var journal := menu._other_page.get_child(0)
	_check(journal.rows.size() == 64 and "尚无" in journal._detail.text, "A new character starts with no battle history")
	_tap(journal.categories["隐藏"])
	_tap(journal.filters[1])
	await _view("journal-hidden")
	_check(journal.rows.filter(func(row): return row.visible).size() == 7, "Only seven locked clues")
	_tap(menu._tab_btns.trial)
	await _view("trial-first")
	_check(menu.get_global_rect().grow(1).encloses(menu._frame.get_global_rect())
		and menu.get_global_rect().encloses(menu._trial_page.fight.get_global_rect()), "Tabs and the trial action fit")

func _trial() -> void:
	var hud := game.hud
	var menu := hud.armory_menu
	var run := menu.trial_run
	_tap(menu._trial_page.upgrades[Slot.WEAPON])
	await _view("trial-armed")
	_check(run.embers == 0 and run.prepared and run.stats().element == El.FIRE, "Spend only the four trial embers")
	_tap(menu._trial_page.fight)
	_check_trial_entry()
	await _view("trial-ready")
	if not _check(game._trial == run and game._in_combat and game.combat.player_spells.is_empty()
		and not hud._btn_magic.visible and game.combat.enemy.element == El.ICE, "Trial launch uses the promised loadout"):
		return
	var c := game.combat
	_tap(hud._btn_pause)
	game._on_restart_battle()
	_check(paused and run.fighting and not hud._cp_restart.visible and not hud._cp_inv_btn.visible,
		"Pause cannot restart, slow time or reset the wounds")
	_tap(hud._cp_resume)
	await _duel()
	await _view("trial-second")
	if not _check(run.wins == 1 and run.hp == c.player_hp and run.hp < c.player_max_hp
		and run.embers == 3 and menu.visible and not run.fighting and not hud._victory_panel.visible,
		"Only local rewards after a live victory; wounds carry forward"):
		return
	_tap(menu._trial_page.stoke)
	await _view("trial-stoke")
	_check(run.stoked and run.preview().income == 6, "A new risk changes the projected payout")
	_tap(menu._trial_page.fight)
	_check_trial_entry()
	await process_frame
	_check(game.combat.player_hp == run.hp and game.combat.player_shield_hp == run.stats().shield,
		"Round two starts with the previous HP but a fresh shield")
	_tap(hud._btn_pause)
	_tap(hud._cp_retreat)
	await _view("trial-retreat")
	_check(run.ended and run.wins == 1 and run.last_result.retreated and run.embers == 3, "Retreat pays nothing")
	_tap(menu._trial_page.restart)
	await process_frame
	_check(run.wins == 0 and run.hp == run.stats().max_hp and run.embers == 4, "Explicit fresh run")
	menu.closed.emit()

func _check_trial_entry() -> void:
	var camera := game.cam_director.camera
	_check(game._active_enemy_rig != null and camera.is_position_in_frustum(game._active_enemy_rig.spell_target())
		and camera.is_position_in_frustum(game.player_rig.spell_target()),
		"Start each trial round on the fighters, not the previous room or victory shot")
