class_name EBAssetRegistry
extends RefCounted

## Imported model dimensions in metres. The palm frames belong to the
## skinned meshes, not to the weapon catalogue (see tools/import/grip_pose.gd).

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
	"robot_mech":          {"path": "res://assets/models/cc0/characters/robot_mech_rigged.glb",          "height": 1.50,
		"helm_scale": 1.16, "helm_seat": Vector3(0, -0.091, 0.002)},
	"armored_knight_gold": {"path": "res://assets/models/cc0/characters/armored_knight_gold_rigged.glb", "height": 2.10},
}

## Anchor on the middle of the usable shaft, not the pommel or the AABB.
## "axis" is local to the handle (not necessarily parallel to a curved blade).
## "radius" is the handle radius after import; "ratio" is length / stature.
const WEAPONS := {
	"longsword":                  {"path": "res://assets/models/cc0/weapons/longsword.glb",                  "pommel": Vector3(0.951, 0, 0),      "tip": Vector3(-0.951, 0, 0),      "grip_pt": Vector3(0.672, -0.001, -0.001), "radius": 0.035, "ratio": 0.54},
	"wooden_training_sword":      {"path": "res://assets/models/cc0/weapons/wooden_training_sword.glb",      "pommel": Vector3(-0.35, 0.025, 0), "tip": Vector3(0.371, 1, 0),       "grip_pt": Vector3(-0.271, 0.131, 0),  "radius": 0.031, "ratio": 0.46},
	"medieval_arming_sword":      {"path": "res://assets/models/cc0/weapons/medieval_arming_sword.glb",      "pommel": Vector3(0, 1, 0),         "tip": Vector3.ZERO,               "grip_pt": Vector3(0, 0.856, 0),       "radius": 0.028, "ratio": 0.49},
	"viking_sword":               {"path": "res://assets/models/cc0/weapons/viking_sword.glb",               "pommel": Vector3(0, -0.032, 0),    "tip": Vector3(0, 1.048, 0),       "grip_pt": Vector3(0, 0.103, 0),       "radius": 0.023, "ratio": 0.51},
	"chaos_katana":               {"path": "res://assets/models/cc0/weapons/chaos_katana.glb",               "pommel": Vector3(-0.486, 0.035, 0),"tip": Vector3(0.493, 0.961, 0),   "grip_pt": Vector3(-0.335, 0.136, 0),  "radius": 0.027, "ratio": 0.55, "axis": Vector3(0.805, 0.594, 0)},
	"runic_fantasy_sword":        {"path": "res://assets/models/cc0/weapons/runic_fantasy_sword.glb",        "pommel": Vector3(0, 1.2, 0),       "tip": Vector3.ZERO,               "grip_pt": Vector3(0, 1.03, 0),        "radius": 0.023, "ratio": 0.55},
	"moonlight_greatsword":       {"path": "res://assets/models/cc0/weapons/moonlight_greatsword.glb",       "pommel": Vector3(-0.725, 1.577, 0),"tip": Vector3(0.741, 0.005, 0),   "grip_pt": Vector3(-0.491, 1.315, 0),  "radius": 0.034, "ratio": 0.57},
	"golden_dragon_slayer":       {"path": "res://assets/models/cc0/weapons/golden_dragon_slayer.glb",       "pommel": Vector3(0, 1.574, -0.782),"tip": Vector3(0, 0.003, 0.8),     "grip_pt": Vector3(0, 1.334, -0.532),  "radius": 0.041, "ratio": 0.57},
	"dragon_fossil_blade":        {"path": "res://assets/models/cc0/weapons/dragon_fossil_blade.glb",        "pommel": Vector3(0, 0.053, -0.55), "tip": Vector3(0, 0.053, 0.55),    "grip_pt": Vector3(0, 0.053, -0.404),  "radius": 0.020, "ratio": 0.55},
	"tomb_lord_sword":            {"path": "res://assets/models/cc0/weapons/tomb_lord_sword.glb",            "pommel": Vector3(0, 1.578, -0.778),"tip": Vector3(0, 0.006, 0.799),   "grip_pt": Vector3(0.003, 1.341, -0.530), "radius": 0.042, "ratio": 0.56},
	"crimson_greatsword":         {"path": "res://assets/models/cc0/weapons/crimson_greatsword.glb",         "pommel": Vector3(0, 1.584, -0.79), "tip": Vector3(0, 0.001, 0.797),   "grip_pt": Vector3(0, 1.33, -0.53),    "radius": 0.040, "ratio": 0.59},
	"void_shadow_greatsword":     {"path": "res://assets/models/cc0/weapons/void_shadow_greatsword.glb",     "pommel": Vector3(0, 1.582, -0.764),"tip": Vector3(0, 0.014, 0.778),   "grip_pt": Vector3(0, 1.335, -0.53),   "radius": 0.043, "ratio": 0.59},
	"colossal_rusted_greatsword": {"path": "res://assets/models/cc0/weapons/colossal_rusted_greatsword.glb", "pommel": Vector3(0, 2.148, -1.047),"tip": Vector3(0, 0.002, 1.091),   "grip_pt": Vector3(0.005, 1.806, -0.719), "radius": 0.066, "ratio": 0.63},
	"halberd":                    {"path": "res://assets/models/cc0/weapons/halberd.glb",                    "pommel": Vector3(0, -0.954, 0),    "tip": Vector3(0, 0.95, 0),        "grip_pt": Vector3(0, -0.433, 0),      "radius": 0.022, "ratio": 0.97, "head": 0.68},
	"dark_knight_halberd":        {"path": "res://assets/models/cc0/weapons/dark_knight_halberd.glb",        "pommel": Vector3(0.634, 0.002, 0), "tip": Vector3(-0.469, 2.197, 0),  "grip_pt": Vector3(0.342, 0.625, 0),   "radius": 0.033, "ratio": 0.98, "head": 0.63, "axis": Vector3(-0.454, 0.891, 0)},
	"winged_spear":               {"path": "res://assets/models/cc0/weapons/winged_spear.glb",               "pommel": Vector3(0, -0.952, 0),    "tip": Vector3(0, 0.951, 0),       "grip_pt": Vector3(-0.001, -0.41, 0),  "radius": 0.021, "ratio": 1.01, "head": 0.72},
	"divine_lightning_spear":     {"path": "res://assets/models/cc0/weapons/divine_lightning_spear.glb",     "pommel": Vector3(0, 0, -0.033),    "tip": Vector3(0, 2.2, -0.033),    "grip_pt": Vector3(0, 0.48, -0.033),   "radius": 0.024, "ratio": 0.98, "head": 0.54, "edge": Vector3.FORWARD},
	"battle_axe":                 {"path": "res://assets/models/cc0/weapons/battle_axe.glb",                 "pommel": Vector3(0.116, -0.967, 0),"tip": Vector3(-0.147, 0.951, 0),  "grip_pt": Vector3(0.114, -0.424, 0),  "radius": 0.046, "ratio": 0.63, "head": 0.74, "axis": Vector3.UP},
	"flanged_mace":               {"path": "res://assets/models/cc0/weapons/flanged_mace.glb",               "pommel": Vector3(0, -0.951, 0),    "tip": Vector3(0, 0.95, 0),        "grip_pt": Vector3(0, -0.415, 0),      "radius": 0.055, "ratio": 0.44, "head": 0.70},
	"inquisitor_mace":            {"path": "res://assets/models/cc0/weapons/inquisitor_mace.glb",            "pommel": Vector3(0, 0.057, 0.398), "tip": Vector3(0, 0.057, -0.4),    "grip_pt": Vector3(-0.001, 0.057, 0.173), "radius": 0.019, "ratio": 0.45, "head": 0.61},
	"boss_war_hammer":            {"path": "res://assets/models/cc0/weapons/boss_war_hammer.glb",            "pommel": Vector3(0, 0.026, 0.34),  "tip": Vector3(0, 1.076, -0.309),  "grip_pt": Vector3(0.001, 0.3405, 0.1384), "radius": 0.032, "ratio": 0.56, "head": 0.56},
	"viking_sword_helicoidal":    {"path": "res://assets/models/cc0/weapons/viking_sword_helicoidal.glb",    "pommel": Vector3(0, 0.782, -0.374), "tip": Vector3(0, 0.002, 0.393),   "grip_pt": Vector3(0.0011, 0.6277, -0.2384), "radius": 0.032, "ratio": 0.47},
	"medieval_longsword":         {"path": "res://assets/models/cc0/weapons/medieval_longsword.glb",         "pommel": Vector3(0, 1.2, 0),       "tip": Vector3.ZERO,              "grip_pt": Vector3(0, 1.02, 0),        "radius": 0.032, "ratio": 0.55},
	"exile_sword":                {"path": "res://assets/models/cc0/weapons/exile_sword.glb",                "pommel": Vector3(0, 1.058, -0.537), "tip": Vector3(0, 0.002, 0.547),   "grip_pt": Vector3(0, 0.873, -0.339),   "radius": 0.039, "ratio": 0.54, "head": 0.39},
	"absolute_shadow_sword":      {"path": "res://assets/models/cc0/weapons/absolute_shadow_sword.glb",      "pommel": Vector3(0, 1.036, -0.537), "tip": Vector3(0, 0.002, 0.546),   "grip_pt": Vector3(0, 0.8841, -0.3529), "radius": 0.030, "ratio": 0.57},
	"holy_war_halberd":           {"path": "res://assets/models/cc0/weapons/holy_war_halberd.glb",           "pommel": Vector3(0.505, 0.011, 0), "tip": Vector3(-0.288, 2.196, 0),  "grip_pt": Vector3(0.305, 0.553, 0),   "radius": 0.0495, "ratio": 0.61, "head": 0.70},
	"cutlass":                    {"path": "res://assets/models/cc0/weapons/cutlass.glb",                    "pommel": Vector3(-0.396, 0.088, 0), "tip": Vector3(0.417, 0.078, 0),   "grip_pt": Vector3(-0.326, 0.088, 0),  "radius": 0.0133, "ratio": 0.50, "axis": Vector3.RIGHT},
	"rapier":                     {"path": "res://assets/models/cc0/weapons/rapier.glb",                     "pommel": Vector3(-0.522, 0.014, 0), "tip": Vector3(0.522, 0.009, 0),   "grip_pt": Vector3(-0.411, 0.01434, 0), "radius": 0.0126, "ratio": 0.56, "axis": Vector3.RIGHT, "edge": Vector3.BACK, "head": 0.22},
	"trident":                    {"path": "res://assets/models/cc0/weapons/trident.glb",                    "pommel": Vector3(-0.9, 0.02, 0),    "tip": Vector3(0.9, 0.023, 0),     "grip_pt": Vector3(-0.342, 0.0209, 0),  "radius": 0.0164, "ratio": 0.97, "edge": Vector3.BACK, "head": 0.74},
	"war_hammer":                 {"path": "res://assets/models/cc0/weapons/war_hammer.glb",                 "pommel": Vector3(-0.447, 0.018, -0.0148), "tip": Vector3(0.447, 0.05, -0.014), "grip_pt": Vector3(-0.295, 0.0231, -0.0148), "radius": 0.0188, "ratio": 0.51, "edge": Vector3.BACK, "head": 0.78},
	"scythe":                     {"path": "res://assets/models/cc0/weapons/scythe.glb",                     "pommel": Vector3(-0.861, 0.0199, -0.337), "tip": Vector3(0.673, 0.0025, 0.3674), "grip_pt": Vector3(-0.3799, 0.0211, -0.34765), "radius": 0.0187, "ratio": 0.90, "axis": Vector3.RIGHT, "edge": Vector3.BACK, "heel": Vector3(0.77, 0.012, -0.325)},
}

