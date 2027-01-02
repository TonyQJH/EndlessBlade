class_name EBProgression
extends RefCounted

## Character progression, loadout snapshots and the reward ledger.

const BASE_HP: int = 300
const HP_PER_HEALTH_STAT: int = 60
const BASE_ATTACK: int = 5
const BASE_SHIELD: int = 5
const BASE_MAGIC: int = 1
const STARTING_STATS := {"health": 5, "attack": 5, "shield": 5, "magic": 2}
const POINTS_PER_MASTERY := 1
const POINTS_PER_LEVEL := 2
const RESTAT_COSTS: Array[int] = [100000, 250000, 500000, 1000000, 2000000]
const MIN_BLOODLINE := -10
# Leave headroom for derived stats, enemy scaling and quadratic spell damage.
const MAX_SAVED_COUNT := 100_000_000
const MAX_EXACT_INTEGER := (1 << 53) - 1
const BONUS_RATES := {
	EBTypes.BonusType.GOLD_DROP: 15,
	EBTypes.BonusType.ITEM_DROP: 8,
	EBTypes.BonusType.LIFE_DROP: 12,
}
const SETTINGS := {
	"muted": false, "invert_y": false, "large_dodge": false, "subtitles": true,
	"camera_shake": true, "blood": true, "cinematic_camera": true, "parry_assist": true,
	"music": 100, "effects": 100, "voice": 100,
}

var slot_name: String = "旅人"
var preferences: Dictionary = {}
var journal: Dictionary = {}
var level: int = 1
var char_xp: int = 0
var skill_points: int = 0

var stat_health: int
var stat_attack: int
var stat_shield: int
var stat_magic: int

var current_hp: int = 600
var gold: int = 250
var potions: int = 2

var bloodline: int = 1
var ng_plus_level: int = 0
var god_king_kills: int = 0
var restat_count: int = 0

var dark_gear_unlocked: bool = false
var ng_plus_gear_unlocked: bool = false
var deathless_killed: Dictionary = {
	"kuero": false,
	"gortoel": false,
	"ealoseum": false,
}
var prologue_completed: bool = false
var pledged := false
# The bell resets the guards, not the traveller's memory of the first reply.
var gatekeeper_known := false
var return_seen := false
var king_met := false
var altar_seen := false
var vault_opened := false
var mech_seen := false
var names_restored := false
var blade_forged := false
var _stored_kit := {}
var _stored_loot := {}

# Inventory & Mastery
var owned_items: Array[String] = []
var equipped: Dictionary = {}        # {EquipSlot: item_id}
var item_xp: Dictionary = {}         # {item_id: int}
var mastered_items: Dictionary = {}  # {item_id: true}
var unlocked_store_items: Dictionary = {}

# Castle checkpoint inside current bloodline
var castle_state: Dictionary = {}

func _init() -> void:
	reset_new_character()

func reset_new_character() -> void:
	slot_name = "旅人"
	preferences.clear()
	journal.clear()
	level = 1
	char_xp = 0
	skill_points = 0
	_reset_stats()
	gold = 250
	potions = 2
	bloodline = 1
	ng_plus_level = 0
	god_king_kills = 0
	restat_count = 0
	dark_gear_unlocked = false
	ng_plus_gear_unlocked = false
	deathless_killed = {"kuero": false, "gortoel": false, "ealoseum": false}
	prologue_completed = false
	pledged = false
	gatekeeper_known = false
	return_seen = false
	king_met = false
	altar_seen = false
	vault_opened = false
	mech_seen = false
	names_restored = false
	blade_forged = false
	_stored_kit.clear()
	_stored_loot.clear()
	owned_items.clear()
	equipped = EBItemCatalog.starter_loadout()
	for id in equipped.values():
		owned_items.append(id)
	item_xp.clear()
	mastered_items.clear()
	unlocked_store_items.clear()
	reset_castle_run(true)

static func valid_name(text: String) -> bool:
	if text.is_empty() or text != text.strip_edges() or text.length() > 12:
		return false
	for i in text.length():
		var c := text.unicode_at(i)
		if c < 32 or (c >= 127 and c <= 159) or text[i] in ["[", "]", "<", ">"] \
				or (c >= 0x200b and c <= 0x200f) or (c >= 0x2028 and c <= 0x202e) \
				or (c >= 0x2060 and c <= 0x206f) or c == 0xfeff:
			return false
	return true

