extends "res://tests/test_field_run.gd"

## godot --headless --path . --script res://tests/test_economy_cycles.gd
## Conditional ledger, NOT a playthrough. Reuse the route stops, memory-only
## scene and actual placement payloads. Only the outer defeat runs combat.
const K := EBInteractable.Kind
const B := EBTypes.BonusType
const ROUNDS := 6
var points := {}

func _run() -> void:
	await _start()
	for it in game.castle.interactables:
		points[it.interact_id] = it
	var routes := []
	for fork in [BRIDGE, WELL]:
		var path := []
		for stop in ENTRY + fork + LIFT:
			if stop.size() == 3 and points[stop[2]].kind != K.PORTAL:
				path.append(stop[2])
		routes.append(path + ["chest_throne", "pot_throne"])
	var funded: EBProgression
	print("经济模型：假定胜场 >75 秒、满盾、无施法/连击/必杀；初装 vs 换装，%d 轮" % ROUNDS)
	print("凑够即买四件套再买甲，次轮起战前换满槽；可买[开局,首次够甲/换后,首轮末,末轮]")
	for route in routes:
		for king_win in [false, true]:
			var hold := _cycles(route, king_win, false)
			var swap := _cycles(route, king_win, true)
			if not funded:
				funded = hold.profile # Continue the bridge / lost-to-king ledger below.
			_check(swap.profile.owned_items.has(ARMOR) and swap.xp > hold.xp and swap.idle < hold.idle,
				"Earned upgrades should reopen capped slots")
			print("长桥" if route == routes[0] else "井道", " 胜王" if king_win else " 败王",
				" | 初装 ", hold.text, " | 换装 ", swap.text)
	_drops(funded, routes)
	game.free()
	print("轮回经济：%d 项检查，%d 失败" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _collect(p: EBProgression, it: EBInteractable) -> Dictionary:
	var id := it.interact_id
	match it.kind:
		K.ENEMY:
			var foe := EBEnemyCatalog.build_enemy(it.payload.enemy_id, p.bloodline, p.god_king_kills, p.level)
			var c := EBCombatEngine.new(204)
			c.start_battle(p.get_effective_stats(), foe)
			c.battle_time = 80.0
			return p.apply_battle_rewards(c.compute_battle_rewards(), id)
		K.CHEST, K.GOLD_BAG:
			return p.apply_loot(it.payload.gold, id if it.kind == K.CHEST else "")
		K.POTION:
			p.potions += it.payload.potions
	return {}

func _wear(p: EBProgression, id: String) -> int:
	var before := p.gold
	var cost := 0 if p.owned_items.has(id) else int(EBItemCatalog.get_item(id).cost)
	_check((p.owned_items.has(id) or p.buy_item(id)) and p.equip_item(id) and p.gold == before - cost,
		"BL%d: equip %s from %d G" % [p.bloodline, id, before])
	return cost

# From BL2, replace mastered slots before combat, one price step up. No sales.
func _upgrade(p: EBProgression) -> int:
	var spent := 0
	for id in p.equipped.values():
		if not p.is_mastered(id):
			continue
		var worn_item := EBItemCatalog.get_item(id)
		for item in EBItemCatalog.items_by_slot(worn_item.slot):
			if item.cost > worn_item.cost and not p.is_mastered(item.id) and p.is_item_purchasable(item.id):
				if item.cost <= p.gold or p.owned_items.has(item.id):
					spent += _wear(p, item.id)
				break
	return spent

func _cycles(route: Array, king_win: bool, trade: bool) -> Dictionary:
	var p := EBProgression.new()
	game.progression = p # Also used by the field test's affordable-unowned filter.
	var budget := p.gold
	var spent := 0
	var xp := 0
	var pool := 0
	var idle := 0
	var first_zero := ""
	var armor := ""
	var offers := [_affordable()]
	var kit_cost := 0
	for id in KIT:
		kit_cost += EBItemCatalog.get_item(id).cost
	for i in ROUNDS:
		# A lost king fight advances the bloodline but pays nothing.
		for id in route + (["enc_god_king"] if king_win else []):
			var it: EBInteractable = points[id]
			if trade and i > 0 and it.kind == K.ENEMY:
				spent += _upgrade(p)
			if trade and i == 0 and not king_win and id == "enc_dark_knight":
				var expected := p.to_dict()
				expected.current_hp = p.get_max_hp()
				var writes := saves.writes.size()
				game._begin_duel(it)
				game._step_combat(90.0) # No input. Retry this same fight below.
				var before := game._execution_left
				game._on_menu_toggled()
				game.hud.restart_battle_pressed.emit()
				game.hud.retreat_battle_pressed.emit()
				game._step_combat(2.0)
				_check(game._in_execution and game._combat_paused and game._execution_left == before
					and not game.hud._cp_restart.visible and not game.hud._cp_retreat.visible,
					"Pause freezes a fall but cannot undo the result")
				game.hud.combat_resume_pressed.emit()
				game._step_combat(2.0)
				_check(p.journal.losses == 1 and p.journal.wins == 0 and p.journal.damage_taken == game.combat.stats.damage_taken
					and saves.writes.size() == writes + 1 and saves.slots[0] == p.to_dict(),
					"Settle one loss and the restored HP in one save, even across pause")
				expected.journal = p.journal
				_check(not game._in_combat and game.combat.phase == Phase.DEFEAT and not it.consumed and p.to_dict() == expected,
					"Outer loss heals and records the fight: no loot, XP, consumption or bloodline advance")
			var r := _collect(p, it)
			budget += r.get("gold_gained", 0)
			if it.kind == K.ENEMY:
				xp += r.char_xp_gained
				pool += r.total_xp_pool
				if r.char_xp_gained == 0:
					idle += 1
					if first_zero.is_empty():
						_check(p.equipped.values().all(p.is_mastered), id + ": XP stalled before full mastery")
						first_zero = " BL%d/%s(可买%d)" % [p.bloodline, id, _affordable()]
			if trade and not p.owned_items.has(KIT[0]) and p.gold >= kit_cost:
				for item in KIT:
					spent += _wear(p, item)
			if armor.is_empty() and p.gold >= EBItemCatalog.get_item(ARMOR).cost:
				armor = "BL%d/%s %d" % [p.bloodline, id, p.gold]
				if trade:
					var choices := _affordable()
					spent += _wear(p, ARMOR)
					armor += "→%d" % p.gold
					_check(_affordable() < choices, "Buying armor removes at least that offer")
				offers.append(_affordable())
		p.advance_bloodline(king_win)
		var absorbed := 0
		for amount in p.item_xp.values():
			absorbed += amount
		_check(p.bloodline == i + 2 and p.god_king_kills == (i + 1 if king_win else 0)
			and p.is_item_purchasable("wpn_endless_blade") == king_win and not p.has_endless_blade()
			and p.gold == budget - spent and p.gold >= 0 and xp == absorbed, "BL%d: wallet, XP and unlocks" % (i + 1))
		if i == 0 or i == ROUNDS - 1:
			offers.append(_affordable())
	var text := "甲%s G，余额%d(花%d) 可买%s，Lv%d XP%d/%d，零收%d%s" % [
		armor, p.gold, spent, offers, p.level, xp, pool, idle, first_zero]
	return {"profile": p, "xp": xp, "idle": idle, "text": text}

func _drops(p: EBProgression, routes: Array) -> void:
	for id in ["wpn_titan_hammer", "shd_citadel_wall", "hlm_scout_visor"]:
		_wear(p, id)
	# Paired counterfactual, NOT extra samples. Selling every drop keeps the
	# pool open on the same (source, bloodline, kills, NG+) keys.
	var seller := EBProgression.new()
	seller.from_dict(p.to_dict())
	var hits := [0, 0, 0, 0]
	var eligible := 0
	var rolls := 0
	var ids := {}
	var twin := EBProgression.new()
	for i in 128:
		var stable := true
		var matched := true
		for id in routes[i % routes.size()]:
			var it: EBInteractable = points[id]
			var before := p.to_dict()
			twin.from_dict(JSON.parse_string(JSON.stringify(before)))
			var r := _collect(p, it)
			stable = stable and r == _collect(twin, it) and twin.to_dict() == p.to_dict()
			var alt := _collect(seller, it)
			if it.kind not in [K.CHEST, K.ENEMY]:
				continue
			ids[id] = true
			rolls += 1
			hits[0] += int(r.bonus_bag > 0)
			hits[1] += r.potions_gained
			hits[2] += int(not r.dropped_item.is_empty())
			if not alt.dropped_item.is_empty():
				hits[3] += 1
				matched = seller.sell_item(alt.dropped_item) and matched
			# No flat gold tier or guaranteed items here. Keeping drops can empty a price band.
			var cap := maxi(500, 4 * (r.gold_gained - r.bonus_bag))
			var stocked := EBItemCatalog.all_items().values().any(func(item):
				return item.unlock == "store" and item.cost <= cap and item.id not in before.owned_items)
			eligible += int(stocked)
			matched = matched and r.item_pool_empty == (not stocked) and not alt.item_pool_empty
			matched = matched and r.dropped_item.is_empty() == (not stocked or alt.dropped_item.is_empty())
		_check(stable, "BL%d: identical receipts and balances after JSON reload" % p.bloodline)
		_check(matched, "BL%d: only an empty pool may suppress the same item roll" % p.bloodline)
		p.advance_bloodline(false)
		seller.advance_bloodline(false)
	print("败王交替路线，%d 处共%d次；装备空池%d，保留实得%.2f%%" % [
		ids.size(), rolls, rolls - eligible, 100.0 * hits[2] / rolls])
	for i in hits.size():
		var kind: int = [B.GOLD_DROP, B.LIFE_DROP, B.ITEM_DROP, B.ITEM_DROP][i]
		var n := eligible if i == 2 else rolls
		var rate := EBProgression.loot_percent(kind, p.get_bonus_tier(kind)) / 100.0
		var label: String = ["钱袋", "药水", "装备(有货)", "装备(即卖对照)"][i]
		_check(n > 0 and rate > 0 and absf(hits[i] - n * rate) <= 5 * sqrt(n * rate * (1 - rate)),
			label + ": broad sanity bound only; deterministic hashes, not independent trials")
		print("%s %d/%d = %.2f%%，标称%.0f%%" % [label, hits[i], n, 100.0 * hits[i] / max(1, n), 100 * rate])
