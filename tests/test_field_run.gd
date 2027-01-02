extends "res://tests/test_play_loop.gd"

## godot --headless --path . --fixed-fps 60 --script res://tests/test_field_run.gd
## Reuse the fresh main scene, memory saves, seed and touch gestures, not the
## single-guard script. Each row is a joystick destination (x, z), optionally
## followed by the expected interaction ring. No position or combat-state edits.
const ENTRY := [
	[5, -2, "gold_entry_1"], [5, -8, "pot_entry_1"], [-3, -4, "chest_entry_tree"],
]
const BRIDGE := [
	[0, -8, "enc_entry_guard"], [0, -17], [-4, -20],
	[-8, -23, "gold_court_1"], [-8.4, -30, "chest_court_side"],
	[-8, -24], [-3, -20], [3, -20], [3, -24],
	[13, -23, "enc_balcony1"], [16.5, -23, "chest_balcony1"],
	[3, -24], [3, -28], [0, -29, "enc_courtyard"], [0, -36],
	[-2, -38, "gold_bridge_1"], [0, -42, "enc_bridge_titan"], [2, -47, "pot_bridge_1"],
	[0, -54], [-2, -60, "gold_stairs_1"], [8, -59, "enc_balcony2"],
	[11.5, -59, "chest_balcony2"], [0, -60],
]
const WELL := [
	[-4.5, -10, "portal_well"], [-20, -13, "gold_dungeon_1"],
	[-18, -15.5, "enc_dungeon_1"], [-18, -25, "enc_dungeon_2"],
	[-20.5, -30, "chest_dungeon_cell"], [-18, -32, "portal_dungeon_up"],
]
const LIFT := [
	[0, -71.5, "enc_elevator_golem"], [0, -81], [6.4, -79.8, "chest_elevator"],
	[0, -81, "portal_elevator_up"], [0, -94.5, "enc_dark_knight"],
]
const KIT := ["wpn_steel_edge", "shd_iron_guard", "hlm_gold_fury", "rng_flames"]
const ARMOR := "arm_bronze"
# Fixed first-run rolls with the starter helm. The gold helm replaces this bonus.
const VIALS := ["enc_courtyard", "enc_bridge_titan", "enc_balcony2", "chest_elevator"]

# Victory screen, before camp: wallet, combat HP before level healing, level,
# remaining character XP, unspent points, affordable unowned items. Both runs
# share the opening; the second half checks the actual cost of changing gear.
# With seed 204, playing through the end of chains changes later opener
# rolls and the combo bonus. The gate now yields 68 XP in each slot.
# With one super per duel and level-scaled vitality the number of
# counters before the next opener changes, not the unit price of loot.
# Unupgraded dark knight fights now exceed 45s (10% rather than 18%
# speed bonus), leaving 695 XP for the last uncapped slot instead of 733.
# test_weapon_elements checks both exchanges without the route RNG.
const BRIDGE_START := [[710, 1064, 1, 340, 0, 10], [1410, 1039, 1, 810, 0, 16], [2290, 1031, 2, 392, 3, 21]]
const BRIDGE_END := {
	false: [[3010, 998, 2, 994, 4, 25], [4040, 857, 2, 1382, 6, 30],
		[5970, 693, 3, 279, 8, 35], [9420, 843, 3, 974, 8, 44]],
	true: [[1331, 878, 2, 1367, 3, 11], [2619, 735, 3, 1337, 5, 20],
		[5032, 742, 4, 1172, 7, 30], [2945, 724, 5, 631, 13, 21]],
}
const WELL_START := [[1425, 896, 2, 148, 3, 16], [1915, 996, 2, 772, 4, 20]]
const WELL_END := {
	false: [[3575, 861, 2, 1353, 6, 28], [7025, 624, 3, 598, 8, 39]],
	true: [[2130, 742, 3, 1057, 6, 17], [6443, 724, 5, 172, 12, 35]],
}

var wins := 0
var profiles := {}
var families := {}
var worn := {}

func _run() -> void:
	for bridge in [true, false]:
		for trade in [false, true]:
			print("\n", "长桥" if bridge else "井道", " / ", "换装" if trade else "初装")
			saves = MemorySaves.new()
			await _start()
			await _route(bridge, trade)
			game.free()
			await process_frame
	_check(wins == 22 and profiles.size() == 9 and families.size() == 5,
		"Both loadouts on both routes, stopping after the outer guard: %s / %s" % [profiles, families])
	_check(worn.size() == 10, "Five starter and five purchased items used in combat: " + str(worn))
	print("连续实战：2 路线 × 2 配装，%d 胜，%d 名敌人，%d 流派，%d 件装备，%d 项检查，%d 失败" % [
		wins, profiles.size(), families.size(), worn.size(), checks, failed])
	quit(0 if failed == 0 else 1)

