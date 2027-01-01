extends SceneTree

## godot --headless --script res://tests/test_catalog_paths.gd
## In-memory transactions, not a playthrough. Test the prices and mastery
## ledgers independently of travel, the four gates and the release scene.
const S := EBTypes.EquipSlot
const B := EBTypes.BonusType
const P := EBTypes.SpellId
const SLOTS := { # Store / accessible after first king / later gated
	S.WEAPON: [47, 49, 5], S.SHIELD: [25, 26, 3], S.HELM: [27, 28, 3],
	S.ARMOR: [6, 7, 2], S.RING: [19, 20, 3],
}
const SPELLS := { # Early ranks / ranks exclusive to later rings
	P.FIRE: [[1, 3, 4], []], P.ICE: [[1, 2, 3], []], P.SHOCK: [[1, 2, 3], [6]],
	P.POISON: [[1, 2, 4], []], P.HEAL: [[1, 2, 3, 4], [5]], P.SHIELD: [[1, 2, 4], [5]],
	P.LIGHT: [[2, 3, 4, 5], []], P.DARK: [[1, 2, 4], [6]],
}
var checks := 0
var failed := 0

func _initialize() -> void:
	_test_catalog()
	_test_restarts()
	_test_cycles()
	_test_restore()
	print("装备与成长：%d 项检查，%d 失败" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _reload(p: EBProgression) -> EBProgression:
	var restored := EBProgression.new()
	restored.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	return restored

func _battle(p: EBProgression, xp: int, bonus := 0, drop := "") -> Dictionary:
	return p.apply_battle_rewards({"base_xp": xp, "bonus_xp_total": bonus, "base_gold": 0, "drop_item": drop})

func _test_catalog() -> void:
	var start := EBProgression.new()
	# Cap all starters through settlement so subsequent XP can only go to the tested item.
	var first := _battle(start, 20_000)
	_check(first.char_xp_gained == 5400 and first.newly_mastered.size() == 5, "初装五件实际精通")
	start.gold = 3_000_000 # Enough for any one item, including locked gear.
	var lost := _reload(start)
	lost.advance_bloodline(false)
	var king := _reload(lost)
	king.advance_bloodline(true)
	king = _reload(king)
	_check(king.god_king_kills == 1 and not king.has_endless_blade(), "胜王只解锁，不直接发剑")
	var drops := _reload(start)
	for boss in ["kuero", "gortoel", "ealoseum"]:
		var id: String = EBEnemyCatalog.build_enemy(boss).drop_item
		_check(not drops.is_item_purchasable(id) and _battle(drops, 0, 0, id).dropped_item == id
			and drops.is_item_purchasable(id) and drops.sell_item(id), boss + "：固定掉落后才可回购")
	var ng := _reload(start)
	ng.start_new_game_plus()
	var dark := _reload(start)
	dark.enter_negative_bloodline()
	for i in 9:
		dark.advance_bloodline(true)
	dark.restart_bloodline_1()
	var gates := {"god_king": king, "boss_drop": _reload(drops), "ng_plus": _reload(ng), "dark_neg10": _reload(dark)}
	var initial := start.to_dict()
	var groups := {}
	var reachable := {}
	var preview := {}
	var total_cost := 0
	var total_xp := 0
	var regular := 0
	var available := 0
	for slot in S.values():
		var counts := [0, 0, 0]
		for item in EBItemCatalog.items_by_slot(slot):
			var id: String = item.id
			groups[item.unlock] = int(groups.get(item.unlock, 0)) + 1
			var open: bool = item.unlock in ["starter", "store"]
			_check(start.is_item_purchasable(id) == open and lost.is_item_purchasable(id) == open,
				id + "：初始门槛与败王后相同")
			for key in gates:
				_check(gates[key].is_item_purchasable(id) == (open or item.unlock == key), id + "：解锁条件 " + key)
			var projected := start.preview_stats(id)
			if not open:
				_check(not start.buy_item(id) and not start.equip_item(id) and not start.instant_master_item(id),
					id + "：有钱也不能绕过门槛")
			_check(start.to_dict() == initial, id + "：试装和失败交易不写入角色")
			var p := _reload(gates.get(item.unlock, start))
			if item.unlock == "starter":
				_check(p.equipped[slot] == id and p.is_mastered(id) and p.sell_value(id) == 0, id + "：初装不可出售")
			else:
				p.gold = item.cost - 1
				_check(not p.buy_item(id) and p.gold == item.cost - 1, id + "：差一金币不能买")
				p.gold += 1
				_check(p.buy_item(id) and p.gold == 0 and p.owned_items.count(id) == 1, id + "：按标价购买")
			_check(p.equip_item(id) and p.equipped[slot] == id and p.get_effective_stats() == projected,
				id + "：实装与试装一致")
			var live := king.is_item_purchasable(id)
			counts[1 if live else 2] += 1
			if slot == S.RING:
				var pairs := reachable if live else preview
				var spells: Array = p.get_effective_stats().spells if live else projected.spells
				for spell in spells:
					pairs[Vector2i(spell.id, spell.level)] = true
			if item.unlock == "store":
				counts[0] += 1
				total_cost += item.cost
				total_xp += _test_mastery(p, item)
			elif not live:
				# The three relics, five dark and eight NG+ wares were
				# previously preview-only. Exercise the entire buyback
				# path including the doubled XP cap in a new journey.
				p = _reload(p)
				var battle := EBCombatEngine.new(1)
				battle.start_battle(p.get_effective_stats(), EBEnemyCatalog.build_enemy("iron_guard", 1, 0, p.level))
				_check(battle.player_attack == projected.attack and battle.player_max_hp == projected.max_hp
					and battle.player_shield_hp == projected.shield and battle.player_spells == projected.spells
					and p.equipped[slot] == id, id + "：新渠道装备随重载进入下一战")
				p.gold = p.instant_master_cost(id)
				_check(p.instant_master_item(id) and p.is_mastered(id) and p.gold == 0, id + "：按当前周目需求精通")
				var grants := p.skill_points
				var old := str(EBItemCatalog.starter_loadout()[slot])
				_check(p.equip_item(old) and p.sell_item(id) and p.is_item_purchasable(id), id + "：售出不丢购买权")
				p = _reload(p)
				p.gold = item.cost
				_check(p.buy_item(id) and p.equip_item(id) and p.is_mastered(id) and not p.instant_master_item(id)
					and p.skill_points == grants, id + "：售后再购保留精通且不重复授点")
		_check(counts == SLOTS[slot], "装备槽分布 " + str(S.find_key(slot)))
		regular += counts[0]
		available += counts[1]
		print("%s：常规 %d，胜王后可达 %d，另有条件 %d" % [S.find_key(slot), counts[0], counts[1], counts[2]])
	var size := EBItemCatalog.all_items().size()
	_check(size == 146 and groups == {"starter": 5, "store": 124, "god_king": 1,
		"boss_drop": 3, "ng_plus": 8, "dark_neg10": 5}, "目录与六种来源不重不漏")
	_check(regular == 124 and available == 130 and total_cost == 15_529_470 and total_xp == 1_311_000,
		"常规商品原价合计和精通实收经验")
	print("目录 %d 件：初装 %d，常规 %d，胜王 %d，掉落 %d，NG+ %d，负轮回 %d" % [
		size, groups.starter, regular, groups.god_king, groups.boss_drop, groups.ng_plus, groups.dark_neg10])
	print("首胜后可达 %d，后续解锁 %d；常规逐件购买、实装、精通、出售、回购、重载 %d 件，标价合计 %d G，吸收 %d XP" % [
		available, size - available, regular, total_cost, total_xp])
	_test_spells(reachable, preview)

func _test_mastery(p: EBProgression, item: Dictionary) -> int:
	var id: String = item.id
	var cap: int = item.mastery_xp
	var wallet: int = item.cost + cap * 4
	p.gold = wallet
	var sale := roundi(float(item.cost) * 35.0 / 100.0)
	_check(not p.buy_item(id) and not p.sell_item(id) and p.gold == wallet and p.sell_value(id) == sale,
		id + "：不能重复买、不能卖在身装备")
	var points := p.skill_points
	var level := p.level
	var share := 24 + 4 * int(item.bonuses.get(B.XP, 0)) + 2 * int(item.bonuses.get(B.XP_GAIN, 0))
	var partial := _battle(p, 100, 20)
	p = _reload(p)
	_check(partial.xp_by_item.size() == 5 and partial.xp_by_item[id] == share and partial.char_xp_gained == share
		and p.item_xp[id] == share and not p.is_mastered(id) and p.instant_master_cost(id) == (cap - share) * 4,
		id + "：加成后五等分，读回未满进度")
	var full := _battle(p, cap * 5)
	_check(full.newly_mastered == [id] and full.xp_by_item[id] == cap - share and full.char_xp_gained == cap - share
		and full.mastery_points_gained == 1 and p.is_mastered(id) and p.item_xp[id] == cap
		and p.skill_points == points + 1 + (p.level - level) * 2, id + "：只吸收剩余经验，首次精通给一点")
	points = p.skill_points
	_check(p.equip_item(EBItemCatalog.starter_loadout()[item.slot]) and p.sell_value(id) == sale * 2
		and p.sell_item(id) and not p.sell_item(id) and p.gold == wallet + sale * 2, id + "：换下后双倍回收一次")
	p = _reload(p)
	_check(not p.owned_items.has(id) and p.is_mastered(id) and p.buy_item(id) and p.equip_item(id)
		and p.gold == wallet + sale * 2 - item.cost, id + "：已售精通未丢，原价回购")
	p = _reload(p)
	var before := p.to_dict()
	var again := _battle(p, cap * 5)
	_check(p.equipped[item.slot] == id and p.is_mastered(id) and p.skill_points == points
		and again.char_xp_gained == 0 and again.mastery_points_gained == 0
		and again.newly_mastered.is_empty() and not p.instant_master_item(id) and p.to_dict() == before,
		id + "：重载后战斗和付费都不能重领")
	return partial.char_xp_gained + full.char_xp_gained

func _test_spells(reachable: Dictionary, preview: Dictionary) -> void:
	for pair in reachable:
		preview.erase(pair) # A locked ring can share a spell with a store ring.
	var actual := [0, 0, 0, 0, 0, 0]
	var locked := [0, 0, 0, 0, 0, 0]
	for spell in SPELLS:
		var ranks := [[], []]
		for rank in range(1, 7):
			var pair := Vector2i(spell, rank)
			if reachable.has(pair):
				ranks[0].append(rank)
				actual[rank - 1] += 1
			elif preview.has(pair):
				ranks[1].append(rank)
				locked[rank - 1] += 1
		var label := EBTypes.spell_name_zh(spell)
		_check(ranks == SPELLS[spell], label + "法术等级分布")
		print("%s：早期 %s，后续解锁 %s" % [label, ranks[0], ranks[1]])
	_check(reachable.size() == 26 and preview.size() == 4 and actual == [7, 7, 5, 6, 1, 0]
		and locked == [0, 0, 0, 0, 2, 2], "同系同级去重，不能将无戒指的公式算作可达")
	print("8 系 × 6 级：早期 %d %s，后续解锁 %d %s，无载体 %d" % [
		reachable.size(), actual, preview.size(), locked, 48 - reachable.size() - preview.size()])

func _take_pickups(p: EBProgression) -> void:
	p.apply_loot(85, "")
	p.potions += 1
	p.castle_state.picked_loot.append_array(["gold_entry_1", "pot_entry_1"])
	p.apply_loot(220, "chest_entry_tree")
	p.castle_state.opened_chests.append("chest_entry_tree")

func _kept_pickups(p: EBProgression) -> bool:
	return p.castle_state.picked_loot == ["gold_entry_1", "pot_entry_1"] and p.castle_state.opened_chests == ["chest_entry_tree"]

func _test_restarts() -> void:
	var p := EBProgression.new()
	for win in [false, true]: # Restart from BL1, then manually return from BL2.
		_take_pickups(p)
		var budget := p.gold
		var potions := p.potions
		p.castle_state.defeated_rooms = ["enc_entry_guard", "gate_entry"]
		p.castle_state.current_room = "elevator_room"
		p.castle_state.altar_unlocked = true
		p.current_hp = 1
		for i in 3:
			p.restart_bloodline_1()
			p = _reload(p)
			_check(p.bloodline == 1 and p.current_hp == p.get_max_hp() and p.castle_state.current_room == "entry_gate"
				and p.castle_state.defeated_rooms.is_empty() and not p.castle_state.altar_unlocked,
				"重开恢复入口、生命、敌人和门禁")
			_check(_kept_pickups(p) and p.gold == budget and p.potions == potions, "手动重开不刷新钱袋、药品、宝箱")
		p.advance_bloodline(win)
		_check(p.bloodline == 2 and p.castle_state.picked_loot.is_empty() and p.castle_state.opened_chests.is_empty(),
			"胜王或败王正常换轮才重置拾取")

func _test_cycles() -> void:
	var p := EBProgression.new()
	p.gold = 3_000_000
	_check(p.buy_item("wpn_iron_claw") and p.equip_item("wpn_iron_claw"), "准备可用的普通装备")
	_battle(p, 5000)
	_check(p.allocate_stat("health"), "准备已分配点数")
	var journal := {"total": 7, "runs": [3, {"won": true}]}
	p.journal = journal.duplicate(true)
	var snapshot := p.to_dict()
	snapshot.journal.runs[1].won = false
	_check(p.journal == journal, "导出战绩为深拷贝")
	snapshot = p.to_dict()
	p.from_dict(snapshot)
	snapshot.journal.runs[0] = 0
	p = _reload(p)
	_check(p.journal == journal and p.journal.runs[0] is int and p.journal.runs[1].won is bool,
		"读入战绩为深拷贝，JSON 还原整型和布尔值")
	p.enter_negative_bloodline()
	var forged := p.to_dict()
	forged.equipped = snapshot.equipped
	p.from_dict(forged)
	_check(p.bloodline == -1 and p.equipped == EBItemCatalog.dark_gear_loadout() and p.owned_items == snapshot.owned_items
		and not p.equip_item("wpn_iron_claw") and p.mastery_alternative().is_empty(), "负档忽略伪造的合法同槽装束，借装不进库存")
	for i in 8:
		p.advance_bloodline(true)
	_check(p.bloodline == -9 and not p.buy_item("wpn_dark_xsc2"), "负九轮仍不能买黑暗装备")
	p.advance_bloodline(true)
	_check(p.bloodline == -10 and p.dark_gear_unlocked, "负十轮永久开放黑暗装备")
	_take_pickups(p)
	for win in [false, true]:
		p.advance_bloodline(win)
		p = _reload(p)
		_check(p.bloodline == -10 and _kept_pickups(p) and p.equipped == EBItemCatalog.dark_gear_loadout(),
			"负十轮封底，继续战斗不进入负十一轮")
	p.restart_bloodline_1()
	var returned := EBItemCatalog.starter_loadout()
	returned[S.WEAPON] = "wpn_iron_claw"
	_check(p.equipped == returned and p.owned_items == snapshot.owned_items
		and p.item_xp == snapshot.item_xp and _kept_pickups(p) and p.journal == journal,
		"转回普通轮只卸下借装，角色进度和拾取账保留")
	_check(p.buy_item("wpn_dark_xsc2"), "普通轮可以买已解锁的黑暗装备")
	p.enter_negative_bloodline()
	p = _reload(p)
	p.restart_bloodline_1()
	_check(p.equipped == returned and p.owned_items.has("wpn_dark_xsc2") and p.equip_item("wpn_dark_xsc2"),
		"返回普通轮恢复原来配装，保留已买下但未装备的黑暗装备")
	for mult in [2, 4]:
		_take_pickups(p)
		p.start_new_game_plus()
		p = _reload(p)
		_check(p.bloodline == 1 and p.required_mastery_xp("wpn_oathborn") == 500 * mult
			and p.is_item_purchasable("wpn_obsidian") and p.dark_gear_unlocked and p.god_king_kills == 0,
			"NG+ 精通经验翻倍，保留永久门槛并清本周目击杀数")
		_check(p.gold == 0 and p.potions == 2 and p.equipped == EBItemCatalog.starter_loadout()
			and p.owned_items.size() == 5 and p.mastered_items.is_empty() and p.item_xp.is_empty()
			and p.castle_state == EBProgression.new().castle_state, "NG+ 重置背包、精通和城堡")
		_check(p.journal == journal and p.level == snapshot.level and p.char_xp == snapshot.char_xp
			and p.skill_points == snapshot.skill_points and p.stat_health == snapshot.stat_health, "NG+ 保留战绩、经验与已用未用点数")
	_take_pickups(p)
	p.reset_new_character()
	_check(p.to_dict() == EBProgression.new().to_dict(), "重置角色清空战绩、拾取、门槛和成长")

func _test_restore() -> void:
	var p := EBProgression.new()
	p.from_dict({"bloodline": -17.0, "ng_plus_level": 2.0, "equipped": EBItemCatalog.starter_loadout()})
	_check(p.bloodline == -10 and p.dark_gear_unlocked and p.ng_plus_gear_unlocked
		and p.equipped == EBItemCatalog.dark_gear_loadout(), "旧档负轮封底并补齐已达成的解锁")
	p.from_dict({"level": 4.0, "char_xp": 1050.0, "god_king_kills": 1.0, "equipped": {S.ARMOR: "arm_iron"},
		"mastered_items": {"shd_wooden": true}, "item_xp": {"hlm_steel": 180.0, "wpn_oathborn": 15.0},
		"castle_state": {"current_room": "elevator_room", "opened_chests": ["old_box"]}})
	_check(p.owned_items.has("arm_iron") and p.current_hp == p.get_max_hp() and p.is_item_purchasable("wpn_endless_blade")
		and p.castle_state.opened_chests == ["old_box"] and p.castle_state.current_room == "elevator_room"
		and p.castle_state.picked_loot.is_empty() and p.item_xp.wpn_oathborn == 15, "旧档整型槽键、护甲生命与部分进度")
	_check(p.is_mastered("hlm_steel") and p.item_xp.shd_wooden == 600 and _battle(p, 5).mastery_points_gained == 0,
		"旧满条或孤立标记不可再次领奖")
	p.start_new_game_plus()
	_check(p.god_king_kills == 0 and p.is_item_purchasable("wpn_endless_blade"), "旧档仅记击杀数，NG+ 仍保留解锁")
	p.from_dict({"ng_plus_level": 34, "restat_count": 5})
	_check(p.required_mastery_xp("wpn_oathborn") == (500 << 34) and p.restat_cost() == 4_000_000,
		"可精确表示的翻倍需求不提前封顶")
	p.from_dict({"slot_name": {}, "journal": [], "level": [], "char_xp": "900", "skill_points": true,
		"stat_health": {}, "stat_attack": false, "stat_shield": "10", "stat_magic": null, "current_hp": NAN,
		"gold": INF, "potions": [], "bloodline": {}, "ng_plus_level": null, "god_king_kills": "1", "restat_count": [],
		"ng_plus_gear_unlocked": "true", "dark_gear_unlocked": 1, "prologue_completed": {},
		"deathless_killed": {"kuero": "false"}, "unlocked_store_items": {"rng_dragoor_scale": "yes", "unknown": true},
		"preferences": {"music": false, "muted": "no"}, "owned_items": [null, "unknown"],
		"equipped": {"0": [], "1": "arm_iron", "2": "unknown"}, "mastered_items": {"hlm_steel": 1},
		"item_xp": {"hlm_steel": {}}, "castle_state": {"current_room": [], "defeated_rooms": [1, false],
			"opened_chests": null, "picked_loot": {}, "altar_unlocked": "no"}})
	_check(p.to_dict() == EBProgression.new().to_dict(), "坏类型使用新角色默认值，不引入幽灵装备、门槛或战绩")
	p.from_dict({"bloodline": 0, "level": -1, "char_xp": -50, "skill_points": -1, "stat_magic": -1, "current_hp": -1,
		"gold": -99, "potions": -3, "ng_plus_level": -1, "god_king_kills": -1, "restat_count": -10})
	_check(p.bloodline == 1 and p.level == 1 and p.char_xp == 0 and p.current_hp == 1 and p.refundable_points() == 0
		and p.skill_points == 0 and p.gold == 0 and p.potions == 0 and p.ng_plus_level == 0
		and p.god_king_kills == 0 and p.restat_cost() == 100_000, "零轮回与负余额归位")
	var huge := 0x7fffffffffffffff
	p.from_dict({"level": huge, "char_xp": 1.0e300, "skill_points": huge, "stat_health": huge, "current_hp": huge,
		"gold": 1.0e300, "potions": huge, "restat_count": huge, "ng_plus_level": huge, "bloodline": huge})
	_check(p.current_hp == p.get_max_hp() and p.current_hp > 0 and p.char_xp < p.xp_for_next_level()
		and p.restat_cost() > 0 and p.required_mastery_xp("arm_dark_omega") > 0
		and p.instant_master_cost("arm_dark_omega") == 4 * p.required_mastery_xp("arm_dark_omega"),
		"极端数值不能让生命、经验阈值或指数价格溢出")
	_check(_battle(p, 5).char_xp_gained == 5 and p.level > 0 and p.gold > 0, "坏档修复后仍能结算")
	p.from_dict({})
	_check(p.to_dict() == EBProgression.new().to_dict(), "切到空档无前一槽残留")
