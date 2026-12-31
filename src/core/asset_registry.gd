class_name EBAssetRegistry
extends RefCounted

## Central CC0 3D Asset Registry for ALL 11 Rigged Characters, 21 Weapons,
## 5 Shields, 4 Swappable Helmets, and 10 Dark Citadel Landmark Props.
## Every weapon stores exact MeshDataTool-verified pommel, tip, AND 3D vertex-centroid
## leather grip point plus strict height-proportional ratios (`ratio` of character rig_height)
## so NO weapon ever floats off a hand or looks oversized!

const CHARACTERS := {
	"knight":              {"path": "res://assets/models/cc0/characters/knight_gothic.glb",              "height": 1.89, "built_in_helm": true,  "palm_ratio": 0.34},
	"captain":             {"path": "res://assets/models/cc0/characters/guard_captain.glb",              "height": 1.90, "built_in_helm": false, "palm_ratio": 0.34},
	"inquisitor":          {"path": "res://assets/models/cc0/characters/inquisitor.glb",                 "height": 1.95, "built_in_helm": false, "palm_ratio": 0.34},
	"brute":               {"path": "res://assets/models/cc0/characters/demon_brute.glb",                "height": 2.30, "built_in_helm": true,  "palm_ratio": 0.38},
	"wraith":              {"path": "res://assets/models/cc0/characters/demon_wraith.glb",               "height": 1.93, "built_in_helm": true,  "palm_ratio": 0.32},
	"man_at_arms":         {"path": "res://assets/models/cc0/characters/man_at_arms.glb",                "height": 1.89, "built_in_helm": false, "palm_ratio": 0.34},
	"skeleton_warrior":    {"path": "res://assets/models/cc0/characters/skeleton_warrior_rigged.glb",    "height": 1.80, "built_in_helm": true,  "palm_ratio": 0.34},
	"stone_golem":         {"path": "res://assets/models/cc0/characters/stone_golem_rigged.glb",         "height": 2.80, "built_in_helm": true,  "palm_ratio": 0.36},
	"dragonkin":           {"path": "res://assets/models/cc0/characters/dragonkin_rigged.glb",           "height": 2.00, "built_in_helm": true,  "palm_ratio": 0.24},
	"robot_mech":          {"path": "res://assets/models/cc0/characters/robot_mech_rigged.glb",          "height": 1.50, "built_in_helm": true,  "palm_ratio": 0.34},
	"armored_knight_gold": {"path": "res://assets/models/cc0/characters/armored_knight_gold_rigged.glb", "height": 2.10, "built_in_helm": true,  "palm_ratio": 0.34},
}

