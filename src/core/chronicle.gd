extends RefCounted

## One character's journal is a flat map of stable counter names to integers.
## Only totals and personal bests unlock goals, never the current streak or kit.
## Thus there is no second list of unlocks to reconcile after a sale or reset.
const TOTALS := [
	"damage_taken", "damage_dealt", "physical_dealt", "elemental_dealt",
	"elemental_taken", "elemental_blocked", "life_stolen", "parries", "clean_parries",
	"dodges", "blocks", "stabs", "clashes_won", "combos", "huge_hits", "mega_hits",
	"ultra_hits", "supers_used", "spells_cast", "scratch_hits",
]
const MAX_COUNT := 9007199254740991 # Largest safe integer across a JSON round trip.

# [counter, target, title, condition, optional clue shown instead until earned]
enum Goal { KEY, TARGET, TITLE, CONDITION, CLUE }
const GOALS := {
	"征途": [
		["wins", 1, "破晓一战", "赢得首场探索决斗"],
		["wins", 10, "十道剑痕", "累计赢得 10 场决斗"],
		["wins", 50, "长路有锋", "累计赢得 50 场决斗"],
		["best_streak", 5, "乘胜而行", "连续赢得 5 场决斗"],
		["flawless", 1, "纤尘未染", "不受伤害赢得一场决斗"],
		["flawless", 5, "风过无痕", "累计无伤获胜 5 场"],
		["damage_dealt", 10000, "万钧落刃", "累计造成 10000 点伤害"],
		["chests", 5, "寻锁人", "同一轮回开启 5 个宝箱"],
		["pickups", 5, "沿途补给", "同一轮回拾取 5 份金币袋或药水，不含宝箱"],
		["gold", 10000, "行囊渐沉", "同时持有 10000 金币"],
	],
	"守势": [
		["parries", 20, "借力卸锋", "累计招架 20 次"],
		["clean_parries", 5, "分毫之间", "累计精准招架 5 次"],
		["best_clean", 3, "听刃辨向", "单场精准招架 3 次"],
		["dodges", 30, "侧身如风", "累计成功闪避 30 次"],
		["best_dodges", 6, "折步穿林", "单场成功闪避 6 次"],
		["blocks", 30, "盾面留痕", "累计成功格挡 30 次"],
		["best_blocks", 6, "寸步不让", "单场成功格挡 6 次"],
		["clashes_won", 1, "火星迸裂", "首次赢得拼刀"],
		["clashes_won", 8, "压过刀锋", "累计赢得 8 次拼刀"],
		["guard_styles", 3, "见招拆招", "单场成功使用招架、闪避、格挡三种防御并获胜"],
	],
	"攻势": [
		["physical_dealt", 5000, "千锤试刃", "累计造成 5000 点物理伤害"],
		["scratch_hits", 25, "抢隙", "趁对手蓄力或收招，累计造成 25 次擦伤"],
		["stabs", 5, "锋指破绽", "点击蓝圈，累计命中 5 次突刺"],
		["best_stabs", 2, "再进一寸", "单场命中 2 次突刺"],
		["huge_hits", 1, "回锋三叠", "破防时打出三连击，如右、左、右"],
		["mega_hits", 1, "双进双退", "破防时打出四连击，如右、右、左、左"],
		["ultra_hits", 1, "纵横收势", "破防时打出五连击，如右、左、上、下、右"],
		["combos", 30, "连绵剑雨", "累计打出 30 次连击"],
		["best_combos", 3, "攻势不绝", "单场打出 3 次连击"],
		["supers_used", 5, "蓄势雷鸣", "累计发动 5 次必杀"],
	],
	"术法": [
		["spells_cast", 1, "指尖成印", "首次成功施放魔法"],
		["spells_cast", 20, "熟记于心", "累计施放 20 次魔法"],
		["best_spells", 2, "余韵再起", "单场施放 2 次魔法"],
		["elemental_dealt", 1000, "异彩流转", "累计造成 1000 点元素伤害"],
		["best_elemental", 300, "元素奔涌", "单场造成 300 点元素伤害"],
		["elemental_blocked", 60, "对症设防", "利用抗性累计抵消 60 点元素伤害"],
		["life_stolen", 100, "回流", "用吸血武器累计恢复 100 点生命"],
		["both_charges", 1, "双星并耀", "同一场决斗中施放魔法并发动必杀"],
	],
	"修习": [
		["level", 3, "渐入佳境", "角色达到 3 级"],
		["level", 10, "百炼成钢", "角色达到 10 级"],
		["points", 5, "自择其路", "为角色分配 5 点属性"],
		["focus", 5, "一心专修", "为同一项属性分配 5 点"],
		["breadth", 4, "四方兼修", "为生命、攻击、盾防、魔法各分配至少 1 点"],
		["max_hp", 1500, "气血充盈", "含装备的生命上限达到 1500"],
		["attack", 40, "锋芒渐露", "含装备的攻击达到 40"],
		["shield", 30, "固若磐石", "含装备的盾防达到 30"],
		["magic", 12, "灵光汇聚", "含装备的魔法达到 12"],
	],
	"整备": [
		["owned", 10, "添置行装", "同时拥有 10 件不同装备"],
		["mastered", 1, "初识器性", "精通首件装备"],
		["mastered", 10, "器物知音", "精通 10 件不同装备，已出售的也计入"],
		["mastered_weapons", 5, "五刃皆通", "精通 5 把不同武器"],
		["mastered_kit", 5, "得心应手", "同时穿戴 5 件已精通的装备"],
		["replaced", 5, "焕然一新", "五个部位同时换上非初始装备"],
		["weapon_elements", 3, "藏锋异色", "同时拥有 3 种不同元素的武器"],
		["spells", 3, "一环三式", "装备能施放 3 种魔法的戒指"],
		["resists", 2, "双重屏障", "同时装备 2 种不同的元素抗性"],
		["bonuses", 3, "巧配成套", "整套装备同时提供 3 种不同加成"],
	],
	"隐藏": [
		["comeback", 1, "重整旗鼓", "在战败后的下一场决斗中获胜", "败退后再拔剑"],
		["broken_win", 1, "盾碎人未退", "盾牌破碎后仍赢得决斗", "即使最后一道防线也有尽头"],
		["footwork", 1, "足下生风", "只用闪避防御，成功闪避至少 3 次并无伤获胜", "能否只靠脚步全身而退？"],
		["three_combos", 1, "三式归一", "单场打出三、四、五连击各一次并获胜", "在一场决斗中变换连击的节奏"],
		["clash_stabs", 1, "交刃双响", "单场赢得拼刀、命中至少 2 次突刺并获胜", "赢得拼刀后留意接连出现的蓝圈"],
		["attuned", 1, "同源攻守", "装备元素武器与对应抗性，造成元素伤害并获胜", "让武器与护具的元素彼此呼应"],
		["old_friends", 1, "故物如新", "穿戴全套已精通的初始装备获胜", "出发时的五件行装仍有用武之地"],
	],
}

