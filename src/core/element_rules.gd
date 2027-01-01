extends RefCounted

## One preview/settlement calculation for both weapons. Amounts are damage
## budgets before the victim's remaining HP cap, not additional hit events.
const WeaponProfile := preload("res://src/core/weapon_profile.gd")
const E := EBTypes.Element
const Kind := EBTypes.AttackKind
const ADVANTAGE := 1.35
const RESIDUAL := 0.10
const ENEMY_AFFIX_PERCENT := 35

static func weapon(element: int, power: int, target: Dictionary, multiplier := 1.0) -> Dictionary:
	var el := element if power > 0 else E.NONE
	var resisted := EBTypes.element_is_resisted(el, target.get("resistances", []))
	var strong := not resisted and EBTypes.element_strong_against(el, target.get("element", E.NONE))
	var scale := RESIDUAL if resisted else (ADVANTAGE if strong else 1.0)
	var amount := roundi(power * multiplier * scale) if el != E.NONE else 0
	var delayed := EBTypes.element_is_sustained(el)
	return {"element": el, "resisted": resisted, "strong": strong,
		"instant": 0 if delayed else amount, "sustained": amount if delayed else 0}

static func _base_damage(enemy: Dictionary, move: Dictionary, clash_lost: bool) -> int:
	# Catalog moves and trial modifiers compose to at most four decimals.
	# Multiply before dividing: 90 * 0.35 can be 31.499999..., not 31.5.
	var basis_points := 11500 if clash_lost else roundi(float(move.get("damage_mult", 1.0)) * 10000.0)
	return int(enemy.get("attack", 20)) * basis_points

static func _power(base: int) -> int:
	return maxi(1, roundi(base * ENEMY_AFFIX_PERCENT / 1000000.0))

static func tell_power(enemy: Dictionary, move: Dictionary) -> int:
	return _power(_base_damage(enemy, move, false)) if move.get("element", enemy.get("element", E.NONE)) else 0

static func weapon_contact(move: Dictionary) -> bool:
	# Even the Mech's enchanted rush leads with the shoulder, not the blade.
	return move.get("kind", -1) in [Kind.SLASH, Kind.THRUST, Kind.TITAN_SMASH]

static func weapon_bonus_pct(enemy: Dictionary, move: Dictionary) -> int:
	if not weapon_contact(move):
		return 0
	# Don't infer new equipment from the ID of an older combat snapshot.
	var profile: Dictionary = enemy.get("weapon_profile", {})
	return clampi(int(profile.get("bonus_pct", 0)), 0, WeaponProfile.MAX_BONUS_PCT)

static func incoming(enemy: Dictionary, move: Dictionary, shield: int, resists: Array,
		guarding: bool, clash_lost := false) -> Dictionary:
	# The opponent's affinity is NOT a status on every limb. In particular
	# an explicit NONE on a kick, bash or stepback overrides the profile.
	var el: int = move.get("element", enemy.get("element", E.NONE))
	var base := _base_damage(enemy, move, clash_lost)
	var blocked: bool = guarding and move.get("blockable", true) and not clash_lost
	# One rounded physical result. Neither the panel nor the elemental
	# budget inherits the weapon factor, even after a trial modifier.
	var physical := 0
	if not blocked:
		var defense := 10000.0 if clash_lost else 10000.0 + shield * 120
		physical = maxi(1, roundi(base * (100 + weapon_bonus_pct(enemy, move)) / (100.0 * defense)))
	var power := 0 if el == E.NONE else _power(base)
	var resisted := EBTypes.element_is_resisted(el, resists)
	var delayed := EBTypes.element_is_sustained(el)
	return {"element": el, "blocked": blocked, "physical": physical, "resisted": resisted,
		"prevented": power if resisted else 0, "instant": 0 if resisted or delayed else power,
		"sustained": power if delayed and not resisted else 0}
