extends RefCounted

## Combat tuning, not measured mass. Long hafts and head-heavy weapons take
## longer to redirect. Resolve once at assembly, never in the animation loop.
const Family := EBTypes.EnemyArchetype
const Kind := EBTypes.AttackKind
enum Beat { OPEN, RETURN, FINISH }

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

## Only the freshly built base chains pass here. Stage haste and frost
## operate on copies afterwards. The viewer and the duel use the same data.
static func pace(chains: Array, family: int, weight: float) -> void:
	for chain: Array in chains:
		for i in chain.size():
			var move: Dictionary = chain[i]
			var quick: bool = i == 1 and move.kind == Kind.SLASH
			var finisher := i > 0 and i == chain.size() - 1
			var paired := family == Family.DUAL_BLADE
			var load := weight * (0.55 if move.kind in [Kind.KICK, Kind.BASH] else 1.0)
			move.weight = weight
			move.beat = Beat.RETURN if quick else (Beat.FINISH if finisher else Beat.OPEN)
			move.offhand = paired and move.kind == Kind.SLASH and move.dir in [
				EBTypes.Dir8.LEFT, EBTypes.Dir8.DOWN_LEFT, EBTypes.Dir8.UP_LEFT]
			var beat := 0.86 if quick else (1.12 if finisher else 1.0)
			move.windup = maxf(0.32, move.windup * beat * (1.0 + 0.40 * load))
			move.active *= (0.93 if paired else 1.0) + 0.62 * load
			move.recovery *= (0.95 if paired else 1.0) + 0.84 * load

static func interlude(family: int, stage: int) -> String:
	var final := stage == 3
	match family:
		Family.DUAL_BLADE: return "cross" if final else "sidestep"
		Family.POLEARM: return "flourish" if final else "plant"
		Family.HEAVY_SHIELD: return "wall" if final else "brace"
		Family.GIANT_TITAN: return "fury_roar" if final else "roar"
	return "rally" if final else "retreat"
