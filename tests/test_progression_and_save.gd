class_name TestProgressionAndSave
extends RefCounted

static func run(t: RefCounted) -> void:
	var prog := EBProgression.new()
	var base_hp: int = prog.get_max_hp()

	# 1. Exact stat formulas (+60 HP / +1 Attack / +1 Shield / +1 Magic)
	prog.skill_points = 4
	var eff0: Dictionary = prog.get_effective_stats()
	t.expect(prog.allocate_stat("health") and prog.get_max_hp() == base_hp + 60, "+60 HP per Health point")
	t.expect(prog.allocate_stat("attack") and int(prog.get_effective_stats()["attack"]) == int(eff0["attack"]) + 1, "+1 Attack per point")
	t.expect(prog.allocate_stat("shield") and int(prog.get_effective_stats()["shield"]) == int(eff0["shield"]) + 1, "+1 Shield per point")
	t.expect(prog.allocate_stat("magic") and int(prog.get_effective_stats()["magic"]) == int(eff0["magic"]) + 1, "+1 Magic stat per point")

	# 2. Exact 1/5 XP split & mastered items stop feeding character XP + sell price doubles!
	var res1: Dictionary = prog.apply_battle_rewards({
		"base_xp": 1000,
		"bonus_xp_total": 0,
		"base_gold": 100,
	})
	# Share per slot = 200. Steel Helm needs 180 XP -> masters on first fight (+1 SP!), absorbs 180.
	# Other 4 slots each absorb 200 -> total char XP = 180 + 800 = 980!
	t.expect(prog.is_mastered("hlm_steel"), "Steel Helm mastered at 180 XP")
	t.expect(int(res1["char_xp_gained"]) == 980, "Only actually absorbed unmastered XP counts (180 + 4*200 = 980)")
	t.expect(prog.skill_points == 1 and res1.mastery_points_gained == 1 and res1.level_points_gained == 0,
		"Mastering Steel Helm awards +1 skill point without leveling")

	# Check sell price doubles after mastering an item
	prog.gold = 5000
	t.expect(prog.buy_item("wpn_iron_claw"), "Buy Iron Claw")
	var unmastered_sell: int = prog.sell_value("wpn_iron_claw")
	t.expect(prog.instant_master_item("wpn_iron_claw"), "Instant master via ^ button")
	t.expect(prog.sell_value("wpn_iron_claw") == unmastered_sell * 2, "Mastered item doubles in sell value")

	# 3. Non-combat potion allowed, in-combat potion refused
	prog.current_hp = 100
	t.expect(not prog.use_health_potion(true), "Cannot drink Health Potion mid-combat")
	t.expect(prog.use_health_potion(false) and prog.current_hp > 100, "Health Potion heals outside combat")

	# 4. Exponential restat cost (100k -> 250k -> 500k)
	t.expect(prog.restat_cost() == 100000, "First restat costs 100,000")
	prog.gold = 400000
	t.expect(prog.redistribute_stats(), "First restat succeeds")
	t.expect(prog.restat_cost() == 250000, "Second restat costs 250,000")
	t.expect(not prog.redistribute_stats() and prog.gold == 300000 and prog.restat_count == 1,
		"Do not charge a second time for a character with no spent points")
	t.expect(prog.allocate_stat("attack"), "Reallocate a point before paying to redistribute again")
	t.expect(prog.redistribute_stats() and prog.restat_cost() == 500000, "Third restat costs 500,000")

	# 5. Negative Bloodlines (-1 .. -10): locked Dark gear, -10 unlocks in store, Restart BL1 preserves progress
	prog.enter_negative_bloodline()
	t.expect(prog.bloodline == -1 and String(prog.equipped[EBTypes.EquipSlot.WEAPON]) == "wpn_dark_xsc2", "Negative BL -1 equips Dark X-SC2")
	t.expect(not prog.equip_item("wpn_oathborn"), "Cannot unequip Dark gear during Negative Bloodlines")
	var prior := prog.god_king_kills
	prog.advance_bloodline(false)
	t.expect(prog.bloodline == -1 and not prog.dark_gear_unlocked, "Refusing to fight cannot advance the shadow ladder")
	for _i in range(9):
		prog.advance_bloodline(true)
	t.expect(prog.god_king_kills == prior, "Borrowed equipment cannot advance the normal king")
	t.expect(prog.bloodline == -10 and prog.dark_gear_unlocked, "Reaching Bloodline -10 permanently unlocks Dark gear in store")
	prog.restart_bloodline_1()
	t.expect(prog.bloodline == 1 and prog.is_item_purchasable("wpn_dark_xsc2"), "Restart Bloodline 1 returns to BL1 with Dark gear purchasable")

	# 6. New Game+: retains level & stats, wipes gold/gear, doubles required mastery XP, unlocks NG+ gear
	var lv_before: int = prog.level
	var need_before: int = prog.required_mastery_xp("wpn_oathborn")
	prog.start_new_game_plus()
	t.expect(prog.ng_plus_level == 1 and prog.level == lv_before and prog.gold == 0, "NG+ keeps level, wipes gold")
	t.expect(prog.required_mastery_xp("wpn_oathborn") == need_before * 2, "NG+ doubles mastery XP requirement")
	t.expect(prog.is_item_purchasable("wpn_obsidian") and prog.is_item_purchasable("arm_omega"), "NG+ unlocks exclusive tech gear")

	_test_transactions(t)
	_test_settlement(t)
	_test_loot(t)
	_test_stats(t)
	_test_allocations(t)
	_test_point_ledger(t)
	_test_preview(t)
	_test_restore(t)
	_test_save_slots(t, prog)

	# Project catalog sizes, independently of placement or unlock state.
	var w_cnt := EBItemCatalog.items_by_slot(EBTypes.EquipSlot.WEAPON).size()
	var s_cnt := EBItemCatalog.items_by_slot(EBTypes.EquipSlot.SHIELD).size()
	var h_cnt := EBItemCatalog.items_by_slot(EBTypes.EquipSlot.HELM).size()
	var a_cnt := EBItemCatalog.items_by_slot(EBTypes.EquipSlot.ARMOR).size()
	var r_cnt := EBItemCatalog.items_by_slot(EBTypes.EquipSlot.RING).size()
	t.expect(w_cnt == 54, "54 weapon entries (got %d)" % w_cnt)
	t.expect(s_cnt == 29, "29 shield entries (got %d)" % s_cnt)
	t.expect(h_cnt == 31, "31 helmet entries (got %d)" % h_cnt)
	t.expect(a_cnt == 9, "9 armor entries (got %d)" % a_cnt)
	t.expect(r_cnt == 23, "23 ring entries (got %d)" % r_cnt)
	t.expect(EBItemCatalog.all_items().size() == 146, "146 catalog entries")
	t.expect(EBEnemyCatalog.all_standard_enemy_ids().size() == 35, "35 standard profiles")
	t.expect(EBEnemyCatalog.all_boss_ids().size() == 7, "7 boss profiles")
	var missing_assets := 0
	for k in EBAssetRegistry.CHARACTERS.keys():
		if not ResourceLoader.exists(String(EBAssetRegistry.CHARACTERS[k]["path"])): missing_assets += 1
	for k in EBAssetRegistry.WEAPONS.keys():
		if not ResourceLoader.exists(String(EBAssetRegistry.WEAPONS[k]["path"])): missing_assets += 1
	for k in EBAssetRegistry.SHIELDS.keys():
		if not ResourceLoader.exists(String(EBAssetRegistry.SHIELDS[k]["path"])): missing_assets += 1
	for k in EBAssetRegistry.HELMETS.keys():
		if not ResourceLoader.exists(String(EBAssetRegistry.HELMETS[k]["path"])): missing_assets += 1
	for k in EBAssetRegistry.PROPS.keys():
		if not ResourceLoader.exists(String(EBAssetRegistry.PROPS[k])): missing_assets += 1
	t.expect(missing_assets == 0, "All CC0 character/weapon/shield/helmet/prop GLBs exist on disk (missing=%d)" % missing_assets)

	print("PASS: TestProgressionAndSave (146 items, 35 enemies + 7 bosses, all CC0 GLBs verified, exact stats/XP/mastery/BL/NG+/JSON save)")

