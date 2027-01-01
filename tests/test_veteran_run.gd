extends "res://tests/test_field_run.gd"

## godot --headless --path . --fixed-fps 60 --script res://tests/test_veteran_run.gd
## Synthetic starts, not a claim that these savings are reachable by that cycle.
## Only level-up points; no prior mastery, XP, king kills, NG+ or special unlocks.
## Pay for five store items before spawning at the gate with full HP and two vials.
const SEEDS := [3507, 3519]
# Drop rolls depend on source and bloodline, not the combat seed.
# Balances by bridge flag: gold, potions, level, unspent points.
const LANCER := {
	"name": "翼枪塔盾", "level": 9, "cycle": 3, "budget": 35000, "cost": 34840,
	"points": {"health": 5, "attack": 7, "shield": 3, "magic": 1},
	"gear": ["wpn_winged_lance", "shd_crusader", "hlm_scout_visor", "arm_iron", "rng_elements"],
	"rig": ["knight", "winged_spear", "tower_shield", "knight_visored_helmet"],
	"spell": EBTypes.SpellId.ICE, "rank": 1, "stroke": [Vector2(90, -110), Vector2(90, 110)],
	"gold_rate": 1.25, "bonus_xp_rate": 2, "drops": {},
	"bags": ["chest_entry_tree", "chest_dungeon_cell", "enc_dark_knight"],
	"balances": {true: [19247, 3, 11, 8], false: [15193, 2, 11, 8]},
}
const REAPER := {
	"name": "魔冠毒镰", "level": 17, "cycle": 6, "budget": 176000, "cost": 175300,
	"points": {"health": 9, "attack": 16, "shield": 5, "magic": 2},
	"gear": ["wpn_poison_scythe", "shd_night_ward", "hlm_mana_crown", "arm_adamant", "rng_pyromancer"],
	"rig": ["armored_knight_gold", "scythe", "black_knight_shield", "great_helm"],
	"spell": EBTypes.SpellId.DARK, "rank": 2, "stroke": [Vector2(0, 110), Vector2(90, -110)],
	"gold_rate": 1.0, "bonus_xp_rate": 1, "bags": [],
	"drops": {"chest_balcony2": "hlm_mighty", "enc_dungeon_2": "wpn_iron_claw"},
	"balances": {true: [20845, 3, 19, 7], false: [15650, 2, 19, 6]},
}
const Kind := EBInteractable.Kind

func _run() -> void:
	for build in [LANCER, REAPER]:
		for bridge in [true, false]:
			var previous := []
			for combat_seed in SEEDS:
				print("\n", "长桥" if bridge else "井道", " / ", build.name, " / seed ", combat_seed)
				var sample := await _play(bridge, build, combat_seed)
				_check(sample.size() == (7 if bridge else 4), "Every duel settled through the outer guard")
				if not previous.is_empty():
					_check(sample != previous, "Different seeds must exercise different combat sequences")
				previous = sample
				game.free()
				await process_frame
	_check(wins == 44 and profiles.size() == 9 and families.size() == 5 and worn.size() == 10,
		"Both routes, all nine outer enemies, five styles and ten worn items")
	print("中高阶实走：2 路线 × 2 配装 × 2 种子，%d 胜，%d 项检查，%d 失败" % [wins, checks, failed])
	quit(0 if failed == 0 else 1)

func _profile(build: Dictionary) -> EBProgression:
	var p := EBProgression.new()
	p.bloodline = build.cycle
	p.level = build.level
	p.skill_points = (p.level - 1) * EBProgression.POINTS_PER_LEVEL
	_check(p.allocate_stats(build.points) and p.skill_points == 0, "Spend only the starting level budget")
	p.gold = build.budget
	for id in build.gear:
		_check(EBItemCatalog.get_item(id).unlock == "store" and p.buy_item(id) and p.equip_item(id), "Buy and equip " + id)
	p.reset_castle_run()
	_check(p.gold == build.budget - build.cost and p.equipped.values() == build.gear, "Pay the full five-slot price")
	return p

func _matches_rig(build: Dictionary) -> bool:
	var rig := game.player_rig
	return [rig._model_key, rig._weapon_key, rig._shield_key, rig._helm_key] == build.rig \
		and (rig.find_child("HelmCrest", true, false) != null) == (build == REAPER)

