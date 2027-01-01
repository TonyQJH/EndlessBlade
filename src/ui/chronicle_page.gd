extends HBoxContainer

## Read-only snapshot. Filtering changes visibility, not the character or book.
const Chronicle := preload("res://src/core/chronicle.gd")
const TouchScroll := preload("res://src/ui/touch_scroll.gd")
const Ink := preload("res://src/ui/gear_readout.gd")
const UI := preload("res://src/ui/citadel_style.gd")
const ALL := "全部战绩"
const STATES := ["全部", "未达成", "已获得"]

var categories: Dictionary[String, Button] = {}
var filters: Array[Button] = []
var rows: Array[PanelContainer] = []
var scroll: TouchScroll
var empty: Label
var _menu: EBArmoryMenu
var _entries: Array[Dictionary]
var _tally := {}
var _captions: Dictionary
var _detail: Label
var _category := ALL
var _state := 0

func setup(menu: EBArmoryMenu, profile: EBProgression, book: Dictionary) -> void:
	for child in get_children():
		child.free()
	categories.clear()
	filters.clear()
	rows.clear()
	_tally.clear()
	_menu = menu
	var c := Chronicle.counters(book, profile)
	_entries = Chronicle.entries(c)
	for entry in _entries:
		for key in [ALL, entry.group]:
			if not _tally.has(key):
				_tally[key] = {"total": 0, "earned": 0}
			_tally[key].total += 1
			_tally[key].earned += int(entry.earned)
	var gear := profile.get_effective_stats()
	_captions = {
		ALL: "尚无探索决斗记录，完成决斗后可在这里查看战况" if c.wins + c.losses == 0 else
			"累计造成伤害  %d      承受伤害  %d      连击  %d      必杀  %d" % [c.damage_dealt, c.damage_taken, c.combos, c.supers_used],
		"征途": "单轮最高    宝箱  %d      地面拾取  %d      ·      最多持有  %d 金币" % [c.chests, c.pickups, c.gold],
		"守势": "累计    招架  %d（精准 %d）    闪避  %d    格挡  %d    拼刀获胜  %d    盾牌破碎  %d" % [
			c.parries, c.clean_parries, c.dodges, c.blocks, c.clashes_won, c.shield_breaks],
		"攻势": "累计    物理伤害  %d    擦伤  %d    突刺  %d    三连击  %d    四连击  %d    五连击  %d" % [
			c.physical_dealt, c.scratch_hits, c.stabs, c.huge_hits, c.mega_hits, c.ultra_hits],
		"术法": "累计    施法  %d    元素伤害  %d    承受元素伤害  %d    抵消  %d    吸血  %d" % [
			c.spells_cast, c.elemental_dealt, c.elemental_taken, c.elemental_blocked, c.life_stolen],
		"修习": "当前    已分配  %d 点    生命上限  %d    攻击  %d    盾防  %d    魔法  %d" % [
			profile.refundable_points(), gear.max_hp, gear.attack, gear.shield, gear.magic],
		"整备": "当前    拥有  %d 件    精通  %d 件    魔法  %d 种    抗性  %d 种    加成  %d 种" % [
			profile.owned_items.size(), profile.mastered_items.size(), gear.spells.size(), EBTypes.resistance_count(gear.resistances), gear.bonuses.size()],
		"隐藏": "未达成时只显示线索，获得后揭晓名称和完整条件",
	}
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 20)
	_build_summary(c)
	_build_list(menu._column(self, 71, 10))
	_state = 0
	_select_category(ALL)

func _build_summary(c: Dictionary) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 29
	var inset := UI.rule(Color.TRANSPARENT, UI.SEAM, 8, SIDE_RIGHT)
	inset.content_margin_right = 28
	panel.add_theme_stylebox_override("panel", inset)
	add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	panel.add_child(stack)
	var header := _menu._row(stack, 8)
	var title := _menu._label("角色战记", 40)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var total: Dictionary = _tally[ALL]
	header.add_child(_menu._label("已获得  %d / %d" % [total.earned, total.total], 24))
	_meter(stack, total.earned, total.total, Ink.GOLD)
	var battles := _menu._label("探索决斗  %d 场    ·    %d 胜    %d 负" % [c.wins + c.losses, c.wins, c.losses], 24)
	battles.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(battles)
	var best := _menu._label("连胜  %d    最长连胜  %d    无伤胜场  %d" % [c.streak, c.best_streak, c.flawless], 21, Ink.QUIET)
	best.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(best)
	for key in _tally:
		var count: Dictionary = _tally[key]
		var button := _menu._btn("", Vector2(0, 62), UI.ENTRY)
		button.size_flags_vertical = SIZE_EXPAND_FILL
		button.pressed.connect(_select_category.bind(key))
		stack.add_child(button)
		categories[key] = button
		var content := _menu._button_content(button)
		var label := _menu._label(key, 24)
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		content.add_child(label)
		var amount := "%d / %d" % [count.earned, count.total]
		content.add_child(_menu._label(amount, 23, Ink.GAIN if count.earned == count.total else Ink.QUIET))
		button.accessibility_name = "%s，已获得 %s" % [key, amount]
	stack.add_child(_menu._label("按角色保留最佳进度，试战不计入", 21, Ink.QUIET))

