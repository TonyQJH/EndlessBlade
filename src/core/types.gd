class_name EBTypes
extends RefCounted

## Core enums and exact Infinity Blade I elemental / directional helpers.

enum Dir8 {
	NONE = 0,
	RIGHT = 1,
	DOWN_RIGHT = 2,
	DOWN = 3,
	DOWN_LEFT = 4,
	LEFT = 5,
	UP_LEFT = 6,
	UP = 7,
	UP_RIGHT = 8,
}

enum Element {
	NONE = 0,
	FIRE = 1,
	ICE = 2,
	SHOCK = 3,
	POISON = 4,
	LIGHT = 5,
	DARK = 6,
	DRAIN = 7,
	SPECTRUM = 8,
}

enum HitQuality {
	FULL = 0,      # 100% physical + full elemental (during Break / Dizzy)
	SCRATCH = 1,   # 20% physical only, no elemental (between enemy swings)
	BLOCKED = 2,   # 0% damage (hitting guarding non-dizzy titan)
	MISSED = 3,    # 0% damage (stepback fury or giant titan chop whiff)
}

## Anatomical left/right, never screen left/right. Location changes the
## response to a confirmed hit, not the damage or gesture tolerance.
enum HitZone { TORSO, HEAD, LEFT_ARM, RIGHT_ARM, RIBS, LEFT_LEG, RIGHT_LEG }

enum EquipSlot {
	WEAPON = 0,
	SHIELD = 1,
	HELM = 2,
	ARMOR = 3,
	RING = 4,
}

enum BonusType {
	NONE = 0,
	GOLD = 1,
	GOLD_DROP = 2,
	XP = 3,
	XP_GAIN = 4,
	ITEM_DROP = 5,
	LIFE_DROP = 6,
}

enum AttackKind {
	SLASH = 0,           # Parryable, blockable, dodgeable
	BASH = 1,            # Shield bash / punch (unblockable, unparryable -> dodge)
	KICK = 2,            # Body kick (unblockable, unparryable -> dodge)
	TITAN_SMASH = 3,     # 15-ft Titan heavy smash (unparryable, directional dodge)
	THRUST = 4,          # Fast center thrust (parryable or blockable)
	STEPBACK_CHARGE = 5, # Charge attack (Zero Mech / Archarin -> dodge opens free stab)
}

enum EnemyArchetype {
	SWORD_SHIELD = 0,
	DUAL_BLADE = 1,
	POLEARM = 2,
	HEAVY_SHIELD = 3,
	GIANT_TITAN = 4,
}

enum SpellId {
	NONE = 0,
	FIRE = 1,
	ICE = 2,
	SHOCK = 3,
	POISON = 4,
	HEAL = 5,
	SHIELD = 6,
	LIGHT = 7,
	DARK = 8,
}

enum BreakKind {
	NONE = 0,
	PARRY = 1,
	DODGE = 2,
	BLOCK = 3,
	SUPER = 4,
	CLASH = 5,
	STAB = 6,
	SHOCK = 7,
}

enum ComboKind {
	NONE = 0,
	HUGE = 1,   # 3-hit alternating: 200%
	MEGA = 2,   # 4-hit double-alternating: 250%
	ULTRA = 3,  # 5-hit four-direction + finisher: 300%
}

enum CombatPhase {
	INTRO = 0,
	NEUTRAL = 1,
	ENEMY_WINDUP = 2,
	ENEMY_ACTIVE = 3,
	ENEMY_RECOVERY = 4,
	BREAK_WINDOW = 5,
	CLASH_QTE = 6,
	# 7 was a blocking stab QTE. Stabs now share recovery/break time.
	GOD_KING_CHOICE = 8,
	PHASE_TRANSITION = 9,
	VICTORY = 10,
	DEFEAT = 11,
}

enum DodgeSide {
	NONE = 0,
	LEFT = -1,
	RIGHT = 1,
	EITHER = 2,
}