static func _test_transactions(t: RefCounted) -> void:
	var p := EBProgression.new()
	var id := "wpn_iron_claw"
	t.expect(not p.buy_item(id) and p.gold == 250, "Insufficient gold leaves the balance unchanged")
	p.gold = 15000
	t.expect(p.buy_item(id) and not p.buy_item(id) and p.gold == 14550, "Charge for a purchase only once")
	t.expect(p.equip_item(id) and not p.sell_item(id), "Cannot sell equipped gear")
	p.apply_battle_rewards({"base_xp": 500, "bonus_xp_total": 0, "base_gold": 0})
	t.expect(p.equip_item("wpn_oathborn") and p.sell_item(id) and not p.sell_item(id) and p.gold == 14708, "Credit the quoted sale value exactly once")
	t.expect(p.buy_item(id) and p.item_xp[id] == 100 and p.instant_master_cost(id) == 3200, "Rebuy preserves partial mastery")
	t.expect(p.instant_master_item(id) and p.level == 2 and p.char_xp == 300 and p.skill_points == 3, "Instant mastery awards only the remaining XP plus one mastery point")
	var balance := p.gold
	t.expect(p.sell_item(id) and p.buy_item(id) and p.gold == balance + 316 - 450, "Rebuy a mastered item at full cost after the doubled refund")
	t.expect(p.is_mastered(id) and not p.instant_master_item(id) and p.skill_points == 3, "Rebuy cannot award a second mastery point")
	t.expect(p.equip_item(id) and not p.sell_item("wpn_oathborn") and p.owned_items.has("wpn_oathborn"), "Cannot discard unsellable starter gear via sell_item")
	t.expect(p.sell_value("hlm_scout_visor") == 473 and p.sell_value("arm_iron") == 7263, "35% sale prices round exact half-gold amounts up")

