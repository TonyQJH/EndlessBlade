extends "res://tests/test_field_run.gd"

## Take one real starting character through the well, enter the last
## room on foot, then exercise all three outcomes from that earned save.
## Input-only. Never place a character, grant gold, inject a hit or open a gate.
func _run() -> void:
	await _start()
	await _route(false, true)
	var menu := game.hud.armory_menu
	menu.closed.emit()
	for frame in 45:
		await process_frame
	if not await _walk_to(Vector2(0, -104.5)):
		_finish_cycle()
		return
	var before := game.progression.to_dict()
	# A newly raised portcullis stays visible above the doorway. Cold load
	# hides it; in both cases the collider and passage must be open.
	var gate := game.castle.gates.gate_throne_inner.get_child(0) as CollisionShape3D
	_check(before.journal.wins == 4 and before.bloodline == 1 and before.god_king_kills == 0
		and gate.disabled and game.player.global_position.z < -104.0, "Walk through the earned inner gate")
	for result: String in ["leave", "loss", "victory"]:
		game.free()
		await process_frame
		saves = MemorySaves.new()
		saves.slots[0] = before.duplicate(true)
		await _start()
		if not await _walk_to(Vector2(0, -104.5)) or not await _walk_to(Vector2(0, -110.0)):
			break
		if not _check(game.hud._active_interact_id == "enc_god_king", "Reach the last opponent on reload"):
			break
		_tap(game.hud._interact_ring_btn)
		await _resolve(result)
		if result == "victory":
			_check(game.campaign.film and game.campaign._story == "crown", "King's death leads to the old channel")
			game.campaign.skip()
		elif not await _watch("pledge" if result == "leave" else "return"):
			break
		var p := game.progression
		var c := game.combat
		if not _check(not game._in_combat, result + ": no stranded prompt or input lock"):
			break
		if result == "leave":
			var oath := before.duplicate(true)
			oath.pledged = true
			oath.king_met = true
			oath.current_hp = mini(before.current_hp, c.player_hp)
			_check(c.stats.joined_god_king and p.to_dict() == oath and not game.hud._victory_panel.visible
				and game._can_explore() and saves.load_slot(0).to_dict() == oath,
				"The vigil records wounds and the promise but grants no victory or equipment")
			continue
		var won := result == "victory"
		_check(p.gatekeeper_known and p.return_seen == (not won) and p.bloodline == 2
			and p.god_king_kills == int(won) and p.current_hp == p.get_max_hp()
			and p.castle_state.current_room == "entry_gate" and p.castle_state.defeated_rooms.is_empty(),
			"New cycle starts full at the entrance: " + result)
		_check(p.journal.wins == 4 + int(won) and p.journal.losses == int(not won) and (p.gold > before.gold) == won
			and game.hud._victory_panel.visible == won, "Reward and journal outcome: " + result)
		_check(p.is_item_purchasable("wpn_endless_blade") == won and not p.has_endless_blade(),
			"Winning unlocks the shop, not a free weapon")
		var saved := p.to_dict()
		_check(saves.load_slot(0).to_dict() == saved, "Atomic cycle save")
		game.free()
		await process_frame
		await _start()
		var world := game.castle.encounter_snapshot()
		_check(game.progression.to_dict() == saved and game.castle.keepsake and game.castle.keepsake.visible
			and not world.iron_guard.defeated and world.iron_guard.enemy.level == 6
			and world.the_god_king.enemy.level == (100 if won else 50)
			and world.the_god_king.enemy.resistances == [EBTypes.Element.SPECTRUM],
			"Cold reload restores the new opponents, affinity and gate state")
		if won and not failed:
			await _next_journey()
	_finish_cycle()

