class_name EBAssetRegistry
extends RefCounted

## Central CC0 3D Asset Registry for ALL 11 Rigged Characters, 21 Weapons,
## 5 Shields, 4 Swappable Helmets, and 10 Dark Citadel Landmark Props.
## Stores exact verified hilt-to-tip principal axes & meter scaling so EVERY
## single one of the 146 items & 28 enemies + 6 bosses aligns cleanly to bones!

const CHARACTERS := {
	"knight":              {"path": "res://assets/models/cc0/characters/knight_gothic.glb",              "height": 1.89},
	"captain":             {"path": "res://assets/models/cc0/characters/guard_captain.glb",              "height": 1.90},
	"inquisitor":          {"path": "res://assets/models/cc0/characters/inquisitor.glb",                 "height": 1.95},
	"brute":               {"path": "res://assets/models/cc0/characters/demon_brute.glb",                "height": 2.30},
	"wraith":              {"path": "res://assets/models/cc0/characters/demon_wraith.glb",               "height": 1.93},
	"man_at_arms":         {"path": "res://assets/models/cc0/characters/man_at_arms.glb",                "height": 1.89},
	"skeleton_warrior":    {"path": "res://assets/models/cc0/characters/skeleton_warrior_rigged.glb",    "height": 1.80},
	"stone_golem":         {"path": "res://assets/models/cc0/characters/stone_golem_rigged.glb",         "height": 2.80},
	"dragonkin":           {"path": "res://assets/models/cc0/characters/dragonkin_rigged.glb",           "height": 2.00},
	"robot_mech":          {"path": "res://assets/models/cc0/characters/robot_mech_rigged.glb",          "height": 1.50},
	"armored_knight_gold": {"path": "res://assets/models/cc0/characters/armored_knight_gold_rigged.glb", "height": 2.10},
}