func _walk_to(goal: Vector2) -> bool:
	# A lift now plays in real time and can leave the camera looking
	# along a different corridor. Do not press the stick during a ride.
	for i in 480:
		if not game.campaign.busy():
			break
		await process_frame
	if not _check(game._can_explore(), "Control returned after the trip"):
		return false
	var origin := Vector2(260, 760)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	_touch(origin, true)
	for frame in 240:
		var offset := goal - Vector2(game.player.position.x, game.player.position.z)
		if offset.length() < 0.3:
			break
		drag.position = origin + offset.rotated(game.cam_director.yaw).limit_length() * EBInputRouter.JOY_MAX_RADIUS
		root.push_input(drag, true)
		await process_frame
	_touch(drag.position, false)
	for frame in 8:
		await process_frame
	var pos := game.player.position
	return _check(goal.distance_to(Vector2(pos.x, pos.z)) < 0.4 and game.player.is_on_floor(),
		"Joystick toward %s stopped at %s" % [goal, pos])

func _route(bridge: bool, trade: bool) -> void:
	var p := game.progression
	var ledger: Array = BRIDGE_START + BRIDGE_END[trade] if bridge else WELL_START + WELL_END[trade]
	var kit := false
	var armor := false
	var old := p.to_dict()
	_check(p.gold == 250 and p.potions == 2 and p.current_hp == 1080 and _affordable() == 2, "Fresh field budget")
	for stop in ENTRY + (BRIDGE if bridge else WELL) + LIFT:
		if not await _walk_to(Vector2(stop[0], stop[1])):
			return
		if stop.size() == 2:
			continue
		var id: String = stop[2]
		var hud := game.hud
		var point := game._find_nearest_in_range()
		if not _check(point != null and point.interact_id == id and hud._active_interact_id == id,
				"%s at %s: saw '%s'" % [id, game.player.position, hud._active_interact_id]):
			return
		var writes := saves.writes.size()
		_tap(hud._interact_ring_btn)
		var base := int(point.payload.get("gold", 0))
		if point.kind == EBInteractable.Kind.ENEMY:
			base = point.payload.enemy_def.gold_reward
			if not await _encounter(point, old, kit, armor, ledger.pop_front()):
				return
		elif point.kind == EBInteractable.Kind.PORTAL:
			_check(game.campaign.journey.travelling and p.castle_state.current_room == point.payload.room and p.current_hp == old.current_hp,
				id + ": travel without healing")
		else:
			_check(point.consumed and p.current_hp == old.current_hp
				and (id in p.castle_state.picked_loot or id in p.castle_state.opened_chests), id + ": pickup recorded")
			print("  ", id, " +", p.gold - old.gold, " G → ", p.gold, " G, 药 ", p.potions)
		var gain := roundi(base * (1.25 if kit else 1.0))
		var vial := point.kind == EBInteractable.Kind.POTION or (not kit and id in VIALS)
		_check(p.potions == old.potions + int(vial) and p.owned_items == old.owned_items,
			id + ": exact potion pickups and drops, no free equipment")
		_check(p.gold == old.gold + gain and saves.writes.size() == writes + 1 and saves.slots[0] == p.to_dict(),
			id + ": actual gold and one settled memory save")
		if id == "chest_elevator":
			_check(old.gold < 6400 and (p.gold >= 6400) == bridge, "Only the bridge can now fund bronze armor")
		var drink := id in ["enc_balcony1", "enc_dungeon_2"]
		var buy_kit := trade and id in ["enc_courtyard", "enc_dungeon_2"]
		var buy_armor := trade and bridge and id == "chest_elevator"
		if drink or buy_kit or buy_armor:
			await _camp(drink, KIT if buy_kit else ([ARMOR] if buy_armor else []))
			kit = kit or buy_kit
			armor = armor or buy_armor
		old = p.to_dict()
	_check(ledger.is_empty(), "Every expected reward was observed on this path")
	await _invest()

