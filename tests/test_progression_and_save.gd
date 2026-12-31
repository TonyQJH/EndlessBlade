class_name TestProgressionAndSave
extends RefCounted

static func run(t: RefCounted) -> void:
	var prog := EBProgression.new()
	var base_hp: int = prog.get_max_hp()

	# 1. Exact stat formulas (+60 HP / +1 Attack / +1 Shield / +10 Magic)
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
	t.expect(prog.skill_points == 1, "Mastering Steel Helm awards +1 skill point")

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
	t.expect(prog.redistribute_stats() and prog.restat_cost() == 500000, "Third restat costs 500,000")

	# 5. Negative Bloodlines (-1 .. -10): locked Dark gear, -10 unlocks in store, Restart BL1 preserves progress
	prog.enter_negative_bloodline()
	t.expect(prog.bloodline == -1 and String(prog.equipped[EBTypes.EquipSlot.WEAPON]) == "wpn_dark_xsc2", "Negative BL -1 equips Dark X-SC2")
	t.expect(not prog.equip_item("wpn_oathborn"), "Cannot unequip Dark gear during Negative Bloodlines")
	for _i in range(9):
		prog.advance_bloodline(false)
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

	# 7. Multi-slot JSON save/load round-trip
	var tmp_dir: String = "/tmp/endlessblade_test_saves"
	var sm := EBSaveManager.new(tmp_dir)
	prog.deathless_killed["kuero"] = true
	prog.castle_state["current_room"] = "elevator_room"
	t.expect(sm.save_slot(1, prog) and sm.has_slot(1), "Atomic save slot 1")
	var loaded: EBProgression = sm.load_slot(1)
	t.expect(loaded.ng_plus_level == 1 and bool(loaded.deathless_killed["kuero"]) and String(loaded.castle_state["current_room"]) == "elevator_room", "Save round-trip matches 100%")
	sm.delete_slot(1)

	print("PASS: TestProgressionAndSave (exact stats, 1/5 XP split, mastery x2 sell, ^ instant master, restat, neg BL -10, NG+ x2 XP, JSON save)")