static func _test_settlement(t: RefCounted) -> void:
	var p := EBProgression.new()
	p.gold = 100000
	for id in ["wpn_ruin", "hlm_mighty", "shd_grummun", "arm_iron"]:
		t.expect(p.buy_item(id) and p.equip_item(id), "Equip stacked XP bonus: " + id)
	var res := p.apply_battle_rewards({"base_xp": 100, "bonus_xp_total": 21, "base_gold": 0})
	t.expect(res.total_xp_pool == 222 and res.char_xp_gained == 220, "XP tiers affect only base XP; performance tiers affect only bonus XP")
	for id in p.equipped.values():
		t.expect(p.item_xp[id] == 44, "Fractional fifths are not reassigned: " + id)
	p.reset_new_character()
	p.gold = 10000
	for id in ["wpn_broad_mace", "shd_crusader", "hlm_gold_fury"]:
		t.expect(p.buy_item(id) and p.equip_item(id), "Equip stacked gold bonus: " + id)
	var balance := p.gold
	res = p.apply_battle_rewards({"base_xp": 0, "bonus_xp_total": 0, "base_gold": 10})
	t.expect(res.gold_gained == 18 and p.gold == balance + 18, "Gold tiers stack and settlement reports the actual credit")

	p.reset_new_character()
	var reward := {"base_xp": 20000, "bonus_xp_total": 0, "base_gold": 10, "drop_item": "rng_dragoor_scale"}
	res = p.apply_battle_rewards(reward)
	t.expect(res.char_xp_gained == 5400 and res.newly_mastered.size() == 5, "Overflow is capped independently at each slot's remaining capacity")
	t.expect(res.levels_gained == 3 and p.level == 4 and p.char_xp == 1050 and p.skill_points == 11, "Multi-level settlement preserves XP and skill point totals")
	t.expect(res.mastery_points_gained == 5 and res.level_points_gained == 6, "Separate five mastery points from six level points")
	t.expect(res.dropped_item == reward.drop_item and p.is_item_purchasable(reward.drop_item), "A valid drop also unlocks repurchase")
	res = p.apply_battle_rewards(reward)
	t.expect(res.char_xp_gained == 0 and res.newly_mastered.is_empty() and p.skill_points == 11, "All mastered slots stop XP and mastery points")
	t.expect(res.mastery_points_gained == 0 and res.level_points_gained == 0, "Receipts report only this battle's credits")
	t.expect(p.owned_items.count(reward.drop_item) == 1, "Repeated drops do not duplicate inventory")
	t.expect(p.mastery_alternative() == reward.drop_item, "A usable owned alternative precedes any paid recommendation")
	reward.drop_item = "not_an_item"
	res = p.apply_battle_rewards(reward)
	t.expect(res.dropped_item == "" and not p.owned_items.has(reward.drop_item) and not p.unlocked_store_items.has(reward.drop_item), "Unknown drops cannot pollute inventory, unlocks or the summary")
	p.reset_new_character()
	t.expect(p.mastery_alternative().is_empty(), "No diversion when all slots can still absorb XP")
	p.apply_battle_rewards({"base_xp": 980, "bonus_xp_total": 0, "base_gold": 0})
	var option := EBItemCatalog.get_item(p.mastery_alternative())
	t.expect(option.get("slot") == EBTypes.EquipSlot.HELM and option.cost <= p.gold and option.unlock == "store",
		"The first capped slot offers an affordable, unlocked helmet")
	p.gold = 0
	t.expect(p.mastery_alternative().is_empty(), "A character with no affordable or owned choice has no offer")
	p.gold = 50000
	t.expect(p.buy_item(option.id) and p.instant_master_item(option.id) and p.sell_item(option.id)
		and p.mastery_alternative() != option.id, "Sold, mastered gear cannot earn mastery again")
	p.bloodline = -1
	t.expect(p.mastery_alternative().is_empty(), "No recommendation when changes are locked")

