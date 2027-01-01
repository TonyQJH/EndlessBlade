class_name EBItemCatalog
extends RefCounted

## EndlessBlade equipment definitions. Several items share a mesh, with
## different stats, surface finishes or elemental effects.
##   - 54 Weapons
##   - 29 Shields
##   - 31 Helmets
##   -  9 Armors
##   - 23 Magic Rings
##   = 146 inventory entries, not 146 distinct meshes.

## Acquisition tiers, not another attack or mastery multiplier. The shop
## uses the original catalogue price, never a sale value or the player's XP.
enum Rarity { COMMON = 1, FINE, RARE, EPIC, LEGENDARY }
const RARITY_LABELS := ["", "I 普通", "II 精良", "III 稀有", "IV 史诗", "V 传说"]
const RARITY_FLOORS := [0, 2000, 10000, 50000, 400000]

static var _cache: Dictionary = {}

static func all_items() -> Dictionary:
	if _cache.is_empty():
		_cache = _build_catalog()
	return _cache

static func get_item(id: String) -> Dictionary:
	return all_items().get(id, {})

static func items_by_slot(slot: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in all_items().values():
		if int(item["slot"]) == slot:
			out.append(item)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["cost"]) == int(b["cost"]):
			return String(a["id"]) < String(b["id"])
		return int(a["cost"]) < int(b["cost"])
	)
	return out

static func _weapon_rarity(item: Dictionary) -> int:
	match item.unlock:
		"starter": return Rarity.COMMON
		"god_king", "boss_drop", "ng_plus", "dark_neg10": return Rarity.LEGENDARY
	# Upper bound = number of price floors reached, i.e. the one-based tier.
	return RARITY_FLOORS.bsearch(item.cost, false)

static func _mk(
	id: String,
	name_zh: String,
	name_en: String,
	slot: int,
	cost: int,
	mastery_xp: int,
	stats: Dictionary,
	extra: Dictionary = {}
) -> Dictionary:
	return {
		"id": id,
		"name_zh": name_zh,
		"name_en": name_en,
		"slot": slot,
		"cost": cost,
		"mastery_xp": mastery_xp,
		"attack": int(stats.get("attack", 0)),
		"shield": int(stats.get("shield", 0)),
		"health": int(stats.get("health", 0)),
		"magic": int(stats.get("magic", 0)),
		"element": int(extra.get("element", EBTypes.Element.NONE)),
		"element_power": int(extra.get("element_power", 0)),
		"resistances": extra.get("resistances", []),
		"bonuses": extra.get("bonuses", {}),
		"spells": extra.get("spells", []),
		"unlock": String(extra.get("unlock", "store")), # starter|store|god_king|boss_drop|ng_plus|dark_neg10
		"mesh_key": String(extra.get("mesh_key", "")),
		"crest": String(extra.get("crest", "")),
		"color": String(extra.get("color", "#8f9bb3")),
		"glow": String(extra.get("glow", "")),
	}