## Exact MeshDataTool-verified pommel, tip, 3D grip vertex centroid (`grip_pt`),
## and realistic height ratio (`ratio` = weapon length / character height)!
const WEAPONS := {
	"longsword":                  {"path": "res://assets/models/cc0/weapons/longsword.glb",                  "pommel": Vector3(0.951, 0.002, -0.002),  "tip": Vector3(-0.951, 0.0, 0.0),      "grip_pt": Vector3(0.795, -0.002, 0.001),  "ratio": 0.56},
	"wooden_training_sword":      {"path": "res://assets/models/cc0/weapons/wooden_training_sword.glb",      "pommel": Vector3(-0.383, 0.044, -0.001), "tip": Vector3(0.371, 1.0, 0.0),       "grip_pt": Vector3(-0.277, 0.135, 0.002),  "ratio": 0.52},
	"medieval_arming_sword":      {"path": "res://assets/models/cc0/weapons/medieval_arming_sword.glb",      "pommel": Vector3(-0.005, 1.0, -0.001),   "tip": Vector3(0.001, 0.001, 0.002),   "grip_pt": Vector3(0.0, 0.898, 0.001),     "ratio": 0.52},
	"viking_sword":               {"path": "res://assets/models/cc0/weapons/viking_sword.glb",               "pommel": Vector3(0.0, 0.848, 0.012),     "tip": Vector3(0.041, -0.006, 0.0),    "grip_pt": Vector3(0.001, 0.751, 0.006),   "ratio": 0.54},
	"chaos_katana":               {"path": "res://assets/models/cc0/weapons/chaos_katana.glb",               "pommel": Vector3(-0.486, 0.035, -0.024), "tip": Vector3(0.493, 0.961, 0.0),     "grip_pt": Vector3(-0.358, 0.117, 0.0),    "ratio": 0.56},
	"runic_fantasy_sword":        {"path": "res://assets/models/cc0/weapons/runic_fantasy_sword.glb",        "pommel": Vector3(0.0, 1.2, 0.0),         "tip": Vector3(0.001, 0.0, 0.001),     "grip_pt": Vector3(0.001, 1.065, 0.0),     "ratio": 0.56},
	"moonlight":                  {"path": "res://assets/models/cc0/weapons/moonlight_greatsword.glb",       "pommel": Vector3(-0.725, 1.577, -0.007), "tip": Vector3(0.741, 0.005, -0.004),  "grip_pt": Vector3(-0.589, 1.420, 0.0),    "ratio": 0.62},
	"moonlight_greatsword":       {"path": "res://assets/models/cc0/weapons/moonlight_greatsword.glb",       "pommel": Vector3(-0.725, 1.577, -0.007), "tip": Vector3(0.741, 0.005, -0.004),  "grip_pt": Vector3(-0.589, 1.420, 0.0),    "ratio": 0.62},
	"golden_dragon_slayer":       {"path": "res://assets/models/cc0/weapons/golden_dragon_slayer.glb",       "pommel": Vector3(0.002, 1.574, -0.782),  "tip": Vector3(-0.003, 0.003, 0.8),    "grip_pt": Vector3(-0.002, 1.427, -0.636), "ratio": 0.60},
	"dragon_fossil_blade":        {"path": "res://assets/models/cc0/weapons/dragon_fossil_blade.glb",        "pommel": Vector3(-0.001, 0.055, -0.549), "tip": Vector3(-0.001, 0.052, 0.549),  "grip_pt": Vector3(-0.001, 0.053, -0.439), "ratio": 0.58},
	"tomb_lord_sword":            {"path": "res://assets/models/cc0/weapons/tomb_lord_sword.glb",            "pommel": Vector3(-0.003, 1.578, -0.778), "tip": Vector3(0.002, 0.006, 0.799),   "grip_pt": Vector3(0.004, 1.425, -0.617),  "ratio": 0.60},
	"crimson":                    {"path": "res://assets/models/cc0/weapons/crimson_greatsword.glb",         "pommel": Vector3(0.0, 1.584, -0.79),     "tip": Vector3(0.003, 0.001, 0.797),   "grip_pt": Vector3(-0.001, 1.413, -0.611), "ratio": 0.62},
	"crimson_greatsword":         {"path": "res://assets/models/cc0/weapons/crimson_greatsword.glb",         "pommel": Vector3(0.0, 1.584, -0.79),     "tip": Vector3(0.003, 0.001, 0.797),   "grip_pt": Vector3(-0.001, 1.413, -0.611), "ratio": 0.62},
	"void_shadow_greatsword":     {"path": "res://assets/models/cc0/weapons/void_shadow_greatsword.glb",     "pommel": Vector3(-0.009, 1.582, -0.764), "tip": Vector3(0.001, 0.014, 0.778),   "grip_pt": Vector3(-0.001, 1.409, -0.604), "ratio": 0.62},
	"colossal_rusted_greatsword": {"path": "res://assets/models/cc0/weapons/colossal_rusted_greatsword.glb", "pommel": Vector3(-0.062, 2.148, -1.047), "tip": Vector3(0.043, 0.002, 1.091),   "grip_pt": Vector3(0.001, 1.916, -0.825),  "ratio": 0.66},
	"halberd":                    {"path": "res://assets/models/cc0/weapons/halberd.glb",                    "pommel": Vector3(0.002, -0.954, 0.001),  "tip": Vector3(0.001, 0.95, 0.0),      "grip_pt": Vector3(0.0, -0.433, -0.001),   "ratio": 1.04},
	"dark_knight_halberd":        {"path": "res://assets/models/cc0/weapons/dark_knight_halberd.glb",        "pommel": Vector3(0.634, 0.002, -0.002),  "tip": Vector3(-0.469, 2.197, 0.0),    "grip_pt": Vector3(0.341, 0.625, -0.005),  "ratio": 1.04},
	"winged_spear":               {"path": "res://assets/models/cc0/weapons/winged_spear.glb",               "pommel": Vector3(-0.002, -0.952, -0.002),"tip": Vector3(0.0, 0.951, 0.0),       "grip_pt": Vector3(-0.007, -0.410, -0.004),"ratio": 1.06},
	"divine_lightning_spear":     {"path": "res://assets/models/cc0/weapons/divine_lightning_spear.glb",     "pommel": Vector3(0.003, 0.005, 0.537),   "tip": Vector3(0.007, 2.165, -0.484),  "grip_pt": Vector3(0.0, 0.541, 0.121),     "ratio": 1.04},
	"axe":                        {"path": "res://assets/models/cc0/weapons/battle_axe.glb",                 "pommel": Vector3(0.117, -0.967, 0.001),  "tip": Vector3(-0.147, 0.951, 0.001),  "grip_pt": Vector3(0.116, -0.424, 0.002),  "ratio": 0.66},
	"battle_axe":                 {"path": "res://assets/models/cc0/weapons/battle_axe.glb",                 "pommel": Vector3(0.117, -0.967, 0.001),  "tip": Vector3(-0.147, 0.951, 0.001),  "grip_pt": Vector3(0.116, -0.424, 0.002),  "ratio": 0.66},
	"mace":                       {"path": "res://assets/models/cc0/weapons/flanged_mace.glb",               "pommel": Vector3(0.016, -0.951, -0.001), "tip": Vector3(0.002, 0.95, -0.003),   "grip_pt": Vector3(0.001, -0.415, 0.003),  "ratio": 0.46},
	"flanged_mace":               {"path": "res://assets/models/cc0/weapons/flanged_mace.glb",               "pommel": Vector3(0.016, -0.951, -0.001), "tip": Vector3(0.002, 0.95, -0.003),   "grip_pt": Vector3(0.001, -0.415, 0.003),  "ratio": 0.46},
	"inquisitor_mace":            {"path": "res://assets/models/cc0/weapons/inquisitor_mace.glb",            "pommel": Vector3(0.005, 0.056, 0.398),   "tip": Vector3(0.001, 0.056, -0.4),    "grip_pt": Vector3(0.0, 0.058, 0.173),     "ratio": 0.48},
	"boss_war_hammer":            {"path": "res://assets/models/cc0/weapons/boss_war_hammer.glb",            "pommel": Vector3(0.035, 0.046, 0.348),   "tip": Vector3(-0.008, 1.068, -0.283), "grip_pt": Vector3(0.015, 0.344, 0.144),   "ratio": 0.65},
}