static func _test_loot(t: RefCounted) -> void:
	var p := EBProgression.new()
	p.gold = 100000
	for id in ["wpn_titan_hammer", "shd_citadel_wall", "hlm_scout_visor"]:
		t.expect(p.buy_item(id) and p.equip_item(id), "Prepare drop bonus: " + id)
	var before := p.to_dict()
	var seen := {"bonus_bag": false, "potions_gained": false, "dropped_item": false}
	var valid := true
	for i in 100:
		var source := "chest_%d" % i
		p.from_dict(before)
		var receipt := p.apply_loot(200, source)
		valid = valid and p.gold == before.gold + receipt.gold_gained and receipt.gold_gained == 200 + receipt.bonus_bag
		valid = valid and p.potions == before.potions + receipt.potions_gained
		if receipt.bonus_bag > 0:
			seen.bonus_bag = true
		if receipt.potions_gained > 0:
			seen.potions_gained = true
		if not receipt.dropped_item.is_empty():
			seen.dropped_item = true
			var item := EBItemCatalog.get_item(receipt.dropped_item)
			valid = valid and item.unlock == "store" and item.cost <= 800 and p.owned_items.has(item.id) and not before.owned_items.has(item.id)
		p.from_dict(before)
		valid = valid and receipt == p.apply_loot(200, source)
	t.expect(valid and not seen.values().has(false), "All three drop bonuses can trigger; reloading cannot reroll a chest or bypass a lock")
	p.from_dict(before)
	var r := p.apply_battle_rewards({"base_xp": 100000, "bonus_xp_total": 0, "base_gold": 70, "drop_item": "rng_dragoor_scale"}, "foe")
	var total := 0
	for amount in r.xp_by_item.values():
		total += amount
	t.expect(r.xp_by_item.size() == 5 and total == r.char_xp_gained and total < r.total_xp_pool,
		"Five mastery bars account for awarded XP, not overflow")
	t.expect(r.dropped_item == "rng_dragoor_scale" and not r.item_pool_empty, "A random drop never displaces guaranteed gear")
	var next := p.apply_battle_rewards({"base_xp": 1000, "bonus_xp_total": 0, "base_gold": 0})
	t.expect(next.xp_by_item.values().count(0) == 5, "Fully mastered items remain visible with zero awarded XP")
	for item in EBItemCatalog.all_items().values():
		if item.unlock == "store" and item.cost <= 500 and not p.owned_items.has(item.id):
			p.buy_item(item.id)
	var empty := p.apply_loot(80, "chest_entry_tree")
	t.expect(empty.item_pool_empty and empty.dropped_item.is_empty() and not p.apply_loot(80, "").item_pool_empty,
		"An exhausted price band is reported only for eligible loot sources")

