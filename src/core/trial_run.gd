extends RefCounted

## One in-memory watch. Only a won duel advances the route or relights the forge.
const Elements := preload("res://src/core/element_rules.gd")
const E := EBTypes.Element
const S := EBTypes.EquipSlot
const Phase := EBTypes.CombatPhase
const GOAL := 20
const MEND_COST := 2
const STOKE_BONUS := 2
const STOKE_PERCENT := 25
const HP_PER_POINT := EBProgression.HP_PER_HEALTH_STAT

# First circuit: all ordinary profiles, no boss, story lock or repeat.
# The next circuit offsets both the edge and hazard independently.
const WATCH := [
	"iron_guard", "horned_guardian", "brute", "assassin", "feral_troll",
	"hedge_knight", "rookbane", "warden", "shadow_reaver", "iron_golem",
	"cavalier", "wood_jester", "frost_paladin", "plated_sorok", "executioner",
	"rogue_knight", "plated_golem", "knight_templar", "marrow_fiend", "sun_champion",
	"skeleton_knight", "blood_sentinel", "venom_paladin", "void_stalker", "storm_paladin",
	"iron_warden", "inferno_paladin", "stone_titan",
	"wick_keeper", "sluice_diver", "bone_fisher", "bell_founder", "tide_bearer",
	"stone_scribe", "mute_cantor",
]
const EDGES := [E.ICE, E.FIRE, E.SHOCK, E.POISON, E.DARK, E.LIGHT, E.DRAIN]
enum Risk { LESSON, RETURN, FINISH, ENDURANCE, OPENER }
const PAYOUT := [3, 4, 5, 4, 5]
const GEAR := {
	S.WEAPON: ["wpn_steel_edge", "wpn_ember", "wpn_viper_fang", "wpn_glacier", "wpn_storm_edge",
		"wpn_crimson_cleaver", "wpn_shadow_fang", "wpn_dawn_blade", "wpn_frost_king",
		"wpn_thunder_god", "wpn_plague_lord", "wpn_abyss_reaver", "wpn_radiant_justice"],
	S.SHIELD: ["shd_iron_guard", "shd_osseous", "shd_storm_kite", "shd_eclipse_ward",
		"shd_glacial_wall", "shd_paladin_aegis", "shd_blood_barrier", "shd_vanguard"],
	S.ARMOR: ["arm_leather", "arm_bronze", "arm_iron", "arm_plate", "arm_adamant", "arm_helio", "arm_night"],
}

# A trial ticket is single-use, even if a regular pause/restart handler is
# invoked by mistake. All moves, damage and outcomes belong to the engine.
class TrialDuel:
	extends EBCombatEngine

	func start_battle(player_snapshot: Dictionary, enemy_def: Dictionary) -> void:
		if not _initial_player.is_empty():
			return
		super.start_battle(player_snapshot, enemy_def)
		player_magic_stat = 0

	func restart_battle() -> void:
		pass

	func transition_follow_up_enemy(_next_enemy_def: Dictionary) -> void:
		pass

var _duel: EBCombatEngine
var _kit := {}
var kit: Dictionary:
	get: return _kit.duplicate()
var wins := 0
var round_number: int:
	get: return wins + 1
var hp := 0
var ended: bool:
	get: return hp <= 0
var fighting: bool:
	get: return _duel != null
var embers := 0
var prepared := false
var stoked := false
var last_result := {}

func _init() -> void:
	reset()

func reset() -> bool:
	if fighting or not ended:
		return false
	wins = 0
	embers = 4
	prepared = false
	stoked = false
	last_result = {}
	_kit = {S.HELM: "hlm_iron_pot"}
	for slot in GEAR:
		_kit[slot] = GEAR[slot][0]
	hp = stats().max_hp
	return true

func stats() -> Dictionary:
	return _stats_for(_kit)

# A fixed unarmed body, not a character snapshot. No rings, spell charges,
# passive drops or mastery. The rig and the numbers use the same catalog IDs.
func _stats_for(loadout: Dictionary) -> Dictionary:
	var blade := EBItemCatalog.get_item(loadout[S.WEAPON])
	var p := {"hp": hp, "max_hp": 600, "attack": 10, "shield": 10, "level": 1,
		"element": blade.element, "element_power": blade.element_power, "resistances": [],
		"magic": 0, "magic_charge": 0.0, "spells": []}
	for id in loadout.values():
		var item := EBItemCatalog.get_item(id)
		p.max_hp += item.health * HP_PER_POINT
		p.attack += item.attack
		p.shield += item.shield
		p.resistances.append_array(item.resistances)
	return p

func _can_spend(cost: int) -> bool:
	return not fighting and not ended and not prepared and embers >= cost

func offer(slot: int) -> Dictionary:
	if not GEAR.has(slot):
		return {}
	var ladder: Array = GEAR[slot]
	var rank := ladder.find(_kit[slot])
	if rank < 0 or rank + 1 >= ladder.size():
		return {}
	var cost := rank + (3 if slot == S.SHIELD else 4)
	var draft := kit
	draft[slot] = ladder[rank + 1]
	var after := _stats_for(draft)
	# A larger coat raises current health by its added capacity only.
	after.hp += after.max_hp - stats().max_hp
	return {"id": draft[slot], "cost": cost, "after": after, "available": _can_spend(cost)}