## Replaying the castle resets enemies and gates, not one-shot pickups.
func reset_castle_run(refresh_loot := false) -> void:
	castle_state = {
		"current_room": "entry_gate",
		"defeated_rooms": [],
		"opened_chests": [] if refresh_loot else castle_state.opened_chests.duplicate(),
		"picked_loot": [] if refresh_loot else castle_state.picked_loot.duplicate(),
		"altar_unlocked": false,
	}
	current_hp = get_max_hp()

## Are we currently locked inside Negative Bloodlines (-1 .. -10)?
func is_negative_bloodline() -> bool:
	return bloodline < 0

## Saturate only when the next price would no longer fit a JSON integer.
static func _doubled(base: int, times: int, limit: int) -> int:
	if times <= 0:
		return base
	if times >= 53 or base > (limit >> times):
		return limit
	return base << times

## Required XP to master an item doubles with each New Game+ cycle!
func required_mastery_xp(item_id: String) -> int:
	var item: Dictionary = EBItemCatalog.get_item(item_id)
	var base: int = maxi(100, int(item.get("mastery_xp", 1000)))
	return _doubled(base, ng_plus_level, MAX_EXACT_INTEGER >> 2) # Paid mastery costs 4 G/XP.

func is_mastered(item_id: String) -> bool:
	return bool(mastered_items.get(item_id, false))

func xp_for_next_level() -> int:
	return 1000 + (level - 1) * 450

func get_effective_stats() -> Dictionary:
	return _stats_for_loadout(equipped)

## Character contribution, including committed points but no equipment.
func get_unequipped_stats() -> Dictionary:
	return _stats_for_loadout({})

## Inspect any catalog item, including locked gear, without equipping it.
func preview_stats(item_id: String) -> Dictionary:
	var item := EBItemCatalog.get_item(item_id)
	if item.is_empty():
		return get_effective_stats()
	var loadout := equipped.duplicate()
	loadout[int(item["slot"])] = item_id
	return _stats_for_loadout(loadout)

## Invalid drafts preview the unchanged loadout, never a partially applied split.
func preview_allocations(points: Dictionary) -> Dictionary:
	if _allocation_cost(points) <= 0:
		return get_effective_stats()
	return _stats_for_loadout(equipped, points)

func _stats_for_loadout(loadout: Dictionary, points: Dictionary = {}) -> Dictionary:
	var extra_health := int(points.get("health", 0))
	var h := stat_health + extra_health
	var a := stat_attack + int(points.get("attack", 0))
	var s := stat_shield + int(points.get("shield", 0))
	var m := stat_magic + int(points.get("magic", 0))
	var el: int = EBTypes.Element.NONE
	var el_pow: int = 0
	var resists: Array = []
	var spells: Array = []
	var bonuses: Dictionary = {}

	for slot in loadout:
		var item: Dictionary = EBItemCatalog.get_item(String(loadout[slot]))
		if item.is_empty():
			continue
		h += int(item["health"])
		a += int(item["attack"])
		s += int(item["shield"])
		m += int(item["magic"])
		if int(slot) == EBTypes.EquipSlot.WEAPON:
			el = int(item["element"])
			el_pow = int(item["element_power"])
		for r in item["resistances"]:
			if not resists.has(r):
				resists.append(r)
		for sp in item["spells"]:
			spells.append(sp.duplicate(true))
		var item_bonuses: Dictionary = item["bonuses"]
		for btype in item_bonuses.keys():
			bonuses[btype] = int(bonuses.get(btype, 0)) + int(item_bonuses[btype])

	var max_hp := BASE_HP + h * HP_PER_HEALTH_STAT
	return {
		"level": level,
		"max_hp": max_hp,
		"hp": clampi(current_hp + extra_health * HP_PER_HEALTH_STAT, 1, max_hp),
		"attack": BASE_ATTACK + a,
		"shield": BASE_SHIELD + s,
		"magic": BASE_MAGIC + m,
		"element": el,
		"element_power": el_pow,
		"resistances": resists,
		"spells": spells,
		"bonuses": bonuses,
	}

func get_max_hp() -> int:
	return int(get_effective_stats()["max_hp"])

func get_bonus_tier(bonus_type: int) -> int:
	return int(get_effective_stats()["bonuses"].get(bonus_type, 0))