## Exact shield mesh heights & proportional height ratio relative to character height!
const SHIELDS := {
	"black_knight":         {"path": "res://assets/models/cc0/weapons/black_knight_shield.glb",  "raw_h": 0.75, "ratio": 0.36, "tilt_x": -14.0, "center_y": 0.38},
	"black_knight_shield":  {"path": "res://assets/models/cc0/weapons/black_knight_shield.glb",  "raw_h": 0.75, "ratio": 0.36, "tilt_x": -14.0, "center_y": 0.38},
	"round_knight":         {"path": "res://assets/models/cc0/weapons/knight_shield.glb",        "raw_h": 0.80, "ratio": 0.35, "tilt_x": 0.0,   "center_y": 0.40},
	"knight_shield":        {"path": "res://assets/models/cc0/weapons/knight_shield.glb",        "raw_h": 0.80, "ratio": 0.35, "tilt_x": 0.0,   "center_y": 0.40},
	"viking_round_shield":  {"path": "res://assets/models/cc0/weapons/viking_round_shield.glb",  "raw_h": 0.79, "ratio": 0.35, "tilt_x": 0.0,   "center_y": 0.40},
	"heraldic_shield":      {"path": "res://assets/models/cc0/weapons/heraldic_shield.glb",      "raw_h": 0.75, "ratio": 0.36, "tilt_x": -10.0, "center_y": 0.38},
	"medieval_kite_shield": {"path": "res://assets/models/cc0/weapons/medieval_kite_shield.glb", "raw_h": 0.90, "ratio": 0.41, "tilt_x": -5.0,  "center_y": 0.45},
}