static func _test_stats(t: RefCounted) -> void:
	var p := EBProgression.new()
	t.expect(not p.allocate_stat("attack"), "Cannot allocate with no points")
	p.skill_points = 3
	p.current_hp -= 100
	t.expect(not p.allocate_stat("invalid") and p.skill_points == 3, "Unknown stats consume no skill points")
	t.expect(p.allocate_stat("health") and p.current_hp == p.get_max_hp() - 100, "Health allocation preserves missing HP")
	p.gold = p.restat_cost()
	t.expect(p.redistribute_stats() and p.skill_points == 3 and p.gold == 0, "Restat refunds only spent points")
	var stats := p.get_effective_stats()
	var original: int = stats.spells[0].level
	stats.spells[0].level += 1
	var observed: int = p.get_effective_stats().spells[0].level
	stats.spells[0].level = original
	t.expect(observed == original, "Modifying a returned spell cannot alter the shared catalog")

static func _test_allocations(t: RefCounted) -> void:
	var p := EBProgression.new()
	p.gold = 100000
	for id in ["wpn_ember", "shd_osseous", "hlm_arcane_hood", "arm_iron", "rng_elements"]:
		t.expect(p.buy_item(id) and p.equip_item(id), "Prepare allocation preview: " + id)
	p.skill_points = 8
	p.current_hp = p.get_max_hp() - 171
	var snapshot := p.to_dict()
	var before := p.get_effective_stats()
	for invalid in [
		{}, {"health": 0, "magic": 0}, {"attack": 1, "magic": -1}, {"health": 2, "hp": 0},
		{"shield": true}, {"health": 1.5}, {"attack": "1"}, {"magic": null}, {0: 1},
		{"magic": 5, "attack": 4}, {"health": 1, "shield": 0x7fffffffffffffff},
	]:
		t.expect(p.preview_allocations(invalid) == before and not p.allocate_stats(invalid) and p.to_dict() == snapshot,
			"Reject the whole invalid draft without mutating HP or points: " + str(invalid))
	var split := {"health": 2, "attack": 2, "shield": 1, "magic": 2}
	var preview := p.preview_allocations(split)
	t.expect(preview.max_hp == before.max_hp + 120 and preview.hp == before.hp + 120
		and preview.attack == before.attack + 2 and preview.shield == before.shield + 1 and preview.magic == before.magic + 2,
		"All four preview values include gear, preserve missing HP and use combat stat units")
	preview.spells[0].level = 0
	preview.bonuses.clear()
	t.expect(p.get_effective_stats() == before and p.to_dict() == snapshot, "A draft and its returned collections are read-only with respect to the character")
	preview = p.preview_allocations(split)
	t.expect(p.allocate_stats(split) and p.get_effective_stats() == preview and p.skill_points == 1 and p.refundable_points() == 7,
		"One atomic split exactly matches the entire preview")
	var committed := p.to_dict()
	t.expect(not p.allocate_stats(split) and p.to_dict() == committed, "An obsolete split cannot spend the last point")
	t.expect(p.allocate_stat("shield") and p.skill_points == 0 and not p.allocate_stats({"magic": 1}),
		"The single-point API uses the same balance")
	committed = p.to_dict()
	t.expect(not p.redistribute_stats() and p.to_dict() == committed, "An unaffordable refund does not change gold, points or the price")
	p.gold = p.restat_cost()
	t.expect(p.redistribute_stats() and p.skill_points == 8 and p.refundable_points() == 0 and p.get_effective_stats().max_hp == before.max_hp,
		"Refund only actual points, not starting stats or equipped bonuses")

static func _test_point_ledger(t: RefCounted) -> void:
	var p := EBProgression.new()
	var price := p.instant_master_cost("arm_leather")
	p.gold = price - 1
	var snapshot := p.to_dict()
	t.expect(not p.instant_master_item("arm_leather") and snapshot == p.to_dict(), "An unaffordable mastery cannot credit points or XP")
	p.gold = price
	t.expect(p.instant_master_item("arm_leather") and p.gold == 0 and p.level == 3 and p.char_xp == 1350 and p.skill_points == 5,
		"Paid mastery can cross two levels: one mastery point plus four level points")
	t.expect(p.allocate_stats({"health": 1, "magic": 1}) and p.skill_points == 3, "Paid mastery and level points can be spent together")
	var receipt := p.apply_battle_rewards({"base_xp": 20000, "bonus_xp_total": 0, "base_gold": 0})
	t.expect(receipt.xp_by_item.arm_leather == 0 and receipt.mastery_points_gained == 4 and receipt.level_points_gained == 2
		and p.skill_points == 9 and p.refundable_points() == 2, "A battle only credits the four remaining items and one more level")
	p.gold = p.restat_cost()
	t.expect(p.redistribute_stats() and p.skill_points == 11 and p.is_mastered("arm_leather") and p.current_hp == p.get_max_hp(),
		"Refund joins unspent points, clamps HP and keeps the mastery ledger")
	t.expect(p.allocate_stats({"attack": 2}) and not p.instant_master_item("arm_leather"), "Spending and refunding never reopen mastery")
	p.start_new_game_plus()
	t.expect(p.skill_points == 9 and p.refundable_points() == 2 and not p.is_mastered("arm_leather"),
		"Only a new cycle resets mastery; both available and invested points carry over")
	p.reset_new_character()
	t.expect(p.skill_points == 0 and p.refundable_points() == 0, "A new character has no inherited points")