static func loot_percent(bonus_type: int, tier: int) -> int:
	return clampi(tier * int(BONUS_RATES.get(bonus_type, 0)), 0, 75)

## Find an XP-bearing alternative only for a capped slot. Inventory comes
## before spending gold. A sold and mastered item is not a fresh XP source.
func mastery_alternative() -> String:
	if is_negative_bloodline():
		return ""
	var best := ""
	var price := 0
	for item in EBItemCatalog.all_items().values():
		if not is_mastered(equipped.get(item.slot, "")) or is_mastered(item.id):
			continue
		if owned_items.has(item.id):
			return item.id
		if item.cost <= gold and (best.is_empty() or item.cost < price) and is_item_purchasable(item.id):
			best = item.id
			price = item.cost
	return best

## One roll per opened chest / defeated encounter, independent of frame rate,
## attack RNG and visual effects. Reloading the same encounter cannot reroll it.
func apply_loot(base_gold: int, source_id: String, guaranteed := "") -> Dictionary:
	var bonuses: Dictionary = get_effective_stats().bonuses
	var earned := roundi(base_gold * (1.0 + int(bonuses.get(EBTypes.BonusType.GOLD, 0)) * 0.25))
	var bag := 0
	var vials := 0
	var pool_empty := false
	var drop := guaranteed if not EBItemCatalog.get_item(guaranteed).is_empty() else ""
	if not source_id.is_empty():
		var rolls := RandomNumberGenerator.new()
		rolls.seed = hash([source_id, bloodline, god_king_kills, ng_plus_level])
		var b := EBTypes.BonusType
		if rolls.randi_range(0, 99) < loot_percent(b.GOLD_DROP, int(bonuses.get(b.GOLD_DROP, 0))):
			bag = roundi(base_gold * 0.5)
		if rolls.randi_range(0, 99) < loot_percent(b.LIFE_DROP, int(bonuses.get(b.LIFE_DROP, 0))):
			vials = 1
		var item_chance := loot_percent(b.ITEM_DROP, int(bonuses.get(b.ITEM_DROP, 0)))
		if drop.is_empty() and item_chance > 0:
			var pool: Array[String] = []
			for item in EBItemCatalog.all_items().values():
				# Never mint gated, unique or unaffordable endgame items from
				# an early chest. A fixed encounter drop always takes priority.
				if item.unlock == "store" and item.cost <= maxi(500, 4 * base_gold) and not owned_items.has(item.id):
					pool.append(item.id)
			pool_empty = pool.is_empty()
			if not pool_empty and rolls.randi_range(0, 99) < item_chance:
				drop = pool[rolls.randi_range(0, pool.size() - 1)]
	gold += earned + bag
	potions += vials
	if not drop.is_empty():
		unlocked_store_items[drop] = true
		if not owned_items.has(drop):
			owned_items.append(drop)
		else:
			drop = ""
	return {"gold_gained": earned + bag, "bonus_bag": bag, "potions_gained": vials,
		"dropped_item": drop, "item_pool_empty": pool_empty}

## Post-battle reward settlement:
## - XP+ multiplies fixed base monster XP
## - XPGain+ multiplies combat bonus XP
## - Total XP splits evenly (1/5) across the 5 equipped slots
## - ONLY XP actually absorbed into unmastered items advances character XP!
func apply_battle_rewards(rewards: Dictionary, encounter_id := "") -> Dictionary:
	var bonuses: Dictionary = get_effective_stats()["bonuses"]
	var xp_plus := int(bonuses.get(EBTypes.BonusType.XP, 0))
	var xp_gain := int(bonuses.get(EBTypes.BonusType.XP_GAIN, 0))

	var base_xp: int = int(round(float(rewards["base_xp"]) * (1.0 + float(xp_plus) * 0.20)))
	var bonus_xp: int = int(round(float(rewards["bonus_xp_total"]) * (1.0 + float(xp_gain) * 0.50)))
	var total_xp: int = base_xp + bonus_xp
	var share_per_slot: int = int(floor(float(total_xp) / 5.0))

	var gained_char_xp: int = 0
	var newly_mastered: Array[String] = []
	var xp_by_item := {}

	for slot in [
		EBTypes.EquipSlot.WEAPON, EBTypes.EquipSlot.SHIELD,
		EBTypes.EquipSlot.HELM, EBTypes.EquipSlot.ARMOR, EBTypes.EquipSlot.RING,
	]:
		var id: String = String(equipped.get(slot, ""))
		var absorbed := _absorb_mastery_xp(id, share_per_slot)
		xp_by_item[id] = absorbed
		gained_char_xp += absorbed
		if absorbed > 0 and is_mastered(id):
			newly_mastered.append(id)

	var levels_gained: int = _add_character_xp(gained_char_xp)
	var receipt := apply_loot(int(rewards["base_gold"]), encounter_id, str(rewards.get("drop_item", "")))
	receipt.merge({
		"total_xp_pool": total_xp,
		"share_per_slot": share_per_slot,
		"base_xp_earned": base_xp,
		"bonus_xp_earned": bonus_xp,
		"xp_by_item": xp_by_item,
		"char_xp_gained": gained_char_xp,
		"levels_gained": levels_gained,
		"newly_mastered": newly_mastered,
		"mastery_points_gained": newly_mastered.size() * POINTS_PER_MASTERY,
		"level_points_gained": levels_gained * POINTS_PER_LEVEL,
	})
	return receipt