## Tilt compensates the source's lean about its centre, not the origin at its foot.
## "back" is the resting plane of the back of the boss, along the outward normal.
## "mount" fits the two bail ends inside the plate: depth beyond the back
## as a fraction of shield height, then dz/dy along the raked mounting strip.
const SHIELDS := {
	"black_knight_shield":  {"path": "res://assets/models/cc0/weapons/black_knight_shield.glb",  "raw_h": 0.75, "ratio": 0.35, "tilt_x": 20.4, "back": 0.045,  "mount": Vector2(0.049, 0.05)},
	"knight_shield":        {"path": "res://assets/models/cc0/weapons/knight_shield.glb",        "raw_h": 0.80, "ratio": 0.33, "tilt_x": 0.0,  "back": -0.060, "mount": Vector2(0.055, 0.0)},
	"viking_round_shield":  {"path": "res://assets/models/cc0/weapons/viking_round_shield.glb",  "raw_h": 0.79, "ratio": 0.34, "tilt_x": 0.0,  "back": -0.070, "mount": Vector2(0.057, 0.0)},
	"heraldic_shield":      {"path": "res://assets/models/cc0/weapons/heraldic_shield.glb",      "raw_h": 0.75, "ratio": 0.35, "tilt_x": 8.9,  "back": -0.015, "mount": Vector2(0.073, 0.20)},
	"medieval_kite_shield": {"path": "res://assets/models/cc0/weapons/medieval_kite_shield.glb", "raw_h": 0.90, "ratio": 0.40, "tilt_x": 4.2,  "back": 0.018,  "mount": Vector2(0.030, 0.09)},
	"round_wood_iron_bound_shield": {"path": "res://assets/models/cc0/weapons/round_wood_iron_bound_shield.glb", "raw_h": 0.40, "ratio": 0.35, "tilt_x": 0.0, "back": -0.012, "mount": Vector2(0.049, 0.0)},
	"buckler":       {"path": "res://assets/models/cc0/weapons/buckler.glb",      "raw_h": 0.351,  "ratio": 0.27, "tilt_x": 90.0, "center": Vector3.ZERO, "back": 0.033, "mount": Vector2(0.0114, 0.0), "curvature": 0.32},
	"kite_shield":   {"path": "res://assets/models/cc0/weapons/kite_shield.glb",  "raw_h": 1.019,  "ratio": 0.42, "tilt_x": 90.0, "center": Vector3.ZERO, "back": 0.036, "mount": Vector2(0.021, 0.0)},
	"tower_shield":  {"path": "res://assets/models/cc0/weapons/tower_shield.glb", "raw_h": 1.2983, "ratio": 0.45, "tilt_x": 0.0, "back": -0.004, "mount": Vector2(0.012, 0.0)},
}

