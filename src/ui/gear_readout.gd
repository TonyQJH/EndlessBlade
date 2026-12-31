extends VBoxContainer

## Item contribution and full-loadout comparison are deliberately separate:
## two pieces granting the same resistance do not make it twice as strong.
const Glyph := preload("res://src/ui/effect_glyph.gd")
const GOLD := Color("#f5d492")
const TEXT := Color("#f2f0e9")
const QUIET := Color("#afbeca")
const GAIN := Color("#8fe0b4")
const LOSS := Color("#ff9880")
const ICE := Color("#92d3eb")
const STATS := {"max_hp": "生命上限", "attack": "攻击", "shield": "盾防", "magic": "魔法"}
const B := EBTypes.BonusType
const BONUS_NAMES := {
	B.GOLD: "金币收益", B.XP: "基础经验", B.XP_GAIN: "战绩经验",
	B.GOLD_DROP: "额外钱袋", B.LIFE_DROP: "药水掉落", B.ITEM_DROP: "装备掉落",
}

var title := _label("", 36, GOLD)
var contribution := _label("", 23, TEXT)
var mastery := _label("", 21, QUIET)
var bar := ProgressBar.new()
var baseline := _label("", 22, QUIET)
var effects := RichTextLabel.new()
var rows := {}

func _ready() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(title)
	add_child(contribution)
	add_child(mastery)
	bar.custom_minimum_size.y = 9
	bar.show_percentage = false
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#344454")
	bar.add_theme_stylebox_override("background", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = ICE
	bar.add_theme_stylebox_override("fill", fill)
	add_child(bar)
	baseline.custom_minimum_size.y = 54
	add_child(baseline)
	_row(["整套属性", "当前", "试装后", "变化"], true)
	for key in STATS:
		rows[key] = _row([STATS[key], "", "", ""], false)
	var divider := ColorRect.new()
	divider.custom_minimum_size.y = 1
	divider.color = Color("#425162")
	add_child(divider)
	effects.bbcode_enabled = true
	effects.size_flags_vertical = Control.SIZE_EXPAND_FILL
	effects.custom_minimum_size.y = 90
	effects.add_theme_font_size_override("normal_font_size", 22)
	effects.add_theme_constant_override("line_separation", 6)
	effects.add_theme_color_override("default_color", QUIET)
	add_child(effects)

func _label(text: String, px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	return label

func _row(values: Array, header: bool) -> Array[Label]:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 32 if header else 38
	add_child(row)
	var labels: Array[Label] = []
	for i in values.size():
		var cell := _label(values[i], 20 if header else 24, QUIET if header else TEXT)
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		cell.size_flags_horizontal = SIZE_EXPAND_FILL
		cell.size_flags_stretch_ratio = 1.25 if i == 0 else 1.0
		row.add_child(cell)
		labels.append(cell)
	return labels

func display(prog: EBProgression, id: String) -> void:
	var item := EBItemCatalog.get_item(id)
	var current_id: String = prog.equipped.get(item.slot, "")
	var original := EBItemCatalog.get_item(current_id)
	var before := prog.get_effective_stats()
	var after := prog.preview_stats(id)
	title.text = item.name_zh
	contribution.text = "单件    " + summary(item)
	var cap := prog.required_mastery_xp(id)
	var xp := cap if prog.is_mastered(id) else mini(int(prog.item_xp.get(id, 0)), cap)
	mastery.text = "精通   %d / %d XP" % [xp, cap] if xp < cap else "已精通   ·   不再吸收经验"
	bar.max_value = cap
	bar.value = xp
	(bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = GOLD if xp == cap else ICE
	baseline.text = "正在装备" if id == current_id else "替换   " + str(original.get("name_zh", "空槽位"))
	for key in STATS:
		var delta := int(after[key]) - int(before[key])
		var cells: Array[Label] = rows[key]
		cells[1].text = str(before[key])
		cells[2].text = str(after[key])
		cells[3].text = "%+d" % delta if delta else "—"
		var ink := GAIN if delta > 0 else (LOSS if delta < 0 else QUIET)
		cells[1].add_theme_color_override("font_color", QUIET)
		cells[2].add_theme_color_override("font_color", ink if delta else TEXT)
		cells[3].add_theme_color_override("font_color", ink)
	effects.text = _effect_changes(before, after, original, item)
	effects.scroll_to_line(0)

static func summary(item: Dictionary) -> String:
	var parts: Array[String] = []
	if item.get("attack", 0): parts.append("攻击 +%d" % item.attack)
	if item.get("shield", 0): parts.append("盾防 +%d" % item.shield)
	if item.get("health", 0): parts.append("生命 +%d" % (item.health * EBProgression.HP_PER_HEALTH_STAT))
	if item.get("magic", 0): parts.append("魔法 +%d" % item.magic)
	if item.get("element", 0): parts.append("%s +%d" % [EBTypes.element_name_zh(item.element), item.element_power])
	return "   ".join(parts)

static func _modifiers(data: Dictionary) -> Dictionary:
	var result := {}
	if data.get("element", 0) != EBTypes.Element.NONE:
		result[EBTypes.element_name_zh(data.element) + "伤害"] = [int(data.element_power), ""]
	for el in range(EBTypes.Element.FIRE, EBTypes.Element.DRAIN + 1):
		if EBTypes.element_is_resisted(el, data.get("resistances", [])):
			result[EBTypes.element_name_zh(el) + "抗性"] = [1, ""]
	for spell in data.get("spells", []):
		result[EBTypes.spell_name_zh(spell.id) + "术"] = [int(spell.level), "级", spell.id]
	for key in data.get("bonuses", {}):
		var tier := int(data.bonuses[key])
		var amount := EBProgression.loot_percent(key, tier)
		match key:
			B.GOLD: amount = tier * 25
			B.XP: amount = tier * 20
			B.XP_GAIN: amount = tier * 50
		result[BONUS_NAMES[key]] = [amount, "%"]
	return result

static func _effect_changes(before: Dictionary, after: Dictionary, previous: Dictionary, item: Dictionary) -> String:
	var old := _modifiers(before)
	var next := _modifiers(after)
	var affected := _modifiers(item)
	affected.merge(_modifiers(previous))
	var changes: Array[String] = []
	var gained: Array[String] = []
	var removed: Array[String] = []
	var resistance := {"保留": [], "获得": [], "失去": []}
	if after.hp < before.hp:
		changes.append("[color=#ff9880]当前生命将降至 %d[/color]" % after.hp)
	for key in affected:
		var was := int(old.get(key, [0])[0])
		var now := int(next.get(key, [0])[0])
		if key.ends_with("抗性"):
			var verb := "保留" if was == now else ("获得" if now else "失去")
			resistance[verb].append(key.trim_suffix("抗性"))
			continue
		var unit: String = affected[key][1]
		var value := " %d%s" % [maxi(was, now), unit]
		if unit == "级" and now > 0:
			var rank := "%d级" % now if was == 0 or was == now else "%d级 → %d级" % [was, now]
			var ink := TEXT if was == now else (GAIN if now > was else LOSS)
			changes.append("[color=#%s]%s%s %s[/color]    %s" % [
				ink.to_html(false), "获得   " if was == 0 else "", key, rank, Glyph.rune_effect(affected[key][2])])
		elif now == was:
			changes.append(key + value)
		elif now == 0:
			removed.append(key + value)
		elif was == 0:
			gained.append(key + value)
		else:
			var ink := GAIN if now > was else LOSS
			changes.append("[color=#%s]%s  %d%s → %d%s[/color]" % [ink.to_html(false), key, was, unit, now, unit])
	if not resistance["保留"].is_empty():
		changes.append("抗性   " + "、".join(resistance["保留"]))
	if not resistance["获得"].is_empty():
		gained.append("抗性   " + "、".join(resistance["获得"]))
	if not resistance["失去"].is_empty():
		removed.append("抗性   " + "、".join(resistance["失去"]))
	if not gained.is_empty():
		changes.append("[color=#8fe0b4]获得   " + "   ·   ".join(gained) + "[/color]")
	if not removed.is_empty():
		changes.append("[color=#ff9880]失去   " + "   ·   ".join(removed) + "[/color]")
	return "\n".join(changes)