## Battles and paid mastery share one cap and one first-completion award.
func _absorb_mastery_xp(id: String, offered: int) -> int:
	if offered <= 0 or is_mastered(id) or EBItemCatalog.get_item(id).is_empty():
		return 0
	var cap := required_mastery_xp(id)
	var previous := clampi(int(item_xp.get(id, 0)), 0, cap)
	var absorbed := mini(offered, cap - previous)
	if absorbed <= 0:
		return 0
	item_xp[id] = previous + absorbed
	if item_xp[id] == cap:
		mastered_items[id] = true
		skill_points += POINTS_PER_MASTERY
	return absorbed

func _add_character_xp(amount: int) -> int:
	if amount <= 0:
		return 0
	char_xp += amount
	var gained: int = 0
	while char_xp >= xp_for_next_level():
		char_xp -= xp_for_next_level()
		level += 1
		gained += 1
	if gained > 0:
		skill_points += gained * POINTS_PER_LEVEL
		current_hp = get_max_hp()
	return gained

func allocate_stat(stat_key: String) -> bool:
	return allocate_stats({stat_key: 1})

## Validate every entry against the remaining budget before adding it. Summing
## unchecked input first could wrap an oversized request back into the budget.
func _allocation_cost(points: Dictionary) -> int:
	var spent := 0
	for key in points:
		if not key is String or not STARTING_STATS.has(key) or not points[key] is int:
			return -1
		var amount: int = points[key]
		if amount < 0 or amount > skill_points - spent:
			return -1
		spent += amount
	return spent

func allocate_stats(points: Dictionary) -> bool:
	var spent := _allocation_cost(points)
	if spent <= 0:
		return false
	var after := _stats_for_loadout(equipped, points)
	stat_health += int(points.get("health", 0))
	stat_attack += int(points.get("attack", 0))
	stat_shield += int(points.get("shield", 0))
	stat_magic += int(points.get("magic", 0))
	current_hp = after.hp
	skill_points -= spent
	return true

func _reset_stats() -> void:
	stat_health = STARTING_STATS.health
	stat_attack = STARTING_STATS.attack
	stat_shield = STARTING_STATS.shield
	stat_magic = STARTING_STATS.magic

func restat_cost() -> int:
	if restat_count < RESTAT_COSTS.size():
		return RESTAT_COSTS[restat_count]
	var doublings := restat_count - RESTAT_COSTS.size() + 1
	return _doubled(RESTAT_COSTS[-1], doublings, MAX_EXACT_INTEGER)

func refundable_points() -> int:
	return (stat_health - STARTING_STATS.health) + (stat_attack - STARTING_STATS.attack) \
		+ (stat_shield - STARTING_STATS.shield) + (stat_magic - STARTING_STATS.magic)

func redistribute_stats() -> bool:
	var cost: int = restat_cost()
	var refund := refundable_points()
	if cost <= 0 or gold < cost or refund <= 0:
		return false
	gold -= cost
	restat_count += 1
	_reset_stats()
	skill_points += refund
	current_hp = mini(current_hp, get_max_hp())
	return true

