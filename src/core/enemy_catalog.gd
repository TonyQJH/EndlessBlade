class_name EBEnemyCatalog
extends RefCounted

## Enemy archetypes, attack move tables, Bloodline scaling, and all 6 official
## Infinity Blade I Boss profiles (Dark Knight, God King, Kuero, Gortoel,
## Ealoseum, Zero Mech + Archarin).

static func make_move(
	dir: int,
	kind: int,
	windup: float,
	active: float = 0.22,
	recovery: float = 0.26,
	damage_mult: float = 1.0,
	dodge_safe: int = EBTypes.DodgeSide.EITHER,
	extra: Dictionary = {}
) -> Dictionary:
	var is_body: bool = kind == EBTypes.AttackKind.BASH or kind == EBTypes.AttackKind.KICK
	var is_giant: bool = kind == EBTypes.AttackKind.TITAN_SMASH
	var is_charge: bool = kind == EBTypes.AttackKind.STEPBACK_CHARGE
	return {
		"dir": dir,
		"angle": EBTypes.dir_to_angle(dir),
		"kind": kind,
		"windup": windup,
		"active": active,
		"recovery": recovery,
		"damage_mult": damage_mult,
		"parryable": bool(extra.get("parryable", not is_body and not is_giant and not is_charge)),
		"blockable": bool(extra.get("blockable", not is_body and not is_charge)),
		"dodgeable": bool(extra.get("dodgeable", true)),
		"dodge_safe": dodge_safe,
		"clash_chance": float(extra.get("clash_chance", 0.28 if kind == EBTypes.AttackKind.SLASH else 0.0)),
		"stab_chance": float(extra.get("stab_chance", 1.0 if is_charge else 0.22)),
		"element": int(extra.get("element", EBTypes.Element.NONE)),
	}

static func _sword_shield_chains(speed: float, el: int = EBTypes.Element.NONE) -> Array:
	var w: float = 0.62 / speed
	return [
		[
			make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, w, 0.22, 0.24, 1.0, EBTypes.DodgeSide.RIGHT, {"element": el}),
			make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.SLASH, w * 0.92, 0.22, 0.26, 1.1, EBTypes.DodgeSide.LEFT, {"element": el}),
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.SLASH, w * 0.98, 0.22, 0.30, 1.25, EBTypes.DodgeSide.EITHER, {"element": el, "clash_chance": 0.45}),
		],
		[
			make_move(EBTypes.Dir8.DOWN_RIGHT, EBTypes.AttackKind.SLASH, w, 0.22, 0.22, 1.0, EBTypes.DodgeSide.RIGHT, {"element": el}),
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.BASH, w * 0.95, 0.24, 0.28, 1.35, EBTypes.DodgeSide.EITHER),
			make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.SLASH, w * 0.88, 0.22, 0.28, 1.2, EBTypes.DodgeSide.LEFT, {"element": el}),
		],
	]

static func _dual_blade_chains(speed: float, el: int = EBTypes.Element.NONE) -> Array:
	var w: float = 0.50 / speed
	return [
		[
			make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.SLASH, w, 0.20, 0.18, 0.85, EBTypes.DodgeSide.LEFT, {"element": el}),
			make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, w * 0.9, 0.20, 0.18, 0.9, EBTypes.DodgeSide.RIGHT, {"element": el}),
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.KICK, w * 0.95, 0.22, 0.22, 1.15, EBTypes.DodgeSide.EITHER),
			make_move(EBTypes.Dir8.UP_RIGHT, EBTypes.AttackKind.SLASH, w * 0.88, 0.20, 0.28, 1.25, EBTypes.DodgeSide.RIGHT, {"element": el, "clash_chance": 0.4}),
		],
	]

static func _polearm_chains(speed: float, el: int = EBTypes.Element.NONE) -> Array:
	var w: float = 0.58 / speed
	return [
		[
			make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, w, 0.22, 0.24, 1.05, EBTypes.DodgeSide.RIGHT, {"element": el}),
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.THRUST, w * 0.9, 0.20, 0.24, 1.15, EBTypes.DodgeSide.EITHER, {"element": el}),
			make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.SLASH, w * 0.92, 0.22, 0.28, 1.25, EBTypes.DodgeSide.LEFT, {"element": el}),
		],
	]

