class_name EBEnemyCatalog
extends RefCounted

## Combat profiles and attack families. Castle placement is defined in
## EBCastleMap; having a profile here does not open a story encounter.
const Motion := preload("res://src/core/duel_motion.gd")
const WeaponProfile := preload("res://src/core/weapon_profile.gd")
const D := EBTypes.Dir8
const Side := EBTypes.DodgeSide

# Retain old internal ids for saved seals, imported rigs and recorded
# takes. The three custodians have their own names in the Ash Bell story.
const CUSTODIANS := {
	"kuero": {"name": "焚契双刃", "item": "rng_dragoor_scale", "tip": "火冰皆抗，挡刀用抗火盾，踢击要闪"},
	"gortoel": {"name": "雷砧巨匠", "item": "shd_dragoor_bone", "tip": "抗雷毒，侧闪末锤后找胸前破绽"},
	"ealoseum": {"name": "蚀光执事", "item": "wpn_dragoor_blade", "tip": "吸血穿盾，须用吸血抗性或招架"},
}

static func all_standard_enemy_ids() -> Array[String]:
	return [
		"iron_guard", "hedge_knight", "cavalier", "rogue_knight", "knight_templar", "warden",
		"inferno_paladin", "frost_paladin", "storm_paladin", "venom_paladin",
		"sun_champion", "skeleton_knight",
		"assassin", "wood_jester", "marrow_fiend", "shadow_reaver", "void_stalker",
		"horned_guardian", "rookbane", "plated_sorok", "blood_sentinel",
		"brute", "executioner", "iron_warden",
		"feral_troll", "iron_golem", "plated_golem", "stone_titan",
		"wick_keeper", "bell_founder", "sluice_diver", "bone_fisher", "tide_bearer", "mute_cantor", "stone_scribe",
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
			{"parryable": false, "blockable": true}))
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
	var blockable := bool(extra.get("blockable", not is_body and not is_charge))
	var sweep := is_giant and blockable and dir in [D.LEFT, D.RIGHT]
	return {
		"dir": dir,
		"angle": EBTypes.dir_to_angle(dir),
		"kind": kind,
		"windup": windup,
		"active": active,
		"recovery": recovery,
		"damage_mult": damage_mult,
		"parryable": bool(extra.get("parryable", not is_body and not is_charge and (not is_giant or sweep))),
		"blockable": blockable,
		"dodgeable": bool(extra.get("dodgeable", true)),
		"dodge_safe": dodge_safe,
		"clash_chance": float(extra.get("clash_chance", 0.28 if kind == EBTypes.AttackKind.SLASH else 0.0)),
		"stab_chance": float(extra.get("stab_chance", 0.22)), # Only rolled on a finishing parry.
		"overreach": Motion.Spot.CHEST if is_charge else Motion.Spot.NONE,
		"element": int(extra.get("element", EBTypes.Element.NONE)),
	}

static func _cut(el: int, dir: int, windup: float, active: float, recovery: float, damage: float, clash := 0.28) -> Dictionary:
	var safe := Side.EITHER
	if dir in [D.RIGHT, D.DOWN_RIGHT, D.UP_RIGHT]:
		safe = Side.RIGHT
	elif dir in [D.LEFT, D.DOWN_LEFT, D.UP_LEFT]:
		safe = Side.LEFT
	return make_move(dir, EBTypes.AttackKind.SLASH, windup, active, recovery, damage, safe,
		{"element": el, "clash_chance": clash})

