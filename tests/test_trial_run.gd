extends SceneTree

## godot --headless --path . --script res://tests/test_trial_run.gd
## No main scene, save slots or filesystem-backed characters.
const TrialRun := preload("res://src/core/trial_run.gd")
const Page := preload("res://src/ui/trial_page.gd")
const Phase := EBTypes.CombatPhase
const Kind := EBTypes.AttackKind
const S := EBTypes.EquipSlot
const E := EBTypes.Element
const ROUNDS := 36 # One beyond the new first circuit of 35.

var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)
	return ok

func _run() -> void:
	var profile := EBProgression.new()
	var before := profile.to_dict().duplicate(true)
	var catalog := EBItemCatalog.all_items().duplicate(true)
	var other := EBCombatEngine.new(42)
	other.start_battle(profile.get_effective_stats(), EBEnemyCatalog.build_enemy("iron_guard"))
	var rng := other._rng.state
	_transactions()
	var veteran := _survival()
	await _page(profile, veteran)
	_expect(profile.to_dict() == before and EBItemCatalog.all_items() == catalog
		and other.enemy == EBEnemyCatalog.build_enemy("iron_guard") and other._rng.state == rng
		and other.battle_time == 0 and not other.player_spells.is_empty(), "No character, catalog or regular duel changes")
	print("烽火试炼：实战 %d 胜，%d 项检查，%d 失败" % [veteran.wins, checks, failed])
	quit(0 if failed == 0 else 1)

func _transactions() -> void:
	var run := TrialRun.new()
	var twin := TrialRun.new()
	var first := run.preview()
	var kit := run.kit
	kit[S.RING] = "rng_elements"
	first.enemy.chains[0][0].element = E.DRAIN
	first.player.resistances.append(E.SPECTRUM)
	_expect(run.preview() == twin.preview() and run.kit == twin.kit and run.kit.size() == 4
		and not run.kit.has(S.RING), "No shared kit, previews or element arrays")
	_expect(not run.mend() and not run.reset() and not run.set_stoked(true)
		and not run.upgrade(S.RING) and not run.upgrade(-1) and not run.settle(null), "No free refresh or invalid service")
	var a := run.begin_duel()
	var b := twin.begin_duel()
	_expect(a != b and a.phase == Phase.NEUTRAL and a.battle_time == 0 and a.current_move.is_empty()
		and a.enemy.chains.size() == 1 and a.enemy.chains[0].all(func(m): return m.blockable),
		"First duel is a fresh, unadvanced lesson")
	_expect(run.fighting and run.begin_duel() == null and not run.settle(null) and not run.settle(a)
		and not run.forfeit(b) and not run.upgrade(S.ARMOR) and not run.reset(), "One live ticket, no spending during combat")
	a.phase = Phase.VICTORY
	_expect(not run.settle(a), "Changing phase alone is not victory")
	a.phase = Phase.NEUTRAL
	a.step(3.0)
	b.step(3.0)
	var wounded := a.player_hp
	a.restart_battle()
	a.start_battle({}, {})
	a.transition_follow_up_enemy(EBEnemyCatalog.build_enemy("brute"))
	_expect(wounded < run.hp and a.player_hp == wounded and a.battle_time == b.battle_time
		and a.enemy == b.enemy and a.current_move == b.current_move, "Re-entry cannot erase an early wound or reroll the fight")
	b._damage_enemy(b.enemy_hp, E.NONE, "slash")
	_expect(not run.settle(b) and not twin.forfeit(b) and twin.settle(b)
		and not twin.settle(b), "Even an identical completed duel belongs to just one run")
	var balance := run.embers
	var income: int = run.preview().income
	a._damage_enemy(a.enemy_hp, E.NONE, "slash")
	a.pop_events()
	_expect(run.settle(a) and run.wins == 1 and run.round_number == 2 and run.hp == wounded
		and not run.fighting and not run.ended and not run.settle(a) and run.embers == balance + income,
		"Victory pays once, even after presentation consumed all events")
	var missing: int = run.stats().max_hp - run.hp
	var price := run.offer(S.ARMOR)
	price.cost = -1000
	price.after.hp = 99999
	_expect(run.upgrade(S.ARMOR) and run.stats().max_hp - run.hp == missing and run.embers == twin.embers - 4
		and not run.mend() and not run.upgrade(S.ARMOR) and not run.reset(), "Real price, same wounds, one service")
	var normal := run.preview()
	_expect(run.set_stoked(true) and run.preview().enemy.attack > normal.enemy.attack
		and run.preview().income == normal.income + TrialRun.STOKE_BONUS and not run.set_stoked(true)
		and run.set_stoked(false) and run.preview() == normal, "Risk toggle changes only the pending station")
	var next := run.begin_duel()
	_expect(next != a and next.player_hp == run.hp and next.player_max_hp == run.stats().max_hp
		and not run.settle(a) and not run.forfeit(a) and not run.set_stoked(true), "Old duel cannot settle or abort the next")
	balance = run.embers
	next.step(500)
	_expect(next.phase == Phase.DEFEAT and run.settle(next) and run.ended and run.hp == 0
		and run.wins == 1 and run.embers == balance and not run.upgrade(S.SHIELD) and run.begin_duel() == null,
		"A real defeat ends the run and pays nothing")
	_expect(run.reset() and not run.reset() and run.last_result.is_empty() and run.preview() == TrialRun.new().preview(),
		"Only defeat enables a fresh start")
	var blade := run.offer(S.WEAPON)
	_expect(run.upgrade(S.WEAPON) and run.stats() == blade.after and run.preview().strike.strong, "Fire counters the opening ice")
	var cheap := run.begin_duel()
	cheap._damage_enemy(cheap.enemy_hp, E.NONE, "slash")
	_expect(run.settle(cheap) and run.embers < run.offer(S.ARMOR).cost and not run.upgrade(S.ARMOR)
		and not run.prepared, "An unaffordable purchase cannot consume the slot")
	var quit_early := run.begin_duel()
	balance = run.embers
	_expect(run.forfeit(quit_early) and run.ended and run.last_result.retreated and not run.forfeit(quit_early),
		"Exit is a single loss, not a retry")
	quit_early._damage_enemy(quit_early.enemy_hp, E.NONE, "slash")
	_expect(not run.settle(quit_early) and run.embers == balance and run.wins == 1 and run.reset()
		and run.kit == TrialRun.new().kit, "Finishing a discarded engine cannot mint currency")