## Health potions are only available in exploration.
func use_health_potion(in_combat: bool) -> bool:
	if in_combat or potions <= 0 or current_hp >= get_max_hp():
		return false
	potions -= 1
	var heal: int = int(round(float(get_max_hp()) * 0.65))
	current_hp = mini(get_max_hp(), current_hp + heal)
	return true

func is_item_purchasable(item_id: String) -> bool:
	var item: Dictionary = EBItemCatalog.get_item(item_id)
	if item.is_empty():
		return false
	match String(item["unlock"]):
		"starter", "store": return true
		"god_king": return god_king_kills >= 1 or bool(unlocked_store_items.get(item_id, false))
		"boss_drop": return bool(unlocked_store_items.get(item_id, false))
		"ng_plus": return ng_plus_gear_unlocked
		"dark_neg10": return dark_gear_unlocked
		_: return false

func buy_item(item_id: String) -> bool:
	if owned_items.has(item_id) or not is_item_purchasable(item_id):
		return false
	var item: Dictionary = EBItemCatalog.get_item(item_id)
	var cost: int = int(item["cost"])
	if gold < cost:
		return false
	gold -= cost
	owned_items.append(item_id)
	return true

## Sale value is retained on repurchase and doubled after mastery.
func sell_value(item_id: String) -> int:
	var item: Dictionary = EBItemCatalog.get_item(item_id)
	if item.is_empty():
		return 0
	# Multiplying by 0.35 turns some exact halves (1350 -> 472.5) into 472.499...
	var base := roundi(float(item["cost"]) * 35.0 / 100.0)
	return base * 2 if is_mastered(item_id) else base

func sell_item(item_id: String) -> bool:
	if not owned_items.has(item_id) or equipped.values().has(item_id) or _stored_kit.values().has(item_id):
		return false
	var value := sell_value(item_id)
	if value <= 0:
		return false
	gold += value
	owned_items.erase(item_id)
	return true

func equip_item(item_id: String) -> bool:
	# Dark gear cannot be unequipped during Negative Bloodlines!
	if is_negative_bloodline():
		return false
	if not owned_items.has(item_id):
		return false
	var item: Dictionary = EBItemCatalog.get_item(item_id)
	if item.is_empty():
		return false
	equipped[int(item["slot"])] = item_id
	current_hp = mini(current_hp, get_max_hp())
	return true

## Compare candidate item against currently equipped item in the same slot.
func compare_item(item_id: String) -> Dictionary:
	var cand: Dictionary = EBItemCatalog.get_item(item_id)
	if cand.is_empty():
		return {}
	var cur_id: String = String(equipped.get(int(cand["slot"]), ""))
	var cur: Dictionary = EBItemCatalog.get_item(cur_id)
	return {
		"attack_delta": int(cand["attack"]) - int(cur.get("attack", 0)),
		"shield_delta": int(cand["shield"]) - int(cur.get("shield", 0)),
		"health_delta": int(cand["health"]) - int(cur.get("health", 0)),
		"magic_delta": int(cand["magic"]) - int(cur.get("magic", 0)),
	}

## Only the remaining mastery XP is priced.
func instant_master_cost(item_id: String) -> int:
	if is_mastered(item_id):
		return 0
	var need: int = required_mastery_xp(item_id)
	var rem: int = maxi(0, need - int(item_xp.get(item_id, 0)))
	return maxi(100, rem * 4)

func instant_master_item(item_id: String) -> bool:
	if not owned_items.has(item_id) or is_mastered(item_id):
		return false
	var cost: int = instant_master_cost(item_id)
	if cost <= 0 or gold < cost:
		return false
	var absorbed := _absorb_mastery_xp(item_id, required_mastery_xp(item_id))
	if absorbed <= 0:
		return false
	gold -= cost
	_add_character_xp(absorbed)
	return true

## Advance to next Bloodline (positive increments +1; negative decrements -1 down to -10!).
func advance_bloodline(defeated_god_king: bool) -> void:
	var previous := bloodline
	if is_negative_bloodline():
		# A borrowed kit must not inflate the main king's level or earn
		# his unlock. Losing a watch never advances the negative ladder.
		if not defeated_god_king:
			current_hp = get_max_hp()
			return
		bloodline = maxi(MIN_BLOODLINE, bloodline - 1)
		if bloodline == MIN_BLOODLINE:
			dark_gear_unlocked = true
	else:
		if defeated_god_king:
			god_king_kills += 1
			unlocked_store_items["wpn_endless_blade"] = true
		elif not names_restored:
			return_seen = true
		bloodline += 1
	reset_castle_run(bloodline != previous)