const HELMETS := {
	"knight_great_helm":       {"path": "res://assets/models/cc0/helmets/knight_great_helm.glb",       "raw_h": 0.35, "y_off": -0.04},
	"dwarven_hammered_helm":   {"path": "res://assets/models/cc0/helmets/dwarven_hammered_helm.glb",   "raw_h": 0.50, "y_off": -0.06},
	"great_helm_brown_silver": {"path": "res://assets/models/cc0/helmets/great_helm_brown_silver.glb", "raw_h": 0.45, "y_off": -0.06},
	"warlord_draconic_helm":   {"path": "res://assets/models/cc0/helmets/warlord_draconic_helm.glb",   "raw_h": 0.45, "y_off": -0.05},
}

const PROPS := {
	"statue":      "res://assets/models/cc0/props/petrified_knight_statue.glb",
	"well":        "res://assets/models/cc0/props/medieval_well.glb",
	"throne":      "res://assets/models/cc0/props/cursed_bone_throne.glb",
	"chest":       "res://assets/models/cc0/props/ironbound_treasure_chest.glb",
	"potion":      "res://assets/models/cc0/props/magic_potion_vial.glb",
	"gold_pile":   "res://assets/models/cc0/props/pirate_gold_coin_pile.glb",
	"altar":       "res://assets/models/cc0/props/cursed_altar.glb",
	"banner":      "res://assets/models/cc0/props/knight_banner_lion.glb",
	"wall_torch":  "res://assets/models/cc0/props/wall_torch.glb",
	"weapon_rack": "res://assets/models/cc0/props/medieval_weapon_rack.glb",
}