# Resolve the preview against real impacts, including unpaid DoT ticks.
func _check_preview(data: Dictionary, title: String) -> void:
	var heavy := {}
	var physical := true
	for chain in data.enemy.chains:
		for move in chain:
			if move.kind in [Kind.BASH, Kind.KICK, Kind.STEPBACK_CHARGE]:
				physical = physical and move.element == E.NONE
			else:
				physical = physical and move.element == data.enemy.element
				if move.damage_mult > heavy.get("damage_mult", 0.0):
					heavy = move
	_expect(physical and not heavy.is_empty(), title + "only weapons inherit the edge")
	for guarding in [false, true]:
		var probe := EBCombatEngine.new(1)
		probe.start_battle(data.player, data.enemy)
		probe._start_chain([heavy], false)
		probe.set_block(guarding)
		probe.step(probe.phase_timer + probe.current_move.active)
		var hit: Dictionary = data.guard if guarding else data.direct
		var debt: int = 0 if probe.incoming_dots.is_empty() else probe.incoming_dots[0].remaining
		_expect(probe.stats.damage_taken == hit.physical + hit.instant and debt == hit.sustained
			and (probe.stats.blocks == 1) == hit.blocked, title + "direct/guard preview includes the exact elemental debt")
	var counter := EBCombatEngine.new(2)
	counter.start_battle(data.player, data.enemy)
	counter._enter_break(EBTypes.BreakKind.PARRY)
	var cut := counter.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	var extra: int = 0 if counter.active_dots.is_empty() else counter.active_dots[0].remaining
	_expect(cut.damage == data.player.attack + data.strike.instant and extra == data.strike.sustained,
		title + "first counter matches the actual equipped edge")

# Take one opening hit each round. Defend, answer and tap at human-scale
# intervals; never edit HP, phases, timers or rewards during the endurance run.
func _play(duel: EBCombatEngine) -> void:
	var ready := 0
	var right := true
	for frame in 3600:
		if duel.phase in [Phase.VICTORY, Phase.DEFEAT]:
			return
		if duel.is_blocking and duel.move_resolved:
			duel.set_block(false)
		if frame >= ready:
			match duel.phase:
				Phase.ENEMY_WINDUP:
					if duel.phase_timer <= 0.10 and duel.stats.damage_taken > 0:
						var move := duel.current_move
						if move.blockable and duel.stats.blocks == 0:
							duel.set_block(true)
						elif move.parryable:
							duel.submit_slash(move.dir, move.angle)
						else:
							duel.press_dodge(EBTypes.DodgeSide.RIGHT if move.dodge_safe == EBTypes.DodgeSide.RIGHT else EBTypes.DodgeSide.LEFT)
							duel.release_dodge()
						ready = frame + 4
				Phase.BREAK_WINDOW:
					if duel.stab_spot():
						duel.tap_stab()
					else:
						duel.submit_slash(EBTypes.Dir8.RIGHT if right else EBTypes.Dir8.LEFT, 0.0 if right else PI)
						right = not right
					ready = frame + 10
				Phase.CLASH_QTE:
					duel.tap_clash()
					ready = frame + 4
				Phase.NEUTRAL:
					if duel.activate_super():
						ready = frame + 7
		duel.step(1.0 / 30.0)

