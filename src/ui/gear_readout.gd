extends VBoxContainer

## Item contribution and full-loadout comparison are deliberately separate:
## two pieces granting the same resistance do not make it twice as strong.
const Glyph := preload("res://src/ui/effect_glyph.gd")
const Affinity := preload("res://src/ui/element_readout.gd")
const UI := preload("res://src/ui/citadel_style.gd")
const GOLD := UI.GOLD
const TEXT := UI.TEXT
const QUIET := UI.QUIET
const GAIN := UI.GAIN
const LOSS := UI.LOSS
const ICE := UI.ICE
# Only the inscription changes ink. Keep the silhouette, selection rim and
# elemental mark independent so colour never carries the grade by itself.
const RARITY_INK := {
	EBItemCatalog.Rarity.COMMON: QUIET, EBItemCatalog.Rarity.FINE: GAIN,
	EBItemCatalog.Rarity.RARE: ICE, EBItemCatalog.Rarity.EPIC: Color("#d4b7f3"),
	EBItemCatalog.Rarity.LEGENDARY: GOLD,
}
const STATS := {"max_hp": "生命上限", "attack": "攻击", "shield": "盾防", "magic": "魔法"}
const B := EBTypes.BonusType
const BONUS_NAMES := {
	B.GOLD: "金币收益", B.XP: "基础经验", B.XP_GAIN: "战绩经验",
	B.GOLD_DROP: "额外钱袋", B.LIFE_DROP: "药水掉落", B.ITEM_DROP: "装备掉落",
}
const SOURCES := {
	"starter": "初始配发", "god_king": "击败不死之王", "boss_drop": "首领掉落",
	"ng_plus": "NG+ 解锁", "dark_neg10": "负十轮解锁",
}

var title := _label("", 60, TEXT)
var rarity := _label("", 21, QUIET)
var _inscription := _label("", 20, GOLD)
var _power := HBoxContainer.new()
var _emblem := UI.stamp(UI.Mark.SWORD, 43)
var contribution := _label("", 31, GOLD)
var mastery := _label("", 22, QUIET)
var bar := ProgressBar.new()
var baseline := _label("", 24, QUIET)
var effects := RichTextLabel.new()
var rows := {}
var _summary := HBoxContainer.new()
var _values := {}

func _ready() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 0)
	add_child(heading)
	var engraving := FontVariation.new()
	engraving.base_font = UI.theme().get_font(&"font", UI.HEADING)
	engraving.spacing_glyph = 4
	_inscription.add_theme_font_override("font", engraving)
	var line := HBoxContainer.new()
	heading.add_child(line)
	_inscription.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(_inscription)
	rarity.mouse_filter = MOUSE_FILTER_PASS
	line.add_child(rarity)
	title.theme_type_variation = UI.HEADING
	heading.add_child(title)
	var rule := Control.new()
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	rule.custom_minimum_size.y = 18
	rule.draw.connect(_draw_rule.bind(rule))
	add_child(rule)
	_power.add_theme_constant_override("separation", 13)
	_power.add_child(_emblem)
	contribution.theme_type_variation = UI.HEADING
	contribution.size_flags_horizontal = SIZE_EXPAND_FILL
	contribution.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_power.add_child(contribution)
	add_child(_power)
	add_child(mastery)
	bar.custom_minimum_size.y = 5
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", UI.box(UI.SEAM))
	bar.add_theme_stylebox_override("fill", UI.box(ICE))
	add_child(bar)
	baseline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	baseline.custom_minimum_size.y = 60
	add_child(baseline)
	for key in STATS:
		rows[key] = _stat_line(key)
	effects.bbcode_enabled = true
	effects.size_flags_vertical = Control.SIZE_EXPAND_FILL
	effects.custom_minimum_size.y = 90
	effects.add_theme_font_size_override("normal_font_size", 24)
	effects.add_theme_constant_override("line_separation", 8)
	effects.add_theme_color_override("default_color", QUIET)
	add_child(effects)
	_summary.add_theme_constant_override("separation", 9)
	_summary.custom_minimum_size.y = 64
	add_child(_summary)
	_summary.add_child(_label("试装后", 20, QUIET))
	for key in STATS:
		var group := HBoxContainer.new()
		group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		group.alignment = BoxContainer.ALIGNMENT_END
		group.add_theme_constant_override("separation", 6)
		group.add_child(UI.stamp(UI.ATTRIBUTES[key], 26, QUIET))
		var amount := _label("", 24, TEXT)
		_values[key] = amount
		group.add_child(amount)
		_summary.add_child(group)

func _draw_rule(rule: Control) -> void:
	var w := rule.size.x
	rule.draw_line(Vector2(0, 9), Vector2(w, 9), UI.SEAM, 1.5)
	rule.draw_colored_polygon(PackedVector2Array([Vector2(0, 9), Vector2(9, 4),
		Vector2(18, 9), Vector2(9, 14)]), GOLD)
	rule.draw_colored_polygon(PackedVector2Array([Vector2(22, 7.5), Vector2(w * 0.8, 9),
		Vector2(22, 10.5)]), UI.BRASS)