static func _heavy_shield_chains(speed: float, el: int = EBTypes.Element.NONE) -> Array:
	var w: float = 0.66 / speed
	return [
		[
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.BASH, w, 0.24, 0.26, 1.3, EBTypes.DodgeSide.EITHER),
			make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, w * 0.95, 0.22, 0.26, 1.25, EBTypes.DodgeSide.RIGHT, {"element": el, "dodgeable": false}),
			make_move(EBTypes.Dir8.DOWN_LEFT, EBTypes.AttackKind.SLASH, w * 0.92, 0.22, 0.30, 1.4, EBTypes.DodgeSide.LEFT, {"element": el, "clash_chance": 0.5}),
		],
	]

static func _giant_titan_chains(speed: float, el: int = EBTypes.Element.NONE, include_charge: bool = false) -> Array:
	var w: float = 0.74 / speed
	var chains: Array = [
		[
			# Official IB1 tip: 15-ft Titan smashes to right -> dodge right; smashes left -> dodge left!
			make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.TITAN_SMASH, w, 0.24, 0.32, 1.45, EBTypes.DodgeSide.RIGHT, {"element": el}),
			make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.TITAN_SMASH, w * 0.94, 0.24, 0.32, 1.5, EBTypes.DodgeSide.LEFT, {"element": el}),
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.TITAN_SMASH, w * 1.05, 0.26, 0.36, 1.65, EBTypes.DodgeSide.EITHER, {"element": el, "blockable": false}),
		],
	]
	if include_charge:
		chains.append([
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.STEPBACK_CHARGE, w * 1.05, 0.26, 0.34, 1.7, EBTypes.DodgeSide.EITHER, {"element": el, "stab_chance": 1.0}),
		])
	return chains

