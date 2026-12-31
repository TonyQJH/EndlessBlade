class_name EBProgression
extends RefCounted

## Exact Infinity Blade I RPG progression, 1/5 equipment Mastery XP split,
## XP+ vs XPGain+, stat allocation (+60 HP / +1 Atk / +1 Shield / +10 Magic),
## exponential restat, Health Potions, Bloodlines, Negative Bloodlines (-1..-10),
## and New Game+ (2x mastery XP per NG+).

const BASE_HP: int = 300
const HP_PER_HEALTH_STAT: int = 60
const BASE_ATTACK: int = 5
const BASE_SHIELD: int = 5
const BASE_MAGIC: int = 1
const RESTAT_COSTS: Array[int] = [100000, 250000, 500000, 1000000, 2000000]

var slot_name: String = "Siris"
var level: int = 1
var char_xp: int = 0
var skill_points: int = 0

var stat_health: int = 5
var stat_attack: int = 5
var stat_shield: int = 5
var stat_magic: int = 2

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
	level = 1
	char_xp = 0
	skill_points = 0
	stat_health = 5
	stat_attack = 5
	stat_shield = 5
	stat_magic = 2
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
	owned_items.clear()
	equipped = EBItemCatalog.starter_loadout()
	for id in equipped.values():
		owned_items.append(id)
	item_xp.clear()
	mastered_items.clear()
	unlocked_store_items.clear()
	current_hp = get_max_hp()
	reset_castle_run()

func reset_castle_run() -> void:
	castle_state = {
		"current_room": "entry_gate",
		"defeated_rooms": [],
		"opened_chests": [],
		"picked_loot": [],
		"altar_unlocked": false,
	}
	current_hp = get_max_hp()

## Are we currently locked inside Negative Bloodlines (-1 .. -10)?
func is_negative_bloodline() -> bool:
	return bloodline < 0

## Required XP to master an item doubles with each New Game+ cycle!
func required_mastery_xp(item_id: String) -> int:
	var item: Dictionary = EBItemCatalog.get_item(item_id)
	var base: int = maxi(100, int(item.get("mastery_xp", 1000)))
	var mult: int = int(pow(2.0, float(ng_plus_level)))
	return base * mult

func is_mastered(item_id: String) -> bool:
	return bool(mastered_items.get(item_id, false))

func xp_for_next_level() -> int:
	return 1000 + (level - 1) * 450