const HELMETS := {
	"stone_sallet":            {"path": "res://assets/models/forge/stone_sallet.glb", "raw_h": 0.35, "ratio": 0.18},
	"raven_mask":              {"path": "res://assets/models/forge/raven_mask.glb",  "raw_h": 0.35, "ratio": 0.18},
	"toll_crown":              {"path": "res://assets/models/forge/toll_crown.glb",   "raw_h": 0.332, "ratio": 0.174},
	"knight_great_helm":       {"path": "res://assets/models/cc0/helmets/knight_great_helm.glb",       "raw_h": 0.35,  "ratio": 0.18},
	"dwarven_hammered_helm":   {"path": "res://assets/models/cc0/helmets/dwarven_hammered_helm.glb",   "raw_h": 0.50,  "ratio": 0.19},
	"great_helm_brown_silver": {"path": "res://assets/models/cc0/helmets/great_helm_brown_silver.glb", "raw_h": 0.45,  "ratio": 0.22, "cap": Vector3(0.85, 0.84, 0.88)},
	"warlord_draconic_helm":   {"path": "res://assets/models/cc0/helmets/warlord_draconic_helm.glb",   "shell": "dwarven_hammered_helm", "ratio": 0.19, "crest_scale": 3.1, "crest_position": Vector3(0, 0.315, -0.024)},
	"great_helm":              {"path": "res://assets/models/cc0/helmets/great_helm.glb",              "raw_h": 0.332, "ratio": 0.175},
	"knight_helmet":           {"path": "res://assets/models/cc0/helmets/knight_helmet.glb",           "raw_h": 0.4082, "ratio": 0.215, "cap": Vector3(0.84, 0.69, 0.84)},
	"knight_visored_helmet":   {"path": "res://assets/models/cc0/helmets/knight_visored_helmet.glb",   "raw_h": 0.60, "ratio": 0.22, "seat_y": -0.048, "cap": Vector3(0.75, 1, 0.80)},
	"viking_helmet":           {"path": "res://assets/models/cc0/helmets/viking_helmet.glb",           "shell": "great_helm", "ratio": 0.17, "crest_scale": 1.18, "crest_position": Vector3(0, 0.144, 0.0)},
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
	"gothic_window": "res://assets/models/cc0/props/gothic_stained_window.glb",
	"magic_lantern": "res://assets/models/cc0/props/magic_lantern.glb",
	"prison_cage": "res://assets/models/cc0/props/prison_cage.glb",
	"bridge_griffin": "res://assets/models/cc0/props/fantasy_griffin.glb",
}