## Restart the castle without resetting the character.
func restart_bloodline_1() -> void:
	var was_neg: bool = is_negative_bloodline()
	bloodline = 1
	if was_neg:
		# Strip the loan, returning to the actual positive-cycle kit. Old
		# saves predating the loan ledger fall back to their starter set.
		var starter: Dictionary = EBItemCatalog.starter_loadout()
		for slot in starter.keys():
			var eq_id := str(_stored_kit.get(str(slot), ""))
			equipped[slot] = eq_id if owned_items.has(eq_id) else starter[slot]
			if not owned_items.has(equipped[slot]):
				owned_items.append(equipped[slot])
		_stored_kit.clear()
		# A mode toggle is not a fresh source of previously looted gold.
		for key in ["opened_chests", "picked_loot"]:
			for id in _stored_loot.get(key, []):
				if not castle_state[key].has(id):
					castle_state[key].append(id)
		_stored_loot.clear()
	reset_castle_run()

## An explicit choice, never a consequence of losing a training fight.
func enter_negative_bloodline() -> void:
	if is_negative_bloodline():
		return
	for slot in equipped:
		_stored_kit[str(slot)] = equipped[slot]
	for key in ["opened_chests", "picked_loot"]:
		_stored_loot[key] = castle_state[key].duplicate()
	bloodline = -1
	equipped = EBItemCatalog.dark_gear_loadout()
	reset_castle_run()

## Start a new cycle with permanent stats but a fresh inventory and mastery ledger.
func start_new_game_plus() -> void:
	ng_plus_level += 1
	ng_plus_gear_unlocked = true
	gold = 0
	potions = 2
	bloodline = 1
	_stored_kit.clear()
	_stored_loot.clear()
	names_restored = false
	pledged = false
	gatekeeper_known = false
	return_seen = false
	king_met = false
	altar_seen = false
	vault_opened = false
	mech_seen = false
	blade_forged = false
	# Older saves may record the kill without a separate shop unlock.
	if god_king_kills > 0:
		unlocked_store_items["wpn_endless_blade"] = true
	god_king_kills = 0
	deathless_killed = {"kuero": false, "gortoel": false, "ealoseum": false}
	owned_items.clear()
	equipped = EBItemCatalog.starter_loadout()
	for id in equipped.values():
		owned_items.append(id)
	item_xp.clear()
	mastered_items.clear()
	reset_castle_run(true)

func has_endless_blade() -> bool:
	return owned_items.has("wpn_endless_blade") or String(equipped.get(EBTypes.EquipSlot.WEAPON, "")) == "wpn_endless_blade"

func all_deathless_defeated() -> bool:
	return (
		bool(deathless_killed.get("kuero", false))
		and bool(deathless_killed.get("gortoel", false))
		and bool(deathless_killed.get("ealoseum", false))
	)

func can_forge_blade() -> bool:
	var wins: Array = castle_state.defeated_rooms
	return not is_negative_bloodline() and not blade_forged and not has_endless_blade() \
		and is_item_purchasable("wpn_endless_blade") and wins.has("enc_bell_high") and wins.has("enc_cistern")

func open_seals() -> bool:
	if is_negative_bloodline() or bool(castle_state.altar_unlocked):
		return false
	# Victory unlocks the recipe and the shop, not the door. Two route
	# relics are an alternative to saving the full shop price.
	if can_forge_blade():
		owned_items.append("wpn_endless_blade")
		blade_forged = true
	if not has_endless_blade():
		return false
	castle_state.altar_unlocked = true
	return true

## Commit a seal and its unique reward as one transaction with victory.
## Selling the first drop leaves a buyback, not another free drop.
func claim_seal(enemy: Dictionary, rewards: Dictionary) -> Dictionary:
	var key := str(enemy.get("deathless_key", ""))
	if not deathless_killed.has(key):
		return rewards
	var result := rewards.duplicate()
	if deathless_killed[key] or unlocked_store_items.get(str(enemy.drop_item), false):
		result.drop_item = ""
	deathless_killed[key] = true
	return result