func _label(text: String, px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	return label

func _stat_line(key: String) -> Array[Label]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.custom_minimum_size.y = 50
	add_child(row)
	row.add_child(UI.stamp(UI.ATTRIBUTES[key], 32, QUIET))
	var labels: Array[Label] = [_label(STATS[key], 25, TEXT), _label("", 26, QUIET),
		_label("", 31, TEXT), _label("", 27, GAIN)]
	labels[0].size_flags_horizontal = SIZE_EXPAND_FILL
	for cell in labels:
		if cell != labels[0]:
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if cell == labels[3]:
			cell.custom_minimum_size.x = 93
		row.add_child(cell)
	return labels

func display(prog: EBProgression, id: String, opponent := {}) -> void:
	var item := EBItemCatalog.get_item(id)
	var current_id: String = prog.equipped.get(item.slot, "")
	var original := EBItemCatalog.get_item(current_id)
	var before := prog.get_effective_stats()
	var after := prog.preview_stats(id)
	title.text = item.name_zh
	title.add_theme_font_size_override("font_size", mini(62, floori(458.0 / title.text.length())))
	_inscription.text = item.name_en.to_upper()
	_inscription.add_theme_font_size_override("font_size", mini(21, floori(495.0 / _inscription.text.length())))
	rarity.visible = item.has("rarity")
	if rarity.visible:
		rarity.add_theme_color_override("font_color", RARITY_INK[item.rarity])
		rarity.text = "%s   ·   %s" % [item.rarity_label, SOURCES[item.unlock]] if SOURCES.has(item.unlock) \
			else "稀有度   " + item.rarity_label
		rarity.tooltip_text = rarity_hint(item)
		rarity.accessibility_name = rarity.tooltip_text
	contribution.text = summary(item)
	_power.visible = not contribution.text.is_empty()
	var attribute := "attack" if item.attack else ("shield" if item.shield else ("max_hp" if item.health else "magic"))
	_emblem.texture = UI.mark(UI.ATTRIBUTES[attribute])
	var cap := prog.required_mastery_xp(id)
	var xp := cap if prog.is_mastered(id) else mini(int(prog.item_xp.get(id, 0)), cap)
	mastery.text = "精通     %s / %s XP" % [UI.number(xp), UI.number(cap)] if xp < cap else "已精通   ·   不再吸收经验"
	bar.max_value = cap
	bar.value = xp
	(bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = GOLD if xp == cap else ICE
	var comparing := id != current_id
	baseline.text = "替换    " + str(original.get("name_zh", "空槽位")) if comparing else "正在装备"
	var matchup := Affinity.compare(before, after, opponent, item.slot)
	if not matchup.is_empty():
		baseline.text += "\n" + matchup
	# Only actual differences need a before and after. Keep unchanged
	# values in a single loadout line instead of four duplicate columns.
	_summary.visible = comparing
	for key in STATS:
		var delta := int(after[key]) - int(before[key])
		var cells: Array[Label] = rows[key]
		cells[0].get_parent().visible = not comparing or delta != 0
		cells[1].visible = comparing
		cells[3].visible = comparing
		cells[1].text = "%d   →" % before[key]
		cells[2].text = str(after[key])
		cells[3].text = "%+d" % delta if delta else "—"
		var ink := GAIN if delta > 0 else (LOSS if delta < 0 else QUIET)
		cells[3].add_theme_color_override("font_color", ink)
		var amount: Label = _values[key]
		amount.text = str(after[key])
		amount.accessibility_name = STATS[key] + " " + amount.text
		amount.add_theme_color_override("font_color", ink if delta != 0 else TEXT)
	effects.text = _effect_changes(before, after, original, item)
	effects.scroll_to_line(0)

static func rarity_hint(item: Dictionary) -> String:
	if not item.has("rarity"):
		return ""
	var source: String = SOURCES.get(item.unlock, "")
	if source.is_empty():
		var floors := EBItemCatalog.RARITY_FLOORS
		var price := UI.number(floors[item.rarity - 1])
		if item.rarity < floors.size():
			source = "铁匠铺标价 %s–%s G" % [price, UI.number(floors[item.rarity] - 1)]
		else:
			source = "铁匠铺标价 %s G 起" % price
	return "稀有度  %s   ·   %s\n品级不额外增加攻击" % [item.rarity_label, source]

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
	var notes: Array[String] = []
	var gained: Array[String] = []
	var removed: Array[String] = []
	var resistance := {"保留": [], "获得": [], "失去": []}
	if item.element != EBTypes.Element.NONE:
		notes.append(Affinity.weapon_description(item.element))
		notes.append("反击与突刺生效，擦伤只算物理")
	elif not item.resistances.is_empty():
		notes.append("抗性常驻，未举盾也能抵消对应附伤")
		if EBTypes.Element.SPECTRUM in item.resistances and EBTypes.Element.DRAIN not in item.resistances:
			notes.append("全元素防护不含吸血")
	if after.hp < before.hp:
		changes.append("[color=#%s]当前生命将降至 %d[/color]" % [LOSS.to_html(false), after.hp])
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
		changes.append("[color=#%s]获得   " % GAIN.to_html(false) + "   ·   ".join(gained) + "[/color]")
	if not removed.is_empty():
		changes.append("[color=#%s]失去   " % LOSS.to_html(false) + "   ·   ".join(removed) + "[/color]")
	changes.append_array(notes)
	return "\n".join(changes)
