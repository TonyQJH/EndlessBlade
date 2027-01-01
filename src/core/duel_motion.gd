extends RefCounted

## Combat tuning, not measured mass. Long hafts and head-heavy weapons take
## longer to redirect. Resolve once at assembly, never in the animation loop.
const Family := EBTypes.EnemyArchetype
const Kind := EBTypes.AttackKind
const Zone := EBTypes.HitZone
enum Beat { OPEN, RETURN, FINISH }
enum Spot { NONE, LEFT_SHOULDER, RIGHT_SHOULDER, RIBS, KNEE, CHEST, COLLAR }
enum Form { COMMON, HIGH, WALL, FLICK, HOOK }

# A fighter keeps their school even when a trial changes their enchantment.
const FORMS := {
	"inferno_paladin": Form.HIGH, "frost_paladin": Form.WALL,
	"storm_paladin": Form.FLICK, "venom_paladin": Form.HOOK,
}

# A failed rush or overcommitted swing must clear the player before the
# opening. These are our tuning values, shared with the single-move demo.
const RECOIL := 0.14
const STAB_SPAN := 0.60
const OVERREACH := RECOIL + STAB_SPAN + 0.08

# Only the last cut of the named phrase. No last-frame random direction
# changes: the same fighter always gives away the same tell in practice.
const FEINT_CHAIN := {
	"assassin": 1, "shadow_reaver": 0, "horned_guardian": 1, "rookbane": 0,
	"iron_warden": 1, "inferno_paladin": 1, "venom_paladin": 1, "the_dark_knight": 0,
	"wick_keeper": 0, "bone_fisher": 1, "sluice_diver": 1, "mute_cantor": 0,
}

## This describes where a committed attack can leave the opponent open
## *if evaded*. It never authorizes a tap while an attack is winding up.
static func _overreach(family: int, move: Dictionary, index: int, finisher: bool) -> int:
	if move.kind == Kind.STEPBACK_CHARGE:
		return Spot.CHEST
	match family:
		Family.SWORD_SHIELD:
			if finisher and move.kind == Kind.SLASH and move.dir == EBTypes.Dir8.DOWN:
				return Spot.RIBS
		Family.DUAL_BLADE:
			if finisher and move.dir == EBTypes.Dir8.UP_RIGHT:
				return Spot.CHEST
		Family.POLEARM:
			if index == 0 and move.kind == Kind.THRUST:
				return Spot.RIBS
		Family.HEAVY_SHIELD:
			if finisher and move.dir == EBTypes.Dir8.DOWN:
				return Spot.COLLAR
		Family.GIANT_TITAN:
			if move.kind == Kind.TITAN_SMASH and move.dir == EBTypes.Dir8.DOWN:
				return Spot.CHEST if finisher else Spot.KNEE
	return Spot.NONE

static func opening_ratio(elapsed: float) -> float:
	if elapsed < -0.000000001:
		return 0.0
	return clampf(1.0 - elapsed / STAB_SPAN, 0.0, 1.0)

static func stab_zone(spot: int) -> int:
	match spot:
		Spot.LEFT_SHOULDER: return Zone.LEFT_ARM
		Spot.RIGHT_SHOULDER, Spot.COLLAR: return Zone.RIGHT_ARM
		Spot.KNEE: return Zone.LEFT_LEG
		Spot.RIBS: return Zone.RIBS
	return Zone.TORSO

## Aimed at the standing line before the strike, never homing in on a dodge.
static func attack_zone(move: Dictionary) -> int:
	match int(move.get("kind", Kind.SLASH)):
		Kind.KICK: return Zone.RIBS
		Kind.THRUST, Kind.STEPBACK_CHARGE, Kind.BASH: return Zone.TORSO
	match int(move.get("dir", EBTypes.Dir8.NONE)):
		EBTypes.Dir8.DOWN: return Zone.HEAD
		EBTypes.Dir8.LEFT: return Zone.RIGHT_ARM
		EBTypes.Dir8.RIGHT: return Zone.LEFT_ARM
		EBTypes.Dir8.UP_LEFT: return Zone.RIGHT_LEG
		EBTypes.Dir8.UP_RIGHT: return Zone.LEFT_LEG
		EBTypes.Dir8.UP: return Zone.RIBS
	return Zone.TORSO