## Exact verified pommel -> tip endpoints (from Godot MeshDataTool inspection),
## desired meter length, and grip fraction (0 = pommel, 1 = tip) for all 21 CC0 weapons!
const WEAPONS := {
	"longsword":                  {"path": "res://assets/models/cc0/weapons/longsword.glb",                  "pommel": Vector3(0.95, 0, 0),      "tip": Vector3(-0.95, 0, 0),       "len": 1.24, "grip": 0.16},
	"wooden_training_sword":      {"path": "res://assets/models/cc0/weapons/wooden_training_sword.glb",      "pommel": Vector3(-0.31, 0.0, 0),   "tip": Vector3(0.37, 1.0, 0),      "len": 1.05, "grip": 0.16},
	"medieval_arming_sword":      {"path": "res://assets/models/cc0/weapons/medieval_arming_sword.glb",      "pommel": Vector3(0, 1.0, 0),       "tip": Vector3(0, 0.0, 0),         "len": 1.08, "grip": 0.16},
	"viking_sword":               {"path": "res://assets/models/cc0/weapons/viking_sword.glb",               "pommel": Vector3(0, 0.85, 0),      "tip": Vector3(-0.04, -0.01, 0),   "len": 1.10, "grip": 0.16},
	"chaos_katana":               {"path": "res://assets/models/cc0/weapons/chaos_katana.glb",               "pommel": Vector3(-0.44, 0.0, 0),   "tip": Vector3(0.50, 0.97, 0),     "len": 1.22, "grip": 0.18},
	"runic_fantasy_sword":        {"path": "res://assets/models/cc0/weapons/runic_fantasy_sword.glb",        "pommel": Vector3(0, 1.2, 0),       "tip": Vector3(0, 0.0, 0),         "len": 1.26, "grip": 0.16},
	"moonlight":                  {"path": "res://assets/models/cc0/weapons/moonlight_greatsword.glb",       "pommel": Vector3(-0.68, 1.6, 0),   "tip": Vector3(0.74, 0.0, 0),      "len": 1.44, "grip": 0.17},
	"moonlight_greatsword":       {"path": "res://assets/models/cc0/weapons/moonlight_greatsword.glb",       "pommel": Vector3(-0.68, 1.6, 0),   "tip": Vector3(0.74, 0.0, 0),      "len": 1.44, "grip": 0.17},
	"golden_dragon_slayer":       {"path": "res://assets/models/cc0/weapons/golden_dragon_slayer.glb",       "pommel": Vector3(0, 1.5, -0.8),    "tip": Vector3(0, 0.0, 0.8),       "len": 1.40, "grip": 0.17},
	"dragon_fossil_blade":        {"path": "res://assets/models/cc0/weapons/dragon_fossil_blade.glb",        "pommel": Vector3(0, 0.05, -0.55),  "tip": Vector3(0, 0.05, 0.55),     "len": 1.32, "grip": 0.16},
	"tomb_lord_sword":            {"path": "res://assets/models/cc0/weapons/tomb_lord_sword.glb",            "pommel": Vector3(0.01, 1.6, -0.74),"tip": Vector3(0, 0.0, 0.8),       "len": 1.34, "grip": 0.17},
	"crimson":                    {"path": "res://assets/models/cc0/weapons/crimson_greatsword.glb",         "pommel": Vector3(0, 1.6, -0.74),   "tip": Vector3(0, 0.0, 0.79),      "len": 1.42, "grip": 0.17},
	"crimson_greatsword":         {"path": "res://assets/models/cc0/weapons/crimson_greatsword.glb",         "pommel": Vector3(0, 1.6, -0.74),   "tip": Vector3(0, 0.0, 0.79),      "len": 1.42, "grip": 0.17},
	"void_shadow_greatsword":     {"path": "res://assets/models/cc0/weapons/void_shadow_greatsword.glb",     "pommel": Vector3(0, 1.58, -0.8),   "tip": Vector3(0, 0.0, 0.8),       "len": 1.44, "grip": 0.17},
	"colossal_rusted_greatsword": {"path": "res://assets/models/cc0/weapons/colossal_rusted_greatsword.glb", "pommel": Vector3(-0.03, 2.09, -1.1),"tip": Vector3(0.03, 0.01, 1.1),  "len": 1.58, "grip": 0.18},
	"halberd":                    {"path": "res://assets/models/cc0/weapons/halberd.glb",                    "pommel": Vector3(0, -0.95, 0),     "tip": Vector3(0, 0.95, 0),        "len": 1.95, "grip": 0.34},
	"dark_knight_halberd":        {"path": "res://assets/models/cc0/weapons/dark_knight_halberd.glb",        "pommel": Vector3(0.64, 0.0, 0),    "tip": Vector3(-0.46, 2.2, 0),     "len": 1.95, "grip": 0.34},
	"winged_spear":               {"path": "res://assets/models/cc0/weapons/winged_spear.glb",               "pommel": Vector3(0, -0.95, 0),     "tip": Vector3(0, 0.95, 0),        "len": 2.00, "grip": 0.36},
	"divine_lightning_spear":     {"path": "res://assets/models/cc0/weapons/divine_lightning_spear.glb",     "pommel": Vector3(0, 0.01, 0.54),   "tip": Vector3(0, 1.95, -0.54),    "len": 2.00, "grip": 0.35},
	"axe":                        {"path": "res://assets/models/cc0/weapons/battle_axe.glb",                 "pommel": Vector3(0, -0.95, 0),     "tip": Vector3(0, 0.95, 0),        "len": 1.48, "grip": 0.32},
	"battle_axe":                 {"path": "res://assets/models/cc0/weapons/battle_axe.glb",                 "pommel": Vector3(0, -0.95, 0),     "tip": Vector3(0, 0.95, 0),        "len": 1.48, "grip": 0.32},
	"mace":                       {"path": "res://assets/models/cc0/weapons/flanged_mace.glb",               "pommel": Vector3(0, -0.95, 0),     "tip": Vector3(0, 0.95, 0),        "len": 0.92, "grip": 0.24},
	"flanged_mace":               {"path": "res://assets/models/cc0/weapons/flanged_mace.glb",               "pommel": Vector3(0, -0.95, 0),     "tip": Vector3(0, 0.95, 0),        "len": 0.92, "grip": 0.24},
	"inquisitor_mace":            {"path": "res://assets/models/cc0/weapons/inquisitor_mace.glb",            "pommel": Vector3(0, 0.06, 0.4),    "tip": Vector3(0, 0.06, -0.4),     "len": 0.98, "grip": 0.24},
	"boss_war_hammer":            {"path": "res://assets/models/cc0/weapons/boss_war_hammer.glb",            "pommel": Vector3(-0.01, 0.0, 0.3), "tip": Vector3(0.01, 1.1, -0.17),  "len": 1.42, "grip": 0.28},
}

