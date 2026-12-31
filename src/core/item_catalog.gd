class_name EBItemCatalog
extends RefCounted

## Complete Infinity Blade I item schema and core tiered catalog.
## Supports all 5 slots, elemental offense/defense, 6 bonus modifiers (+/++/+++),
## Lv.1-6 ring spells, visual tokens for 3D sockets, and full unlock gating
## (store, God King kill, Deathless drops, NG+ exclusive, Dark Bloodline -10).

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
		return int(a["cost"]) < int(b["cost"])
	)
	return out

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
	var item: Dictionary = {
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
		"bonuses": extra.get("bonuses", {}), # {EBTypes.BonusType: tier (1..3)}
		"spells": extra.get("spells", []),   # [{id: SpellId, level: 1..6}]
		"unlock": String(extra.get("unlock", "store")), # starter|store|god_king|boss_drop|ng_plus|dark_neg10
		"color": String(extra.get("color", "#8f9bb3")),
		"glow": String(extra.get("glow", "")),
	}
	return item

static func _build_catalog() -> Dictionary:
	var list: Array[Dictionary] = [
		# ==================== WEAPONS ====================
		_mk("wpn_oathborn", "誓约古剑", "Oathborn", EBTypes.EquipSlot.WEAPON, 0, 500, {"attack": 8}, {
			"unlock": "starter", "color": "#8a92a1",
		}),
		_mk("wpn_iron_claw", "铁爪短剑", "Iron Claw", EBTypes.EquipSlot.WEAPON, 450, 900, {"attack": 14}, {
			"color": "#7b828e",
		}),
		_mk("wpn_ruin", "破灭之刃", "Ruin", EBTypes.EquipSlot.WEAPON, 1850, 1800, {"attack": 22}, {
			"bonuses": {EBTypes.BonusType.XP: 3}, "color": "#646d7a",
		}),
		_mk("wpn_ember", "余烬火剑", "Ember", EBTypes.EquipSlot.WEAPON, 4800, 2600, {"attack": 26}, {
			"element": EBTypes.Element.FIRE, "element_power": 18, "color": "#c94a29", "glow": "#ff6a2b",
		}),
		_mk("wpn_frostbite", "霜噬寒剑", "Frostbite", EBTypes.EquipSlot.WEAPON, 6200, 3100, {"attack": 30}, {
			"element": EBTypes.Element.ICE, "element_power": 22, "color": "#5ca9d6", "glow": "#7fe3ff",
		}),
		_mk("wpn_storm_edge", "雷鸣魔刃", "Storm Edge", EBTypes.EquipSlot.WEAPON, 12800, 4600, {"attack": 42}, {
			"element": EBTypes.Element.SHOCK, "element_power": 30, "color": "#6a7ef0", "glow": "#9ab3ff",
		}),
		_mk("wpn_poison_scythe", "剧毒镰刃", "Poison Scythe", EBTypes.EquipSlot.WEAPON, 21500, 6200, {"attack": 52}, {
			"element": EBTypes.Element.POISON, "element_power": 38, "color": "#4f9a4b", "glow": "#77e06b",
		}),
		_mk("wpn_aeternum", "永恒重剑", "Aeternum", EBTypes.EquipSlot.WEAPON, 48000, 9500, {"attack": 85}, {
			"element": EBTypes.Element.LIGHT, "element_power": 35, "color": "#d6b873", "glow": "#fff0b3",
		}),
		_mk("wpn_endless_blade", "永劫之刃", "Endless Blade", EBTypes.EquipSlot.WEAPON, 515200, 18000, {"attack": 200}, {
			"unlock": "god_king", "color": "#d8ecff", "glow": "#69d2ff",
		}),
		_mk("wpn_dragoor_blade", "龙古炽焰剑", "Dragoor Blade", EBTypes.EquipSlot.WEAPON, 420000, 28000, {"attack": 115}, {
			"unlock": "boss_drop", "element": EBTypes.Element.FIRE, "element_power": 180, "color": "#e04826", "glow": "#ff8338",
		}),
		_mk("wpn_obsidian", "黑曜古刃", "Obsidian", EBTypes.EquipSlot.WEAPON, 880000, 42000, {"attack": 240}, {
			"unlock": "ng_plus", "element": EBTypes.Element.DARK, "element_power": 90, "color": "#262330", "glow": "#9c4dff",
		}),
		_mk("wpn_xsc2", "X-SC2 量子光刃", "X-SC2", EBTypes.EquipSlot.WEAPON, 1850000, 68000, {"attack": 185}, {
			"unlock": "ng_plus", "element": EBTypes.Element.LIGHT, "element_power": 240, "color": "#94d9ff", "glow": "#b5f0ff",
		}),
		_mk("wpn_dark_xsc2", "暗黑 X-SC2", "Dark X-SC2", EBTypes.EquipSlot.WEAPON, 2495000, 100000, {"attack": 199}, {
			"unlock": "dark_neg10", "element": EBTypes.Element.DARK, "element_power": 301, "color": "#1a1324", "glow": "#c938ff",
		}),

		# ==================== SHIELDS ====================
		_mk("shd_wooden", "旧木圆盾", "Wooden Shield", EBTypes.EquipSlot.SHIELD, 0, 600, {"shield": 9}, {
			"unlock": "starter", "color": "#7c5838",
		}),
		_mk("shd_iron_guard", "铁卫盾", "Iron Guard", EBTypes.EquipSlot.SHIELD, 200, 1420, {"shield": 10}, {
			"color": "#7a8290",
		}),
		_mk("shd_grummun", "格鲁曼之盾", "Grummun", EBTypes.EquipSlot.SHIELD, 960, 2000, {"shield": 8}, {
			"bonuses": {EBTypes.BonusType.XP_GAIN: 1}, "color": "#8b7355",
		}),
		_mk("shd_aegis", "神盾埃癸斯", "Aegis", EBTypes.EquipSlot.SHIELD, 1720, 2000, {"shield": 14}, {
			"color": "#9da8ba",
		}),
		_mk("shd_osseous", "骸骨冰火盾", "Osseous", EBTypes.EquipSlot.SHIELD, 4920, 2200, {"shield": 12}, {
			"resistances": [EBTypes.Element.FIRE, EBTypes.Element.ICE], "color": "#c9c3b8",
		}),
		_mk("shd_odin_guard", "奥丁雷抗盾", "Odin Guard", EBTypes.EquipSlot.SHIELD, 7940, 2600, {"shield": 16}, {
			"resistances": [EBTypes.Element.SHOCK], "color": "#5d749c",
		}),
		_mk("shd_dorn", "多恩抗毒盾", "Dorn", EBTypes.EquipSlot.SHIELD, 9700, 3000, {"shield": 15}, {
			"resistances": [EBTypes.Element.POISON], "color": "#4f6d52",
		}),
		_mk("shd_prime", "至尊铁盾", "Prime", EBTypes.EquipSlot.SHIELD, 11900, 3100, {"shield": 22}, {
			"color": "#a8b3c7",
		}),
		_mk("shd_dragoor_bone", "龙骨御魔盾", "Dragoor Bone", EBTypes.EquipSlot.SHIELD, 385000, 22000, {"shield": 38}, {
			"unlock": "boss_drop", "resistances": [EBTypes.Element.DRAIN, EBTypes.Element.FIRE, EBTypes.Element.ICE], "color": "#d4c6aa", "glow": "#ffaa44",
		}),
		_mk("shd_tempest", "风暴矩阵盾", "Tempest", EBTypes.EquipSlot.SHIELD, 960000, 20000, {"shield": 30, "attack": 15}, {
			"unlock": "ng_plus", "resistances": [EBTypes.Element.SPECTRUM], "color": "#6498c9", "glow": "#75d5ff",
		}),
		_mk("shd_dark_tempest", "暗黑风暴盾", "Dark Tempest", EBTypes.EquipSlot.SHIELD, 1450600, 25000, {"shield": 25, "attack": 25}, {
			"unlock": "dark_neg10", "resistances": [EBTypes.Element.SPECTRUM, EBTypes.Element.DRAIN], "color": "#1a1426", "glow": "#b03aff",
		}),

		# ==================== HELMETS ====================
		_mk("hlm_steel", "精钢头盔", "Steel Helm", EBTypes.EquipSlot.HELM, 0, 180, {"health": 2}, {
			"unlock": "starter", "bonuses": {EBTypes.BonusType.LIFE_DROP: 1}, "color": "#87909f",
		}),
		_mk("hlm_gold_fury", "黄金狂怒盔", "Gold Fury", EBTypes.EquipSlot.HELM, 360, 920, {"attack": 1}, {
			"bonuses": {EBTypes.BonusType.GOLD: 1}, "color": "#c9a449",
		}),
		_mk("hlm_plated_crown", "板甲王冠", "Plated Crown", EBTypes.EquipSlot.HELM, 420, 1200, {"shield": 4}, {
			"bonuses": {EBTypes.BonusType.ITEM_DROP: 1}, "color": "#9ca6b8",
		}),
		_mk("hlm_mighty", "英勇战盔", "Mighty Helm", EBTypes.EquipSlot.HELM, 2700, 3600, {"health": 4}, {
			"bonuses": {EBTypes.BonusType.XP: 1}, "color": "#6f7b8e",
		}),
		_mk("hlm_odin_wisdom", "奥丁智慧盔", "Odin's Wisdom", EBTypes.EquipSlot.HELM, 14350, 4200, {"shield": 4}, {
			"bonuses": {EBTypes.BonusType.GOLD: 3}, "color": "#d6b052",
		}),
		_mk("hlm_mana_crown", "魔力皇冠", "Mana Crown", EBTypes.EquipSlot.HELM, 19500, 5040, {"magic": 6}, {
			"bonuses": {EBTypes.BonusType.ITEM_DROP: 3}, "color": "#6372ba", "glow": "#7ea2ff",
		}),
		_mk("hlm_fusion", "聚变战术盔", "Fusion Helmet", EBTypes.EquipSlot.HELM, 980750, 54000, {"health": 6, "attack": 18}, {
			"unlock": "ng_plus", "bonuses": {EBTypes.BonusType.XP_GAIN: 3}, "color": "#8bb8d9", "glow": "#69e2ff",
		}),
		_mk("hlm_dark_fusion", "暗黑聚变盔", "Dark Fusion", EBTypes.EquipSlot.HELM, 1075000, 75000, {"attack": 25}, {
			"unlock": "dark_neg10", "bonuses": {EBTypes.BonusType.GOLD: 3, EBTypes.BonusType.XP_GAIN: 3}, "color": "#1c1528", "glow": "#c442ff",
		}),

		# ==================== ARMORS (9 official IB1 armors!) ====================
		_mk("arm_leather", "皮甲", "Leather Armor", EBTypes.EquipSlot.ARMOR, 0, 3800, {"health": 6}, {
			"unlock": "starter", "color": "#6e523c",
		}),
		_mk("arm_bronze", "青铜甲", "Bronze Armor", EBTypes.EquipSlot.ARMOR, 6400, 7200, {"health": 10}, {
			"color": "#9a7144",
		}),
		_mk("arm_iron", "黑铁甲", "Iron Armor", EBTypes.EquipSlot.ARMOR, 20750, 10000, {"health": 15}, {
			"bonuses": {EBTypes.BonusType.XP_GAIN: 1}, "color": "#68707d",
		}),
		_mk("arm_plate", "重装板甲", "Plate Armor", EBTypes.EquipSlot.ARMOR, 40850, 13400, {"health": 21}, {
			"color": "#8a94a6",
		}),
		_mk("arm_adamant", "精金战甲", "Adamant Armor", EBTypes.EquipSlot.ARMOR, 96000, 16000, {"health": 28}, {
			"color": "#4f6278",
		}),
		_mk("arm_helio", "曦光圣甲", "Helio Armor", EBTypes.EquipSlot.ARMOR, 204000, 18000, {"health": 34}, {
			"color": "#cfa95a", "glow": "#ffe59c",
		}),
		_mk("arm_night", "暗夜王甲", "Night Armor", EBTypes.EquipSlot.ARMOR, 740000, 58000, {"health": 52}, {
			"color": "#262a3a", "glow": "#5a6cff",
		}),
		_mk("arm_omega", "欧米茄 XOS-7 战甲", "Omega Armor XOS-7", EBTypes.EquipSlot.ARMOR, 1250600, 96000, {"health": 60}, {
			"unlock": "ng_plus", "bonuses": {EBTypes.BonusType.XP_GAIN: 3}, "color": "#8fb7d4", "glow": "#64e3ff",
		}),
		_mk("arm_dark_omega", "暗黑欧米茄 XOS-7", "Dark Omega XOS-7", EBTypes.EquipSlot.ARMOR, 1350600, 150000, {"health": 50}, {
			"unlock": "dark_neg10", "bonuses": {EBTypes.BonusType.XP_GAIN: 3}, "color": "#191224", "glow": "#c13bff",
		}),

		# ==================== MAGIC RINGS ====================
		_mk("rng_shattered", "碎裂冰环", "Shattered Circle", EBTypes.EquipSlot.RING, 0, 320, {"magic": 1}, {
			"unlock": "starter", "spells": [{"id": EBTypes.SpellId.ICE, "level": 1}], "color": "#7bc3e6",
		}),
		_mk("rng_flames", "烈焰指环", "Ring of Flames", EBTypes.EquipSlot.RING, 520, 940, {"magic": 3}, {
			"spells": [{"id": EBTypes.SpellId.FIRE, "level": 1}], "color": "#e05b2d",
		}),
		_mk("rng_lightning", "雷电之环", "Lightning Round", EBTypes.EquipSlot.RING, 540, 940, {"magic": 3}, {
			"spells": [{"id": EBTypes.SpellId.SHOCK, "level": 1}], "color": "#6f86f5",
		}),
		_mk("rng_rusty", "生锈治愈戒", "Rusty Ring", EBTypes.EquipSlot.RING, 590, 940, {"magic": 4}, {
			"spells": [{"id": EBTypes.SpellId.HEAL, "level": 1}], "color": "#58c48d",
		}),
		_mk("rng_elements", "元素之环", "Ring of Elements", EBTypes.EquipSlot.RING, 2440, 900, {"magic": 6}, {
			"spells": [
				{"id": EBTypes.SpellId.SHOCK, "level": 1},
				{"id": EBTypes.SpellId.FIRE, "level": 1},
				{"id": EBTypes.SpellId.ICE, "level": 1},
			], "color": "#a972f5",
		}),
		_mk("rng_shield_halo", "圣盾光环", "Shield Halo", EBTypes.EquipSlot.RING, 4810, 1700, {"magic": 2}, {
			"spells": [
				{"id": EBTypes.SpellId.HEAL, "level": 2},
				{"id": EBTypes.SpellId.SHIELD, "level": 1},
			], "color": "#69b3ff",
		}),
		_mk("rng_venom", "剧毒蛇戒", "Venom Ring", EBTypes.EquipSlot.RING, 5990, 1600, {"magic": 3}, {
			"spells": [
				{"id": EBTypes.SpellId.POISON, "level": 2},
				{"id": EBTypes.SpellId.FIRE, "level": 1},
				{"id": EBTypes.SpellId.SHIELD, "level": 1},
			], "color": "#66bd59",
		}),
		_mk("rng_gridiron", "圣光战戒", "Gridiron", EBTypes.EquipSlot.RING, 10500, 2100, {"magic": 6}, {
			"spells": [
				{"id": EBTypes.SpellId.LIGHT, "level": 2},
				{"id": EBTypes.SpellId.SHIELD, "level": 2},
			], "color": "#f2da79",
		}),
		_mk("rng_circle_life", "生命之环", "Circle of Life", EBTypes.EquipSlot.RING, 38800, 8350, {"magic": 16}, {
			"spells": [
				{"id": EBTypes.SpellId.HEAL, "level": 3},
				{"id": EBTypes.SpellId.SHIELD, "level": 2},
			], "color": "#5ae8a4",
		}),
		_mk("rng_ice_fire", "冰火神戒", "Ring of Ice and Fire", EBTypes.EquipSlot.RING, 75300, 14200, {"magic": 30}, {
			"spells": [
				{"id": EBTypes.SpellId.HEAL, "level": 3},
				{"id": EBTypes.SpellId.FIRE, "level": 3},
				{"id": EBTypes.SpellId.ICE, "level": 3},
			], "color": "#e87e99",
		}),
		_mk("rng_soulless", "无魂暗戒", "Soulless Circle", EBTypes.EquipSlot.RING, 350000, 18350, {"magic": 6}, {
			"spells": [
				{"id": EBTypes.SpellId.DARK, "level": 4},
				{"id": EBTypes.SpellId.POISON, "level": 4},
				{"id": EBTypes.SpellId.FIRE, "level": 4},
			], "color": "#6e38a8",
		}),
		_mk("rng_dragoor_scale", "龙古鳞戒", "Dragoor Scale", EBTypes.EquipSlot.RING, 405000, 24350, {"magic": 16}, {
			"unlock": "boss_drop",
			"spells": [
				{"id": EBTypes.SpellId.HEAL, "level": 4},
				{"id": EBTypes.SpellId.FIRE, "level": 4},
			], "color": "#de5b33", "glow": "#ff8e47",
		}),
		_mk("rng_thorne", "荆棘暗影戒", "Thorne", EBTypes.EquipSlot.RING, 1454000, 68350, {"magic": 1}, {
			"unlock": "ng_plus",
			"spells": [
				{"id": EBTypes.SpellId.DARK, "level": 6},
				{"id": EBTypes.SpellId.SHOCK, "level": 6},
				{"id": EBTypes.SpellId.HEAL, "level": 5},
			], "color": "#4f267d", "glow": "#b569ff",
		}),
		_mk("rng_dark_halo", "暗黑圣环", "Dark Halo", EBTypes.EquipSlot.RING, 1500000, 75000, {"attack": 50}, {
			"unlock": "dark_neg10",
			"spells": [
				{"id": EBTypes.SpellId.SHIELD, "level": 5},
				{"id": EBTypes.SpellId.DARK, "level": 6},
				{"id": EBTypes.SpellId.HEAL, "level": 5},
			], "color": "#1a1126", "glow": "#cc3dff",
		}),
	]
	var out: Dictionary = {}
	for it in list:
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