static func _sword_shield_chains(speed: float, el: int = EBTypes.Element.NONE, form := Motion.Form.COMMON) -> Array:
	var w: float = 0.62 / speed
	# Keep the same damage budget and number of opportunities. The decision
	# is *when and how* to defend, not a hidden bonus from the new animation.
	var bash := make_move(D.DOWN, EBTypes.AttackKind.BASH, w * 0.95, 0.24, 0.28, 1.35)
	match form:
		Motion.Form.HIGH:
			# Shoulder chop, short backhand, then put both feet behind the drop.
			return [
				[_cut(el, D.DOWN_RIGHT, w * 1.12, 0.25, 0.20, 1.0),
				 _cut(el, D.LEFT, w * 0.84, 0.21, 0.23, 1.1),
				 _cut(el, D.DOWN, w * 1.17, 0.26, 0.34, 1.25, 0.45)],
				[_cut(el, D.RIGHT, w, 0.23, 0.21, 1.0), bash,
				 _cut(el, D.DOWN_LEFT, w * 0.95, 0.24, 0.30, 1.2)],
			]
		Motion.Form.WALL:
			# The raised shield pauses before the blade clears its rim.
			# In the second phrase the shield itself leads.
			return [
				[_cut(el, D.DOWN, w * 1.36, 0.26, 0.28, 1.0),
				 _cut(el, D.DOWN_LEFT, w * 1.15, 0.24, 0.23, 1.1),
				 _cut(el, D.RIGHT, w * 0.80, 0.22, 0.34, 1.25, 0.45)],
				[bash, _cut(el, D.LEFT, w * 1.14, 0.23, 0.28, 1.0),
				 _cut(el, D.DOWN, w * 1.10, 0.25, 0.34, 1.2)],
			]
		Motion.Form.FLICK:
			# The quick return must clear the defender's helmet. Descend
			# across the rim rather than loading flat behind the plate.
			return [
				[_cut(el, D.LEFT, w * 0.78, 0.19, 0.16, 1.0),
				 _cut(el, D.DOWN_RIGHT, w * 0.77, 0.19, 0.32, 1.1),
				 _cut(el, D.DOWN, w * 1.08, 0.22, 0.29, 1.25, 0.45)],
				[_cut(el, D.DOWN_RIGHT, w * 0.93, 0.21, 0.17, 1.0),
				 _cut(el, D.LEFT, w * 0.83, 0.20, 0.25, 1.2), bash],
			]
		Motion.Form.HOOK:
			# Rise from the hip. The alternate phrase slips a physical kick
			# in before the delayed return; never poison a boot.
			var kick := make_move(D.DOWN, EBTypes.AttackKind.KICK, w * 0.88, 0.23, 0.22, 1.35)
			return [
				[_cut(el, D.UP_RIGHT, w * 0.98, 0.22, 0.29, 1.0),
				 _cut(el, D.DOWN_LEFT, w * 1.24, 0.24, 0.18, 1.1),
				 _cut(el, D.DOWN, w * 0.76, 0.21, 0.28, 1.25, 0.45)],
				[_cut(el, D.RIGHT, w * 0.98, 0.22, 0.20, 1.0), kick,
				 _cut(el, D.UP_RIGHT, w, 0.22, 0.27, 1.2)],
			]
	return [
		[_cut(el, D.RIGHT, w, 0.22, 0.24, 1.0),
		 _cut(el, D.LEFT, w * 0.92, 0.22, 0.26, 1.1),
		 _cut(el, D.DOWN, w * 0.98, 0.22, 0.30, 1.25, 0.45)],
		[_cut(el, D.DOWN_RIGHT, w, 0.22, 0.22, 1.0), bash,
		 _cut(el, D.LEFT, w * 0.88, 0.22, 0.28, 1.2)],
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
			make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.STEPBACK_CHARGE, w * 1.05, 0.26, 0.34, 1.7, EBTypes.DodgeSide.EITHER, {"element": el}),
		])
	# A short punch between two long arcs. Read the free fist instead
	# of the hammer; the shield won't stop this one.
	chains.append([
		make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.TITAN_SMASH, w, 0.26, 0.34, 1.4, EBTypes.DodgeSide.EITHER, {"element": el}),
		make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.BASH, w * 0.75, 0.23, 0.26, 1.1),
		make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.TITAN_SMASH, w, 0.26, 0.37, 1.6, EBTypes.DodgeSide.RIGHT, {"element": el}),
	])
	return chains