func to_dict() -> Dictionary:
	var eq_str: Dictionary = {}
	for k in equipped.keys():
		eq_str[str(k)] = equipped[k]
	return {
		"schema": 1,
		"preferences": preferences.duplicate(),
		"journal": journal.duplicate(true),
		"slot_name": slot_name,
		"level": level,
		"char_xp": char_xp,
		"skill_points": skill_points,
		"stat_health": stat_health,
		"stat_attack": stat_attack,
		"stat_shield": stat_shield,
		"stat_magic": stat_magic,
		"current_hp": current_hp,
		"gold": gold,
		"potions": potions,
		"bloodline": bloodline,
		"ng_plus_level": ng_plus_level,
		"god_king_kills": god_king_kills,
		"restat_count": restat_count,
		"dark_gear_unlocked": dark_gear_unlocked,
		"ng_plus_gear_unlocked": ng_plus_gear_unlocked,
		"deathless_killed": deathless_killed.duplicate(true),
		"prologue_completed": prologue_completed,
		"pledged": pledged,
		"gatekeeper_known": gatekeeper_known,
		"return_seen": return_seen,
		"king_met": king_met,
		"altar_seen": altar_seen,
		"vault_opened": vault_opened,
		"mech_seen": mech_seen,
		"names_restored": names_restored,
		"blade_forged": blade_forged,
		"stored_kit": _stored_kit.duplicate(),
		"stored_loot": _stored_loot.duplicate(true),
		"owned_items": owned_items.duplicate(),
		"equipped": eq_str,
		"item_xp": item_xp.duplicate(true),
		"mastered_items": mastered_items.duplicate(true),
		"unlocked_store_items": unlocked_store_items.duplicate(true),
		"castle_state": castle_state.duplicate(true),
	}