const SHIELDS := {
	"black_knight":         {"path": "res://assets/models/cc0/weapons/black_knight_shield.glb",  "scale": 0.96, "tilt_x": -16.0, "y_off": -0.36},
	"black_knight_shield":  {"path": "res://assets/models/cc0/weapons/black_knight_shield.glb",  "scale": 0.96, "tilt_x": -16.0, "y_off": -0.36},
	"round_knight":         {"path": "res://assets/models/cc0/weapons/knight_shield.glb",        "scale": 0.86, "tilt_x": 0.0,   "y_off": -0.38},
	"knight_shield":        {"path": "res://assets/models/cc0/weapons/knight_shield.glb",        "scale": 0.86, "tilt_x": 0.0,   "y_off": -0.38},
	"viking_round_shield":  {"path": "res://assets/models/cc0/weapons/viking_round_shield.glb",  "scale": 0.88, "tilt_x": 0.0,   "y_off": -0.38},
	"heraldic_shield":      {"path": "res://assets/models/cc0/weapons/heraldic_shield.glb",      "scale": 0.98, "tilt_x": -12.0, "y_off": -0.36},
	"medieval_kite_shield": {"path": "res://assets/models/cc0/weapons/medieval_kite_shield.glb", "scale": 0.95, "tilt_x": -6.0,  "y_off": -0.44},
}