static func record(book: Dictionary, profile: EBProgression, battle_stats: Dictionary = {}, won := false) -> PackedStringArray:
	var next := counters(book)
	var gear := profile.get_effective_stats()
	var growth := _growth(profile, gear)
	_keep_best(next, growth)
	if not battle_stats.is_empty():
		_battle(next, battle_stats, won, gear, growth)

	var earned := PackedStringArray()
	for group in GOALS.values():
		for goal in group:
			var key: String = goal[Goal.KEY]
			var target: int = goal[Goal.TARGET]
			if next[key] >= target and _count(book.get(key)) < target:
				earned.append(goal[Goal.TITLE])
	book.merge(next, true)
	return earned

# JSON numbers can return as floats. Never coerce strings, booleans or fractions
# into records, or infer a flawless victory from a missing damage field.
static func _count(value: Variant, fallback := 0) -> int:
	if value is float and (not is_finite(value) or value != floorf(value)):
		return fallback
	if not (value is int or value is float) or value < 0 or value > MAX_COUNT:
		return fallback
	return int(value)

## A read-only view may include verifiable growth before the first settlement.
## No amount of character progress can supply missing battle history.
static func counters(book: Dictionary, profile: EBProgression = null) -> Dictionary:
	var result := {}
	for key in TOTALS + ["losses", "streak", "shield_breaks"]:
		result[key] = _count(book.get(key))
	for group in GOALS.values():
		for goal in group:
			var key: String = goal[Goal.KEY]
			result[key] = _count(book.get(key))
	if profile:
		_keep_best(result, _growth(profile, profile.get_effective_stats()))
	return result