static func _chains_for_arch(arch: int, speed: float, el: int, opponent: String) -> Array:
	# The new watches have their own phrases. Reuse contact kinds,
	# handedness and authored reach; never swap sides after the tell.
	var k := EBTypes.AttackKind
	match opponent:
		"wick_keeper":
			# One quick test followed by a held drop; the shield comes
			# late in the alternate phrase, not as an opening attack.
			return [
				[_cut(el, D.LEFT, 0.53, 0.21, 0.22, 0.87), _cut(el, D.DOWN, 0.81, 0.27, 0.38, 1.34)],
				[_cut(el, D.RIGHT, 0.61, 0.23, 0.22, 1.0), _cut(el, D.DOWN_LEFT, 0.57, 0.20, 0.26, 1.08),
				make_move(D.DOWN, k.BASH, 0.57, 0.24, 0.34, 1.20)]]
		"bell_founder":
			return [
				[_cut(el, D.DOWN_RIGHT, 0.82, 0.25, 0.32, 1.2), make_move(D.DOWN, k.BASH, 0.61, 0.24, 0.23, 1.15),
				_cut(el, D.DOWN, 0.72, 0.26, 0.37, 1.38)],
				[_cut(el, D.LEFT, 0.62, 0.26, 0.27, 1.23), _cut(el, D.RIGHT, 0.72, 0.24, 0.28, 1.12),
				_cut(el, D.DOWN_LEFT, 0.69, 0.26, 0.32, 1.26)]]
		"sluice_diver":
			# A matched pair of crosscuts turns into an off-axis knee
			# on the return. No poison on boots, elbows or shield rims.
			return [
				[_cut(el, D.DOWN_LEFT, 0.51, 0.18, 0.19, 0.85), _cut(el, D.UP_RIGHT, 0.57, 0.20, 0.27, 1.10)],
				[_cut(el, D.RIGHT, 0.46, 0.20, 0.18, 0.80), _cut(el, D.LEFT, 0.45, 0.20, 0.18, 0.90),
				make_move(D.DOWN, k.KICK, 0.54, 0.22, 0.24, 1.0), _cut(el, D.DOWN_RIGHT, 0.55, 0.21, 0.29, 1.22)]]
		"bone_fisher":
			# Recover the rear elbow before dragging the three prongs
			# across the front hand. A sword's quick return twists the arm.
			var jab := make_move(D.DOWN, k.THRUST, 0.72, 0.25, 0.35, 1.20, Side.EITHER, {"element": el})
			return [
				[jab, _cut(el, D.RIGHT, 0.74, 0.31, 0.32, 1.10)],
				[_cut(el, D.LEFT, 0.59, 0.29, 0.26, 1.0), jab.duplicate(), _cut(el, D.RIGHT, 0.60, 0.32, 0.37, 1.24)]]
		"tide_bearer":
			var wave := _giant_titan_chains(0.96, el)
			# A short left-to-right pendulum, or an empty-hand blow
			# before a slowly committed vertical smash.
			return [[wave[0][1], wave[0][0]], [wave[1][1], wave[0][2]]]
		"mute_cantor":
			return [
				[make_move(D.DOWN, k.KICK, 0.55, 0.24, 0.20, 1.10), _cut(el, D.LEFT, 0.66, 0.22, 0.24, 1.0),
				_cut(el, D.DOWN, 0.78, 0.23, 0.34, 1.43)],
				[_cut(el, D.RIGHT, 0.57, 0.23, 0.23, 1.12), _cut(el, D.DOWN_LEFT, 0.65, 0.26, 0.33, 1.25)]]
		"stone_scribe":
			var cut := _heavy_shield_chains(speed, el)
			return [[cut[1][0], cut[1][2]], [cut[0][0], cut[0][2], cut[1][1], cut[1][2].duplicate()]]
	match arch:
		EBTypes.EnemyArchetype.DUAL_BLADE: return _dual_blade_chains(speed, el)
		EBTypes.EnemyArchetype.POLEARM: return _polearm_chains(speed, el)
		EBTypes.EnemyArchetype.HEAVY_SHIELD: return _heavy_shield_chains(speed, el)
		EBTypes.EnemyArchetype.GIANT_TITAN: return _giant_titan_chains(speed, el)
	return _sword_shield_chains(speed, el, Motion.FORMS.get(opponent, Motion.Form.COMMON))

static func build_enemy(
	enemy_id: String,
	bloodline: int = 1,
	god_king_kills: int = 0,
	player_level: int = 1,
	rng: RandomNumberGenerator = null,
	level_override := 0
) -> Dictionary:
	var foe := _profile(enemy_id, bloodline, god_king_kills, player_level, rng, level_override)
	# A hand-picked practice level and the independent trial ladder are
	# fixed benchmarks. Neither follows the save slot's character.
	if level_override <= 0:
		match_vitality(foe, player_level)
	return foe

## Scale from authored health, never today's already scaled figure.
## Preserve weapon damage, shield costs, drops and encounter XP. Bosses
## already have a steep bloodline curve; the mirror follows level itself.
static func match_vitality(foe: Dictionary, player_level: int) -> void:
	var rank := clampi(player_level, 1, 81) - 1
	var growth := mini(rank, 20) * 0.03 + maxi(0, rank - 20) * 0.01
	var base := int(foe.get("base_max_hp", foe.max_hp))
	foe.base_max_hp = base
	if foe.id == "archarin":
		foe.max_hp = maxi(1200 + rank * 50, maxi(1, player_level) * 110)
	else:
		foe.max_hp = base + roundi(base * growth * (0.50 if foe.is_boss else 1.0))