static func _build_catalog() -> Dictionary:
	var E := EBTypes.Element
	var S := EBTypes.EquipSlot
	var B := EBTypes.BonusType
	var P := EBTypes.SpellId
	var list: Array[Dictionary] = [
		# ==================== 54 WEAPONS ====================
		_mk("wpn_oathborn", "誓约古剑", "Oathborn", S.WEAPON, 0, 500, {"attack": 8}, {"unlock": "starter", "mesh_key": "wooden_training_sword", "color": "#8a92a1"}),
		_mk("wpn_rusted_blade", "锈蚀铁剑", "Rusted Blade", S.WEAPON, 260, 700, {"attack": 11}, {"mesh_key": "medieval_arming_sword", "color": "#7b6c63"}),
		_mk("wpn_iron_claw", "铁爪短剑", "Iron Claw", S.WEAPON, 450, 900, {"attack": 14}, {"mesh_key": "viking_sword_helicoidal", "color": "#7b828e"}),
		_mk("wpn_steel_edge", "精钢长剑", "Steel Edge", S.WEAPON, 780, 1100, {"attack": 17}, {"mesh_key": "longsword", "color": "#9aa4b4"}),
		_mk("wpn_nordic_cleaver", "北欧阔剑", "Nordic Blade", S.WEAPON, 1120, 1300, {"attack": 19}, {"mesh_key": "viking_sword", "color": "#8c929c"}),
		_mk("wpn_broad_mace", "钉头铁锤", "Iron Mace", S.WEAPON, 1480, 1550, {"attack": 21}, {"bonuses": {B.GOLD: 1}, "mesh_key": "flanged_mace", "color": "#7d8088"}),
		_mk("wpn_ruin", "破灭之刃", "Ruin", S.WEAPON, 1850, 1800, {"attack": 22}, {"bonuses": {B.XP: 3}, "mesh_key": "exile_sword", "color": "#646d7a"}),
		_mk("wpn_war_axe", "战斧破城", "War Axe", S.WEAPON, 2400, 2000, {"attack": 25}, {"mesh_key": "battle_axe", "color": "#837b76"}),
		_mk("wpn_halberd_pike", "骑士长戟", "Knight Halberd", S.WEAPON, 3100, 2200, {"attack": 27}, {"mesh_key": "halberd", "color": "#929aa8"}),
		_mk("wpn_winged_lance", "翼刃长枪", "Winged Lance", S.WEAPON, 3900, 2400, {"attack": 29}, {"bonuses": {B.XP_GAIN: 1}, "mesh_key": "winged_spear", "color": "#a8b2c2"}),
		_mk("wpn_ember", "余烬火剑", "Ember", S.WEAPON, 4800, 2600, {"attack": 26}, {"element": E.FIRE, "element_power": 18, "mesh_key": "chaos_katana", "color": "#c94a29", "glow": "#ff6a2b"}),
		_mk("wpn_frostbite", "霜噬寒剑", "Frostbite", S.WEAPON, 6200, 3100, {"attack": 30}, {"element": E.ICE, "element_power": 22, "mesh_key": "runic_fantasy_sword", "color": "#5ca9d6", "glow": "#7fe3ff"}),
		_mk("wpn_viper_fang", "毒蛇之牙", "Viper Fang", S.WEAPON, 7600, 3400, {"attack": 33}, {"element": E.POISON, "element_power": 22, "mesh_key": "rapier", "color": "#4f8a4b", "glow": "#74de66"}),
		_mk("wpn_sirocco", "热风太刀", "Sirocco", S.WEAPON, 9200, 3800, {"attack": 36}, {"element": E.FIRE, "element_power": 26, "mesh_key": "cutlass", "color": "#d45a30", "glow": "#ff7a33"}),
		_mk("wpn_glacier", "冰川战剑", "Glacier", S.WEAPON, 10800, 4200, {"attack": 39}, {"element": E.ICE, "element_power": 28, "mesh_key": "viking_sword", "color": "#6cbce8", "glow": "#90ebff"}),
		_mk("wpn_storm_edge", "雷鸣魔刃", "Storm Edge", S.WEAPON, 12800, 4600, {"attack": 42}, {"element": E.SHOCK, "element_power": 30, "mesh_key": "runic_fantasy_sword", "color": "#6a7ef0", "glow": "#9ab3ff"}),
		_mk("wpn_crusher_mace", "审判重锤", "Inquisitor Mace", S.WEAPON, 14900, 5000, {"attack": 47}, {"bonuses": {B.GOLD_DROP: 1}, "mesh_key": "inquisitor_mace", "color": "#808694"}),
		_mk("wpn_crimson_cleaver", "血腥巨斧", "Crimson Cleaver", S.WEAPON, 17400, 5400, {"attack": 50}, {"element": E.FIRE, "element_power": 32, "mesh_key": "battle_axe", "color": "#b8382c", "glow": "#ff5533"}),
		_mk("wpn_sun_lance", "烈阳雷枪", "Sun Spear", S.WEAPON, 19500, 5800, {"attack": 51}, {"element": E.SHOCK, "element_power": 35, "mesh_key": "divine_lightning_spear", "color": "#94b0ff", "glow": "#b0ccff"}),
		_mk("wpn_poison_scythe", "剧毒镰刃", "Poison Scythe", S.WEAPON, 21500, 6200, {"attack": 52}, {"element": E.POISON, "element_power": 38, "mesh_key": "scythe", "color": "#4f9a4b", "glow": "#77e06b"}),
		_mk("wpn_shadow_fang", "暗影魔刃", "Shadow Fang", S.WEAPON, 25000, 6600, {"attack": 56}, {"element": E.DARK, "element_power": 36, "mesh_key": "absolute_shadow_sword", "color": "#42325c", "glow": "#9a5cff"}),
		_mk("wpn_dawn_blade", "破晓圣剑", "Dawn Blade", S.WEAPON, 29000, 7100, {"attack": 60}, {"element": E.LIGHT, "element_power": 34, "mesh_key": "medieval_longsword", "color": "#dfc47a", "glow": "#fff2b5"}),
		_mk("wpn_blood_drinker", "嗜血之刃", "Blood Drinker", S.WEAPON, 34000, 7600, {"attack": 64}, {"element": E.DRAIN, "element_power": 28, "mesh_key": "crimson_greatsword", "color": "#a8242e", "glow": "#ff3b52"}),
		_mk("wpn_titan_hammer", "泰坦战锤", "Titan Hammer", S.WEAPON, 39000, 8200, {"attack": 74}, {"bonuses": {B.ITEM_DROP: 2}, "mesh_key": "boss_war_hammer", "color": "#7b7f8c"}),
		_mk("wpn_colossus_blade", "巨灵锈剑", "Colossus Blade", S.WEAPON, 43500, 8800, {"attack": 80}, {"mesh_key": "colossal_rusted_greatsword", "color": "#7d6b5e"}),
		_mk("wpn_aeternum", "永恒重剑", "Aeternum", S.WEAPON, 48000, 9500, {"attack": 85}, {"element": E.LIGHT, "element_power": 35, "mesh_key": "golden_dragon_slayer", "color": "#d6b873", "glow": "#fff0b3"}),
		_mk("wpn_keldrew", "凯尔德鲁焰刀", "Keldrew", S.WEAPON, 56000, 10200, {"attack": 88}, {"element": E.FIRE, "element_power": 48, "mesh_key": "cutlass", "color": "#e05528", "glow": "#ff8844"}),
		_mk("wpn_frost_king", "霜王长剑", "Frost King", S.WEAPON, 65000, 11000, {"attack": 92}, {"element": E.ICE, "element_power": 52, "mesh_key": "medieval_longsword", "color": "#6ac9f5", "glow": "#9ef0ff"}),
		_mk("wpn_thunder_god", "雷神战戟", "Thunder Halberd", S.WEAPON, 74000, 11800, {"attack": 96}, {"element": E.SHOCK, "element_power": 58, "mesh_key": "trident", "color": "#7a95ff", "glow": "#b5c8ff"}),
		_mk("wpn_plague_lord", "瘟疫领主剑", "Plague Lord", S.WEAPON, 84000, 12600, {"attack": 100}, {"element": E.POISON, "element_power": 64, "mesh_key": "tomb_lord_sword", "color": "#55a84c", "glow": "#85f279"}),
		_mk("wpn_abyss_reaver", "深渊收割者", "Abyss Reaver", S.WEAPON, 96000, 13400, {"attack": 106}, {"element": E.DARK, "element_power": 68, "mesh_key": "dark_knight_halberd", "color": "#382852", "glow": "#a85cff"}),
		_mk("wpn_radiant_justice", "圣光裁决", "Radiant Justice", S.WEAPON, 112000, 14200, {"attack": 112}, {"element": E.LIGHT, "element_power": 72, "mesh_key": "rapier", "color": "#ebd182", "glow": "#fff6c4"}),
		_mk("wpn_soul_siphon", "汲魂古剑", "Soul Siphon", S.WEAPON, 128000, 15000, {"attack": 118}, {"element": E.DRAIN, "element_power": 54, "mesh_key": "tomb_lord_sword", "color": "#733058", "glow": "#e0489e"}),
		_mk("wpn_goliath_axe", "歌利亚巨斧", "Goliath Axe", S.WEAPON, 145000, 15800, {"attack": 132}, {"bonuses": {B.GOLD: 2}, "mesh_key": "holy_war_halberd", "color": "#8f7d6e"}),
		_mk("wpn_doom_hammer", "毁灭重锤", "Doom Hammer", S.WEAPON, 162000, 16500, {"attack": 140}, {"element": E.FIRE, "element_power": 65, "mesh_key": "war_hammer", "color": "#943b2c", "glow": "#ff6238"}),
		_mk("wpn_bone_cleaver", "骨魔断刃", "Bone Cleaver", S.WEAPON, 182000, 17200, {"attack": 144}, {"element": E.POISON, "element_power": 75, "mesh_key": "dragon_fossil_blade", "color": "#d4ccb8", "glow": "#8cf075"}),
		_mk("wpn_eclipse", "日蚀魔剑", "Eclipse", S.WEAPON, 205000, 18000, {"attack": 148}, {"element": E.DARK, "element_power": 82, "mesh_key": "void_shadow_greatsword", "color": "#2f2640", "glow": "#b05cff"}),
		_mk("wpn_phoenix_wing", "凤凰炽刃", "Phoenix Wing", S.WEAPON, 230000, 19000, {"attack": 152}, {"element": E.FIRE, "element_power": 90, "mesh_key": "crimson_greatsword", "color": "#e8542a", "glow": "#ff8f3b"}),
		_mk("wpn_zero_kelvin", "绝对零度", "Absolute Zero", S.WEAPON, 255000, 20000, {"attack": 156}, {"element": E.ICE, "element_power": 94, "mesh_key": "moonlight_greatsword", "color": "#7ad8ff", "glow": "#b8f2ff"}),
		_mk("wpn_valkyrie_spear", "女武神雷枪", "Valkyrie Spear", S.WEAPON, 282000, 21000, {"attack": 160}, {"element": E.SHOCK, "element_power": 100, "mesh_key": "divine_lightning_spear", "color": "#8cb0ff", "glow": "#c4dcff"}),
		_mk("wpn_enslaver", "奴役者圣剑", "Enslaver", S.WEAPON, 315000, 22500, {"attack": 165}, {"element": E.DRAIN, "element_power": 85, "mesh_key": "crimson_greatsword", "color": "#7a1c36", "glow": "#ff3875"}),
		_mk("wpn_sunstorm", "烈日风暴", "Sunstorm", S.WEAPON, 355000, 24000, {"attack": 172}, {"element": E.LIGHT, "element_power": 110, "mesh_key": "runic_fantasy_sword", "color": "#f5d472", "glow": "#fff3b0"}),
		_mk("wpn_executioner_blade", "处决者大剑", "Executioner Blade", S.WEAPON, 390000, 25500, {"attack": 185}, {"bonuses": {B.XP: 2}, "mesh_key": "colossal_rusted_greatsword", "color": "#58565e"}),
		_mk("wpn_dragoor_blade", "龙古炽焰剑", "Dragoor Blade", S.WEAPON, 420000, 28000, {"attack": 115}, {"unlock": "boss_drop", "element": E.FIRE, "element_power": 180, "mesh_key": "dragon_fossil_blade", "color": "#e04826", "glow": "#ff8338"}),
		_mk("wpn_imperial_glory", "帝国荣光", "Imperial Glory", S.WEAPON, 455000, 26000, {"attack": 190}, {"bonuses": {B.GOLD: 3}, "mesh_key": "longsword", "color": "#f0c858", "glow": "#ffe99e"}),
		_mk("wpn_endless_blade", "永劫之刃", "Endless Blade", S.WEAPON, 515200, 18000, {"attack": 200}, {"unlock": "god_king", "mesh_key": "moonlight_greatsword", "color": "#d8ecff", "glow": "#69d2ff"}),
		_mk("wpn_seraphim", "炽天使圣剑", "Seraphim", S.WEAPON, 585000, 31000, {"attack": 208}, {"element": E.LIGHT, "element_power": 135, "mesh_key": "golden_dragon_slayer", "color": "#fff0b0", "glow": "#fffad6"}),
		_mk("wpn_inferno_katana", "业火妖刀", "Inferno Katana", S.WEAPON, 645000, 33000, {"attack": 212}, {"element": E.FIRE, "element_power": 145, "mesh_key": "chaos_katana", "color": "#f04422", "glow": "#ff7033"}),
		_mk("wpn_venom_lord", "万毒鬼戟", "Venom Halberd", S.WEAPON, 710000, 35500, {"attack": 218}, {"element": E.POISON, "element_power": 150, "mesh_key": "dark_knight_halberd", "color": "#4eb848", "glow": "#82ff75"}),
		_mk("wpn_void_reaper", "虚空死镰", "Void Reaper", S.WEAPON, 790000, 38500, {"attack": 228}, {"element": E.DARK, "element_power": 160, "mesh_key": "scythe", "color": "#261c38", "glow": "#ae5cff"}),
		_mk("wpn_obsidian", "黑曜古刃", "Obsidian", S.WEAPON, 880000, 42000, {"attack": 240}, {"unlock": "ng_plus", "element": E.DARK, "element_power": 90, "mesh_key": "absolute_shadow_sword", "color": "#262330", "glow": "#9c4dff"}),
		_mk("wpn_aegis_breaker", "破盾巨剑", "Aegis Breaker", S.WEAPON, 1180000, 52000, {"attack": 265}, {"unlock": "ng_plus", "element": E.SHOCK, "element_power": 180, "mesh_key": "colossal_rusted_greatsword", "color": "#7aa8e8", "glow": "#9ee0ff"}),
		_mk("wpn_xsc2", "X-SC2 量子光刃", "X-SC2", S.WEAPON, 1850000, 68000, {"attack": 185}, {"unlock": "ng_plus", "element": E.LIGHT, "element_power": 240, "mesh_key": "moonlight_greatsword", "color": "#94d9ff", "glow": "#b5f0ff"}),
		_mk("wpn_dark_xsc2", "暗黑 X-SC2", "Dark X-SC2", S.WEAPON, 2495000, 100000, {"attack": 199}, {"unlock": "dark_neg10", "element": E.DARK, "element_power": 301, "mesh_key": "void_shadow_greatsword", "color": "#1a1324", "glow": "#c938ff"}),

		# ==================== 29 SHIELDS ====================
		_mk("shd_wooden", "旧木圆盾", "Wooden Shield", S.SHIELD, 0, 600, {"shield": 9}, {"unlock": "starter", "mesh_key": "round_wood_iron_bound_shield", "color": "#7c5838"}),
		_mk("shd_iron_guard", "铁卫盾", "Iron Guard", S.SHIELD, 200, 1420, {"shield": 10}, {"mesh_key": "viking_round_shield", "color": "#7a8290"}),
		_mk("shd_copper_buckler", "青铜圆盾", "Copper Buckler", S.SHIELD, 540, 1700, {"shield": 11}, {"mesh_key": "buckler", "color": "#a8764c"}),
		_mk("shd_grummun", "格鲁曼之盾", "Grummun", S.SHIELD, 960, 2000, {"shield": 8}, {"bonuses": {B.XP_GAIN: 1}, "mesh_key": "round_wood_iron_bound_shield", "color": "#8b7355"}),
		_mk("shd_aegis", "神盾埃癸斯", "Aegis", S.SHIELD, 1720, 2000, {"shield": 14}, {"mesh_key": "heraldic_shield", "color": "#9da8ba"}),
		_mk("shd_steel_kite", "精钢风筝盾", "Steel Kite", S.SHIELD, 2500, 2100, {"shield": 15}, {"mesh_key": "medieval_kite_shield", "color": "#8f9cb0"}),
		_mk("shd_ember_ward", "抗火圆盾", "Ember Ward", S.SHIELD, 3400, 2150, {"shield": 13}, {"resistances": [E.FIRE], "mesh_key": "knight_shield", "color": "#b0553a"}),
		_mk("shd_frost_ward", "抗冰鸢盾", "Frost Ward", S.SHIELD, 4150, 2180, {"shield": 13}, {"resistances": [E.ICE], "mesh_key": "kite_shield", "color": "#649ec4"}),
		_mk("shd_osseous", "骸骨冰火盾", "Osseous", S.SHIELD, 4920, 2200, {"shield": 12}, {"resistances": [E.FIRE, E.ICE], "mesh_key": "heraldic_shield", "color": "#c9c3b8"}),
		_mk("shd_crusader", "十字军大盾", "Crusader Shield", S.SHIELD, 6400, 2400, {"shield": 17}, {"bonuses": {B.GOLD: 1}, "mesh_key": "tower_shield", "color": "#c8bca0"}),
		_mk("shd_odin_guard", "奥丁雷抗盾", "Odin Guard", S.SHIELD, 7940, 2600, {"shield": 16}, {"resistances": [E.SHOCK], "mesh_key": "buckler", "color": "#5d749c"}),
		_mk("shd_dorn", "多恩抗毒盾", "Dorn", S.SHIELD, 9700, 3000, {"shield": 15}, {"resistances": [E.POISON], "mesh_key": "viking_round_shield", "color": "#4f6d52"}),
		_mk("shd_prime", "至尊铁盾", "Prime", S.SHIELD, 11900, 3100, {"shield": 22}, {"mesh_key": "black_knight_shield", "color": "#a8b3c7"}),
		_mk("shd_dawn_guard", "黎明光抗盾", "Dawn Guard", S.SHIELD, 15600, 3600, {"shield": 20}, {"resistances": [E.LIGHT], "mesh_key": "kite_shield", "color": "#dfc87e"}),
		_mk("shd_night_ward", "暗夜抗暗盾", "Night Ward", S.SHIELD, 19800, 4200, {"shield": 21}, {"resistances": [E.DARK], "mesh_key": "black_knight_shield", "color": "#3d3354"}),
		_mk("shd_storm_kite", "雷毒双抗盾", "Storm Kite", S.SHIELD, 26500, 5000, {"shield": 23}, {"resistances": [E.SHOCK, E.POISON], "mesh_key": "medieval_kite_shield", "color": "#5b7d85"}),
		_mk("shd_eclipse_ward", "日月双抗盾", "Eclipse Ward", S.SHIELD, 34500, 5800, {"shield": 24}, {"resistances": [E.LIGHT, E.DARK], "mesh_key": "knight_shield", "color": "#7b6c94"}),
		_mk("shd_citadel_wall", "堡垒壁垒盾", "Citadel Wall", S.SHIELD, 45000, 6800, {"shield": 28}, {"bonuses": {B.LIFE_DROP: 2}, "mesh_key": "tower_shield", "color": "#7a8291"}),
		_mk("shd_crimson_crest", "绯红圣盾", "Crimson Crest", S.SHIELD, 62000, 8200, {"shield": 29}, {"resistances": [E.FIRE, E.DARK], "mesh_key": "heraldic_shield", "color": "#9e3038"}),
		_mk("shd_glacial_wall", "极冰神盾", "Glacial Wall", S.SHIELD, 82000, 9600, {"shield": 30}, {"resistances": [E.ICE, E.SHOCK], "mesh_key": "tower_shield", "color": "#70bde0"}),
		_mk("shd_paladin_aegis", "圣骑荣光盾", "Paladin Aegis", S.SHIELD, 115000, 11500, {"shield": 33}, {"resistances": [E.FIRE, E.ICE, E.LIGHT], "mesh_key": "medieval_kite_shield", "color": "#e3c574"}),
		_mk("shd_dark_iron", "黑曜重盾", "Dark Iron Shield", S.SHIELD, 152000, 13400, {"shield": 35, "attack": 4}, {"resistances": [E.DARK, E.POISON], "mesh_key": "black_knight_shield", "color": "#343040"}),
		_mk("shd_helio_shield", "曦光王盾", "Helio Shield", S.SHIELD, 210000, 15600, {"shield": 36, "health": 4}, {"resistances": [E.SPECTRUM], "mesh_key": "kite_shield", "color": "#e8c45e", "glow": "#ffe99e"}),
		_mk("shd_blood_barrier", "血盾御魔", "Blood Barrier", S.SHIELD, 275000, 17800, {"shield": 37}, {"resistances": [E.DRAIN], "mesh_key": "knight_shield", "color": "#8f2234", "glow": "#ff4460"}),
		_mk("shd_dragoor_bone", "龙骨御魔盾", "Dragoor Bone", S.SHIELD, 385000, 22000, {"shield": 38}, {"unlock": "boss_drop", "resistances": [E.DRAIN, E.FIRE, E.ICE], "mesh_key": "medieval_kite_shield", "color": "#d4c6aa", "glow": "#ffaa44"}),
		_mk("shd_valiant", "无畏皇盾", "Valiant Shield", S.SHIELD, 520000, 19000, {"shield": 42, "attack": 8}, {"bonuses": {B.GOLD_DROP: 3}, "mesh_key": "heraldic_shield", "color": "#d8be7c"}),
		_mk("shd_vanguard", "先锋堡垒", "Vanguard Shield", S.SHIELD, 720000, 20000, {"shield": 45}, {"resistances": [E.SPECTRUM], "mesh_key": "tower_shield", "color": "#8ea8cc"}),
		_mk("shd_tempest", "风暴矩阵盾", "Tempest", S.SHIELD, 960000, 20000, {"shield": 30, "attack": 15}, {"unlock": "ng_plus", "resistances": [E.SPECTRUM], "mesh_key": "kite_shield", "color": "#6498c9", "glow": "#75d5ff"}),
		_mk("shd_dark_tempest", "暗黑风暴盾", "Dark Tempest", S.SHIELD, 1450600, 25000, {"shield": 25, "attack": 25}, {"unlock": "dark_neg10", "resistances": [E.SPECTRUM, E.DRAIN], "mesh_key": "black_knight_shield", "color": "#1a1426", "glow": "#b03aff"}),

		# ==================== 31 HELMETS ====================
		_mk("hlm_steel", "精钢头盔", "Steel Helm", S.HELM, 0, 180, {"health": 2}, {"unlock": "starter", "bonuses": {B.LIFE_DROP: 1}, "mesh_key": "stone_sallet", "color": "#cfd5db"}),
		_mk("hlm_iron_pot", "铁桶战盔", "Iron Great Helm", S.HELM, 240, 620, {"health": 3}, {"mesh_key": "great_helm", "color": "#737a87"}),
		_mk("hlm_gold_fury", "黄金狂怒盔", "Gold Fury", S.HELM, 360, 920, {"attack": 1}, {"bonuses": {B.GOLD: 1}, "mesh_key": "great_helm_brown_silver", "color": "#c9a449"}),
		_mk("hlm_plated_crown", "板甲王冠", "Plated Crown", S.HELM, 420, 1200, {"shield": 4}, {"bonuses": {B.ITEM_DROP: 1}, "mesh_key": "great_helm", "crest": "crown", "color": "#9ca6b8"}),
		_mk("hlm_copper_crest", "铜脊战盔", "Copper Crest", S.HELM, 880, 1650, {"health": 3, "shield": 2}, {"mesh_key": "knight_helmet", "color": "#a87750"}),
		_mk("hlm_scout_visor", "侦查面甲", "Scout Visor", S.HELM, 1350, 2100, {"attack": 2}, {"bonuses": {B.GOLD_DROP: 1}, "mesh_key": "knight_visored_helmet", "color": "#8490a3"}),
		_mk("hlm_dwarf_iron", "矮人锻铁盔", "Dwarven Helm", S.HELM, 1980, 2800, {"shield": 5}, {"mesh_key": "dwarven_hammered_helm", "color": "#7c808a"}),
		_mk("hlm_mighty", "英勇战盔", "Mighty Helm", S.HELM, 2700, 3600, {"health": 4}, {"bonuses": {B.XP: 1}, "mesh_key": "knight_great_helm", "crest": "comb", "color": "#6f7b8e"}),
		_mk("hlm_arcane_hood", "秘法钢盔", "Arcane Helm", S.HELM, 3800, 3800, {"magic": 3}, {"bonuses": {B.XP_GAIN: 1}, "mesh_key": "knight_visored_helmet", "crest": "shards", "color": "#5f6fa8"}),
		_mk("hlm_berserker", "狂战角盔", "Berserker Helm", S.HELM, 5400, 3950, {"attack": 4}, {"mesh_key": "viking_helmet", "color": "#8f4c40"}),
		_mk("hlm_templar", "圣殿十字盔", "Templar Helm", S.HELM, 7200, 4050, {"health": 5, "shield": 3}, {"bonuses": {B.LIFE_DROP: 2}, "mesh_key": "knight_great_helm", "crest": "crown", "color": "#d4c8a8"}),
		_mk("hlm_warden", "典狱重盔", "Warden Helm", S.HELM, 9500, 4100, {"shield": 7}, {"mesh_key": "knight_visored_helmet", "crest": "comb", "color": "#646c7a"}),
		_mk("hlm_gilded_crest", "镀金冠盔", "Gilded Crest", S.HELM, 11800, 4150, {"attack": 3, "magic": 2}, {"bonuses": {B.GOLD: 2}, "mesh_key": "great_helm_brown_silver", "crest": "wings", "color": "#d9b459"}),
		_mk("hlm_odin_wisdom", "奥丁智慧盔", "Odin's Wisdom", S.HELM, 14350, 4200, {"shield": 4}, {"bonuses": {B.GOLD: 3}, "mesh_key": "viking_helmet", "crest": "comb", "color": "#d6b052"}),
		_mk("hlm_mana_crown", "魔力皇冠", "Mana Crown", S.HELM, 19500, 5040, {"magic": 6}, {"bonuses": {B.ITEM_DROP: 3}, "mesh_key": "great_helm", "crest": "shards", "color": "#6372ba", "glow": "#7ea2ff"}),
		_mk("hlm_crimson_horn", "绯红角盔", "Crimson Horn", S.HELM, 27500, 6200, {"attack": 6}, {"bonuses": {B.XP: 2}, "mesh_key": "warlord_draconic_helm", "color": "#b0322c", "glow": "#ff5538"}),
		_mk("hlm_frost_crown", "寒霜王盔", "Frost Crown", S.HELM, 38000, 7400, {"magic": 8, "health": 4}, {"mesh_key": "dwarven_hammered_helm", "crest": "shards", "color": "#74c2e8", "glow": "#9ef0ff"}),
		_mk("hlm_shadow_mask", "暗影假面盔", "Shadow Mask", S.HELM, 52000, 8800, {"attack": 8}, {"bonuses": {B.GOLD_DROP: 2}, "mesh_key": "knight_visored_helmet", "crest": "swept", "color": "#382f4c", "glow": "#9954ff"}),
		_mk("hlm_paladin_helm", "圣骑荣光盔", "Paladin Helm", S.HELM, 72000, 10500, {"health": 7, "shield": 6}, {"mesh_key": "knight_helmet", "crest": "wings", "color": "#e3c574"}),
		_mk("hlm_oroku", "大蛇御盔", "Oroku", S.HELM, 98000, 12800, {"health": 8}, {"bonuses": {B.LIFE_DROP: 3}, "mesh_key": "dwarven_hammered_helm", "crest": "swept", "color": "#506e58"}),
		_mk("hlm_blood_lord", "血主龙盔", "Blood Lord Helm", S.HELM, 134000, 15200, {"attack": 11, "health": 4}, {"mesh_key": "warlord_draconic_helm", "crest": "crown", "color": "#94222e", "glow": "#ff4455"}),
		_mk("hlm_citadel_lord", "古堡领主盔", "Citadel Lord", S.HELM, 178000, 18000, {"shield": 10, "health": 6}, {"bonuses": {B.XP_GAIN: 2}, "mesh_key": "dwarven_hammered_helm", "crest": "crown", "color": "#8f98a8"}),
		_mk("hlm_helio_helm", "曦光王盔", "Helio Helm", S.HELM, 235000, 21500, {"health": 8, "magic": 8}, {"bonuses": {B.GOLD: 3}, "mesh_key": "great_helm", "crest": "sunburst", "color": "#f2cf68", "glow": "#fff0a8"}),
		_mk("hlm_night_helm", "暗夜王盔", "Night Helm", S.HELM, 310000, 25500, {"attack": 13, "shield": 6}, {"mesh_key": "knight_great_helm", "crest": "swept", "color": "#282c3e", "glow": "#5a72ff"}),
		_mk("hlm_archmage", "大魔导王冠", "Archmage Crown", S.HELM, 410000, 29500, {"magic": 16}, {"bonuses": {B.ITEM_DROP: 3}, "mesh_key": "knight_great_helm", "crest": "shards", "color": "#6f7ee0", "glow": "#a0b4ff"}),
		_mk("hlm_draconic_king", "古龙战王盔", "Draconic King", S.HELM, 535000, 34500, {"attack": 15, "health": 7}, {"mesh_key": "warlord_draconic_helm", "crest": "wings", "color": "#c9502e", "glow": "#ff8844"}),
		_mk("hlm_deathless_crown", "不死神王盔", "Deathless Crown", S.HELM, 680000, 40000, {"attack": 16, "magic": 10}, {"bonuses": {B.XP: 3}, "mesh_key": "dwarven_hammered_helm", "crest": "sunburst", "color": "#b8b0cc", "glow": "#82e4ff"}),
		_mk("hlm_sovereign", "主宰金盔", "Sovereign Helm", S.HELM, 810000, 45000, {"health": 10, "shield": 12}, {"bonuses": {B.GOLD_DROP: 3}, "mesh_key": "great_helm_brown_silver", "crest": "sunburst", "color": "#f0c858", "glow": "#ffec9e"}),
		_mk("hlm_vortex", "涡流战盔", "Vortex Helm", S.HELM, 895000, 49000, {"attack": 17, "magic": 12}, {"unlock": "ng_plus", "mesh_key": "knight_helmet", "crest": "swept", "color": "#7bb8db", "glow": "#8ae8ff"}),
		_mk("hlm_fusion", "聚变战术盔", "Fusion Helmet", S.HELM, 980750, 54000, {"health": 6, "attack": 18}, {"unlock": "ng_plus", "bonuses": {B.XP_GAIN: 3}, "mesh_key": "knight_visored_helmet", "crest": "wings", "color": "#8bb8d9", "glow": "#69e2ff"}),
		_mk("hlm_dark_fusion", "暗黑聚变盔", "Dark Fusion", S.HELM, 1075000, 75000, {"attack": 25}, {"unlock": "dark_neg10", "bonuses": {B.GOLD: 3, B.XP_GAIN: 3}, "mesh_key": "great_helm", "crest": "swept", "color": "#1c1528", "glow": "#c442ff"}),

		# ==================== ARMOR ====================
		_mk("arm_leather", "皮甲", "Leather Armor", S.ARMOR, 0, 3800, {"health": 6}, {"unlock": "starter", "mesh_key": "man_at_arms", "color": "#8a705a"}),
		_mk("arm_bronze", "青铜甲", "Bronze Armor", S.ARMOR, 6400, 7200, {"health": 10}, {"mesh_key": "captain", "color": "#b88a58"}),
		_mk("arm_iron", "黑铁甲", "Iron Armor", S.ARMOR, 20750, 10000, {"health": 15}, {"bonuses": {B.XP_GAIN: 1}, "mesh_key": "knight", "color": "#7b8494"}),
		_mk("arm_plate", "重装板甲", "Plate Armor", S.ARMOR, 40850, 13400, {"health": 21}, {"mesh_key": "knight", "color": "#b0bccf"}),
		_mk("arm_adamant", "精金战甲", "Adamant Armor", S.ARMOR, 96000, 16000, {"health": 28}, {"mesh_key": "armored_knight_gold", "color": "#647e99"}),
		_mk("arm_helio", "曦光圣甲", "Helio Armor", S.ARMOR, 204000, 18000, {"health": 34}, {"mesh_key": "armored_knight_gold", "color": "#e6be60", "glow": "#ffe59c"}),
		_mk("arm_night", "暗夜王甲", "Night Armor", S.ARMOR, 740000, 58000, {"health": 52}, {"mesh_key": "knight", "color": "#3a3e54", "glow": "#5a6cff"}),
		_mk("arm_omega", "欧米茄 XOS-7 战甲", "Omega Armor XOS-7", S.ARMOR, 1250600, 96000, {"health": 60}, {"unlock": "ng_plus", "bonuses": {B.XP_GAIN: 3}, "mesh_key": "knight", "color": "#94c4e8", "glow": "#64e3ff"}),
		_mk("arm_dark_omega", "暗黑欧米茄 XOS-7", "Dark Omega XOS-7", S.ARMOR, 1350600, 150000, {"health": 50}, {"unlock": "dark_neg10", "bonuses": {B.XP_GAIN: 3}, "mesh_key": "knight", "color": "#261c36", "glow": "#c13bff"}),

		# ==================== 23 MAGIC RINGS ====================
		_mk("rng_shattered", "碎裂冰环", "Shattered Circle", S.RING, 0, 320, {"magic": 1}, {"unlock": "starter", "spells": [{"id": P.ICE, "level": 1}], "color": "#7bc3e6"}),
		_mk("rng_flames", "烈焰指环", "Ring of Flames", S.RING, 520, 940, {"magic": 3}, {"spells": [{"id": P.FIRE, "level": 1}], "color": "#e05b2d"}),
		_mk("rng_lightning", "雷电之环", "Lightning Round", S.RING, 540, 940, {"magic": 3}, {"spells": [{"id": P.SHOCK, "level": 1}], "color": "#6f86f5"}),
		_mk("rng_rusty", "生锈治愈戒", "Rusty Ring", S.RING, 590, 940, {"magic": 4}, {"spells": [{"id": P.HEAL, "level": 1}], "color": "#58c48d"}),
		_mk("rng_toxic_band", "毒雾戒", "Toxic Band", S.RING, 980, 1000, {"magic": 4}, {"spells": [{"id": P.POISON, "level": 1}], "color": "#5ea856"}),
		_mk("rng_ward_ring", "护盾铁环", "Ward Ring", S.RING, 1550, 1100, {"magic": 4}, {"spells": [{"id": P.SHIELD, "level": 1}], "color": "#7ba3cc"}),
		_mk("rng_elements", "元素之环", "Ring of Elements", S.RING, 2440, 900, {"magic": 6}, {"spells": [{"id": P.SHOCK, "level": 1}, {"id": P.FIRE, "level": 1}, {"id": P.ICE, "level": 1}], "color": "#a972f5"}),
		_mk("rng_shadow_band", "暗影指环", "Shadow Band", S.RING, 3500, 1300, {"magic": 5}, {"spells": [{"id": P.DARK, "level": 1}, {"id": P.ICE, "level": 1}], "color": "#623d94"}),
		_mk("rng_shield_halo", "圣盾光环", "Shield Halo", S.RING, 4810, 1700, {"magic": 2}, {"spells": [{"id": P.HEAL, "level": 2}, {"id": P.SHIELD, "level": 1}], "color": "#69b3ff"}),
		_mk("rng_venom", "剧毒蛇戒", "Venom Ring", S.RING, 5990, 1600, {"magic": 3}, {"spells": [{"id": P.POISON, "level": 2}, {"id": P.FIRE, "level": 1}, {"id": P.SHIELD, "level": 1}], "color": "#66bd59"}),
		_mk("rng_frost_spark", "冰雷双环", "Frost Spark", S.RING, 8200, 1900, {"magic": 5}, {"spells": [{"id": P.ICE, "level": 2}, {"id": P.SHOCK, "level": 2}], "color": "#6bb8f0"}),
		_mk("rng_gridiron", "圣光战戒", "Gridiron", S.RING, 10500, 2100, {"magic": 6}, {"spells": [{"id": P.LIGHT, "level": 2}, {"id": P.SHIELD, "level": 2}], "color": "#f2da79"}),
		_mk("rng_pyromancer", "炽焰魔戒", "Pyromancer Ring", S.RING, 18500, 4200, {"magic": 10}, {"spells": [{"id": P.FIRE, "level": 3}, {"id": P.DARK, "level": 2}], "color": "#eb6234"}),
		_mk("rng_circle_life", "生命之环", "Circle of Life", S.RING, 38800, 8350, {"magic": 16}, {"spells": [{"id": P.HEAL, "level": 3}, {"id": P.SHIELD, "level": 2}], "color": "#5ae8a4"}),
		_mk("rng_storm_caller", "唤雷神戒", "Storm Caller", S.RING, 56000, 11200, {"magic": 22}, {"spells": [{"id": P.SHOCK, "level": 3}, {"id": P.LIGHT, "level": 3}], "color": "#85a8ff"}),
		_mk("rng_ice_fire", "冰火神戒", "Ring of Ice and Fire", S.RING, 75300, 14200, {"magic": 30}, {"spells": [{"id": P.HEAL, "level": 3}, {"id": P.FIRE, "level": 3}, {"id": P.ICE, "level": 3}], "color": "#e87e99"}),
		_mk("rng_plague_halo", "瘟疫圣环", "Plague Halo", S.RING, 148000, 16200, {"magic": 26}, {"spells": [{"id": P.POISON, "level": 4}, {"id": P.HEAL, "level": 3}], "color": "#64cf59"}),
		_mk("rng_solar_band", "太阳神戒", "Solar Band", S.RING, 245000, 17500, {"magic": 32}, {"spells": [{"id": P.LIGHT, "level": 4}, {"id": P.SHIELD, "level": 4}], "color": "#f5dc78", "glow": "#fff4b8"}),
		_mk("rng_soulless", "无魂暗戒", "Soulless Circle", S.RING, 350000, 18350, {"magic": 6}, {"spells": [{"id": P.DARK, "level": 4}, {"id": P.POISON, "level": 4}, {"id": P.FIRE, "level": 4}], "color": "#6e38a8"}),
		_mk("rng_dragoor_scale", "龙古鳞戒", "Dragoor Scale", S.RING, 405000, 24350, {"magic": 16}, {"unlock": "boss_drop", "spells": [{"id": P.HEAL, "level": 4}, {"id": P.FIRE, "level": 4}], "color": "#de5b33", "glow": "#ff8e47"}),
		_mk("rng_celestial", "天界奥环", "Celestial Band", S.RING, 780000, 42000, {"magic": 38}, {"spells": [{"id": P.LIGHT, "level": 5}, {"id": P.HEAL, "level": 4}, {"id": P.SHIELD, "level": 4}], "color": "#a8e6ff", "glow": "#d4f6ff"}),
		_mk("rng_thorne", "荆棘暗影戒", "Thorne", S.RING, 1454000, 68350, {"magic": 1}, {"unlock": "ng_plus", "spells": [{"id": P.DARK, "level": 6}, {"id": P.SHOCK, "level": 6}, {"id": P.HEAL, "level": 5}], "color": "#4f267d", "glow": "#b569ff"}),
		_mk("rng_dark_halo", "暗黑圣环", "Dark Halo", S.RING, 1500000, 75000, {"attack": 50}, {"unlock": "dark_neg10", "spells": [{"id": P.SHIELD, "level": 5}, {"id": P.DARK, "level": 6}, {"id": P.HEAL, "level": 5}], "color": "#1a1126", "glow": "#cc3dff"}),
	]
	var out: Dictionary = {}
	for it in list:
		if it.slot == S.WEAPON:
			it.rarity = _weapon_rarity(it)
			it.rarity_label = RARITY_LABELS[it.rarity]
		out[it["id"]] = it
	return out

## Exact Dark Gear loadout locked onto the player during Negative Bloodlines (-1 .. -10).
static func dark_gear_loadout() -> Dictionary:
	return {
		EBTypes.EquipSlot.WEAPON: "wpn_dark_xsc2",
		EBTypes.EquipSlot.SHIELD: "shd_dark_tempest",
		EBTypes.EquipSlot.HELM: "hlm_dark_fusion",
		EBTypes.EquipSlot.ARMOR: "arm_dark_omega",
		EBTypes.EquipSlot.RING: "rng_dark_halo",
	}

static func starter_loadout() -> Dictionary:
	return {
		EBTypes.EquipSlot.WEAPON: "wpn_oathborn",
		EBTypes.EquipSlot.SHIELD: "shd_wooden",
		EBTypes.EquipSlot.HELM: "hlm_steel",
		EBTypes.EquipSlot.ARMOR: "arm_leather",
		EBTypes.EquipSlot.RING: "rng_shattered",
	}