func _build_list(parent: VBoxContainer) -> void:
	var tabs := _menu._row(parent, 8)
	for state in STATES:
		var button := _menu._action(tabs, state, UI.FILTER)
		button.pressed.connect(_filter.bind(filters.size()))
		filters.append(button)
	_detail = _menu._label("", 22, Ink.QUIET)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size.y = 38
	parent.add_child(_detail)
	scroll = TouchScroll.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 0)
	scroll.add_child(list)
	for entry in _entries:
		_add_row(list, entry)
	empty = _menu._label("", 25, Ink.QUIET)
	empty.size_flags_vertical = SIZE_EXPAND_FILL
	empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(empty)

func _add_row(list: VBoxContainer, entry: Dictionary) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = 106
	panel.add_theme_stylebox_override("panel", UI.rule(Color.TRANSPARENT, UI.SEAM, 16))
	list.add_child(panel)
	rows.append(panel)
	var row := _menu._row(panel, 24)
	var info := _menu._column(row, 1, 4)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	var header := _menu._row(info, 16)
	header.add_child(_menu._label(entry.title, 26, Ink.GOLD if entry.earned else Ink.TEXT))
	if not entry.hidden or entry.earned:
		header.add_child(_menu._label(entry.group, 20, Ink.QUIET))
	var condition := _menu._label(entry.condition, 22, Ink.QUIET)
	condition.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(condition)
	var progress := VBoxContainer.new()
	progress.custom_minimum_size.x = 250
	progress.alignment = BoxContainer.ALIGNMENT_CENTER
	progress.add_theme_constant_override("separation", 10)
	row.add_child(progress)
	var status := _menu._row(progress, 12)
	var state := _menu._label("已获得" if entry.earned else "未达成", 21, Ink.GAIN if entry.earned else Ink.QUIET)
	state.size_flags_horizontal = SIZE_EXPAND_FILL
	status.add_child(state)
	if entry.hidden and not entry.earned:
		state.text = "尚未揭晓"
		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		return
	status.add_child(_menu._label("%d / %d" % [entry.progress, entry.target], 22))
	_meter(progress, entry.progress, entry.target, Ink.GAIN if entry.earned else Ink.ICE)

func _meter(parent: VBoxContainer, value: int, target: int, color: Color) -> void:
	var rail := ColorRect.new()
	rail.color = UI.SEAM
	rail.custom_minimum_size.y = 6
	rail.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(rail)
	var bar := ColorRect.new()
	bar.color = color
	bar.anchor_right = float(value) / target
	bar.anchor_bottom = 1.0
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	rail.add_child(bar)

func _select_category(key: String) -> void:
	_category = key
	for group in categories:
		categories[group].set_pressed_no_signal(group == key)
	var tally: Dictionary = _tally[key]
	var counts := [tally.total, tally.total - tally.earned, tally.earned]
	for i in filters.size():
		filters[i].text = "%s   %d" % [STATES[i], counts[i]]
	_detail.text = _captions[key]
	_filter(_state)

func _filter(index: int) -> void:
	_state = index
	scroll.cancel_scroll()
	for i in filters.size():
		filters[i].set_pressed_no_signal(i == index)
	var shown := 0
	for i in rows.size():
		var entry := _entries[i]
		rows[i].visible = (_category == ALL or entry.group == _category) and (index == 0 or entry.earned == (index == 2))
		shown += int(rows[i].visible)
	scroll.scroll_vertical = 0
	scroll.visible = shown > 0
	empty.visible = shown == 0
	empty.text = "此组战绩已全部获得" if index == 1 else "暂无已获得的战绩\n切换到「未达成」查看目标"