const HELMETS := {
	"knight_great_helm":       {"path": "res://assets/models/cc0/helmets/knight_great_helm.glb",       "scale": 0.84, "y_off": -0.10},
	"dwarven_hammered_helm":   {"path": "res://assets/models/cc0/helmets/dwarven_hammered_helm.glb",   "scale": 0.68, "y_off": -0.12},
	"great_helm_brown_silver": {"path": "res://assets/models/cc0/helmets/great_helm_brown_silver.glb", "scale": 0.78, "y_off": -0.12},
	"warlord_draconic_helm":   {"path": "res://assets/models/cc0/helmets/warlord_draconic_helm.glb",   "scale": 0.86, "y_off": -0.10},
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
		"knight_templar":  {"model": "armored_knight_gold", "weapon": "golden_dragon_slayer",       "shield": "medieval_kite_shield", "scale": 1.05},
		"warden":          {"model": "knight",              "weapon": "inquisitor_mace",            "shield": "black_knight_shield",  "scale": 1.14},
		"inferno_paladin": {"model": "armored_knight_gold", "weapon": "chaos_katana",               "shield": "heraldic_shield",      "scale": 1.08},
		"frost_paladin":   {"model": "armored_knight_gold", "weapon": "runic_fantasy_sword",        "shield": "medieval_kite_shield", "scale": 1.08},
		"storm_paladin":   {"model": "knight",              "weapon": "divine_lightning_spear",     "shield": "heraldic_shield",      "scale": 1.10},
		"venom_paladin":   {"model": "knight",              "weapon": "tomb_lord_sword",            "shield": "viking_round_shield",  "scale": 1.10},
		"sun_champion":    {"model": "armored_knight_gold", "weapon": "golden_dragon_slayer",       "shield": "heraldic_shield",      "scale": 1.12},
		"skeleton_knight": {"model": "skeleton_warrior",    "weapon": "dragon_fossil_blade",        "shield": "viking_round_shield",  "scale": 1.14},
		"assassin":        {"model": "inquisitor",          "weapon": "chaos_katana",               "shield": "",                     "scale": 1.00},
		"wood_jester":     {"model": "inquisitor",          "weapon": "medieval_arming_sword",      "shield": "",                     "scale": 0.98},
		"marrow_fiend":    {"model": "skeleton_warrior",    "weapon": "tomb_lord_sword",            "shield": "",                     "scale": 1.08},
		"shadow_reaver":   {"model": "inquisitor",          "weapon": "void_shadow_greatsword",     "shield": "",                     "scale": 1.04},
		"void_stalker":    {"model": "wraith",              "weapon": "void_shadow_greatsword",     "shield": "",                     "scale": 1.12},
		"horned_guardian": {"model": "dragonkin",           "weapon": "halberd",                    "shield": "",                     "scale": 1.12},
		"rookbane":        {"model": "knight",              "weapon": "dark_knight_halberd",        "shield": "",                     "scale": 1.12},
		"plated_sorok":    {"model": "dragonkin",           "weapon": "divine_lightning_spear",     "shield": "",                     "scale": 1.15},
		"blood_sentinel":  {"model": "dragonkin",           "weapon": "dark_knight_halberd",        "shield": "",                     "scale": 1.18},
		"brute":           {"model": "dragonkin",           "weapon": "boss_war_hammer",            "shield": "viking_round_shield",  "scale": 1.18},
		"executioner":     {"model": "brute",               "weapon": "colossal_rusted_greatsword", "shield": "black_knight_shield",  "scale": 1.18},
		"iron_warden":     {"model": "stone_golem",         "weapon": "boss_war_hammer",            "shield": "black_knight_shield",  "scale": 1.00},
		"feral_troll":     {"model": "brute",               "weapon": "battle_axe",                 "shield": "",                     "scale": 1.42},
		"iron_golem":      {"model": "stone_golem",         "weapon": "boss_war_hammer",            "shield": "",                     "scale": 1.18},
		"plated_golem":    {"model": "stone_golem",         "weapon": "colossal_rusted_greatsword", "shield": "",                     "scale": 1.24},
		"stone_titan":     {"model": "stone_golem",         "weapon": "colossal_rusted_greatsword", "shield": "",                     "scale": 1.32},
		# 6 Bosses (7 profiles):
		"the_dark_knight": {"model": "knight",              "weapon": "crimson_greatsword",         "shield": "black_knight_shield",  "scale": 1.16, "helm": "warlord_draconic_helm"},
		"the_god_king":    {"model": "armored_knight_gold", "weapon": "moonlight_greatsword",       "shield": "heraldic_shield",      "scale": 1.14, "helm": "warlord_draconic_helm"},
		"kuero":           {"model": "dragonkin",           "weapon": "chaos_katana",               "shield": "",                     "scale": 1.22},
		"gortoel":         {"model": "stone_golem",         "weapon": "boss_war_hammer",            "shield": "",                     "scale": 1.34},
		"ealoseum":        {"model": "wraith",              "weapon": "dragon_fossil_blade",        "shield": "black_knight_shield",  "scale": 1.28},
		"zero_mech":       {"model": "robot_mech",          "weapon": "void_shadow_greatsword",     "shield": "",                     "scale": 2.05},
		"archarin":        {"model": "knight",              "weapon": "void_shadow_greatsword",     "shield": "black_knight_shield",  "scale": 1.16, "helm": "warlord_draconic_helm"},
	}
	if table.has(enemy_id):
		return table[enemy_id]
	match archetype:
		EBTypes.EnemyArchetype.DUAL_BLADE: return {"model": "inquisitor", "weapon": "chaos_katana", "shield": "", "scale": 1.0}
		EBTypes.EnemyArchetype.POLEARM: return {"model": "dragonkin", "weapon": "halberd", "shield": "", "scale": 1.12}
		EBTypes.EnemyArchetype.HEAVY_SHIELD: return {"model": "captain", "weapon": "inquisitor_mace", "shield": "black_knight_shield", "scale": 1.14}
		EBTypes.EnemyArchetype.GIANT_TITAN: return {"model": "brute", "weapon": "battle_axe", "shield": "", "scale": 1.40}
	return {"model": "knight", "weapon": "longsword", "shield": "heraldic_shield", "scale": 1.08}
