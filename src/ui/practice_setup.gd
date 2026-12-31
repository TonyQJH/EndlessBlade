extends PanelContainer

## Debug-only draft. No inventory, purchase or equipment signals are sent.
var gear: Dictionary[int, OptionButton] = {}
var level := SpinBox.new()
var summary: Label
var opening: Label
var _profile: EBProgression

func setup(menu: EBArmoryMenu, profile: EBProgression) -> void:
	_profile = profile
	add_theme_stylebox_override("panel", menu._box(menu.INK, Color("#38444e"), 28))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(stack)
	var heading := menu._row(stack, 12)
	var title := menu._label("试战配装", 32, menu.GOLD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(title)
	var reset := menu._btn("使用现装", Vector2(142, 54))
	reset.pressed.connect(_reset)
	heading.add_child(reset)
	opening = menu._label("", 23)
	stack.add_child(opening)

	var row := _field(menu, stack, "对手等级")
	var minus := menu._btn("−", Vector2(68, 58))
	var plus := menu._btn("+", Vector2(68, 58))
	minus.pressed.connect(_step.bind(-1))
	plus.pressed.connect(_step.bind(1))
	level.min_value = 1
	level.max_value = 9999
	level.alignment = HORIZONTAL_ALIGNMENT_CENTER
	level.size_flags_horizontal = SIZE_EXPAND_FILL
	level.get_line_edit().add_theme_font_size_override("font_size", 24)
	row.add_child(minus)
	row.add_child(level)
	row.add_child(plus)
	for slot: int in menu.SLOT_NAMES:
		var picker := OptionButton.new()
		picker.accessibility_name = "试战" + menu.SLOT_NAMES[slot]
		picker.size_flags_horizontal = SIZE_EXPAND_FILL
		picker.custom_minimum_size.y = 58
		picker.fit_to_longest_item = false
		picker.add_theme_font_size_override("font_size", 23)
		picker.add_theme_stylebox_override("normal", menu._box(menu.STEEL, Color("#415463"), 10))
		picker.add_theme_stylebox_override("hover", menu._box(menu.STEEL.lightened(0.08), menu.GOLD, 10))
		var popup := picker.get_popup()
		popup.max_size = Vector2i(0, 490)
		popup.add_theme_font_size_override("font_size", 23)
		popup.add_theme_constant_override("v_separation", 14)
		for item: Dictionary in EBItemCatalog.all_items().values():
			if item.slot != slot:
				continue
			picker.add_item(item.name_zh)
			picker.set_item_metadata(picker.item_count - 1, item.id)
		picker.item_selected.connect(_refresh.unbind(1))
		gear[slot] = picker
		_field(menu, stack, menu.SLOT_NAMES[slot]).add_child(picker)
	summary = menu._label("", 22, menu.GAIN)
	stack.add_child(summary)
	stack.add_child(menu._label("仅本次试用全部装备，不写存档，不发奖励。", 21, menu.MUTED))
	_reset()

func _field(menu: EBArmoryMenu, stack: Control, caption: String) -> HBoxContainer:
	var row := menu._row(stack, 10)
	var label := menu._label(caption, 22, menu.MUTED)
	label.custom_minimum_size.x = 112
	row.add_child(label)
	return row

func _step(delta: int) -> void:
	level.apply()
	level.value += delta

func _reset() -> void:
	for slot in gear:
		var picker := gear[slot]
		for i in picker.item_count:
			if picker.get_item_metadata(i) == _profile.equipped.get(slot):
				picker.select(i)
				break
	_refresh()

func loadout() -> Dictionary:
	var kit := {}
	for slot in gear:
		kit[slot] = gear[slot].get_selected_metadata()
	return kit

func _refresh() -> void:
	var stats := _profile._stats_for_loadout(loadout())
	summary.text = "生命 %d    攻击 %d    盾防 %d    魔力 %d" % [stats.max_hp, stats.attack, stats.shield, stats.magic]