func upgrade(slot: int) -> bool:
	var quote := offer(slot)
	if not quote.get("available", false):
		return false
	_kit[slot] = quote.id
	hp = quote.after.hp
	embers -= quote.cost
	prepared = true
	return true

func mend_amount() -> int:
	var capacity: int = stats().max_hp
	return mini(capacity - hp, roundi(capacity * 0.25)) if not ended else 0

func can_mend() -> bool:
	return _can_spend(MEND_COST) and mend_amount() > 0

func mend() -> bool:
	if not can_mend():
		return false
	hp += mend_amount()
	embers -= MEND_COST
	prepared = true
	return true

func set_stoked(value: bool) -> bool:
	if fighting or ended or wins == 0 or value == stoked:
		return false
	stoked = value
	return true

func _risk() -> int:
	return Risk.LESSON if wins == 0 else 1 + (wins - 1 + _circuit()) % (Risk.size() - 1)

func _circuit() -> int:
	@warning_ignore("integer_division")
	return wins / WATCH.size()

func _income() -> int:
	return PAYOUT[_risk()] + (STOKE_BONUS if stoked else 0)

func _opponent() -> Dictionary:
	var foe := EBEnemyCatalog.build_enemy(WATCH[wins % WATCH.size()], 1, 0, 1, null, round_number)
	foe.gold_reward = 0
	foe.xp_reward = 0
	foe.element = EDGES[(wins + _circuit()) % EDGES.size()]
	if not foe.resistances.has(foe.element):
		foe.resistances.append(foe.element)
	var risk := _risk()
	if risk == Risk.LESSON:
		foe.chains = [foe.chains[0]] # Three blockable cuts; no bash on the first watch.
	elif risk == Risk.ENDURANCE:
		foe.max_hp = roundi(foe.max_hp * 1.2)
	if stoked:
		foe.attack = roundi(foe.attack * (1.0 + STOKE_PERCENT / 100.0))
	for chain: Array in foe.chains:
		for i in chain.size():
			var move: Dictionary = chain[i]
			# Hands, feet and the engine's optional stepback stay physical.
			if Elements.weapon_contact(move):
				move.element = foe.element
			if risk == Risk.LESSON:
				move.windup *= 1.35
			elif risk == Risk.RETURN and i == 1:
				move.windup *= 0.85
			elif risk == Risk.FINISH and i == chain.size() - 1:
				move.damage_mult *= 1.25
			elif risk == Risk.OPENER and i == 0:
				move.damage_mult *= 1.2
	return foe

## The heaviest weapon strike, not a fictitious 1x attack. The preview is
## disposable; even deep changes to it cannot edit the pending duel.
func preview() -> Dictionary:
	if ended:
		return {}
	var foe := _opponent()
	var p := stats()
	var heavy := {}
	for chain in foe.chains:
		for move: Dictionary in chain:
			if Elements.weapon_contact(move) and move.damage_mult > heavy.get("damage_mult", 0.0):
				heavy = move
	return {"enemy": foe, "player": p, "risk": _risk(), "income": _income(),
		"strike": Elements.weapon(p.element, p.element_power, foe),
		"direct": Elements.incoming(foe, heavy, p.shield, p.resistances, false),
		"guard": Elements.incoming(foe, heavy, p.shield, p.resistances, true)}

func begin_duel() -> EBCombatEngine:
	if fighting or ended:
		return null
	_duel = TrialDuel.new(round_number)
	_duel.start_battle(stats(), _opponent())
	return _duel

func settle(duel: EBCombatEngine) -> bool:
	if not fighting or duel != _duel:
		return false
	match duel.phase:
		Phase.VICTORY:
			if duel.enemy_hp != 0 or duel.player_hp <= 0 or duel.player_hp > hp:
				return false
		Phase.DEFEAT:
			if duel.player_hp != 0:
				return false
		_:
			return false
	_finish(false)
	return true

func forfeit(duel: EBCombatEngine) -> bool:
	if not fighting or duel != _duel or duel.phase in [Phase.VICTORY, Phase.DEFEAT]:
		return false
	_finish(true)
	return true

func _finish(retreated: bool) -> void:
	var won := not retreated and _duel.phase == Phase.VICTORY
	var earned := _income() if won else 0
	last_result = {"retreated": retreated, "id": _duel.enemy.id, "name": _duel.enemy.name_zh,
		"earned": earned, "taken": _duel.stats.damage_taken, "dealt": _duel.stats.damage_dealt,
		"parries": _duel.stats.parries, "dodges": _duel.stats.dodges, "blocks": _duel.stats.blocks}
	hp = _duel.player_hp if won else 0
	_duel = null
	if won:
		wins += 1
		embers += earned
		prepared = false
		stoked = false