func _encounter(point: EBInteractable, old: Dictionary, kit: bool, armor: bool, expected: Array) -> bool:
	var id := point.interact_id
	var c := game.combat
	var hud := game.hud
	if not _check(game._in_combat and game._active_encounter == point, "Start " + id):
		return false
	var max_hp := 1200 if armor else (960 if kit else 1080)
	_check(c.player_hp == old.current_hp and c.player_level == old.level and c.player_max_hp == max_hp
		and c.player_attack == (28 if kit else 18) and c.player_shield_stat == (20 if kit else 19)
		and c.player_magic_stat == (6 if kit else 4)
		and c.get_equipped_spell_ids() == [EBTypes.SpellId.FIRE if kit else EBTypes.SpellId.ICE],
		id + ": live HP, level, armor, weapon, shield and spell enter the next encounter")
	_check(c.player_shield_hp == c.player_shield_stat and c.super_charge == 0 and c.magic_charge == 100,
		id + ": defenses and charge reset, not HP")
	_check(c.enemy_max_hp == point.payload.enemy_def.max_hp and (old.level == 1 or c.enemy_max_hp > c.enemy.base_max_hp),
		id + ": the scouted health includes all levels gained along this road")
	await _fight()
	if not _check(not game._in_combat and hud._victory_panel.visible and c.phase == Phase.VICTORY
			and point.consumed and game.progression.castle_state.defeated_rooms.count(id) == 1,
			"%s: expected a settled victory; phase=%d, HP=%d vs %d" % [id, c.phase, c.player_hp, c.enemy_hp]):
		return false
	wins += 1
	profiles[c.enemy.id] = true
	families[c.enemy.archetype] = true
	_check_rewards(id, old, expected)
	for frame in 3:
		await process_frame
	if id != "enc_dark_knight":
		_tap_label(hud._victory_panel, "继续探索")
	return true

# Allocate only after recording the last unspent balance so the two
# equipment strategies above remain directly comparable.
func _invest() -> void:
	var menu := game.hud.armory_menu
	var p := game.progression
	var points := p.skill_points
	var before := p.get_effective_stats()
	var writes := saves.writes.size()
	_tap(game.hud._victory_stats)
	await process_frame
	if not _check(menu.visible and menu._stats != null, "Open allocation directly from the last victory"):
		return
	for key in ["health", "attack", "shield", "magic"]:
		_tap(menu._stats.plus[key])
	_check(points == p.skill_points and saves.writes.size() == writes, "Preview leaves the entire reward intact")
	_tap(menu._stats.confirm)
	var after := saves.load_slot(0).get_effective_stats()
	_check(p.skill_points == points - 4 and saves.writes.size() == writes + 1 and after == p.get_effective_stats()
		and after.max_hp == before.max_hp + 60 and after.hp == before.hp + 60 and after.attack == before.attack + 1
		and after.shield == before.shield + 1 and after.magic == before.magic + 1,
		"Spend earned points on all four stats; the stored loadout also preserves any existing wound")

# The victory receipt is already committed, but not interactive until
# the film returns input. Use game time, independent of the display rate.
func _watch(chapter: String) -> bool:
	var flow := game.campaign
	if not _check(flow.film and flow._story == chapter and flow.busy() and not game.hud.visible,
			"Story owns input: " + chapter):
		return false
	var duration := 1.0
	for shot in flow.film.SCRIPT[chapter]:
		duration += shot[1]
	for frame in ceili(duration / root.get_process_delta_time()):
		if not flow.film:
			break
		await process_frame
	return _check(not flow.film and (flow.lesson != null if chapter == "intro" else game.hud.visible and not flow.busy()),
		"Story returned control: " + chapter)

# Leave the first windup unanswered to exercise actual wounds. Block once,
# parry or dodge the rest. Keep this fixed economy replay on its dodge route.
func _fight() -> void:
	var c := game.combat
	var reveal: bool = c.enemy.id == "the_dark_knight" and not game.progression.gatekeeper_known
	var next := 0
	var right := true
	var saw_break := false
	for frame in 7200:
		await process_frame
		if not game._in_combat:
			if reveal:
				_check(game.progression.gatekeeper_known and saves.load_slot(0).gatekeeper_known,
					"The first reply survives a reload")
				await _watch("gatekeeper")
			return
		if c.is_blocking and c.move_resolved:
			_touch(game.hud.get_shield_rect().get_center(), false)
		if c.phase == Phase.BREAK_WINDOW and not saw_break:
			next = maxi(next, frame + 16) # Let the guard visibly recoil.
		saw_break = c.phase == Phase.BREAK_WINDOW
		if frame < next or game._impact_frozen:
			continue
		if game.hud.stab_visible():
			_tap(game.hud._btn_stab)
			next = frame + 21
			continue
		match c.phase:
			Phase.ENEMY_WINDUP:
				if c.phase_timer > 0.10 or c.stats.damage_taken == 0:
					continue
				if c.stats.blocks == 0 and c.current_move.blockable:
					_touch(game.hud.get_shield_rect().get_center(), true)
				elif c.current_move.parryable and c.current_move.kind != EBTypes.AttackKind.TITAN_SMASH:
					_swipe(c.current_move.dir)
				else:
					_tap(game.hud._btn_dodge_r if c.current_move.dodge_safe == EBTypes.DodgeSide.RIGHT else game.hud._btn_dodge_l)
				next = frame + 8
			Phase.CLASH_QTE:
				_tap(game.hud._btn_clash)
				next = frame + 8
			Phase.BREAK_WINDOW:
				_swipe(EBTypes.Dir8.RIGHT if right else EBTypes.Dir8.LEFT)
				right = not right
				next = frame + 18
			Phase.NEUTRAL:
				if c.super_charge == 100:
					_tap(game.hud._btn_super)
					next = frame + 12