func _play(bridge: bool, build: Dictionary, combat_seed: int) -> Array:
	var start := _profile(build)
	saves = MemorySaves.new()
	saves.save_slot(0, start)
	await _start()
	game.combat._rng.seed = combat_seed
	var p := game.progression
	_check(p.to_dict() == start.to_dict() and _matches_rig(build), "Cold start with the paid body and mounts")
	var sample := []
	var wounds := 0
	for stop in ENTRY + (BRIDGE if bridge else WELL) + LIFT:
		if not await _walk_to(Vector2(stop[0], stop[1])):
			return []
		if stop.size() == 2:
			continue
		var id: String = stop[2]
		var point := game._find_nearest_in_range()
		if not _check(point != null and point.interact_id == id and game.hud._active_interact_id == id,
				"%s: expected ring at %s, saw %s" % [id, game.player.position, game.hud._active_interact_id]):
			return []
		var old := p.to_dict()
		var writes := saves.writes.size()
		_tap(game.hud._interact_ring_btn)
		var base := int(point.payload.get("gold", 0))
		if point.kind == Kind.ENEMY:
			if not await _duel_at(point, old, build):
				return []
			base = point.payload.enemy_def.gold_reward
			var stats := game.combat.stats
			wounds += int(stats.damage_taken)
			sample.append([stats.parries, stats.dodges, stats.stabs, stats.clashes_won, stats.combos])
		elif point.kind == Kind.PORTAL:
			_check(p.castle_state.current_room == point.payload.room and p.current_hp == old.current_hp, id + ": travel")
		else:
			_check(point.consumed and p.current_hp == old.current_hp
				and (id in p.castle_state.picked_loot or id in p.castle_state.opened_chests), id + ": pickup")
		var gain := roundi(base * build.gold_rate) + (roundi(base * 0.5) if id in build.bags else 0)
		var owned: Array = old.owned_items.duplicate()
		if id in build.drops:
			owned.append(build.drops[id])
		_check(p.gold == old.gold + gain and p.potions == old.potions + int(point.kind == Kind.POTION)
			and p.owned_items == owned and p.equipped.values() == build.gear, id + ": exact payout, drops and loadout")
		_check(saves.writes.size() == writes + 1 and saves.slots[0] == p.to_dict(), id + ": one settled save")
		if id in ["enc_entry_guard", "enc_dungeon_1"]:
			await _camp(true, [])
	var balance := [p.gold, p.potions, p.level, p.skill_points]
	_check(balance == build.balances[bridge], "Expected %s, got %s" % [build.balances[bridge], balance])
	print("  %d 胜，受伤 %d，%d → %d G，药 %d，HP %d/%d，Lv.%d，%d 点，装备掉落 %s" % [
		sample.size(), wounds, start.gold, p.gold, p.potions, p.current_hp, p.get_max_hp(), p.level, p.skill_points,
		p.owned_items.slice(start.owned_items.size())])
	var settled := p.to_dict()
	var settled_writes := saves.writes.size()
	game.free()
	await process_frame
	await _start()
	_check(game.progression.to_dict() == settled and _matches_rig(build) and saves.writes.size() == settled_writes,
		"Cold reload restores the paid loadout and ledger without another payout")
	_check(game.castle.room_at(game.player.global_position) == "throne_room"
		and game.castle.enemy_rigs.enc_entry_guard.visible != bridge and game.castle.enemy_rigs.enc_dungeon_1.visible == bridge
		and not game.castle.enemy_rigs.enc_dark_knight.visible and not game.castle.gates.gate_throne_inner.visible
		and game.castle.enemy_rigs.enc_god_king.visible, "Reload preserves the chosen route and only the outer victory")
	return sample

