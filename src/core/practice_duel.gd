extends EBCombatEngine

## The inspector supplies a temporary kit and an opening exchange. All
## impacts, breaks and subsequent exchanges use the regular combat engine.
var kit := {}
var _stage := 1
var _sequence := 0
var _stepback := false
var _opening := true

## The setup card and the live duel use the same level curves and resistance
## roll. Returning a copy lets practice disable story choices safely.
static func opponent_for(profile: EBProgression, opponent: Dictionary, level: int) -> Dictionary:
	if level == opponent.level:
		var fixed := opponent.duplicate(true)
		fixed.max_hp = fixed.get("base_max_hp", fixed.max_hp)
		return fixed
	var rolls := RandomNumberGenerator.new()
	rolls.seed = 35
	return EBEnemyCatalog.build_enemy(opponent.id, profile.bloodline, profile.god_king_kills, profile.level, rolls, level)

static func opening_hp(max_hp: int, stage: int) -> int:
	return floori(max_hp * (4 - stage) / 3.0)

func configure(profile: EBProgression, opponent: Dictionary, options: Dictionary) -> void:
	_stage = clampi(options.stage, 1, 3)
	_sequence = clampi(options.chain_index, 0, opponent.chains.size() - 1)
	_stepback = options.stepback
	kit = profile.equipped.duplicate()
	for slot in kit:
		var item := EBItemCatalog.get_item(options.kit.get(slot, ""))
		if item.get("slot", -1) == slot:
			kit[slot] = item.id
	var hero := profile._stats_for_loadout(kit)
	hero.hp = hero.max_hp
	var selected := opponent_for(profile, opponent, options.level)
	# A practice fight never offers a story choice or changes the bloodline.
	selected.has_three_phases = false
	start_battle(hero, selected)

func start_battle(player_snapshot: Dictionary, enemy_def: Dictionary) -> void:
	_rng.seed = 3507
	super.start_battle(player_snapshot, enemy_def)
	_opening = true
	enemy_stage = _stage
	stage2_triggered = _stage >= 2
	stage3_triggered = _stage >= 3
	enemy_hp = opening_hp(enemy_max_hp, _stage)

func _begin_next_chain() -> void:
	if _opening:
		_opening = false
		_start_chain(enemy.chains[_sequence], _stepback)
	else:
		super._begin_next_chain()