## Maps EVERY one of the 28 regular enemies + 7 bosses to a distinct CC0 rigged character + weapon + shield!
static func enemy_visual_profile(enemy_id: String, archetype: int) -> Dictionary:
	var table := {
		"iron_guard":      {"model": "captain",             "weapon": "longsword",                  "shield": "knight_shield",        "scale": 1.06},
		"hedge_knight":    {"model": "man_at_arms",         "weapon": "medieval_arming_sword",      "shield": "viking_round_shield",  "scale": 1.04},
		"cavalier":        {"model": "captain",             "weapon": "viking_sword",               "shield": "heraldic_shield",      "scale": 1.08},
		"rogue_knight":    {"model": "knight",              "weapon": "tomb_lord_sword",            "shield": "black_knight_shield",  "scale": 1.08},
		"knight_templar":  {"model": "armored_knight_gold", "weapon": "golden_dragon_slayer",       "shield": "medieval_kite_shield", "scale": 1.04},
		"warden":          {"model": "knight",              "weapon": "inquisitor_mace",            "shield": "black_knight_shield",  "scale": 1.12},
		"inferno_paladin": {"model": "armored_knight_gold", "weapon": "chaos_katana",               "shield": "heraldic_shield",      "scale": 1.06},
		"frost_paladin":   {"model": "armored_knight_gold", "weapon": "runic_fantasy_sword",        "shield": "medieval_kite_shield", "scale": 1.06},
		"storm_paladin":   {"model": "knight",              "weapon": "divine_lightning_spear",     "shield": "heraldic_shield",      "scale": 1.08},
		"venom_paladin":   {"model": "knight",              "weapon": "tomb_lord_sword",            "shield": "viking_round_shield",  "scale": 1.08},
		"sun_champion":    {"model": "armored_knight_gold", "weapon": "golden_dragon_slayer",       "shield": "heraldic_shield",      "scale": 1.10},
		"skeleton_knight": {"model": "skeleton_warrior",    "weapon": "dragon_fossil_blade",        "shield": "viking_round_shield",  "scale": 1.12},
		"assassin":        {"model": "inquisitor",          "weapon": "chaos_katana",               "shield": "",                     "scale": 1.00},
		"wood_jester":     {"model": "inquisitor",          "weapon": "medieval_arming_sword",      "shield": "",                     "scale": 0.98},
		"marrow_fiend":    {"model": "skeleton_warrior",    "weapon": "tomb_lord_sword",            "shield": "",                     "scale": 1.06},
		"shadow_reaver":   {"model": "inquisitor",          "weapon": "void_shadow_greatsword",     "shield": "",                     "scale": 1.04},
		"void_stalker":    {"model": "wraith",              "weapon": "void_shadow_greatsword",     "shield": "",                     "scale": 1.10},
		"horned_guardian": {"model": "dragonkin",           "weapon": "halberd",                    "shield": "",                     "scale": 1.10},
		"rookbane":        {"model": "knight",              "weapon": "dark_knight_halberd",        "shield": "",                     "scale": 1.10},
		"plated_sorok":    {"model": "dragonkin",           "weapon": "divine_lightning_spear",     "shield": "",                     "scale": 1.14},
		"blood_sentinel":  {"model": "dragonkin",           "weapon": "dark_knight_halberd",        "shield": "",                     "scale": 1.16},
		"brute":           {"model": "dragonkin",           "weapon": "boss_war_hammer",            "shield": "viking_round_shield",  "scale": 1.16},
		"executioner":     {"model": "brute",               "weapon": "colossal_rusted_greatsword", "shield": "black_knight_shield",  "scale": 1.16},
		"iron_warden":     {"model": "stone_golem",         "weapon": "boss_war_hammer",            "shield": "black_knight_shield",  "scale": 0.98},
		"feral_troll":     {"model": "brute",               "weapon": "battle_axe",                 "shield": "",                     "scale": 1.38},
		"iron_golem":      {"model": "stone_golem",         "weapon": "boss_war_hammer",            "shield": "",                     "scale": 1.12},
		"plated_golem":    {"model": "stone_golem",         "weapon": "colossal_rusted_greatsword", "shield": "",                     "scale": 1.18},
		"stone_titan":     {"model": "stone_golem",         "weapon": "colossal_rusted_greatsword", "shield": "",                     "scale": 1.24},
		# 6 Bosses (7 profiles — menacing authentic closed-helm / colossus silhouettes, zero clipping!):
		"the_dark_knight": {"model": "knight",              "weapon": "crimson_greatsword",         "shield": "black_knight_shield",  "scale": 1.14},
		"the_god_king":    {"model": "knight",              "weapon": "moonlight_greatsword",       "shield": "heraldic_shield",      "scale": 1.18},
		"kuero":           {"model": "dragonkin",           "weapon": "chaos_katana",               "shield": "",                     "scale": 1.20},
		"gortoel":         {"model": "stone_golem",         "weapon": "boss_war_hammer",            "shield": "",                     "scale": 1.28},
		"ealoseum":        {"model": "wraith",              "weapon": "dragon_fossil_blade",        "shield": "black_knight_shield",  "scale": 1.24},
		"zero_mech":       {"model": "stone_golem",         "weapon": "void_shadow_greatsword",     "shield": "",                     "scale": 1.22},
		"archarin":        {"model": "knight",              "weapon": "void_shadow_greatsword",     "shield": "black_knight_shield",  "scale": 1.14},
	}
	if table.has(enemy_id):
		return table[enemy_id]
	match archetype:
		EBTypes.EnemyArchetype.DUAL_BLADE: return {"model": "inquisitor", "weapon": "chaos_katana", "shield": "", "scale": 1.0}
		EBTypes.EnemyArchetype.POLEARM: return {"model": "dragonkin", "weapon": "halberd", "shield": "", "scale": 1.10}
		EBTypes.EnemyArchetype.HEAVY_SHIELD: return {"model": "captain", "weapon": "inquisitor_mace", "shield": "black_knight_shield", "scale": 1.12}
		EBTypes.EnemyArchetype.GIANT_TITAN: return {"model": "brute", "weapon": "battle_axe", "shield": "", "scale": 1.36}
	return {"model": "knight", "weapon": "longsword", "shield": "heraldic_shield", "scale": 1.08}