func _duel_at(point: EBInteractable, old: Dictionary, build: Dictionary) -> bool:
	var id := point.interact_id
	var c := game.combat
	var p := game.progression
	var expected := p.get_effective_stats()
	if not _check(game._in_combat and game._active_encounter == point and c.player_hp == old.current_hp
			and c.player_level == old.level and c.player_max_hp == expected.max_hp and c.player_attack == expected.attack
			and c.player_shield_hp == expected.shield and c.player_magic_stat == expected.magic
			and c.player_spells == expected.spells and c.player_resistances == expected.resistances
			and c.player_element == expected.element and c.player_element_power == expected.element_power,
			id + ": live loadout and wounds"):
		return false
	if not await _cast_on_windup(id, build):
		return false
	# The spell is the only damage dealt so far. Account for the real opening
	# heal separately from wounds suffered later and the level-up refill.
	var resisted := EBTypes.element_is_resisted(EBTypes.spell_to_element(build.spell), c.enemy.resistances)
	var drained := 0
	if build.spell == EBTypes.SpellId.DARK and not resisted:
		drained = mini(c.player_max_hp - old.current_hp, roundi((c.enemy_max_hp - c.enemy_hp) * EBCombatEngine.DARK_DRAIN_RATIO))
	var slowed: bool = build.spell == EBTypes.SpellId.ICE and not resisted
	_check(c.player_hp == old.current_hp + drained and c.chilled_moves_left() == (EBCombatEngine.CHILL_MOVES if slowed else 0),
		id + ": initial spell respects resistance and available health")
	await _fight()
	if not _check(not game._in_combat and c.phase == Phase.VICTORY and game.hud._victory_panel.visible
			and point.consumed and p.castle_state.defeated_rooms.count(id) == 1,
			"%s: phase %d, HP %d vs %d at %.1fs" % [id, c.phase, c.player_hp, c.enemy_hp, c.battle_time]):
		return false
	wins += 1
	profiles[c.enemy.id] = true
	families[c.enemy.archetype] = true
	_check(c.stats.damage_dealt == c.enemy_max_hp and c.stats.blocks == 1 and c.stats.damage_taken > 0
		and c.player_hp == old.current_hp + drained - c.stats.damage_taken
		and p.current_hp == (expected.max_hp if p.level > old.level else c.player_hp), id + ": wounds and level healing")
	var rewards := c.compute_battle_rewards()
	var share := floori((rewards.base_xp + rewards.bonus_xp_total * build.bonus_xp_rate) / 5.0)
	var xp: Dictionary = old.item_xp.duplicate()
	for item in old.equipped.values():
		worn[item] = true
		xp[item] = mini(int(xp.get(item, 0)) + share, p.required_mastery_xp(item))
	_check(rewards.magic_bonus_xp > 0 and p.item_xp == xp and p.skill_points == p.mastered_items.size() + 2 * (p.level - build.level),
		id + ": spell bonus, five capped shares and unspent rewards")
	for frame in 3:
		await process_frame
	if id != "enc_dark_knight":
		_tap_label(game.hud._victory_panel, "继续探索")
	return true

# Trace an ice corner or a dark V over twelve real frames. Interrupt the first
# windup, then let the shared field replay take the first uninterrupted hit.
func _cast_on_windup(id: String, build: Dictionary) -> bool:
	var c := game.combat
	# Wait for the announced guard to expire, including the walk-in. Do
	# not skip the challenge with a premature press on the rune button.
	var deadline := ceili(c.phase_timer / root.get_process_delta_time()) + 3
	for frame in deadline:
		await process_frame
		if c.phase == Phase.ENEMY_WINDUP:
			break
	_tap(game.hud._btn_magic)
	if not _check(c.phase == Phase.ENEMY_WINDUP and c.magic_drawing and game.hud._rune_pad.visible
			and game.input_router.mode == EBInputRouter.Mode.RUNE_DRAW, id + ": open rune pad during windup"):
		return false
	var center := root.get_visible_rect().get_center()
	var tip := center + Vector2(-90, -110)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = tip
	_touch(tip, true)
	for offset in build.stroke:
		var start := drag.position
		for step in range(1, 7):
			await process_frame
			var pos := start.lerp(center + offset, step / 6.0)
			drag.relative = pos - drag.position
			drag.position = pos
			root.push_input(drag, true)
	_touch(drag.position, false)
	return _check(c.phase == Phase.NEUTRAL and c.move_resolved and c.magic_charge == 0 and c.stats.spells_cast == 1
		and c.enemy_hp < c.enemy_max_hp and not game.hud._rune_pad.visible and game.input_router.mode == EBInputRouter.Mode.COMBAT
		and c.events.any(func(e: Dictionary): return e.type == "spell_cast" and e.spell == build.spell and e.level == build.rank),
		id + ": ring spell interrupts the attack, deals damage and returns control")