static func dir_to_angle(d: int) -> float:
	match d:
		Dir8.RIGHT: return 0.0
		Dir8.DOWN_RIGHT: return PI * 0.25
		Dir8.DOWN: return PI * 0.5
		Dir8.DOWN_LEFT: return PI * 0.75
		Dir8.LEFT: return PI
		Dir8.UP_LEFT: return -PI * 0.75
		Dir8.UP: return -PI * 0.5
		Dir8.UP_RIGHT: return -PI * 0.25
		_: return 0.0

static func angle_to_dir8(angle_rad: float) -> int:
	var a: float = fposmod(angle_rad + PI * 0.125, TAU)
	var sector: int = int(floor(a / (PI * 0.25))) % 8
	match sector:
		0: return Dir8.RIGHT
		1: return Dir8.DOWN_RIGHT
		2: return Dir8.DOWN
		3: return Dir8.DOWN_LEFT
		4: return Dir8.LEFT
		5: return Dir8.UP_LEFT
		6: return Dir8.UP
		7: return Dir8.UP_RIGHT
		_: return Dir8.RIGHT

static func opposite_dir(d: int) -> int:
	if d == Dir8.NONE:
		return Dir8.NONE
	return ((d - 1 + 4) % 8) + 1

static func is_opposite(a: int, b: int) -> bool:
	return a != Dir8.NONE and b == opposite_dir(a)

static func same_axis(a: int, b: int) -> bool:
	return a != Dir8.NONE and (a == b or is_opposite(a, b))

static func is_orthogonal(a: int, b: int) -> bool:
	if a == Dir8.NONE or b == Dir8.NONE:
		return false
	var step: int = abs(((a - 1) - (b - 1) + 8) % 8)
	return step == 2 or step == 6

## IB1 official elemental oppositions: Fire<->Ice, Shock<->Poison, Light<->Dark.
static func element_strong_against(atk: int, target_el: int) -> bool:
	return (
		(atk == Element.FIRE and target_el == Element.ICE)
		or (atk == Element.ICE and target_el == Element.FIRE)
		or (atk == Element.SHOCK and target_el == Element.POISON)
		or (atk == Element.POISON and target_el == Element.SHOCK)
		or (atk == Element.LIGHT and target_el == Element.DARK)
		or (atk == Element.DARK and target_el == Element.LIGHT)
	)

static func element_is_resisted(atk: int, resistances: Array) -> bool:
	if atk == Element.NONE:
		return false
	if resistances.has(Element.SPECTRUM) and atk != Element.DRAIN:
		return true
	return resistances.has(atk)

## Count covered incoming weapon types, not the number of icons on a shield.
static func resistance_count(resistances: Array) -> int:
	var covered := 0
	for el in range(Element.FIRE, Element.DRAIN + 1):
		covered += int(element_is_resisted(el, resistances))
	return covered

## Shock, Poison and Light split a damage budget over up to ten pulses.
## Spectrum is a ward in the current equipment catalog.
static func element_is_sustained(el: int) -> bool:
	return el == Element.SHOCK or el == Element.POISON or el == Element.LIGHT or el == Element.SPECTRUM

static func spell_to_element(spell: int) -> int:
	match spell:
		SpellId.FIRE: return Element.FIRE
		SpellId.ICE: return Element.ICE
		SpellId.SHOCK: return Element.SHOCK
		SpellId.POISON: return Element.POISON
		SpellId.LIGHT: return Element.LIGHT
		SpellId.DARK: return Element.DARK
		_: return Element.NONE

static func element_name_zh(el: int) -> String:
	match el:
		Element.FIRE: return "烈焰"
		Element.ICE: return "寒冰"
		Element.SHOCK: return "雷霆"
		Element.POISON: return "剧毒"
		Element.LIGHT: return "圣光"
		Element.DARK: return "暗影"
		Element.DRAIN: return "吸血"
		Element.SPECTRUM: return "全元素"
		_: return "物理"

static func spell_name_zh(spell: int) -> String:
	match spell:
		SpellId.FIRE: return "烈焰"
		SpellId.ICE: return "寒冰"
		SpellId.SHOCK: return "雷霆"
		SpellId.POISON: return "剧毒"
		SpellId.HEAL: return "治愈"
		SpellId.SHIELD: return "圣盾"
		SpellId.LIGHT: return "圣光"
		SpellId.DARK: return "暗影"
		_: return "无"
