extends RefCounted

## Scouting, the move viewer, practice and combat describe the same hit.
const Rules := preload("res://src/core/element_rules.gd")
const E := EBTypes.Element

static func weapon_description(element: int) -> String:
	if element == E.DRAIN:
		return "汲取实际附伤，最多恢复已损失的生命"
	if element == E.NONE:
		return "物理攻击"
	var effect := "持续附伤" if EBTypes.element_is_sustained(element) else "即时附伤"
	for other in range(E.FIRE, E.DARK + 1):
		if EBTypes.element_strong_against(element, other):
			return "%s   ·   克制%s" % [effect, EBTypes.element_name_zh(other)]
	return effect

static func outgoing(gear: Dictionary, enemy: Dictionary) -> String:
	var hit := Rules.weapon(gear.element, gear.element_power, enemy)
	if hit.element == E.NONE:
		return "反击   物理 %d" % gear.attack
	var status := "  ·  克制" if hit.strong else ("  ·  被抵抗" if hit.resisted else "")
	var kind := EBTypes.element_name_zh(hit.element)
	if hit.sustained > 0:
		kind += "持续"
	return "反击   物理 %d + %s %d%s" % [gear.attack, kind, hit.instant + hit.sustained, status]

static func guarded(gear: Dictionary, enemy: Dictionary, moves: Array) -> String:
	for move: Dictionary in moves:
		if not move.blockable or move.element == E.NONE:
			continue
		var hit := Rules.incoming(enemy, move, gear.shield, gear.resistances, true)
		var kind := EBTypes.element_name_zh(hit.element)
		if hit.resisted:
			return "挡下首个附魔招式   ·   %s抵消 %d" % [kind, hit.prevented]
		return "挡下首个附魔招式   ·   %s穿盾 %d%s" % [kind, hit.instant + hit.sustained, "（持续）" if hit.sustained else ""]
	return "本组可挡招式均为物理" if moves.any(func(m): return m.blockable) else "本组无法格挡"

static func enemy_weapon(enemy: Dictionary) -> String:
	var weapon: Dictionary = enemy.get("weapon_profile", {})
	if weapon.is_empty():
		return ""
	var effect := "物理 +%d%%" % weapon.bonus_pct if weapon.bonus_pct else "物理基准"
	return "%s   ·   %s" % [weapon.name_zh, effect]

## Unguarded physical damage after the equipped shield's passive reduction.
## Inspect a selected chain, or all ordinary weapon contacts when scouting.
static func physical_range(gear: Dictionary, enemy: Dictionary, moves: Array = []) -> String:
	var chains: Array = [moves] if not moves.is_empty() else enemy.get("chains", [])
	return _incoming_range(gear, enemy, chains, false)

## A scout doesn't know which chain will be rolled. Quote a range for
## the blockable weapon strikes only, including unpaid pulses exactly once.
static func guard_range(gear: Dictionary, enemy: Dictionary) -> String:
	return _incoming_range(gear, enemy, enemy.get("chains", []), true)

static func _incoming_range(gear: Dictionary, enemy: Dictionary, chains: Array, guarding: bool) -> String:
	var low := -1
	var high := 0
	var shield: int = gear.get("shield", 0)
	var resists: Array = gear.get("resistances", [])
	for chain: Array in chains:
		for move: Dictionary in chain:
			if guarding:
				if not move.blockable or not move.element:
					continue
			elif not Rules.weapon_contact(move):
				continue
			var hit := Rules.incoming(enemy, move, shield, resists, guarding)
			var amount: int = hit.instant + hit.sustained if guarding else hit.physical
			low = amount if low < 0 else mini(amount, low)
			high = maxi(amount, high)
	if low < 0:
		return "0" if guarding else "—"
	return str(high) if low == high else "%d–%d" % [low, high]

static func compare(gear: Dictionary, draft: Dictionary, enemy: Dictionary, slot: int) -> String:
	if enemy.is_empty():
		return ""
	var prefix := "%s   ·   " % enemy.name_zh
	if slot == EBTypes.EquipSlot.SHIELD:
		return prefix + "每击穿盾 %s → %s" % [guard_range(gear, enemy), guard_range(draft, enemy)]
	if slot == EBTypes.EquipSlot.WEAPON:
		return prefix + outgoing(draft, enemy)
	return ""

## One full, non-combo strike, including all delayed damage exactly once.
static func counter_damage(gear: Dictionary, enemy: Dictionary) -> int:
	var hit := Rules.weapon(gear.element, gear.element_power, enemy)
	return gear.attack + hit.instant + hit.sustained

## Suggest an owned piece first, otherwise the cheapest normally offered
## counter. Never point a new player at a story lock or auto-buy anything.
static func counter_item(profile: EBProgression, enemy: Dictionary, slot: int,
		loadout: Dictionary = {}, minimum_damage := 0) -> String:
	var draft := (profile.equipped if loadout.is_empty() else loadout).duplicate()
	var gear := profile._stats_for_loadout(draft)
	var shield := slot == EBTypes.EquipSlot.SHIELD
	var weakness := EBEnemyCatalog.weaknesses(enemy)
	if shield and (enemy.element == E.NONE or EBTypes.element_is_resisted(enemy.element, gear.resistances)):
		return ""
	if not shield:
		if weakness.is_empty() or gear.element in weakness:
			return ""
		# A ward can add or remove attack. Beat both the original kit and
		# the same kit with just the ward before replacing the weapon.
		minimum_damage = maxi(minimum_damage, counter_damage(gear, enemy))
	var offer := ""
	for item in EBItemCatalog.items_by_slot(slot):
		var useful: bool = EBTypes.element_is_resisted(enemy.element, item.resistances) if shield else item.element in weakness
		if not useful:
			continue
		if not shield:
			draft[slot] = item.id
			if counter_damage(profile._stats_for_loadout(draft), enemy) <= minimum_damage:
				continue
		if item.id in profile.owned_items:
			return item.id
		if offer.is_empty() and profile.is_item_purchasable(item.id):
			offer = item.id
	return offer

static func counter_result(hit: Dictionary) -> String:
	var el: int = hit.element
	if el == E.NONE:
		return ""
	var name := EBTypes.element_name_zh(el)
	if el == E.DRAIN and hit.healed > 0:
		return "吸血   +%d 生命" % hit.healed
	var result := "克制" if hit.strong else ("被抵抗" if hit.resisted else "")
	if hit.sustained:
		return "%s持续 %d   %s" % [name, hit.sustained, result]
	return "物理 %d + %s %d   %s" % [hit.physical, name, hit.instant, result]

static func received(hit: Dictionary) -> String:
	var name := EBTypes.element_name_zh(hit.element)
	if hit.resisted:
		return "%s抵抗   抵消 %d%s" % [name, hit.prevented, "   物理 −%d" % hit.physical if hit.physical else ""]
	var prefix := "物理 −%d   " % hit.physical if hit.physical else ""
	var effect := "穿盾" if hit.blocked else ""
	if hit.sustained:
		return "%s%s%s   持续 %d" % [prefix, name, effect, hit.sustained]
	var text := "%s%s%s  −%d" % [prefix, name, effect, hit.instant]
	if hit.healed:
		text += "   敌恢复 %d" % hit.healed
	return text