static func leverage(weapon: String) -> float:
	match weapon:
		"wooden_training_sword", "cutlass", "rapier": return 0.0
		"boss_war_hammer", "war_hammer", "colossal_rusted_greatsword": return 1.0
		"battle_axe", "scythe", "holy_war_halberd": return 0.85
		"flanged_mace", "inquisitor_mace", "crimson_greatsword", "void_shadow_greatsword": return 0.62
	return clampf((float(EBAssetRegistry.WEAPONS[weapon].ratio) - 0.46) * 1.8, 0.06, 0.74)

static func load_for(height: float, family: int, weapon: String) -> float:
	var size := smoothstep(2.04, 3.60, height)
	var head := maxf(0.0, leverage(weapon) - 0.20)
	if family == Family.DUAL_BLADE:
		head *= 0.25 # Their paired blades are shortened to fit.
	return clampf(0.84 * size + 0.30 * head, 0.0, 1.0)

## Perceived impulse only. A quick return and a committed drop from the
## same fighter shouldn't produce identical audio and camera motion.
static func impact_force(move: Dictionary, weight: float) -> float:
	var swing := clampf(float(move.get("damage_mult", 1.0)) - 1.0, -0.2, 0.65)
	var force := 0.23 + 0.48 * weight + 0.46 * swing
	match int(move.get("beat", Beat.OPEN)):
		Beat.RETURN: force -= 0.11
		Beat.FINISH: force += 0.16
	if move.get("kind") == Kind.STEPBACK_CHARGE:
		force += 0.23
	return clampf(force, 0.10, 1.0)

## Only the freshly built base chains pass here. Stage haste and frost
## operate on copies afterwards. The viewer and the duel use the same data.
static func pace(chains: Array, family: int, weight: float, opponent: String) -> void:
	for index in chains.size():
		var chain: Array = chains[index]
		for i in chain.size():
			var move: Dictionary = chain[i]
			var quick: bool = i == 1 and move.kind == Kind.SLASH
			var finisher := i > 0 and i == chain.size() - 1
			var paired := family == Family.DUAL_BLADE
			var load := weight * (0.55 if move.kind in [Kind.KICK, Kind.BASH] else 1.0)
			move.weight = weight
			move.overreach = _overreach(family, move, i, finisher)
			move.beat = Beat.RETURN if quick else (Beat.FINISH if finisher else Beat.OPEN)
			move.offhand = paired and move.kind == Kind.SLASH and move.dir in [
				EBTypes.Dir8.LEFT, EBTypes.Dir8.DOWN_LEFT, EBTypes.Dir8.UP_LEFT]
			# Borrow time from the return and spend it on the last tell.
			# Polearms and hammers need the recovery to redirect their mass.
			var beat := 0.78 if quick else (1.20 if finisher else 1.0)
			if paired and move.kind == Kind.KICK:
				beat = 0.94
			move.windup = maxf(0.32, move.windup * beat * (1.0 + 0.40 * load))
			if finisher and move.kind == Kind.SLASH and index == FEINT_CHAIN.get(opponent, -1):
				move.feint = true
				move.windup += 0.16
			move.active *= (0.93 if paired else 1.0) + 0.62 * load
			move.recovery *= (0.95 if paired else 1.0) + 0.84 * load
			if not finisher and family in [Family.SWORD_SHIELD, Family.DUAL_BLADE]:
				move.recovery *= 0.82 if paired else 0.89

static func interlude(family: int, stage: int) -> String:
	var final := stage == 3
	match family:
		Family.DUAL_BLADE: return "cross" if final else "sidestep"
		Family.POLEARM: return "flourish" if final else "plant"
		Family.HEAVY_SHIELD: return "wall" if final else "brace"
		Family.GIANT_TITAN: return "fury_roar" if final else "roar"
	return "rally" if final else "retreat"
