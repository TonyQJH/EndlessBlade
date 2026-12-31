class_name EBEnemyCatalog
extends RefCounted

## Combat profiles and attack families. Castle placement is defined in
## EBCastleMap; having a profile here does not open a story encounter.
const Motion := preload("res://src/core/duel_motion.gd")

static func all_standard_enemy_ids() -> Array[String]:
	return [
		"iron_guard", "hedge_knight", "cavalier", "rogue_knight", "knight_templar", "warden",
		"inferno_paladin", "frost_paladin", "storm_paladin", "venom_paladin",
		"sun_champion", "skeleton_knight",
		"assassin", "wood_jester", "marrow_fiend", "shadow_reaver", "void_stalker",
		"horned_guardian", "rookbane", "plated_sorok", "blood_sentinel",
		"brute", "executioner", "iron_warden",
		"feral_troll", "iron_golem", "plated_golem", "stone_titan",
	]

static func all_boss_ids() -> Array[String]:
	return ["the_dark_knight", "the_god_king", "kuero", "gortoel", "ealoseum", "zero_mech", "archarin"]

static func weaknesses(enemy: Dictionary) -> Array[int]:
	var result: Array[int] = []
	for el in range(EBTypes.Element.FIRE, EBTypes.Element.DARK + 1):
		if EBTypes.element_strong_against(el, enemy.element) and not EBTypes.element_is_resisted(el, enemy.resistances):
			result.append(el)
	return result

static func allows_stepback(chain: Array, stage: int) -> bool:
	return stage > 1 and chain.size() >= 2 and chain[0].kind != EBTypes.AttackKind.STEPBACK_CHARGE

## Both the duel and the inspector derive their timings from this copy.
## Only the duel rolls whether to prefix the optional, blockable charge.
static func stage_chain(chain: Array, stage: int, with_stepback := false) -> Array:
	var speed := 1.0 if stage == 1 else (0.92 if stage == 2 else 0.85)
	var result := []
	if with_stepback and allows_stepback(chain, stage):
		var weight := float(chain[0].get("weight", 0.0))
		result.append(make_move(
			EBTypes.Dir8.DOWN, EBTypes.AttackKind.STEPBACK_CHARGE,
			(0.72 + 0.23 * weight) * speed, 0.22 + 0.10 * weight, 0.22 + 0.16 * weight, 1.15, EBTypes.DodgeSide.EITHER,
			{"parryable": false, "blockable": true, "stab_chance": 0.45}))
	for move: Dictionary in chain:
		var copy := move.duplicate(true)
		copy.windup = maxf(0.28, float(move.get("windup", 0.55)) * speed)
		copy.recovery = maxf(0.16, float(move.get("recovery", 0.24)) * speed)
		result.append(copy)
	return result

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
		[
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.BASH, w * 1.08, 0.22, 0.21, 1.1),
			make_move(EBTypes.Dir8.DOWN_LEFT, EBTypes.AttackKind.SLASH, w, 0.20, 0.19, 0.95, EBTypes.DodgeSide.LEFT, {"element": el}),
			make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, w * 0.95, 0.21, 0.26, 1.15, EBTypes.DodgeSide.RIGHT, {"element": el}),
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
		[
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.THRUST, w * 1.12, 0.23, 0.20, 1.15, EBTypes.DodgeSide.EITHER, {"element": el}),
			make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.SLASH, w, 0.22, 0.22, 1.0, EBTypes.DodgeSide.LEFT, {"element": el}),
			make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, w, 0.25, 0.33, 1.25, EBTypes.DodgeSide.RIGHT, {"element": el}),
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
		[
			make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.SLASH, w, 0.24, 0.30, 1.2, EBTypes.DodgeSide.LEFT, {"element": el}),
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.BASH, w * 0.82, 0.22, 0.24, 1.15),
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.SLASH, w * 1.04, 0.26, 0.35, 1.45, EBTypes.DodgeSide.EITHER, {"element": el}),
		],
	]