static func _test_preview(t: RefCounted) -> void:
	var p := EBProgression.new()
	p.gold = 100000
	for id in ["wpn_ember", "shd_osseous", "hlm_arcane_hood", "arm_iron", "rng_elements"]:
		t.expect(p.buy_item(id) and p.equip_item(id), "Equip preview baseline: " + id)
	p.current_hp = p.get_max_hp()
	var snapshot := p.to_dict()
	var stats := p.get_effective_stats()
	t.expect(stats.element == EBTypes.Element.FIRE and stats.element_power == 18 and stats.spells.size() == 3, "Weapon element and ring spells are active")
	t.expect(stats.resistances == [EBTypes.Element.FIRE, EBTypes.Element.ICE] and stats.bonuses[EBTypes.BonusType.XP_GAIN] == 2, "Shield resistances and stacked traits are active")
	t.expect(p.preview_stats("invalid") == stats, "Unknown preview returns all current stats")
	var lighter := p.preview_stats("arm_leather")
	t.expect(lighter.hp == lighter.max_hp and lighter.hp < p.current_hp, "A lower HP cap applies to the preview only")
	for id in EBItemCatalog.all_items():
		var actual := EBProgression.new()
		actual.from_dict(snapshot)
		if not actual.owned_items.has(id):
			actual.owned_items.append(id)
		t.expect(actual.equip_item(id) and p.preview_stats(id) == actual.get_effective_stats(), "Preview equals actual equip for " + id)
	var locked := p.preview_stats("rng_dark_halo")
	locked.spells[0].level = 0
	locked.resistances.clear()
	locked.bonuses.clear()
	t.expect(p.preview_stats("rng_dark_halo").spells[0].level == 5 and p.get_effective_stats() == stats, "Preview collections are independent of the catalog and equipped stats")
	t.expect(p.to_dict() == snapshot, "All previews leave HP, equipment, inventory and progression unchanged")

static func _test_restore(t: RefCounted) -> void:
	var p := EBProgression.new()
	p.gold = 50000
	p.buy_item("arm_iron")
	p.equip_item("arm_iron")
	var armor_save := p.to_dict()
	armor_save.erase("current_hp")
	armor_save.castle_state = {"current_room": "elevator_room", "opened_chests": ["box"], "picked_loot": null}
	armor_save.preferences = {"effects": 75.0, "music": -10, "large_dodge": true, "slot_idx": 2}
	var other := EBProgression.new()
	other.from_dict(armor_save)
	t.expect(other.preferences == {"effects": 75, "music": 0, "large_dodge": true},
		"Per-character controls and volume restore safely without overwriting the active slot")
	t.expect(other.current_hp == p.get_max_hp(), "Missing HP uses the restored armor, not the previous slot")
	t.expect(other.castle_state.get("picked_loot") is Array and other.castle_state.get("defeated_rooms") is Array and other.castle_state.opened_chests == ["box"], "Partial checkpoints retain data and gain missing interaction lists")
	armor_save.equipped["2"] = "arm_iron"
	armor_save.equipped.erase("0")
	armor_save.owned_items.append("arm_iron")
	armor_save.owned_items.append("unknown")
	other.from_dict(armor_save)
	t.expect(other.equipped == p.equipped and other.owned_items == p.owned_items, "Missing or mismatched slots cannot duplicate gear or grant its stats twice")
	var basic := EBProgression.new().to_dict()
	basic.current_hp = p.get_max_hp()
	other.from_dict(basic)
	t.expect(other.current_hp == other.get_max_hp(), "Restored HP cannot exceed the new loadout's cap")
	other.from_dict({"skill_points": -2, "stat_attack": -10, "gold": 5000,
		"item_xp": {"hlm_steel": 180.0, "arm_leather": -12}, "mastered_items": {"shd_wooden": true}})
	t.expect(other.skill_points == 0 and other.refundable_points() == 0 and other.item_xp.arm_leather == 0,
		"Negative saved balances, stats and mastery XP cannot carry into the next slot")
	t.expect(other.is_mastered("hlm_steel") and other.item_xp.shd_wooden == other.required_mastery_xp("shd_wooden")
		and not other.instant_master_item("hlm_steel") and other.gold == 5000, "Restore a full bar or a lone mastery flag without charging again")
	var receipt := other.apply_battle_rewards({"base_xp": 5, "bonus_xp_total": 0, "base_gold": 0})
	t.expect(receipt.mastery_points_gained == 0 and other.skill_points == 0, "Loading an old full bar does not mint another point")
	other.from_dict({})
	t.expect(other.to_dict() == EBProgression.new().to_dict(), "An empty save restores a playable new character")