# Redact secrets before constructing controls, including their numeric goals.
static func entries(book: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for group in GOALS:
		for goal in GOALS[group]:
			var value := _count(book.get(goal[Goal.KEY]))
			var target: int = goal[Goal.TARGET]
			var earned := value >= target
			var hidden: bool = goal.size() > Goal.CLUE
			var masked := hidden and not earned
			rows.append({
				"group": group, "earned": earned, "hidden": hidden,
				"title": "隐藏战绩" if masked else goal[Goal.TITLE],
				"condition": "线索：" + goal[Goal.CLUE] if masked else goal[Goal.CONDITION],
				"progress": 0 if masked else mini(value, target), "target": 0 if masked else target,
			})
	return rows

static func _keep_best(c: Dictionary, observations: Dictionary) -> void:
	for key in observations:
		c[key] = maxi(c[key], _count(observations[key]))

static func _battle(c: Dictionary, stats: Dictionary, won: bool, gear: Dictionary, growth: Dictionary) -> void:
	var hits := {}
	var reported := false
	for key in TOTALS:
		var value := _count(stats.get(key), -1)
		reported = reported or value >= 0
		hits[key] = maxi(0, value)
		c[key] = mini(MAX_COUNT, c[key] + hits[key])
	if not reported:
		return
	var broken := is_same(stats.get("shield_broken"), true)
	c.shield_breaks = mini(MAX_COUNT, c.shield_breaks + int(broken))
	_keep_best(c, {
		"best_clean": hits.clean_parries, "best_dodges": hits.dodges, "best_blocks": hits.blocks,
		"best_stabs": hits.stabs, "best_combos": hits.combos, "best_spells": hits.spells_cast,
		"best_elemental": hits.elemental_dealt,
		"both_charges": int(hits.spells_cast > 0 and hits.supers_used > 0),
	})
	if not won:
		c.losses = mini(MAX_COUNT, c.losses + 1)
		c.streak = 0
		return

	var comeback: bool = c.losses > 0 and c.streak == 0
	c.wins = mini(MAX_COUNT, c.wins + 1)
	c.streak = mini(MAX_COUNT, c.streak + 1)
	var flawless := _count(stats.get("damage_taken"), -1) == 0
	c.flawless = mini(MAX_COUNT, c.flawless + int(flawless))
	_keep_best(c, {
		"best_streak": c.streak, "comeback": int(comeback), "broken_win": int(broken),
		"guard_styles": int(hits.parries > 0) + int(hits.blocks > 0) + int(hits.dodges > 0),
		"footwork": int(flawless and hits.dodges >= 3 and _count(stats.get("blocks"), -1) == 0
			and _count(stats.get("parries"), -1) == 0),
		"three_combos": int(hits.huge_hits > 0 and hits.mega_hits > 0 and hits.ultra_hits > 0),
		"clash_stabs": int(hits.clashes_won > 0 and hits.stabs >= 2),
		"attuned": int(EBTypes.element_is_resisted(gear.element, gear.resistances)
			and hits.elemental_dealt > 0),
		"old_friends": int(growth.replaced == 0 and growth.mastered_kit == 5),
	})

static func _growth(profile: EBProgression, gear: Dictionary) -> Dictionary:
	var base := EBProgression.STARTING_STATS
	var spent := [profile.stat_health - base.health, profile.stat_attack - base.attack,
		profile.stat_shield - base.shield, profile.stat_magic - base.magic]
	var breadth := 0
	for amount in spent:
		breadth += int(amount > 0)

	var owned := {}
	var elements := {}
	var mastered := 0
	var weapons := 0
	for id in EBItemCatalog.all_items():
		var item := EBItemCatalog.get_item(id)
		var weapon: bool = item.slot == EBTypes.EquipSlot.WEAPON
		if profile.owned_items.has(id):
			owned[id] = true
			if weapon and item.element != EBTypes.Element.NONE:
				elements[item.element] = true
		if is_same(profile.mastered_items.get(id), true):
			mastered += 1
			weapons += int(weapon)
	var starter := EBItemCatalog.starter_loadout()
	var replaced := 0
	var mastered_kit := 0
	for slot in starter:
		var id: String = profile.equipped.get(slot, "")
		if owned.has(id):
			replaced += int(id != starter[slot])
			mastered_kit += int(is_same(profile.mastered_items.get(id), true))

	return {
		"level": profile.level, "gold": profile.gold, "points": profile.refundable_points(),
		"focus": spent.max(), "breadth": breadth,
		"max_hp": gear.max_hp, "attack": gear.attack, "shield": gear.shield, "magic": gear.magic,
		"owned": owned.size(), "mastered": mastered, "mastered_weapons": weapons,
		"replaced": replaced, "mastered_kit": mastered_kit, "weapon_elements": elements.size(),
		"spells": gear.spells.size(), "resists": EBTypes.resistance_count(gear.resistances), "bonuses": gear.bonuses.size(),
		"chests": _unique(profile.castle_state.get("opened_chests")),
		"pickups": _unique(profile.castle_state.get("picked_loot")),
	}

static func _unique(ids: Variant) -> int:
	var found := {}
	if ids is Array:
		for id in ids:
			if id is String and not id.is_empty():
				found[id] = true
	return found.size()