static func _giant_titan_chains(speed: float, el: int = EBTypes.Element.NONE, include_charge: bool = false) -> Array:
	var w: float = 0.74 / speed
	var chains: Array = [
		[
			make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.TITAN_SMASH, w, 0.24, 0.32, 1.45, EBTypes.DodgeSide.RIGHT, {"element": el}),
			make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.TITAN_SMASH, w * 0.94, 0.24, 0.32, 1.5, EBTypes.DodgeSide.LEFT, {"element": el}),
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.TITAN_SMASH, w * 1.05, 0.26, 0.36, 1.65, EBTypes.DodgeSide.EITHER, {"element": el, "blockable": false}),
		],
	]
	if include_charge:
		chains.append([
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.STEPBACK_CHARGE, w * 1.05, 0.26, 0.34, 1.7, EBTypes.DodgeSide.EITHER, {"element": el, "stab_chance": 1.0}),
		])
	# A short punch between two long arcs. Read the free fist instead
	# of the hammer; the shield won't stop this one.
	chains.append([
		make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.TITAN_SMASH, w, 0.26, 0.34, 1.4, EBTypes.DodgeSide.EITHER, {"element": el}),
		make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.BASH, w * 0.75, 0.23, 0.26, 1.1),
		make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.TITAN_SMASH, w, 0.26, 0.37, 1.6, EBTypes.DodgeSide.RIGHT, {"element": el}),
	])
	return chains

static func _chains_for_arch(arch: int, speed: float, el: int) -> Array:
	match arch:
		EBTypes.EnemyArchetype.DUAL_BLADE: return _dual_blade_chains(speed, el)
		EBTypes.EnemyArchetype.POLEARM: return _polearm_chains(speed, el)
		EBTypes.EnemyArchetype.HEAVY_SHIELD: return _heavy_shield_chains(speed, el)
		EBTypes.EnemyArchetype.GIANT_TITAN: return _giant_titan_chains(speed, el)
	return _sword_shield_chains(speed, el)