static func _test_save_slots(t: RefCounted, prog: EBProgression) -> void:
	var tmp := DirAccess.create_temp("endlessblade_test_saves")
	t.expect(tmp != null, "Create an isolated temporary save directory")
	if tmp == null:
		return
	var sm := EBSaveManager.new(tmp.get_current_dir())
	prog.deathless_killed["kuero"] = true
	prog.castle_state["current_room"] = "elevator_room"
	t.expect(sm.save_slot(1, prog) and sm.has_slot(1), "Atomic save slot 1")
	var first := EBProgression.new()
	first.slot_name = "First"
	first.gold = 500000
	first.apply_battle_rewards({"base_xp": 1000, "bonus_xp_total": 0, "base_gold": 400, "drop_item": "rng_dragoor_scale"})
	first.sell_item("rng_dragoor_scale")
	t.expect(first.allocate_stats({"shield": 1}) and first.buy_item("wpn_iron_claw")
		and first.instant_master_item("wpn_iron_claw") and first.sell_item("wpn_iron_claw"),
		"Save spent and unspent points alongside the ledger of a sold item")
	first.current_hp = 321
	first.castle_state.picked_loot.append("bag")
	t.expect(sm.save_slot(0, first) and sm.save_slot(2, prog), "Save two other characters independently")
	var loaded := sm.load_slot(1)
	t.expect(loaded.to_dict() == prog.to_dict(), "Slot 1 round-trips all character and checkpoint fields")
	loaded = sm.load_slot(0)
	t.expect(loaded.to_dict() == first.to_dict() and loaded.item_xp["hlm_steel"] is int, "Switching slots restores mastery, HP, gold and loot with integer XP")
	t.expect(loaded.buy_item("wpn_iron_claw") and not loaded.instant_master_item("wpn_iron_claw")
		and loaded.skill_points == 3 and loaded.refundable_points() == 1, "No repeat reward on sale, save, slot change and repurchase")
	t.expect(loaded.allocate_stats({"magic": 2, "health": 1}) and loaded.skill_points == 0 and loaded.current_hp == 381,
		"Spend the restored balance only on its original character")
	t.expect(loaded.buy_item("rng_dragoor_scale"), "Sold drop remains available to buy after switching slots")
	t.expect(sm.save_slot(0, loaded) and sm.load_slot(0).to_dict() == loaded.to_dict() and sm.load_slot(1).to_dict() == prog.to_dict(), "Replacing a save does not alter adjacent slots")
	t.expect(not sm.has_slot(-1) and not sm.has_slot(EBSaveManager.MAX_SLOTS) and sm.load_slot(-1).slot_name != "First", "Invalid slot indices never alias existing files")
	t.expect(not sm.save_slot(-1, prog) and sm.load_slot(0).slot_name == "First", "Invalid save cannot overwrite slot 0")
	t.expect(not sm.delete_slot(EBSaveManager.MAX_SLOTS) and sm.has_slot(2), "Invalid deletion cannot remove the last slot")
	t.expect(sm.delete_slot(1) and not sm.has_slot(1) and sm.has_slot(0) and sm.has_slot(2), "Delete only the requested slot")