# Keep the actual proceeds from the well run. Return by the bridge,
# scout the balcony and pay for both sides of the elemental exchange.
func _next_journey() -> void:
	var hud := game.hud
	var p := game.progression
	var starting_gold := p.gold
	await _camp(false, [ARMOR])
	var wards := 0
	var damage := 0
	for stop in ENTRY + BRIDGE + LIFT + [[0, -104.5], [0, -110, "enc_god_king"]]:
		if not await _walk_to(Vector2(stop[0], stop[1])):
			return
		if stop.size() == 2:
			continue
		var id: String = stop[2]
		if not _check(hud._active_interact_id == id, "Second route: " + id):
			return
		if id == "enc_balcony2":
			for item: String in ["shd_ember_ward", "wpn_frostbite"]:
				if not await _buy_counter(item):
					return
		var point := game._find_nearest_in_range()
		_tap(hud._interact_ring_btn)
		if point.kind != EBInteractable.Kind.ENEMY:
			continue
		if id == "enc_god_king":
			await _resolve("victory")
			if game.campaign.film:
				game.campaign.skip()
		else:
			await _fight()
		if not _check(not game._in_combat and hud._victory_panel.visible and p.to_dict() == saves.slots[0],
				"Second route: a real saved victory at " + id):
			return
		var stats := game.combat.stats
		if id == "enc_balcony2":
			_check(stats.blocks == 1 and stats.elemental_blocked > 0 and stats.elemental_taken == 0
				and stats.elemental_dealt > 0 and game.combat.player_element == EBTypes.Element.ICE,
				"The purchased ward and frost blade both work against the scouted opponent")
			wards = stats.elemental_blocked
			damage = stats.elemental_dealt
		if id == "enc_god_king":
			break
		for i in 3:
			await process_frame
		_tap_label(hud._victory_panel, "继续探索")
		if p.current_hp * 2 < p.get_max_hp() and p.potions:
			await _camp(true, [])
	_check(p.bloodline == 3 and p.god_king_kills == 2 and p.journal.wins == 13 and p.journal.losses == 0
		and p.journal.elemental_blocked >= wards and p.journal.elemental_dealt >= damage,
		"Well and bridge victories carry forward as one 13-win character")
	var ledger := p.to_dict()
	print("Two consecutive journeys: ", starting_gold, " → ", p.gold, " G, level ", p.level,
		", balcony prevented=", wards, ", frost dealt=", damage, ", wins=", p.journal.wins)
	game.free()
	await process_frame
	await _start()
	_check(ledger == game.progression.to_dict() and game.castle.room_at(game.player.global_position) == "entry_gate",
		"The third journey restores the real purchases, journal, levels and gate state")

func _buy_counter(id: String) -> bool:
	var hud := game.hud
	var menu := hud.armory_menu
	var p := game.progression
	var balance := p.gold
	_tap(hud._btn_scout)
	for i in 3:
		await process_frame
	if not _check(hud._scout_panel.visible and hud.scout_item == id, "On-site scout recommends " + id):
		return false
	_tap(hud._scout_gear)
	for i in 3:
		await process_frame
	if not _check(menu._selected_store_id == id and not menu._store_equip.disabled and p.gold == balance,
			"Compare without charging " + id):
		return false
	_tap(menu._store_equip)
	_tap_label(menu._frame, "返回城堡")
	for i in 5:
		await process_frame
	return _check(game._can_explore() and p.equipped.values().has(id) and p.gold == balance - EBItemCatalog.get_item(id).cost,
		"Apply the actual shop quote " + id)

func _resolve(result: String) -> void:
	var c := game.combat
	var hud := game.hud
	var right := true
	var next := 0
	var choices := 0
	for frame in 30000:
		await process_frame
		if not game._in_combat:
			break
		if result == "loss" or game._in_execution or frame < next or game._impact_frozen or game.campaign.busy():
			continue
		if hud._god_king_modal.visible:
			choices += 1
			_tap_label(hud._god_king_modal, "跪降，效忠于王" if result == "leave" else "拒绝，向王举剑")
			next = frame + 10
			continue
		match c.phase:
			Phase.ENEMY_WINDUP:
				if c.phase_timer > 0.10:
					continue
				if c.current_move.parryable:
					_swipe(c.current_move.dir)
				else:
					_tap(hud._btn_dodge_r)
				next = frame + 9
			Phase.CLASH_QTE:
				_tap(hud._btn_clash)
				next = frame + 5
			Phase.BREAK_WINDOW:
				if hud.stab_visible():
					_tap(hud._btn_stab)
				else:
					_swipe(EBTypes.Dir8.RIGHT if right else EBTypes.Dir8.LEFT)
					right = not right
				next = frame + 11
			Phase.NEUTRAL:
				if c.super_charge == 100:
					_tap(hud._btn_super)
					next = frame + 10
	_check(choices == int(result != "loss") and (result != "victory" or (c.enemy_hp == 0 and c.enemy_stage == 3)),
		"One real choice at the first threshold and every earned phase: " + result)
	print(result, ": t=%.2f s, player %d, enemy %d, cycle %d, choices %d" % [
		c.battle_time, c.player_hp, c.enemy_hp, game.progression.bloodline, choices])

func _finish_cycle() -> void:
	game.free()
	print("Castle cycle: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)