func _check_rewards(id: String, old: Dictionary, expected: Array) -> void:
	var c := game.combat
	var p := game.progression
	var rewards := c.compute_battle_rewards()
	_check(c.stats.supers_used <= 1, id + ": no self-funding super chain")
	var share := floori((rewards.base_xp + rewards.bonus_xp_total) / 5.0)
	var xp: Dictionary = old.item_xp.duplicate()
	var mastered: Dictionary = old.mastered_items.duplicate()
	var gained := 0
	var slots := []
	for item in old.equipped.values():
		worn[item] = true
		var prev := int(xp.get(item, 0))
		var cap := int(EBItemCatalog.get_item(item).mastery_xp)
		xp[item] = mini(prev + share, cap)
		gained += int(p.item_xp.get(item, 0)) - prev
		if xp[item] == cap:
			mastered[item] = true
		slots.append(p.item_xp.get(item))
	_check(p.item_xp == xp and p.mastered_items == mastered, id + ": capped XP for worn items only")
	var offers := _affordable()
	var actual := [p.gold, c.player_hp, p.level, p.char_xp, p.skill_points, offers]
	_check(actual == expected, "%s: expected [G, HP, level, XP, points, offers] %s, got %s" % [id, expected, actual])
	_check(p.skill_points == mastered.size() + (p.level - 1) * 2, id + ": mastery +1 and each level +2")
	_check(c.stats.blocks == 1 and c.stats.damage_taken > 0 and c.player_hp == old.current_hp - c.stats.damage_taken
		and p.current_hp == (p.get_max_hp() if p.level > old.level else c.player_hp), id + ": wounds persist until leveling")
	_check(p.journal.wins == old.journal.get("wins", 0) + 1 and p.journal.damage_taken == old.journal.get("damage_taken", 0) + c.stats.damage_taken
		and p.journal.elemental_taken == old.journal.get("elemental_taken", 0) + c.stats.elemental_taken
		and p.journal.physical_dealt + p.journal.elemental_dealt == p.journal.damage_dealt, id + ": single journal entry with exact damage split")
	print("%s %.1fs +%d → %d G (%d 可买), 药%d, HP %d→%d→%d, 五槽%s +%d XP, Lv.%d:%d, 精通%d+升级%d=%d" % [
		c.enemy.name_zh, c.battle_time, p.gold - old.gold, p.gold, offers, p.potions, old.current_hp, c.player_hp,
		p.current_hp, slots, gained, p.level, p.char_xp, mastered.size(), (p.level - 1) * 2, p.skill_points])

func _affordable() -> int:
	var p := game.progression
	var count := 0
	for item in EBItemCatalog.all_items().values():
		if not p.owned_items.has(item.id) and p.is_item_purchasable(item.id) and item.cost <= p.gold:
			count += 1
	return count

func _tap_label(panel: Control, text: String) -> void:
	for button in panel.find_children("*", "Button", true, false):
		if button.text == text:
			_tap(button)
			return
	_check(false, "Missing action: " + text)

func _camp(drink: bool, items: Array) -> void:
	var p := game.progression
	var menu := game.hud.armory_menu
	var old := p.to_dict()
	_tap(game.hud._btn_pause)
	for frame in 3:
		await process_frame
	if not _check(menu.visible, "Open camp between encounters"):
		return
	if drink:
		_tap(menu._potion_btn)
		_check(old.current_hp < p.current_hp and p.current_hp == p.get_max_hp() and p.potions == old.potions - 1,
			"Drink one potion to recover actual wounds")
	if not items.is_empty():
		_tap(menu._tab_btns.store)
		for frame in 3:
			await process_frame
	for id in items:
		var item := EBItemCatalog.get_item(id)
		var gold := p.gold
		var hp := p.current_hp
		_tap(menu._store_tabs[item.slot])
		for frame in 3:
			await process_frame
		_tap(menu._store_lists[item.slot].buttons[id])
		if not _check(menu._selected_store_id == id and not menu._store_equip.disabled and gold >= item.cost,
				"Can buy %s with %d G" % [id, gold]):
			return
		_tap(menu._store_equip)
		_check(p.gold == gold - item.cost and p.owned_items.count(id) == 1 and p.equipped[item.slot] == id
			and p.current_hp == mini(hp, p.get_max_hp()), id + ": paid, equipped, no free healing")
		await process_frame
	_check(p.item_xp == old.item_xp and saves.slots[0] == p.to_dict(), "Camp preserves all item XP and persists changes")
	print("  整备 ", items, " -", old.gold - p.gold, " G → ", p.gold, " G, 药 ", p.potions, ", HP ", p.current_hp, "/", p.get_max_hp())
	_tap_label(menu._frame, "返回城堡")