## Describe the visible mesh, not a player item (several items can use
## the same mesh, and an enemy doesn't inherit their prices or bonuses).
const ARMAMENTS := {
	"longsword": "精钢长剑", "medieval_arming_sword": "骑士佩剑", "viking_sword": "北境阔剑",
	"tomb_lord_sword": "墓主重剑", "golden_dragon_slayer": "黄金巨剑", "inquisitor_mace": "钉头锤",
	"chaos_katana": "弯刀", "runic_fantasy_sword": "符文剑", "divine_lightning_spear": "雷光长枪",
	"dragon_fossil_blade": "龙骨剑", "void_shadow_greatsword": "虚空重剑", "halberd": "长戟",
	"dark_knight_halberd": "黑铁战戟", "boss_war_hammer": "骸骨战锤", "colossal_rusted_greatsword": "锈蚀巨剑",
	"battle_axe": "战斧", "crimson_greatsword": "绯红巨剑", "moonlight_greatsword": "月光大剑",
	"holy_war_halberd": "双刃巨斧", "war_hammer": "铁战锤", "cutlass": "短弯刀",
	"absolute_shadow_sword": "黑曜刃", "medieval_longsword": "十字长剑",
	"trident": "分水三叉戟", "flanged_mace": "六棱锤", "rapier": "细刃刺剑",
	"knight_shield": "彩绘圆盾", "viking_round_shield": "铁箍圆盾", "heraldic_shield": "纹章盾",
	"black_knight_shield": "黑铁重盾", "medieval_kite_shield": "鸢盾", "buckler": "小圆盾", "tower_shield": "塔盾",
}