func from_dict(d: Dictionary) -> void:
	# Use fresh defaults for fields absent in older or partial saves.
	reset_new_character()
	if d.get("journal") is Dictionary:
		journal = _journal_copy(d.journal)
	var options := _saved_dict(d, "preferences")
	for key in SETTINGS:
		if options.get(key) is bool and SETTINGS[key] is bool:
			preferences[key] = options[key]
		elif SETTINGS[key] is int and (options.get(key) is float or options.get(key) is int):
			preferences[key] = _saved_int(options[key], SETTINGS[key], 0, 100)
	if d.get("slot_name") is String and valid_name(d.slot_name):
		slot_name = d.slot_name
	level = _saved_int(d.get("level"), level, 1)
	char_xp = _saved_int(d.get("char_xp"), 0, 0, xp_for_next_level() - 1)
	skill_points = _saved_int(d.get("skill_points"), 0)
	stat_health = _saved_int(d.get("stat_health"), stat_health, stat_health)
	stat_attack = _saved_int(d.get("stat_attack"), stat_attack, stat_attack)
	stat_shield = _saved_int(d.get("stat_shield"), stat_shield, stat_shield)
	stat_magic = _saved_int(d.get("stat_magic"), stat_magic, stat_magic)
	gold = _saved_int(d.get("gold"), gold, 0, MAX_EXACT_INTEGER)
	potions = _saved_int(d.get("potions"), potions)
	bloodline = _saved_int(d.get("bloodline"), 1, MIN_BLOODLINE)
	if bloodline == 0:
		bloodline = 1
	ng_plus_level = _saved_int(d.get("ng_plus_level"), 0)
	god_king_kills = _saved_int(d.get("god_king_kills"), 0)
	restat_count = _saved_int(d.get("restat_count"), 0)
	dark_gear_unlocked = bloodline == MIN_BLOODLINE or is_same(d.get("dark_gear_unlocked"), true)
	ng_plus_gear_unlocked = ng_plus_level > 0 or is_same(d.get("ng_plus_gear_unlocked"), true)
	prologue_completed = is_same(d.get("prologue_completed"), true)
	pledged = is_same(d.get("pledged"), true)
	names_restored = is_same(d.get("names_restored"), true)
	blade_forged = is_same(d.get("blade_forged"), true)
	var killed := _saved_dict(d, "deathless_killed")
	for key in deathless_killed:
		deathless_killed[key] = is_same(killed.get(key), true)
	_restore_checkpoint(_saved_dict(d, "castle_state"))
	# Only infer past chapters when migrating a slot. The cycle number
	# can later be reset or go negative without erasing a seen scene.
	var past_gate: bool = not is_negative_bloodline() and ("enc_dark_knight" in castle_state.defeated_rooms or bloodline > 1)
	gatekeeper_known = is_same(d.get("gatekeeper_known", past_gate or pledged or god_king_kills > 0 or names_restored), true)
	return_seen = is_same(d.get("return_seen", bloodline > god_king_kills + 1), true)
	king_met = is_same(d.get("king_met", pledged or return_seen or god_king_kills > 0 or names_restored), true)
	altar_seen = is_same(d.get("altar_seen", castle_state.get("altar_unlocked", false)), true)
	vault_opened = is_same(d.get("vault_opened", all_deathless_defeated()), true)
	mech_seen = is_same(d.get("mech_seen", names_restored), true)

	if d.get("owned_items") is Array:
		owned_items.clear()
		for id in d["owned_items"]:
			if id is String and not EBItemCatalog.get_item(id).is_empty() and not owned_items.has(id):
				owned_items.append(id)
	if is_negative_bloodline():
		# The loaned set is mandatory, independent of the serialized loadout.
		equipped = EBItemCatalog.dark_gear_loadout()
		var kit := _saved_dict(d, "stored_kit")
		for slot in equipped:
			var id: Variant = kit.get(str(slot))
			if id is String and owned_items.has(id) and EBItemCatalog.get_item(id).get("slot") == slot:
				_stored_kit[str(slot)] = id
		var loot := _saved_dict(d, "stored_loot")
		for key in ["opened_chests", "picked_loot"]:
			if loot.get(key) is Array:
				_stored_loot[key] = loot[key].filter(func(id: Variant) -> bool: return id is String)
	else:
		var eq_raw := _saved_dict(d, "equipped")
		for slot in equipped:
			var id: Variant = eq_raw.get(str(slot), eq_raw.get(slot))
			if id is String and EBItemCatalog.get_item(id).get("slot") == slot:
				equipped[slot] = id
			if not owned_items.has(equipped[slot]):
				owned_items.append(equipped[slot])
	var max_hp := get_max_hp()
	current_hp = _saved_int(d.get("current_hp"), max_hp, 1, max_hp)

	# A sold item keeps its ledger. Reconcile older saves with just a full
	# bar or just the flag, without crediting the same mastery on the next hit.
	var xp := _saved_dict(d, "item_xp")
	var flags := _saved_dict(d, "mastered_items")
	var unlocks := _saved_dict(d, "unlocked_store_items")
	for id in EBItemCatalog.all_items():
		if is_same(unlocks.get(id), true):
			unlocked_store_items[id] = true
		var complete := is_same(flags.get(id), true)
		var value: Variant = xp.get(id)
		if not complete and not (value is float or value is int):
			continue
		var cap := required_mastery_xp(id)
		item_xp[id] = cap if complete else _saved_int(value, 0, 0, cap)
		if item_xp[id] == cap:
			mastered_items[id] = true

func _restore_checkpoint(saved: Dictionary) -> void:
	if saved.get("current_room") is String and not saved.current_room.is_empty():
		castle_state.current_room = saved.current_room
	castle_state.altar_unlocked = is_same(saved.get("altar_unlocked"), true)
	for key in ["defeated_rooms", "opened_chests", "picked_loot"]:
		if saved.get(key) is Array:
			for id in saved[key]:
				if id is String and not id.is_empty():
					castle_state[key].append(id)

## JSON numbers arrive as floats. Clamp before conversion to avoid int overflow.
static func _saved_int(value: Variant, fallback: int, minimum := 0, maximum := MAX_SAVED_COUNT) -> int:
	if value is int:
		return clampi(value, minimum, maximum)
	if value is float and is_finite(value):
		return int(clampf(value, minimum, maximum))
	return fallback

## Restore integer counters at any depth without knowing the journal's layout.
static func _journal_copy(value: Variant) -> Variant:
	if value is Dictionary:
		var result := {}
		for key in value:
			if key is String:
				result[key] = _journal_copy(value[key])
		return result
	if value is Array:
		return value.map(_journal_copy)
	if value is float and is_finite(value) and value == floorf(value) and absf(value) <= MAX_EXACT_INTEGER:
		return _saved_int(value, 0, -MAX_EXACT_INTEGER, MAX_EXACT_INTEGER)
	return value

static func _saved_dict(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key)
	return value.duplicate(true) if value is Dictionary else {}