static func build_enemy(
	enemy_id: String,
	bloodline: int = 1,
	god_king_kills: int = 0,
	player_level: int = 1,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var bl_mag: int = maxi(1, absi(bloodline))
	var base_scale: int = maxi(1, bl_mag)
	var e: Dictionary = {}

	match enemy_id:
		"iron_guard":
			var lv: int = 1 + (base_scale - 1) * 5
			e = _pack(enemy_id, "锈甲卫兵", "Iron Guard", EBTypes.EnemyArchetype.SWORD_SHIELD, lv,
				220 + lv * 55, 16 + lv * 4, EBTypes.Element.NONE, [], _sword_shield_chains(0.95),
				120 + lv * 30, 180 + lv * 35, false, "#6e7480")
		"horned_guardian":
			var lv: int = 2 + (base_scale - 1) * 5
			e = _pack(enemy_id, "角盔守卫", "Horned Guardian", EBTypes.EnemyArchetype.POLEARM, lv,
				260 + lv * 60, 18 + lv * 4, EBTypes.Element.NONE, [], _polearm_chains(1.0),
				150 + lv * 32, 220 + lv * 40, false, "#7b6c5a")
		"assassin":
			var lv: int = 4 + (base_scale - 1) * 6
			e = _pack(enemy_id, "暗影刺客", "Assassin", EBTypes.EnemyArchetype.DUAL_BLADE, lv,
				290 + lv * 58, 20 + lv * 5, EBTypes.Element.POISON, [EBTypes.Element.POISON],
				_dual_blade_chains(1.12, EBTypes.Element.POISON),
				220 + lv * 40, 290 + lv * 45, false, "#36453e")
		"feral_troll":
			var lv: int = 6 + (base_scale - 1) * 6
			e = _pack(enemy_id, "狂暴巨魔", "Feral Troll", EBTypes.EnemyArchetype.GIANT_TITAN, lv,
				420 + lv * 82, 28 + lv * 6, EBTypes.Element.NONE, [EBTypes.Element.ICE],
				_giant_titan_chains(1.0),
				320 + lv * 50, 380 + lv * 55, false, "#5a5347")
		"iron_golem":
			var lv: int = 8 + (base_scale - 1) * 7
			e = _pack(enemy_id, "黑铁魔像", "Iron Golem", EBTypes.EnemyArchetype.GIANT_TITAN, lv,
				500 + lv * 88, 32 + lv * 6, EBTypes.Element.FIRE, [EBTypes.Element.FIRE],
				_giant_titan_chains(0.95, EBTypes.Element.FIRE),
				380 + lv * 58, 450 + lv * 62, false, "#5e504b")
		"inferno_paladin":
			var lv: int = 10 + (base_scale - 1) * 7
			e = _pack(enemy_id, "炼狱圣骑", "Inferno Paladin", EBTypes.EnemyArchetype.SWORD_SHIELD, lv,
				460 + lv * 75, 30 + lv * 6, EBTypes.Element.FIRE, [EBTypes.Element.FIRE],
				_sword_shield_chains(1.08, EBTypes.Element.FIRE),
				420 + lv * 60, 500 + lv * 65, false, "#8f3829")
		"the_dark_knight":
			var lv: int = 15 + (base_scale - 1) * 10
			e = _pack(enemy_id, "暗黑骑士", "The Dark Knight", EBTypes.EnemyArchetype.SWORD_SHIELD, lv,
				750 + lv * 95, 42 + lv * 7, EBTypes.Element.DARK, [EBTypes.Element.DARK],
				_sword_shield_chains(1.15, EBTypes.Element.DARK),
				900 + lv * 90, 950 + lv * 95, true, "#1c1a24")
			e["is_dark_knight"] = true
		"the_god_king":
			# Exact IB1 formula: Lv 50 * (kills + 1); Bloodline >= 2 gains Spectrum magic resistance!
			var lv: int = 50 * (god_king_kills + 1)
			var resists: Array = [EBTypes.Element.SPECTRUM] if (bloodline >= 2 or god_king_kills >= 1) else [EBTypes.Element.DARK]
			e = _pack(enemy_id, "不死之王", "The God King", EBTypes.EnemyArchetype.SWORD_SHIELD, lv,
				1800 + lv * 140, 65 + lv * 8, EBTypes.Element.LIGHT, resists,
				_sword_shield_chains(1.25, EBTypes.Element.LIGHT),
				3500 + lv * 180, 2600 + lv * 140, true, "#c9a042")
			e["is_god_king"] = true
			e["has_three_phases"] = true
			e["unlocks_on_kill"] = "wpn_endless_blade"
		"kuero":
			var lv: int = 150 + maxi(0, god_king_kills - 1) * 50
			e = _pack(enemy_id, "库埃罗", "Kuero", EBTypes.EnemyArchetype.DUAL_BLADE, lv,
				5200 + lv * 120, 140 + lv * 6, EBTypes.Element.FIRE,
				[EBTypes.Element.FIRE, EBTypes.Element.ICE],
				_dual_blade_chains(1.32, EBTypes.Element.FIRE),
				25000, 16000, true, "#8c2d2d")
			e["drop_item"] = "rng_dragoor_scale"
			e["deathless_key"] = "kuero"
		"gortoel":
			var lv: int = 200 + maxi(0, god_king_kills - 1) * 50
			e = _pack(enemy_id, "戈托尔", "Gortoel", EBTypes.EnemyArchetype.GIANT_TITAN, lv,
				7500 + lv * 135, 185 + lv * 6, EBTypes.Element.SHOCK,
				[EBTypes.Element.SHOCK, EBTypes.Element.POISON],
				_giant_titan_chains(1.18, EBTypes.Element.SHOCK),
				40000, 24000, true, "#4d5948")
			e["drop_item"] = "shd_dragoor_bone"
			e["deathless_key"] = "gortoel"
		"ealoseum":
			var lv: int = 250 + maxi(0, god_king_kills - 1) * 50
			e = _pack(enemy_id, "埃洛修姆", "Ealoseum", EBTypes.EnemyArchetype.HEAVY_SHIELD, lv,
				9600 + lv * 145, 220 + lv * 7, EBTypes.Element.DRAIN,
				[EBTypes.Element.SHOCK, EBTypes.Element.DARK, EBTypes.Element.LIGHT],
				_heavy_shield_chains(1.35, EBTypes.Element.DRAIN),
				65000, 36000, true, "#2f3c4f")
			e["drop_item"] = "wpn_dragoor_blade"
			e["deathless_key"] = "ealoseum"
		"zero_mech":
			var lv: int = 300 + maxi(0, god_king_kills - 1) * 50
			# Randomizes elemental resistances every single battle (authentic IB1!)
			var pool: Array = [
				EBTypes.Element.FIRE, EBTypes.Element.ICE, EBTypes.Element.SHOCK,
				EBTypes.Element.POISON, EBTypes.Element.LIGHT, EBTypes.Element.DARK,
			]
			var r: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
			if rng == null:
				r.randomize()
			var picked: Array = []
			for _i in range(3):
				var idx: int = r.randi_range(0, pool.size() - 1)
				picked.append(pool[idx])
				pool.remove_at(idx)
			e = _pack(enemy_id, "零号机甲", "Zero Mech", EBTypes.EnemyArchetype.GIANT_TITAN, lv,
				12500 + lv * 155, 260 + lv * 7, EBTypes.Element.DRAIN, picked,
				_giant_titan_chains(1.22, EBTypes.Element.DRAIN, true),
				120000, 55000, true, "#63788a")
			e["follow_up_enemy"] = "archarin"
		"archarin":
			# True final boss: mirrors player's level, dark damage, lower HP, seamless follow-up!
			var lv: int = maxi(1, player_level)
			var chains: Array = [
				[
					make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, 0.48, 0.20, 0.20, 1.1, EBTypes.DodgeSide.RIGHT, {"element": EBTypes.Element.DARK}),
					make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.KICK, 0.50, 0.22, 0.22, 1.25, EBTypes.DodgeSide.EITHER),
				],
				[
					make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.SLASH, 0.46, 0.20, 0.20, 1.1, EBTypes.DodgeSide.LEFT, {"element": EBTypes.Element.DARK}),
					make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.BASH, 0.48, 0.22, 0.24, 1.3, EBTypes.DodgeSide.EITHER),
				],
				[
					make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, 0.45, 0.20, 0.18, 1.05, EBTypes.DodgeSide.RIGHT, {"element": EBTypes.Element.DARK}),
					make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.SLASH, 0.45, 0.20, 0.18, 1.1, EBTypes.DodgeSide.LEFT, {"element": EBTypes.Element.DARK}),
					make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.SLASH, 0.48, 0.20, 0.26, 1.3, EBTypes.DodgeSide.EITHER, {"element": EBTypes.Element.DARK}),
				],
			]
			e = _pack(enemy_id, "先祖阿卡林", "Archarin", EBTypes.EnemyArchetype.SWORD_SHIELD, lv,
				maxi(1200, lv * 110), 90 + lv * 5, EBTypes.Element.DARK, [EBTypes.Element.DARK],
				chains, 180000, 80000, true, "#2e1f3a")
			e["is_true_final_boss"] = true
		_:
			return build_enemy("iron_guard", bloodline, god_king_kills, player_level, rng)

	return e

static func _pack(
	id: String,
	name_zh: String,
	name_en: String,
	archetype: int,
	level: int,
	max_hp: int,
	attack: int,
	element: int,
	resistances: Array,
	chains: Array,
	gold_reward: int,
	xp_reward: int,
	is_boss: bool,
	color: String
) -> Dictionary:
	return {
		"id": id,
		"name_zh": name_zh,
		"name_en": name_en,
		"archetype": archetype,
		"level": level,
		"max_hp": max_hp,
		"attack": attack,
		"element": element,
		"resistances": resistances,
		"chains": chains,
		"gold_reward": gold_reward,
		"xp_reward": xp_reward,
		"is_boss": is_boss,
		"color": color,
	}