func get_effective_stats() -> Dictionary:
	var h: int = stat_health
	var a: int = stat_attack
	var s: int = stat_shield
	var m: int = stat_magic
	var el: int = EBTypes.Element.NONE
	var el_pow: int = 0
	var resists: Array = []
	var spells: Array = []
	var bonuses: Dictionary = {}

	for slot in equipped.keys():
		var item: Dictionary = EBItemCatalog.get_item(String(equipped[slot]))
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
			spells.append(sp)
		var item_bonuses: Dictionary = item["bonuses"]
		for btype in item_bonuses.keys():
			bonuses[btype] = int(bonuses.get(btype, 0)) + int(item_bonuses[btype])

	return {
		"level": level,
		"max_hp": BASE_HP + h * HP_PER_HEALTH_STAT,
		"hp": clampi(current_hp, 1, BASE_HP + h * HP_PER_HEALTH_STAT),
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

## Exact IB1 post-battle reward settlement:
## - XP+ multiplies fixed base monster XP
## - XPGain+ multiplies combat bonus XP
## - Total XP splits evenly (1/5) across the 5 equipped slots
## - ONLY XP actually absorbed into unmastered items advances character XP!
func apply_battle_rewards(rewards: Dictionary) -> Dictionary:
	var xp_plus: int = get_bonus_tier(EBTypes.BonusType.XP)
	var xp_gain: int = get_bonus_tier(EBTypes.BonusType.XP_GAIN)
	var gold_plus: int = get_bonus_tier(EBTypes.BonusType.GOLD)

	var base_xp: int = int(round(float(rewards["base_xp"]) * (1.0 + float(xp_plus) * 0.20)))
	var bonus_xp: int = int(round(float(rewards["bonus_xp_total"]) * (1.0 + float(xp_gain) * 0.50)))
	var total_xp: int = base_xp + bonus_xp
	var share_per_slot: int = int(floor(float(total_xp) / 5.0))

	var gained_char_xp: int = 0
	var newly_mastered: Array[String] = []

	for slot in [
		EBTypes.EquipSlot.WEAPON, EBTypes.EquipSlot.SHIELD,
		EBTypes.EquipSlot.HELM, EBTypes.EquipSlot.ARMOR, EBTypes.EquipSlot.RING,
	]:
		var id: String = String(equipped.get(slot, ""))
		if id.is_empty() or is_mastered(id):
			continue
		var need: int = required_mastery_xp(id)
		var cur: int = int(item_xp.get(id, 0))
		var absorbed: int = mini(share_per_slot, maxi(0, need - cur))
		item_xp[id] = cur + absorbed
		gained_char_xp += absorbed
		if int(item_xp[id]) >= need:
			mastered_items[id] = true
			skill_points += 1
			newly_mastered.append(id)

	var levels_gained: int = _add_character_xp(gained_char_xp)

	var earned_gold: int = int(round(float(rewards["base_gold"]) * (1.0 + float(gold_plus) * 0.25)))
	gold += earned_gold

	var dropped: String = String(rewards.get("drop_item", ""))
	if not dropped.is_empty():
		unlocked_store_items[dropped] = true
		if not owned_items.has(dropped):
			owned_items.append(dropped)

	return {
		"total_xp_pool": total_xp,
		"char_xp_gained": gained_char_xp,
		"levels_gained": levels_gained,
		"newly_mastered": newly_mastered,
		"gold_gained": earned_gold,
		"dropped_item": dropped,
	}

func _add_character_xp(amount: int) -> int:
	if amount <= 0:
		return 0
	char_xp += amount
	var gained: int = 0
	while char_xp >= xp_for_next_level():
		char_xp -= xp_for_next_level()
		level += 1
		skill_points += 2
		current_hp = get_max_hp()
		gained += 1
	return gained

func allocate_stat(stat_key: String) -> bool:
	if skill_points <= 0:
		return false
	match stat_key:
		"health":
			stat_health += 1
			current_hp = mini(get_max_hp(), current_hp + HP_PER_HEALTH_STAT)
		"attack": stat_attack += 1
		"shield": stat_shield += 1
		"magic": stat_magic += 1
		_: return false
	skill_points -= 1
	return true

func restat_cost() -> int:
	if restat_count < RESTAT_COSTS.size():
		return RESTAT_COSTS[restat_count]
	return RESTAT_COSTS[RESTAT_COSTS.size() - 1] * int(pow(2.0, float(restat_count - RESTAT_COSTS.size() + 1)))

## Official IB1 Redistribute Stat Points (100k -> 250k -> 500k -> 1M -> 2M -> x2...).
func redistribute_stats() -> bool:
	var cost: int = restat_cost()
	if gold < cost:
		return false
	gold -= cost
	restat_count += 1
	var refund: int = (stat_health - 5) + (stat_attack - 5) + (stat_shield - 5) + (stat_magic - 2)
	stat_health = 5
	stat_attack = 5
	stat_shield = 5
	stat_magic = 2
	skill_points += maxi(0, refund)
	current_hp = mini(current_hp, get_max_hp())
	return true

## Non-combat Health Potion usage (cannot be drunk mid-battle in IB1!).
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

## Mastered items double in sell value (official IB1 manual!).
func sell_value(item_id: String) -> int:
	var item: Dictionary = EBItemCatalog.get_item(item_id)
	if item.is_empty():
		return 0
	var base: int = int(round(float(item["cost"]) * 0.35))
	return base * 2 if is_mastered(item_id) else base

func sell_item(item_id: String) -> bool:
	if not owned_items.has(item_id):
		return false
	# Cannot sell currently equipped item
	for eq in equipped.values():
		if String(eq) == item_id:
			return false
	gold += sell_value(item_id)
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

## Official IB1 '^' button: instantly master an owned item using gold!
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
	if gold < cost:
		return false
	gold -= cost
	var need: int = required_mastery_xp(item_id)
	var rem: int = maxi(0, need - int(item_xp.get(item_id, 0)))
	item_xp[item_id] = need
	mastered_items[item_id] = true
	skill_points += 1
	_add_character_xp(rem)
	return true

## Advance to next Bloodline (positive increments +1; negative decrements -1 down to -10!).
func advance_bloodline(defeated_god_king: bool) -> void:
	if defeated_god_king:
		god_king_kills += 1
		unlocked_store_items["wpn_endless_blade"] = true
	if is_negative_bloodline():
		bloodline -= 1
		if bloodline <= -10:
			dark_gear_unlocked = true
	else:
		bloodline += 1
	reset_castle_run()

## Official IB1 "Restart Bloodline 1": keep ALL XP, level, gear & gold; reset castle to BL 1.
func restart_bloodline_1() -> void:
	var was_neg: bool = is_negative_bloodline()
	bloodline = 1
	if was_neg:
		# Strip temporary un-owned Dark gear when returning to positive bloodlines
		var starter: Dictionary = EBItemCatalog.starter_loadout()
		for slot in starter.keys():
			var eq_id: String = String(equipped.get(slot, ""))
			if not owned_items.has(eq_id):
				equipped[slot] = starter[slot]
				if not owned_items.has(starter[slot]):
					owned_items.append(starter[slot])
	reset_castle_run()

## Secret Negative Bloodline trigger: lose to Dark Knight in tutorial -> Bloodline -1 with locked Dark Gear!
func enter_negative_bloodline() -> void:
	bloodline = -1
	equipped = EBItemCatalog.dark_gear_loadout()
	reset_castle_run()

## Official IB1 New Game+: retain level & ALL skill points, wipe gold & gear,
## reset all item mastery XP (and double required XP!), unlock NG+ exclusive tech gear!
func start_new_game_plus() -> void:
	ng_plus_level += 1
	ng_plus_gear_unlocked = true
	gold = 0
	potions = 2
	bloodline = 1
	god_king_kills = 0
	deathless_killed = {"kuero": false, "gortoel": false, "ealoseum": false}
	owned_items.clear()
	equipped = EBItemCatalog.starter_loadout()
	for id in equipped.values():
		owned_items.append(id)
	item_xp.clear()
	mastered_items.clear()
	reset_castle_run()

func has_endless_blade() -> bool:
	return owned_items.has("wpn_endless_blade") or String(equipped.get(EBTypes.EquipSlot.WEAPON, "")) == "wpn_endless_blade"

func all_deathless_defeated() -> bool:
	return (
		bool(deathless_killed.get("kuero", false))
		and bool(deathless_killed.get("gortoel", false))
		and bool(deathless_killed.get("ealoseum", false))
	)

func to_dict() -> Dictionary:
	var eq_str: Dictionary = {}
	for k in equipped.keys():
		eq_str[str(k)] = equipped[k]
	return {
		"schema": 1,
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
		"owned_items": owned_items.duplicate(),
		"equipped": eq_str,
		"item_xp": item_xp.duplicate(true),
		"mastered_items": mastered_items.duplicate(true),
		"unlocked_store_items": unlocked_store_items.duplicate(true),
		"castle_state": castle_state.duplicate(true),
	}

func from_dict(d: Dictionary) -> void:
	slot_name = String(d.get("slot_name", "Siris"))
	level = int(d.get("level", 1))
	char_xp = int(d.get("char_xp", 0))
	skill_points = int(d.get("skill_points", 0))
	stat_health = int(d.get("stat_health", 5))
	stat_attack = int(d.get("stat_attack", 5))
	stat_shield = int(d.get("stat_shield", 5))
	stat_magic = int(d.get("stat_magic", 2))
	current_hp = int(d.get("current_hp", get_max_hp()))
	gold = int(d.get("gold", 0))
	potions = int(d.get("potions", 0))
	bloodline = int(d.get("bloodline", 1))
	ng_plus_level = int(d.get("ng_plus_level", 0))
	god_king_kills = int(d.get("god_king_kills", 0))
	restat_count = int(d.get("restat_count", 0))
	dark_gear_unlocked = bool(d.get("dark_gear_unlocked", false))
	ng_plus_gear_unlocked = bool(d.get("ng_plus_gear_unlocked", false))
	deathless_killed = d.get("deathless_killed", {"kuero": false, "gortoel": false, "ealoseum": false}).duplicate(true)
	prologue_completed = bool(d.get("prologue_completed", false))
	owned_items.clear()
	for id in d.get("owned_items", []):
		owned_items.append(String(id))
	equipped.clear()
	var eq_raw: Dictionary = d.get("equipped", {})
	for k in eq_raw.keys():
		equipped[int(k)] = String(eq_raw[k])
	item_xp = d.get("item_xp", {}).duplicate(true)
	mastered_items = d.get("mastered_items", {}).duplicate(true)
	unlocked_store_items = d.get("unlocked_store_items", {}).duplicate(true)
	castle_state = d.get("castle_state", {}).duplicate(true)
