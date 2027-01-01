extends "res://tests/test_ash_journey.gd"

## A reproducible controller replay, not a human playtest. Train under
## live conditions and take the same first wound as the field ledger.
func _run() -> void:
	await _start()
	var p := game.progression.to_dict()
	var origin := game.player.position
	var previous := game.castle.encounter_snapshot()
	var menu := game.hud.armory_menu
	_tap(game.hud._btn_pause)
	await _rest()
	_tap(menu._tab_btns.trial)
	await _rest()
	var run := menu.trial_run
	var healing := 0
	var damage := 0
	var upgrades := {}
	var order := [EBTypes.EquipSlot.WEAPON, EBTypes.EquipSlot.SHIELD, EBTypes.EquipSlot.ARMOR]
	for i in 21:
		var page := menu._trial_page
		if not _check(page and page.fight and run.wins == i, "Real camp at station %d" % (i + 1)):
			break
		var action := "rest"
		if page.mend and not page.mend.disabled and run.hp < run.stats().max_hp * 0.80:
			healing += run.mend_amount()
			_tap(page.mend)
			action = "mend"
		else:
			for j in 3:
				var slot: int = order[(i + j) % order.size()]
				if not page.upgrades[slot].disabled:
					_tap(page.upgrades[slot])
					upgrades[slot] = true
					action = run.kit[slot]
					break
		await _rest()
		if i % 3 == 2:
			_tap(page.stoke)
			await _rest()
		var before := run.hp
		_tap(page.fight)
		var c := game.combat
		if not _check(game._in_combat and game._trial_ground and c.player_hp == before
				and game.player.position.distance_to(Main.TrialGround.CENTER) < 4.0
				and game.hud.trial_round == i + 1 and not game.hud._btn_magic.visible,
				"Independent arena and carried wounds: %d" % (i + 1)):
			break
		if i == 7:
			_tap(game.hud._btn_pause)
			await _rest()
			_check(paused and c.player_hp == before, "An interrupted run stays in the same fight")
			_tap(game.hud._cp_resume)
		await _fight()
		if not _check(run.wins == i + 1 and menu.visible and c.phase == Phase.VICTORY and not game._trial_ground
				and run.hp == c.player_hp and c.stats.supers_used <= 1, "Settle station %d once" % (i + 1)):
			break
		damage += c.stats.damage_taken
		print("%d. %s / %s / HP %d to %d / %d embers" % [i + 1, c.enemy.name_zh, action, before, run.hp, run.embers])
		await _rest(5)
	_check(run.wins == 21 and not run.ended and healing > 0 and upgrades.size() == 3
		and run.stats().max_hp - run.hp == damage - healing, "Beyond the goal: real healing and all workshop branches")
	_check(game.progression.to_dict() == p and game.player.position.distance_to(origin) < 0.02
		and previous == game.castle.encounter_snapshot() and saves.writes.is_empty(), "No trial changes leaked into the castle")
	game.free()
	await process_frame
	print("Trial circuit: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))