## Visual loadouts share the same fitted models as the armory.
static func enemy_visual_profile(enemy_id: String, archetype: int) -> Dictionary:
	var table := {
		"iron_guard":      {"model": "captain",             "weapon": "longsword",                  "shield": "knight_shield",        "scale": 1.06},
		"hedge_knight":    {"model": "man_at_arms",         "weapon": "medieval_arming_sword",      "shield": "viking_round_shield",  "scale": 1.04},
		"cavalier":        {"model": "captain",             "weapon": "viking_sword",               "shield": "heraldic_shield",      "scale": 1.08, "helmet": "knight_helmet"},
		"rogue_knight":    {"model": "knight",              "weapon": "tomb_lord_sword",            "shield": "black_knight_shield",  "scale": 1.08, "helmet": "viking_helmet"},
		"knight_templar":  {"model": "armored_knight_gold", "weapon": "golden_dragon_slayer",       "shield": "medieval_kite_shield", "scale": 1.04, "helmet": "knight_great_helm", "crest": "wings"},
		"warden":          {"model": "knight",              "weapon": "inquisitor_mace",            "shield": "black_knight_shield",  "scale": 1.12, "helmet": "great_helm"},
		"inferno_paladin": {"model": "armored_knight_gold", "weapon": "chaos_katana",               "shield": "heraldic_shield",      "scale": 1.06},
		"frost_paladin":   {"model": "armored_knight_gold", "weapon": "runic_fantasy_sword",        "shield": "medieval_kite_shield", "scale": 1.06, "helmet": "dwarven_hammered_helm", "crest": "shards"},
		"storm_paladin":   {"model": "knight",              "weapon": "medieval_longsword",         "shield": "heraldic_shield",      "scale": 1.08, "helmet": "knight_great_helm", "crest": "comb"},
		"venom_paladin":   {"model": "knight",              "weapon": "tomb_lord_sword",            "shield": "viking_round_shield",  "scale": 1.08, "helmet": "knight_visored_helmet", "crest": "swept"},
		"sun_champion":    {"model": "armored_knight_gold", "weapon": "golden_dragon_slayer",       "shield": "heraldic_shield",      "scale": 1.10, "helmet": "great_helm_brown_silver", "crest": "sunburst"},
		"skeleton_knight": {"model": "skeleton_warrior",    "weapon": "dragon_fossil_blade",        "shield": "buckler",              "scale": 1.12, "wide_guard": true},
		"assassin":        {"model": "inquisitor",          "weapon": "chaos_katana",               "shield": "",                     "scale": 1.00},
		"wood_jester":     {"model": "inquisitor",          "weapon": "cutlass",                   "shield": "",                     "scale": 0.98, "crest": "wings"},
		"marrow_fiend":    {"model": "skeleton_warrior",    "weapon": "tomb_lord_sword",            "shield": "",                     "scale": 1.06, "crest": "crown"},
		"shadow_reaver":   {"model": "inquisitor",          "weapon": "absolute_shadow_sword",      "shield": "",                     "scale": 1.04, "crest": "shards"},
		"void_stalker":    {"model": "wraith",              "weapon": "void_shadow_greatsword",     "shield": "",                     "scale": 1.10},
		"horned_guardian": {"model": "dragonkin",           "weapon": "halberd",                    "shield": "",                     "scale": 1.10},
		"rookbane":        {"model": "knight",              "weapon": "dark_knight_halberd",        "shield": "",                     "scale": 1.10},
		"plated_sorok":    {"model": "dragonkin",           "weapon": "divine_lightning_spear",     "shield": "",                     "scale": 1.14, "crest": "comb"},
		"blood_sentinel":  {"model": "dragonkin",           "weapon": "dark_knight_halberd",        "shield": "",                     "scale": 1.16, "crest": "swept"},
		"brute":           {"model": "dragonkin",           "weapon": "boss_war_hammer",            "shield": "viking_round_shield",  "scale": 1.16, "wide_guard": true},
		"executioner":     {"model": "brute",               "weapon": "colossal_rusted_greatsword", "shield": "black_knight_shield",  "scale": 1.16, "wide_guard": true},
		"iron_warden":     {"model": "stone_golem",         "weapon": "boss_war_hammer",            "shield": "tower_shield",         "scale": 0.98},
		"feral_troll":     {"model": "brute",               "weapon": "battle_axe",                 "shield": "",                     "scale": 1.38},
		"iron_golem":      {"model": "stone_golem",         "weapon": "boss_war_hammer",            "shield": "",                     "scale": 1.12},
		"plated_golem":    {"model": "stone_golem",         "weapon": "holy_war_halberd",           "shield": "",                     "scale": 1.18, "crest": "shards"},
		"stone_titan":     {"model": "stone_golem",         "weapon": "colossal_rusted_greatsword", "shield": "",                     "scale": 1.24, "crest": "wings"},
		"wick_keeper":     {"model": "captain",             "weapon": "runic_fantasy_sword",        "shield": "buckler",              "scale": 1.04, "helmet": "knight_visored_helmet", "crest": "swept"},
		"bell_founder":    {"model": "armored_knight_gold", "weapon": "flanged_mace",               "shield": "tower_shield",         "scale": 1.10, "helmet": "dwarven_hammered_helm", "crest": "comb", "wide_guard": true},
		"sluice_diver":    {"model": "inquisitor",          "weapon": "cutlass",                    "shield": "",                     "scale": 1.03, "crest": "swept"},
		"bone_fisher":     {"model": "knight",              "weapon": "trident",                    "shield": "",                     "scale": 1.09, "helmet": "viking_helmet", "crest": "shards"},
		"tide_bearer":     {"model": "brute",               "weapon": "war_hammer",                 "shield": "",                     "scale": 1.43, "crest": "crown"},
		"mute_cantor":     {"model": "knight",              "weapon": "moonlight_greatsword",       "shield": "medieval_kite_shield", "scale": 1.10, "helmet": "great_helm_brown_silver", "crest": "wings"},
		"stone_scribe":    {"model": "skeleton_warrior",    "weapon": "inquisitor_mace",            "shield": "black_knight_shield",  "scale": 1.18, "wide_guard": true, "crest": "shards"},
		# Boss loadouts
		"the_dark_knight": {"model": "knight",              "weapon": "crimson_greatsword",         "shield": "black_knight_shield",  "scale": 1.14, "wide_guard": true, "helmet": "raven_mask"},
		"the_god_king":    {"model": "knight",              "weapon": "moonlight_greatsword",       "shield": "heraldic_shield",      "scale": 1.18, "helmet": "toll_crown"},
		"kuero":           {"model": "dragonkin",           "weapon": "chaos_katana",               "shield": "",                     "scale": 1.20, "crest": "crown"},
		"gortoel":         {"model": "stone_golem",         "weapon": "war_hammer",                 "shield": "",                     "scale": 1.28, "crest": "sunburst"},
		"ealoseum":        {"model": "wraith",              "weapon": "dragon_fossil_blade",        "shield": "black_knight_shield",  "scale": 1.24},
		"zero_mech":       {"model": "robot_mech",          "weapon": "void_shadow_greatsword",     "shield": "",                     "scale": 2.25, "helmet": "warlord_draconic_helm"},
		"archarin":        {"model": "knight",              "weapon": "void_shadow_greatsword",     "shield": "black_knight_shield",  "scale": 1.14, "helmet": "great_helm_brown_silver", "crest": "crown"},
	}
	if table.has(enemy_id):
		return table[enemy_id]
	match archetype:
		EBTypes.EnemyArchetype.DUAL_BLADE: return {"model": "inquisitor", "weapon": "chaos_katana", "shield": "", "scale": 1.0}
		EBTypes.EnemyArchetype.POLEARM: return {"model": "dragonkin", "weapon": "halberd", "shield": "", "scale": 1.10}
		EBTypes.EnemyArchetype.HEAVY_SHIELD: return {"model": "captain", "weapon": "inquisitor_mace", "shield": "black_knight_shield", "scale": 1.12}
		EBTypes.EnemyArchetype.GIANT_TITAN: return {"model": "brute", "weapon": "battle_axe", "shield": "", "scale": 1.36}
	return {"model": "knight", "weapon": "longsword", "shield": "heraldic_shield", "scale": 1.08}