func _survival() -> TrialRun:
	var run := TrialRun.new()
	var families := {}
	var seen := {}
	var elements := {}
	var risks := {}
	var gear := {}
	var wounds := 0
	var healed := 0
	var previous := {}
	var order := [S.WEAPON, S.SHIELD, S.ARMOR, S.WEAPON, S.SHIELD, S.ARMOR, S.WEAPON]
	for index in ROUNDS:
		var title := "Station %d: " % (index + 1)
		var slot: int = order[index % order.size()]
		var price := run.offer(slot)
		if run.hp < run.stats().max_hp * 0.76 and run.can_mend():
			var amount := run.mend_amount()
			var old_hp := run.hp
			_expect(run.mend() and run.hp == old_hp + amount and not run.mend(), title + "one paid dressing")
			healed += amount
		elif price.get("available", false):
			_expect(run.upgrade(slot) and run.kit[slot] == price.id and run.stats() == price.after,
				title + "the quote is the new loadout")
			gear[slot] = true
		if index % 3 == 2:
			_expect(run.set_stoked(true), title + "take extra risk")
		var data := run.preview()
		var p: Dictionary = data.player
		var foe: Dictionary = data.enemy
		if index < TrialRun.WATCH.size():
			_expect(not seen.has(foe.id), title + "no repeat on the first circuit")
			seen[foe.id] = foe.element
		else:
			_expect(seen.size() == EBEnemyCatalog.all_standard_enemy_ids().size() and seen.has(foe.id)
				and seen[foe.id] != foe.element, "All ordinary profiles played, new element on return")
		families[foe.archetype] = true
		elements[foe.element] = true
		risks[data.risk] = true
		_expect(foe.id in EBEnemyCatalog.all_standard_enemy_ids() and not foe.is_boss and not foe.has("has_three_phases")
			and foe.element != previous.get("element", -1) and data.risk != previous.get("risk", -1), title + "ordinary rotating opponent")
		previous = {"element": foe.element, "risk": data.risk}
		_check_preview(data, title)
		var duel := run.begin_duel()
		_expect(duel.enemy == foe and duel.player_hp == p.hp and duel.player_max_hp == p.max_hp
			and duel.player_attack == p.attack and duel.player_element == p.element and duel.player_element_power == p.element_power
			and duel.player_shield_hp == p.shield and duel.player_resistances == p.resistances, title + "live loadout and risk")
		_expect(duel.player_spells.is_empty() and duel.player_magic_stat == 0 and not duel.begin_magic_draw()
			and not duel.cast_spell(EBTypes.SpellId.HEAL).cast and not run.kit.has(S.RING), title + "no magic")
		_play(duel)
		if not _expect(duel.phase == Phase.VICTORY and duel.stats.damage_taken > 0 and duel.stage3_triggered,
				title + "finish through combat inputs, HP %d vs %d" % [duel.player_hp, duel.enemy_hp]):
			break
		var reward := duel.compute_battle_rewards()
		_expect(reward.base_gold == 0 and reward.base_xp == 0 and reward.bonus_xp_total == 0 and reward.drop_item.is_empty()
			and duel.magic_charge == 0 and duel.stats.spells_cast == 0, title + "no regular reward or passive spell charge")
		var funds := run.embers
		wounds += duel.stats.damage_taken
		_expect(run.settle(duel) and not run.settle(duel) and run.hp == duel.player_hp and run.embers == funds + data.income
			and run.wins == index + 1 and not run.prepared and not run.stoked and not run.ended, title + "advance once")
	_expect(run.wins == ROUNDS and run.round_number > TrialRun.GOAL and families.size() == 5
		and elements.size() == 7 and risks.size() == 5 and gear.size() == 3, "All styles, edges, risks and upgrades past twenty")
	_expect(healed > 0 and run.stats().max_hp - run.hp == wounds - healed, "All missing HP reconciles without free healing")
	print("累计受伤 %d，包扎 %d，剩余生命 %d/%d，余火 %d" % [wounds, healed, run.hp, run.stats().max_hp, run.embers])
	return run