static func build_enemy(
	enemy_id: String,
	bloodline: int = 1,
	god_king_kills: int = 0,
	player_level: int = 1,
	rng: RandomNumberGenerator = null,
	level_override := 0
) -> Dictionary:
	var bl_mag: int = maxi(1, absi(bloodline))
	var base_scale: int = maxi(1, bl_mag)
	var E := EBTypes.Element
	var A := EBTypes.EnemyArchetype

	# Table of all 28 Regular / Elite Castle & Dungeon Titans:
	# [name_zh, name_en, archetype, base_lv, lv_step, hp_base, hp_per_lv, atk_base, atk_per_lv, speed, el, resists, gold_base, xp_base, color]
	var std: Dictionary = {
		"iron_guard":      ["锈甲卫兵", "Iron Guard", A.SWORD_SHIELD, 1, 5, 220, 55, 16, 4, 0.95, E.NONE, [], 120, 180, "#6e7480"],
		"hedge_knight":    ["雇佣骑士", "Hedge Knight", A.SWORD_SHIELD, 2, 5, 250, 56, 17, 4, 0.98, E.NONE, [], 145, 200, "#7f7260"],
		"cavalier":        ["皇家轻骑", "Cavalier", A.SWORD_SHIELD, 3, 5, 280, 60, 19, 4, 1.02, E.NONE, [], 175, 230, "#8d96a8"],
		"rogue_knight":    ["叛逃骑士", "Rogue Knight", A.SWORD_SHIELD, 5, 6, 330, 64, 22, 5, 1.06, E.DARK, [E.DARK], 240, 290, "#4b4554"],
		"knight_templar":  ["圣殿骑士", "Knight Templar", A.SWORD_SHIELD, 7, 6, 390, 70, 26, 5, 1.05, E.LIGHT, [E.LIGHT], 320, 360, "#c9be9e"],
		"warden":          ["古堡典狱官", "Warden", A.HEAVY_SHIELD, 9, 6, 470, 76, 30, 6, 1.02, E.NONE, [E.ICE], 380, 420, "#626b7a"],
		"inferno_paladin": ["炼狱圣骑", "Inferno Paladin", A.SWORD_SHIELD, 10, 7, 460, 75, 30, 6, 1.08, E.FIRE, [E.FIRE], 420, 500, "#8f3829"],
		"frost_paladin":   ["极冰圣骑", "Frost Paladin", A.SWORD_SHIELD, 10, 7, 465, 75, 30, 6, 1.08, E.ICE, [E.ICE], 430, 505, "#4d85b0"],
		"storm_paladin":   ["雷霆圣骑", "Storm Paladin", A.SWORD_SHIELD, 11, 7, 480, 76, 32, 6, 1.10, E.SHOCK, [E.SHOCK], 460, 530, "#5c6ec2"],
		"venom_paladin":   ["剧毒圣骑", "Venom Paladin", A.SWORD_SHIELD, 11, 7, 480, 76, 31, 6, 1.09, E.POISON, [E.POISON], 460, 530, "#4b804e"],
		"sun_champion":    ["烈阳冠军", "Sun Champion", A.SWORD_SHIELD, 13, 8, 560, 82, 36, 6, 1.14, E.LIGHT, [E.LIGHT, E.FIRE], 580, 640, "#d4b054"],
		"skeleton_knight": ["白骨武士", "Skeleton Knight", A.SWORD_SHIELD, 6, 6, 340, 62, 24, 5, 1.06, E.DARK, [E.POISON], 280, 340, "#bfb6a2"],
		"assassin":        ["暗影刺客", "Assassin", A.DUAL_BLADE, 4, 6, 290, 58, 20, 5, 1.12, E.POISON, [E.POISON], 220, 290, "#36453e"],
		"wood_jester":     ["木面弄臣", "Wood Jester", A.DUAL_BLADE, 5, 6, 310, 60, 22, 5, 1.15, E.NONE, [E.SHOCK], 250, 310, "#755a44"],
		"marrow_fiend":    ["蚀骨魔灵", "Marrow Fiend", A.DUAL_BLADE, 8, 7, 380, 66, 27, 5, 1.18, E.DRAIN, [E.DARK], 390, 440, "#583d66"],
		"shadow_reaver":   ["暗夜收割者", "Shadow Reaver", A.DUAL_BLADE, 12, 7, 450, 72, 34, 6, 1.22, E.DARK, [E.DARK], 520, 580, "#2f2740"],
		"void_stalker":    ["虚空潜行者", "Void Stalker", A.DUAL_BLADE, 14, 8, 510, 78, 38, 6, 1.25, E.SHOCK, [E.DARK, E.SHOCK], 640, 690, "#3a3860"],
		"horned_guardian": ["角盔守卫", "Horned Guardian", A.POLEARM, 2, 5, 260, 60, 18, 4, 1.00, E.NONE, [], 150, 220, "#7b6c5a"],
		"rookbane":        ["破城长戟手", "Rookbane", A.POLEARM, 6, 6, 360, 68, 25, 5, 1.05, E.FIRE, [E.FIRE], 290, 360, "#7a4a3a"],
		"plated_sorok":    ["重甲索洛克", "Plated Sorok", A.POLEARM, 9, 7, 440, 74, 30, 6, 1.08, E.SHOCK, [E.SHOCK], 410, 480, "#5c6678"],
		"blood_sentinel":  ["血誓龙卫", "Blood Sentinel", A.POLEARM, 13, 8, 540, 82, 36, 6, 1.14, E.DRAIN, [E.FIRE], 610, 670, "#8f2c34"],
		"brute":           ["狂战重锤手", "Brute", A.HEAVY_SHIELD, 5, 6, 400, 74, 26, 5, 0.96, E.NONE, [], 260, 330, "#6e5c52"],
		"executioner":     ["地牢处决者", "Executioner", A.HEAVY_SHIELD, 9, 7, 520, 84, 34, 6, 1.02, E.DARK, [E.FIRE], 440, 510, "#473c40"],
		"iron_warden":     ["玄铁堡垒", "Iron Warden", A.HEAVY_SHIELD, 12, 8, 610, 90, 38, 6, 1.05, E.ICE, [E.ICE, E.POISON], 560, 620, "#58687a"],
		"feral_troll":     ["狂暴巨魔", "Feral Troll", A.GIANT_TITAN, 6, 6, 420, 82, 28, 6, 1.00, E.NONE, [E.ICE], 320, 380, "#5a5347"],
		"iron_golem":      ["黑铁魔像", "Iron Golem", A.GIANT_TITAN, 8, 7, 500, 88, 32, 6, 0.95, E.FIRE, [E.FIRE], 380, 450, "#5e504b"],
		"plated_golem":    ["晶核石魔像", "Plated Golem", A.GIANT_TITAN, 11, 7, 620, 94, 38, 6, 0.98, E.SHOCK, [E.SHOCK, E.ICE], 510, 570, "#687a8c"],
		"stone_titan":     ["远古巨像", "Stone Titan", A.GIANT_TITAN, 14, 8, 740, 102, 44, 7, 1.02, E.LIGHT, [E.FIRE, E.ICE], 680, 740, "#7c848f"],
	}

	if std.has(enemy_id):
		var d: Array = std[enemy_id]
		var lv: int = level_override if level_override > 0 else int(d[3]) + (base_scale - 1) * int(d[4])
		return _pack(
			enemy_id, String(d[0]), String(d[1]), int(d[2]), lv,
			int(d[5]) + lv * int(d[6]),
			int(d[7]) + lv * int(d[8]),
			int(d[10]), d[11],
			_chains_for_arch(int(d[2]), float(d[9]), int(d[10])),
			int(d[12]) + lv * 35, int(d[13]) + lv * 42, false, String(d[14])
		)

	# ==================== ALL 6 BOSS ENCOUNTERS (7 BOSS PROFILES) ====================
	var e: Dictionary = {}
	match enemy_id:
		"the_dark_knight":
			var lv: int = level_override if level_override > 0 else 15 + (base_scale - 1) * 10
			e = _pack(enemy_id, "暗黑骑士", "The Dark Knight", A.SWORD_SHIELD, lv,
				750 + lv * 95, 42 + lv * 7, E.DARK, [E.DARK],
				_sword_shield_chains(1.15, E.DARK), 900 + lv * 90, 950 + lv * 95, true, "#1c1a24")
			e["is_dark_knight"] = true
		"the_god_king":
			var lv: int = level_override if level_override > 0 else 50 * (god_king_kills + 1)
			var resists: Array = [E.SPECTRUM] if (bloodline >= 2 or god_king_kills >= 1) else [E.DARK]
			e = _pack(enemy_id, "不死之王", "The God King", A.SWORD_SHIELD, lv,
				1800 + lv * 140, 65 + lv * 8, E.LIGHT, resists,
				_sword_shield_chains(1.25, E.LIGHT), 3500 + lv * 180, 2600 + lv * 140, true, "#c9a042")
			e["is_god_king"] = true
			e["has_three_phases"] = true
			e["unlocks_on_kill"] = "wpn_endless_blade"
		"kuero":
			var lv: int = level_override if level_override > 0 else 150 + maxi(0, god_king_kills - 1) * 50
			e = _pack(enemy_id, "库埃罗", "Kuero", A.DUAL_BLADE, lv,
				5200 + lv * 120, 140 + lv * 6, E.FIRE, [E.FIRE, E.ICE],
				_dual_blade_chains(1.32, E.FIRE), 25000, 16000, true, "#8c2d2d")
			e["drop_item"] = "rng_dragoor_scale"
			e["deathless_key"] = "kuero"
		"gortoel":
			var lv: int = level_override if level_override > 0 else 200 + maxi(0, god_king_kills - 1) * 50
			e = _pack(enemy_id, "戈托尔", "Gortoel", A.GIANT_TITAN, lv,
				7500 + lv * 135, 185 + lv * 6, E.SHOCK, [E.SHOCK, E.POISON],
				_giant_titan_chains(1.18, E.SHOCK), 40000, 24000, true, "#4d5948")
			e["drop_item"] = "shd_dragoor_bone"
			e["deathless_key"] = "gortoel"
		"ealoseum":
			var lv: int = level_override if level_override > 0 else 250 + maxi(0, god_king_kills - 1) * 50
			e = _pack(enemy_id, "埃洛修姆", "Ealoseum", A.HEAVY_SHIELD, lv,
				9600 + lv * 145, 220 + lv * 7, E.DRAIN, [E.SHOCK, E.DARK, E.LIGHT],
				_heavy_shield_chains(1.35, E.DRAIN), 65000, 36000, true, "#2f3c4f")
			e["drop_item"] = "wpn_dragoor_blade"
			e["deathless_key"] = "ealoseum"
		"zero_mech":
			var lv: int = level_override if level_override > 0 else 300 + maxi(0, god_king_kills - 1) * 50
			var pool: Array = [E.FIRE, E.ICE, E.SHOCK, E.POISON, E.LIGHT, E.DARK]
			var r: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
			if rng == null:
				r.randomize()
			var picked: Array = []
			for _i in range(3):
				var idx: int = r.randi_range(0, pool.size() - 1)
				picked.append(pool[idx])
				pool.remove_at(idx)
			e = _pack(enemy_id, "零号机甲", "Zero Mech", A.GIANT_TITAN, lv,
				12500 + lv * 155, 260 + lv * 7, E.DRAIN, picked,
				_giant_titan_chains(1.22, E.DRAIN, true), 120000, 55000, true, "#63788a")
			e["random_resistance_count"] = picked.size()
			e["follow_up_enemy"] = "archarin"
		"archarin":
			var lv: int = level_override if level_override > 0 else maxi(1, player_level)
			var chains: Array = [
				[
					make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, 0.48, 0.20, 0.20, 1.1, EBTypes.DodgeSide.RIGHT, {"element": E.DARK}),
					make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.KICK, 0.50, 0.22, 0.22, 1.25, EBTypes.DodgeSide.EITHER),
				],
				[
					make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.SLASH, 0.46, 0.20, 0.20, 1.1, EBTypes.DodgeSide.LEFT, {"element": E.DARK}),
					make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.BASH, 0.48, 0.22, 0.24, 1.3, EBTypes.DodgeSide.EITHER),
				],
				[
					make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, 0.45, 0.20, 0.18, 1.05, EBTypes.DodgeSide.RIGHT, {"element": E.DARK}),
					make_move(EBTypes.Dir8.LEFT, EBTypes.AttackKind.SLASH, 0.45, 0.20, 0.18, 1.1, EBTypes.DodgeSide.LEFT, {"element": E.DARK}),
					make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.SLASH, 0.48, 0.20, 0.26, 1.3, EBTypes.DodgeSide.EITHER, {"element": E.DARK}),
				],
			]
			e = _pack(enemy_id, "先祖阿卡林", "Archarin", A.SWORD_SHIELD, lv,
				maxi(1200, lv * 110), 90 + lv * 5, E.DARK, [E.DARK], chains, 180000, 80000, true, "#2e1f3a")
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
	var body := EBAssetRegistry.enemy_visual_profile(id, archetype)
	var height := float(EBAssetRegistry.CHARACTERS[body.model].height) * float(body.scale)
	var weight := Motion.load_for(height, archetype, body.weapon)
	Motion.pace(chains, archetype, weight, id)
	return {
		"id": id,
		"weight": weight,
		"regroup_time": (2.05 if archetype == EBTypes.EnemyArchetype.DUAL_BLADE else 2.38) + 0.76 * weight,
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
