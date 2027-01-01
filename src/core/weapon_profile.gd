extends RefCounted

## Enemy weapons use the fitted mesh, not a hero item sharing that mesh.
## These are balance points for one impact, not simulated kilograms.
const BASE_PCT := {"刀剑": 0, "重剑": 3, "长柄": 3, "钉锤": 5, "战斧": 6, "重锤": 8}
const MAX_BONUS_PCT := 12
const PAIRED_RATIO := 0.48
const STAFF_HAND_SPAN := 0.174

static func fitted_length(height: float, ratio: float, paired: bool) -> float:
	return height * (minf(ratio, PAIRED_RATIO) if paired else ratio)

static func _family(key: String) -> String:
	match key:
		"war_hammer", "boss_war_hammer": return "重锤"
		"flanged_mace", "inquisitor_mace": return "钉锤"
		"battle_axe", "holy_war_halberd": return "战斧"
		"halberd", "dark_knight_halberd", "divine_lightning_spear", "winged_spear", "trident", "scythe":
			return "长柄"
		"tomb_lord_sword", "golden_dragon_slayer", "crimson_greatsword", "moonlight_greatsword", \
				"void_shadow_greatsword", "colossal_rusted_greatsword":
			return "重剑"
	return "刀剑"

static func from_visual(body: Dictionary, archetype: int) -> Dictionary:
	var key: String = body.weapon
	var mesh: Dictionary = EBAssetRegistry.WEAPONS[key]
	var height := float(EBAssetRegistry.CHARACTERS[body.model].height) * float(body.scale)
	var paired := archetype == EBTypes.EnemyArchetype.DUAL_BLADE
	var staff: bool = archetype == EBTypes.EnemyArchetype.POLEARM and body.shield.is_empty()
	# Only one blade connects per swing.
	var length := fitted_length(height, mesh.ratio, paired)
	# Grip-to-tip along the handle axis, as in GearFit.weapon. Palm width
	# only affects the transverse axes. A staff's lead hand is 17.4% ahead.
	var span: Vector3 = mesh.tip - mesh.pommel
	var axis: Vector3 = mesh.get("axis", span)
	var reach := length * axis.normalized().dot(mesh.tip - mesh.grip_pt) / span.length()
	if staff:
		reach -= STAFF_HAND_SPAN * length
	# Stature enters only via the fitted length. Each complete 15 cm
	# beyond a normal 90 cm sword reach adds one point, up to four.
	var family := _family(key)
	var reach_pct := clampi(floori((reach - 0.90) / 0.15), 0, 4)
	return {
		"mesh_key": key, "name_zh": EBAssetRegistry.ARMAMENTS.get(key, family), "family": family,
		"grip": "双持" if paired else ("双手" if staff else "单手"),
		"height_m": height, "length_m": length, "reach_m": reach,
		"family_pct": BASE_PCT[family], "reach_pct": reach_pct,
		"bonus_pct": mini(MAX_BONUS_PCT, BASE_PCT[family] + reach_pct),
	}