static func _profile(enemy_id: String, bloodline: int, god_king_kills: int, player_level: int,
		rng: RandomNumberGenerator, level_override: int) -> Dictionary:
	var bl_mag: int = maxi(1, absi(bloodline))
	var base_scale: int = maxi(1, bl_mag)
	var E := EBTypes.Element
	var A := EBTypes.EnemyArchetype

	# Regulars and the seven regional watches:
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
		"wick_keeper":     ["执灯卫", "Wick Keeper", A.SWORD_SHIELD, 4, 5, 275, 56, 19, 4, 1.0, E.FIRE, [E.FIRE], 235, 310, "#bc7138"],
		"bell_founder":    ["铸钟师", "Bell Founder", A.HEAVY_SHIELD, 8, 6, 430, 71, 26, 5, 1.0, E.SHOCK, [E.SHOCK], 400, 490, "#be863c"],
		"sluice_diver":    ["沉渠客", "Sluice Diver", A.DUAL_BLADE, 3, 5, 245, 53, 16, 4, 1.0, E.POISON, [E.POISON], 190, 260, "#397475"],
		"bone_fisher":     ["捞骨人", "Bone Fisher", A.POLEARM, 6, 6, 325, 64, 21, 5, 1.0, E.ICE, [E.ICE], 285, 360, "#96b2c8"],
		"tide_bearer":     ["背潮巨人", "Tide Bearer", A.GIANT_TITAN, 9, 7, 536, 83, 32, 6, 0.96, E.NONE, [E.ICE], 480, 550, "#477584"],
		"mute_cantor":    ["缄声祭司", "Mute Cantor", A.SWORD_SHIELD, 15, 8, 648, 88, 40, 6, 1.0, E.LIGHT, [E.LIGHT], 870, 790, "#6478ac"],
		"stone_scribe":   ["凿碑人", "Stone Scribe", A.HEAVY_SHIELD, 14, 8, 606, 86, 37, 6, 1.02, E.DARK, [E.DARK], 760, 780, "#66536f"],
	}

	if std.has(enemy_id):
		var d: Array = std[enemy_id]
		var lv: int = level_override if level_override > 0 else int(d[3]) + (base_scale - 1) * int(d[4])
		return _pack(
			enemy_id, String(d[0]), String(d[1]), int(d[2]), lv,
			int(d[5]) + lv * int(d[6]),
			int(d[7]) + lv * int(d[8]),
			int(d[10]), d[11],
			_chains_for_arch(int(d[2]), float(d[9]), int(d[10]), enemy_id),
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
			var crown := 50 + (base_scale - 1) * 8 if bloodline < 0 else 50 * (god_king_kills + 1)
			var lv: int = level_override if level_override > 0 else crown
			var resists: Array = [E.SPECTRUM] if (base_scale >= 2 or (bloodline > 0 and god_king_kills >= 1)) else [E.DARK]
			e = _pack(enemy_id, "不死之王", "The God King", A.SWORD_SHIELD, lv,
				1800 + lv * 140, 65 + lv * 8, E.LIGHT, resists,
				_sword_shield_chains(1.25, E.LIGHT), 3500 + lv * 180, 2600 + lv * 140, true, "#c9a042")
			e["is_god_king"] = true
			e["has_three_phases"] = true
			e["unlocks_on_kill"] = "wpn_endless_blade"
		"kuero":
			var lv: int = level_override if level_override > 0 else 150 + maxi(0, god_king_kills - 1) * 50
			e = _pack(enemy_id, CUSTODIANS.kuero.name, "Ashbinder", A.DUAL_BLADE, lv,
				5200 + lv * 120, 140 + lv * 6, E.FIRE, [E.FIRE, E.ICE],
				_dual_blade_chains(1.32, E.FIRE), 25000, 16000, true, "#8c2d2d")
		"gortoel":
			var lv: int = level_override if level_override > 0 else 200 + maxi(0, god_king_kills - 1) * 50
			e = _pack(enemy_id, CUSTODIANS.gortoel.name, "Thunder Smith", A.GIANT_TITAN, lv,
				7500 + lv * 135, 185 + lv * 6, E.SHOCK, [E.SHOCK, E.POISON],
				_giant_titan_chains(1.18, E.SHOCK), 40000, 24000, true, "#4d5948")
		"ealoseum":
			var lv: int = level_override if level_override > 0 else 250 + maxi(0, god_king_kills - 1) * 50
			e = _pack(enemy_id, CUSTODIANS.ealoseum.name, "Eclipse Verger", A.HEAVY_SHIELD, lv,
				9600 + lv * 145, 220 + lv * 7, E.DRAIN, [E.SHOCK, E.DARK, E.LIGHT],
				_heavy_shield_chains(1.35, E.DRAIN), 65000, 36000, true, "#2f3c4f")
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
			e = _pack(enemy_id, "叛誓先祖", "Fallen Ancestor", A.SWORD_SHIELD, lv,
				maxi(1200, lv * 110), 90 + lv * 5, E.DARK, [E.DARK], chains, 180000, 80000, true, "#2e1f3a")
			e["is_true_final_boss"] = true
		_:
			return _profile("iron_guard", bloodline, god_king_kills, player_level, rng, level_override)
	if CUSTODIANS.has(enemy_id):
		e.drop_item = CUSTODIANS[enemy_id].item
		e.deathless_key = enemy_id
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
	var weapon := WeaponProfile.from_visual(body, archetype)
	var weight := Motion.load_for(weapon.height_m, archetype, body.weapon)
	Motion.pace(chains, archetype, weight, id)
	return {
		"id": id,
		"weapon_profile": weapon,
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