func _tap(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = point
		touch.pressed = down
		root.push_input(touch, true)

func _layout(menu: EBArmoryMenu, page: Page, state: String) -> void:
	for area in [Vector2(1280, 720), Vector2(1440, 1080), Vector2(2340, 1080), Vector2(1920, 1080), Vector2(1780, 1040)]:
		menu.size = area
		await process_frame
		await process_frame
		var bounds := menu._page_host.get_global_rect().grow(1)
		var outside := PackedStringArray()
		for control: Control in page.find_children("*", "Control", true, false):
			if not control.is_visible_in_tree():
				continue
			var rect := control.get_global_rect()
			if not bounds.encloses(rect) or not control.get_parent().get_global_rect().grow(1).encloses(rect):
				outside.append(str(control.name))
		_expect(menu.size == area and menu.get_global_rect().grow(1).encloses(bounds)
			and outside.is_empty(), "%s %s: page bounds %s, overflow %s" % [state, area, bounds, outside])

func _page(profile: EBProgression, veteran: TrialRun) -> void:
	var menu := EBArmoryMenu.new()
	menu.theme = Theme.new()
	menu.theme.default_font = load("res://assets/ui/citadel-sc.ttf")
	root.add_child(menu)
	menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
	menu._set_profile(profile, {})
	menu.show()
	var host := VBoxContainer.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu._page_host.add_child(host)
	var page := Page.new()
	host.add_child(page)
	var run := TrialRun.new()
	var requests := []
	page.fight_requested.connect(func(): requests.append(run.round_number))
	page.setup(menu, run)
	await _layout(menu, page, "Opening")
	_expect(page.upgrades.size() == 3 and page.mend.disabled and not page.restart and not page.stoke, "First station actions")
	_tap(page.upgrades[S.SHIELD])
	await process_frame
	await process_frame
	_expect(run.prepared and run.kit[S.SHIELD] == "shd_osseous" and page.upgrades[S.WEAPON].disabled
		and page.find_child("TrialIncoming", true, false).text.ends_with("格挡 0"), "Shield purchase updates live risk")
	_tap(page.fight)
	page.fight.pressed.emit()
	_expect(requests == [1] and not run.fighting, "Fight requests exactly one launch without starting the duel")
	var duel := run.begin_duel()
	page.setup(menu, run)
	page.fight.pressed.emit()
	_expect(requests == [1] and page.fight.disabled and page.mend.disabled and not page.restart, "No launch or reset during combat")
	duel.step(3.0)
	duel._damage_enemy(duel.enemy_hp, E.NONE, "slash")
	_expect(run.settle(duel) and run.hp < run.stats().max_hp, "Return with a wound")
	page.setup(menu, run)
	await _layout(menu, page, "Camp")
	var funds := run.embers
	_tap(page.stoke)
	await process_frame
	await process_frame
	var data := run.preview()
	_expect(run.stoked and run.embers == funds and page.fight.text.contains(str(data.income))
		and page.find_child("TrialOpponent", true, false).text.ends_with(str(data.enemy.attack)), "Visible increased risk and payout")
	_tap(page.mend)
	await process_frame
	await process_frame
	_expect(run.hp == run.stats().max_hp and run.embers == funds - TrialRun.MEND_COST and page.mend.disabled,
		"Pay only once for the actual wound")
	page.setup(menu, run)
	_expect(run.stoked and run.prepared and page.upgrades[S.SHIELD].disabled, "Reopening does not refresh the forge")
	var second := run.begin_duel()
	second.step(500)
	_expect(run.settle(second) and run.ended, "Lose the second station")
	page.setup(menu, run)
	await _layout(menu, page, "Defeat")
	_expect(page.restart and not page.fight and page.upgrades.is_empty(), "Only restart remains on defeat")
	_tap(page.restart)
	_expect(not run.ended and run.wins == 0 and run.preview() == TrialRun.new().preview()
		and requests == [1] and page.fight and not page.restart, "Restart resets this same object without launching")
	page.setup(menu, veteran)
	await _layout(menu, page, "Beyond 20")
	_expect(page.fight and not page.fight.disabled and not page.restart, "The next station is playable after twenty")
	menu.free()
