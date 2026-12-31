class_name EBArmoryMenu
extends Control

## The two equipment tabs share one workbench, never the player's live rig.
## Only main.gd can settle a transaction or change the active save slot.
signal closed
signal selection_pressed
signal equip_requested(item_id: String)
signal sell_requested(item_id: String)
signal buy_requested(item_id: String, auto_equip: bool)
signal master_now_requested(item_id: String)
signal use_potion_requested
# Retained for single-point callers. The allocation page only sends batches.
@warning_ignore("unused_signal")
signal stat_upgrade_requested(stat_key: String)
signal stat_allocation_requested(points: Dictionary)
signal restat_requested
signal restart_bl1_requested
signal reset_character_requested
signal save_slot_changed(slot_idx: int)
signal setting_changed(key: String, value: Variant)

const Art := preload("res://src/ui/gear_art.gd")
const Readout := preload("res://src/ui/gear_readout.gd")
const Glyph := preload("res://src/ui/effect_glyph.gd")
const TouchScroll := preload("res://src/ui/touch_scroll.gd")
const StatAllocation := preload("res://src/ui/stat_allocation.gd")
const Stage := preload("res://src/ui/armory_stage.gdshader")
const S := EBTypes.EquipSlot
const SLOT_NAMES := {S.WEAPON: "武器", S.SHIELD: "盾牌", S.HELM: "头盔", S.ARMOR: "盔甲", S.RING: "戒指"}
const TABS := {"character": "角色装备", "store": "铁匠铺", "stats": "属性加点", "codex": "图鉴", "options": "设置与存档"}
const MODES := {"item": "单品", "try": "试装", "current": "现装"}
const GOLD := Readout.GOLD
const MUTED := Readout.QUIET
const GAIN := Readout.GAIN
const LOSS := Readout.LOSS
const STEEL := Color("#1c2d3b")
const INK := Color("#101c26")
const BRASS := Color("#785022")
const DANGER := Color("#592e2c")

class GearList:
	extends TouchScroll
	var column := VBoxContainer.new()
	var buttons: Dictionary[String, Button] = {}
	var badges: Dictionary[String, Label] = {}
	var selected_id := ""
	var equipped_id := ""

	func _init() -> void:
		size_flags_vertical = SIZE_EXPAND_FILL
		horizontal_scroll_mode = SCROLL_MODE_DISABLED
		follow_focus = true
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 4)
		add_child(column)

	func _button_at(point: Vector2) -> Button:
		for button in buttons.values():
			if button.visible and button.get_global_rect().has_point(point):
				return button
		return null

	func select_item(id: String, reveal: bool) -> void:
		if buttons.has(selected_id):
			buttons[selected_id].set_pressed_no_signal(false)
		selected_id = id
		if not buttons.has(id):
			return
		buttons[id].set_pressed_no_signal(true)
		if reveal:
			await get_tree().process_frame
			if is_visible_in_tree() and selected_id == id and buttons.has(id):
				var item := buttons[id]
				if item.position.y < scroll_vertical or item.position.y + item.size.y > scroll_vertical + size.y:
					var pitch := item.size.y + column.get_theme_constant("separation")
					scroll_vertical = maxi(0, roundi(item.position.y - floorf(size.y * 0.5 / pitch) * pitch))

var _prog: EBProgression
var _settings: Dictionary = {}
var _active_tab := "character"
var _frame := PanelContainer.new()
var _page_host := Control.new()
var _hdr_info: Label
var _balance: Label
var _tab_btns: Dictionary[String, Button] = {}
var _other_page: VBoxContainer
var _stats: StatAllocation
var _pending := ""

# Navigation and scroll positions are independent for each page and slot.
var _gear_page: VBoxContainer
var _slot_cards := {}
var _store_tabs: Dictionary[int, Button] = {}
var _owned_lists: Dictionary[int, GearList] = {}
var _store_lists: Dictionary[int, GearList] = {}
var _equip_slot_filter := S.WEAPON
var _store_slot_filter := S.WEAPON
var _selected_owned_id := ""
var _selected_store_id := ""
var _filters := {"character": 0, "store": 0}
var _filter_buttons: Array[Button] = []
var _list_pane: VBoxContainer
var _empty: Label
var _switch_inventory: Button
var _next_item := ""

var _char_preview: EBCharacterPreview3D
var _store_preview: EBItemPreview3D
var _modes := {"character": "try", "store": "item"}
var _mode_buttons := {}
var _stage: ColorRect
var _stage_hint: Label
var _readout: Readout
var _quote: Label
var _owned_actions: VBoxContainer
var _owned_equip: Button
var _owned_master: Button
var _owned_sell: Button
var _store_actions: HBoxContainer
var _store_buy: Button
var _store_equip: Button
var _potion_btn: Button
var _vitals: Label
var _setting_buttons := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	hide()
	_build_shell()
	resized.connect(_fit_frame)
	visibility_changed.connect(_sync_preview_activity)
	_fit_frame()

func _fit_frame() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	var fit := minf(1.0, minf(size.x / 1780.0, size.y / 1040.0))
	_frame.scale = Vector2.ONE * fit
	_frame.size = size / fit

func _build_shell() -> void:
	_frame.add_theme_stylebox_override("panel", _box(Color("#090e14"), Color("#453c2c"), 24))
	add_child(_frame)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 16)
	_frame.add_child(stack)
	var top := _row(stack, 8)
	for key in TABS:
		var tab := _btn(TABS[key], Vector2(156, 72), INK, true)
		tab.pressed.connect(_change_tab.bind(key))
		_tab_btns[key] = tab
		top.add_child(tab)
	_hdr_info = _label("", 22, MUTED)
	_hdr_info.size_flags_horizontal = SIZE_EXPAND_FILL
	_hdr_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_hdr_info)
	_balance = _label("", 27, GOLD)
	_balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_balance.custom_minimum_size.x = 192
	top.add_child(_balance)
	var close := _btn("返回城堡", Vector2(174, 72))
	close.pressed.connect(closed.emit)
	top.add_child(close)
	_page_host.size_flags_vertical = SIZE_EXPAND_FILL
	stack.add_child(_page_host)

func open_menu(prog: EBProgression, settings: Dictionary, start_tab := "character") -> void:
	_set_profile(prog, settings)
	show()
	_change_tab(start_tab if TABS.has(start_tab) else "character")

func refresh(prog: EBProgression, settings: Dictionary = {}) -> void:
	_set_profile(prog, _settings if settings.is_empty() else settings)
	if visible:
		_rebuild_page()

func _set_profile(prog: EBProgression, settings: Dictionary) -> void:
	_pending = ""
	if _stats:
		_stats.hide() # Invalidate the old controls even on a refresh while closed.
	if _prog != prog or _settings.get("slot_idx", 0) != settings.get("slot_idx", 0):
		_equip_slot_filter = S.WEAPON
		_store_slot_filter = S.WEAPON
		_selected_owned_id = ""
		_selected_store_id = ""
		_filters = {"character": 0, "store": 0}
		_modes = {"character": "try", "store": "item"}
		for lists in [_owned_lists, _store_lists]:
			for list in lists.values():
				list.hide()
				list.queue_free()
			lists.clear()
	_prog = prog
	_settings = EBProgression.SETTINGS.duplicate()
	_settings.merge(settings, true)

func _change_tab(key: String) -> void:
	if key == "stats" and _stats and _stats.is_visible_in_tree():
		_tab_btns.stats.set_pressed_no_signal(true)
		return
	_pending = ""
	_active_tab = key
	_rebuild_page()

func _rebuild_page() -> void:
	if _prog == null:
		return
	_hdr_info.text = "Lv.%d    %d / %d XP     ·     轮回 %d" % [
		_prog.level, _prog.char_xp, _prog.xp_for_next_level(), _prog.bloodline]
	if _prog.ng_plus_level > 0:
		_hdr_info.text += "   NG+%d" % _prog.ng_plus_level
	_balance.text = "%d G" % _prog.gold
	for key in _tab_btns:
		_tab_btns[key].set_pressed_no_signal(key == _active_tab)
	_tab_btns.stats.text = "属性加点  %d" % _prog.skill_points if _prog.skill_points > 0 else TABS.stats
	if _other_page:
		_other_page.hide()
		_other_page.queue_free()
		_other_page = null
		_stats = null
	var browsing := _active_tab in ["character", "store"]
	if _gear_page:
		_gear_page.visible = browsing
	if browsing:
		if not _gear_page:
			_build_workbench()
		_refresh_items(_active_tab == "store")
	else:
		_other_page = VBoxContainer.new()
		_other_page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_other_page.add_theme_constant_override("separation", 14)
		_page_host.add_child(_other_page)
		match _active_tab:
			"stats": _build_stats_page()
			"codex": _build_codex_page()
			"options": _build_options_page()
	_sync_preview_activity()

func _sync_preview_activity() -> void:
	if not visible:
		_pending = ""
	for preview in [_char_preview, _store_preview]:
		if preview:
			preview.process_mode = PROCESS_MODE_INHERIT if is_visible_in_tree() and _gear_page.visible and preview.visible else PROCESS_MODE_DISABLED

func _build_workbench() -> void:
	_gear_page = VBoxContainer.new()
	_gear_page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_gear_page.add_theme_constant_override("separation", 16)
	_page_host.add_child(_gear_page)
	var slots := _row(_gear_page, 10)
	for slot in SLOT_NAMES:
		var card := _btn("", Vector2(0, 108), INK, true)
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.pressed.connect(_choose_slot.bind(slot))
		slots.add_child(card)
		var contents := _button_content(card)
		var image := Art.thumbnail("", 81)
		contents.add_child(image)
		var col := _column(contents, 1, 4)
		col.mouse_filter = MOUSE_FILTER_IGNORE
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var title := _label("", 21, GOLD)
		var name_label := _label("", 23)
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(title)
		col.add_child(name_label)
		var rail := ColorRect.new()
		rail.color = Color("#3c4750")
		rail.custom_minimum_size.y = 5
		rail.mouse_filter = MOUSE_FILTER_IGNORE
		col.add_child(rail)
		var bar := ColorRect.new()
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		bar.anchor_bottom = 1.0
		rail.add_child(bar)
		_slot_cards[slot] = {"button": card, "icon": image, "title": title, "item": name_label, "bar": bar}
		_store_tabs[slot] = card

	var body := _row(_gear_page, 20)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	_list_pane = _column(body, 31, 10)
	var filters := _row(_list_pane, 6)
	for i in 3:
		var button := _action(filters, "", INK, true)
		button.pressed.connect(_filter.bind(i))
		_filter_buttons.append(button)
	_empty = _label("", 24, MUTED)
	_empty.size_flags_vertical = SIZE_EXPAND_FILL
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list_pane.add_child(_empty)
	_switch_inventory = _btn("", Vector2(0, 62))
	_switch_inventory.pressed.connect(_switch_source)
	_list_pane.add_child(_switch_inventory)

	_build_stage(_column(body, 37, 10))
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 32
	panel.add_theme_stylebox_override("panel", _box(INK, Color("#38444e"), 22))
	body.add_child(panel)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	panel.add_child(right)
	_readout = Readout.new()
	right.add_child(_readout)
	_quote = _label("", 23, GOLD)
	_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quote.custom_minimum_size.y = 48
	right.add_child(_quote)
	_build_actions(right)

func _build_stage(parent: VBoxContainer) -> void:
	_stage = ColorRect.new()
	_stage.size_flags_vertical = SIZE_EXPAND_FILL
	var surface := ShaderMaterial.new()
	surface.shader = Stage
	surface.set_shader_parameter("masonry", EBMaterialsLib.castle_wall().albedo_texture)
	_stage.material = surface
	_stage.resized.connect(func(): surface.set_shader_parameter("aspect", _stage.size.x / maxf(1, _stage.size.y)))
	parent.add_child(_stage)
	_char_preview = EBCharacterPreview3D.new()
	_store_preview = EBItemPreview3D.new()
	for preview in [_char_preview, _store_preview]:
		preview.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_stage.add_child(preview)
	_stage_hint = _label("", 20, MUTED)
	_stage_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_hint.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	_stage_hint.offset_top = 10
	_stage.add_child(_stage_hint)
	var mode_row := _row(parent, 5)
	for mode in MODES:
		var b := _action(mode_row, MODES[mode], INK, true)
		b.pressed.connect(_show_mode.bind(mode))
		_mode_buttons[mode] = b
	var vitals := _row(parent, 16)
	_vitals = _label("", 22)
	_vitals.size_flags_horizontal = SIZE_EXPAND_FILL
	_vitals.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vitals.add_child(_vitals)
	_potion_btn = _btn("", Vector2(194, 62), DANGER)
	_potion_btn.pressed.connect(use_potion_requested.emit)
	vitals.add_child(_potion_btn)

func _build_actions(parent: VBoxContainer) -> void:
	_owned_actions = VBoxContainer.new()
	_owned_actions.add_theme_constant_override("separation", 10)
	parent.add_child(_owned_actions)
	var secondary := _row(_owned_actions, 10)
	_owned_master = _action(secondary, "", STEEL)
	_owned_master.pressed.connect(_confirm_trade.bind("master"))
	_owned_sell = _action(secondary, "", DANGER)
	_owned_sell.pressed.connect(_confirm_trade.bind("sell"))
	_owned_equip = _btn("", Vector2(0, 74), BRASS)
	_owned_equip.pressed.connect(func(): equip_requested.emit(_selected_owned_id))
	_owned_actions.add_child(_owned_equip)
	_store_actions = _row(parent, 10)
	_store_buy = _action(_store_actions, "仅购买", STEEL)
	_store_buy.pressed.connect(_buy.bind(false))
	_store_equip = _action(_store_actions, "购买并装备", BRASS)
	_store_equip.pressed.connect(_buy.bind(true))

func _buy(wear: bool) -> void:
	if _active_tab != "store" or _selected_store_id.is_empty():
		return
	if _prog.owned_items.has(_selected_store_id):
		if wear:
			equip_requested.emit(_selected_store_id)
	else:
		# Keep the new purchase in view, even if it no longer matches
		# "can afford" or "not owned". A second tap cannot buy the next row.
		_filters.store = 0
		buy_requested.emit(_selected_store_id, wear)

func _confirm_trade(action: String) -> void:
	if _active_tab != "character" or _selected_owned_id.is_empty():
		return
	var key := action + ":" + _selected_owned_id
	if _pending != key:
		_pending = key
		_update_owned_actions()
		return
	_pending = ""
	if action == "sell":
		sell_requested.emit(_selected_owned_id)
	else:
		# Keep the receipt on this row even with the "unmastered" filter.
		_filters.character = 0
		master_now_requested.emit(_selected_owned_id)

func show_mastery_result(id: String, saved: bool, earned: int) -> void:
	if _active_tab != "character" or id != _selected_owned_id:
		return
	if saved:
		_quote.text = "已精通    ·    本次共获得 %d 属性点" % earned
	else:
		_quote.text = "保存失败，金币未扣除"
	_quote.add_theme_color_override("font_color", GOLD if saved else LOSS)

func show_stat_result(saved: bool, refund: bool, count: int) -> void:
	if _stats:
		_stats.show_result(saved, refund, count)

func _choose_slot(slot: int) -> void:
	_select_slot(slot, _active_tab == "store")

func _select_slot(slot: int, store: bool) -> void:
	if store:
		_store_slot_filter = slot
		_selected_store_id = ""
	else:
		_equip_slot_filter = slot
		_selected_owned_id = ""
	_refresh_items(store)

func inspect_owned(item_id: String) -> void:
	if not _prog.owned_items.has(item_id):
		return
	_filters.character = 0
	_equip_slot_filter = EBItemCatalog.get_item(item_id).slot
	_selected_owned_id = item_id
	_change_tab("character")

func _switch_source() -> void:
	if _active_tab == "store":
		_filters.character = 0
		_equip_slot_filter = _store_slot_filter
		_selected_owned_id = _selected_store_id if _prog.owned_items.has(_selected_store_id) else ""
		_change_tab("character")
	else:
		_filters.store = 0
		_store_slot_filter = _equip_slot_filter
		_selected_store_id = _next_item
		_change_tab("store")

func _filter(index: int) -> void:
	_filters[_active_tab] = index
	_refresh_items(_active_tab == "store")

func _matches(id: String, store: bool) -> bool:
	var index: int = _filters[_active_tab]
	if index == 0:
		return true
	if store:
		return not _prog.owned_items.has(id) and (index == 2 or (
			_prog.is_item_purchasable(id) and _prog.gold >= int(EBItemCatalog.get_item(id).cost)))
	return not _prog.is_mastered(id) if index == 1 else (_prog.sell_value(id) > 0 and not _prog.equipped.values().has(id))

func _refresh_items(store: bool) -> void:
	var slot := _store_slot_filter if store else _equip_slot_filter
	var lists: Dictionary = _store_lists if store else _owned_lists
	if not lists.has(slot):
		var new_list := GearList.new()
		_list_pane.add_child(new_list)
		_list_pane.move_child(new_list, _switch_inventory.get_index())
		lists[slot] = new_list
	var list: GearList = lists[slot]
	list.cancel_scroll()
	for group in [_owned_lists, _store_lists]:
		for other in group.values():
			other.visible = other == list
	_refresh_slots(slot)
	var equipped: String = _prog.equipped.get(slot, "")
	var all_ids: Array[String] = []
	var shown: Array[String] = []
	var preferred := ""
	_next_item = ""
	for item in EBItemCatalog.items_by_slot(slot):
		var id: String = item.id
		var owned := _prog.owned_items.has(id)
		if _next_item.is_empty() and not owned and _prog.is_item_purchasable(id):
			_next_item = id
		if not store and not owned:
			continue
		all_ids.append(id)
		if not list.buttons.has(id):
			_add_item_row(list, id, store)
		var include := _matches(id, store)
		list.buttons[id].visible = include
		if include:
			shown.append(id)
			_update_badge(list.badges[id], id, equipped == id, store)
			if store and preferred.is_empty() and not owned and _prog.is_item_purchasable(id):
				preferred = id
	for old_id in list.buttons.keys():
		if not all_ids.has(old_id):
			list.buttons[old_id].hide()
			list.buttons[old_id].queue_free()
			list.buttons.erase(old_id)
			list.badges.erase(old_id)

	var filters := ["全部  %d" % all_ids.size(), "买得起", "未拥有"] if store else ["全部  %d" % all_ids.size(), "未精通", "可出售"]
	for i in filters.size():
		_filter_buttons[i].text = filters[i]
		_filter_buttons[i].set_pressed_no_signal(i == _filters[_active_tab])
	_switch_inventory.text = ("背包" if store else "铁匠铺") + "   ·   " + SLOT_NAMES[slot] + "   ›"
	_empty.visible = shown.is_empty()
	_empty.text = "没有符合条件的%s\n可切回「全部」查看" % SLOT_NAMES[slot]
	list.visible = not shown.is_empty()

	var selected := _selected_store_id if store else _selected_owned_id
	if not shown.has(selected):
		selected = list.selected_id
	if not store and equipped != list.equipped_id and not list.equipped_id.is_empty() and selected == list.selected_id:
		selected = equipped
	if not shown.has(selected):
		selected = preferred if not preferred.is_empty() else equipped
	if not shown.has(selected):
		selected = shown[0] if not shown.is_empty() else ""
	list.equipped_id = equipped
	if not _next_item.is_empty():
		var next := EBItemCatalog.get_item(_next_item)
		var missing := int(next.cost) - _prog.gold
		if store and shown.is_empty() and _filters.store == 1:
			_empty.text = "还差 %d G 可购入%s\n可切回「全部」试装" % [missing, next.name_zh]
		elif not store and all_ids.size() <= 2:
			_switch_inventory.text = "铁匠铺  ·  %s  %d G   ›" % [next.name_zh, next.cost]
		else:
			_next_item = ""
	_select_item(selected, store, selected != list.selected_id)

func _refresh_slots(active: int) -> void:
	var hp := _prog.get_max_hp()
	_vitals.text = "生命   %d / %d" % [_prog.current_hp, hp]
	_potion_btn.text = "饮用药水  × %d" % _prog.potions
	_potion_btn.disabled = _prog.potions <= 0 or _prog.current_hp >= hp
	for slot in SLOT_NAMES:
		var card: Dictionary = _slot_cards[slot]
		var id: String = _prog.equipped.get(slot, "")
		var mastery := _prog.is_mastered(id)
		card.icon.texture = Art.icon(id)
		card.title.text = SLOT_NAMES[slot] + ("   ·   已精通" if mastery else "")
		card.item.text = EBItemCatalog.get_item(id).get("name_zh", "未装备")
		card.button.accessibility_name = card.title.text + " " + card.item.text
		card.button.set_pressed_no_signal(slot == active)
		card.bar.anchor_right = 1.0 if mastery else clampf(float(_prog.item_xp.get(id, 0)) / _prog.required_mastery_xp(id), 0.0, 1.0)
		card.bar.color = GOLD if mastery else Readout.ICE

func _add_item_row(list: GearList, id: String, store: bool) -> void:
	var item := EBItemCatalog.get_item(id)
	var button := _btn("", Vector2(0, 100), INK, true)
	button.accessibility_name = item.name_zh
	button.pressed.connect(_select_item.bind(id, store))
	list.column.add_child(button)
	var row := _button_content(button)
	row.add_child(Art.thumbnail(id, 82))
	var info := _column(row, 1, 4)
	info.mouse_filter = MOUSE_FILTER_IGNORE
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := _row(info, 6)
	title.mouse_filter = MOUSE_FILTER_IGNORE
	var label := _label(item.name_zh, 24)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_child(label)
	if item.element != EBTypes.Element.NONE:
		title.add_child(Glyph.new(Glyph.Kind.ELEMENT, item.element, 26))
	for el in item.resistances:
		title.add_child(Glyph.new(Glyph.Kind.ELEMENT, el, 26))
	for spell in item.spells:
		title.add_child(Glyph.new(Glyph.Kind.RUNE, spell.id, 26))
	for key in item.bonuses:
		var mark := Glyph.new(Glyph.Kind.BONUS, key, 26)
		mark.accessibility_name = Readout.BONUS_NAMES[key]
		title.add_child(mark)
	var detail := _label(Readout.summary(item), 20, MUTED)
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(detail)
	var badge := _label("", 21)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(badge)
	list.buttons[id] = button
	list.badges[id] = badge

func _update_badge(badge: Label, id: String, equipped: bool, store: bool) -> void:
	var color := MUTED
	if _prog.owned_items.has(id):
		badge.text = "已装备" if equipped else ("已拥有" if store else "")
		color = GOLD if equipped else GAIN
		if _prog.is_mastered(id):
			badge.text += ("\n" if not badge.text.is_empty() else "") + "已精通"
		elif not store:
			var percent := floori(100.0 * int(_prog.item_xp.get(id, 0)) / _prog.required_mastery_xp(id))
			badge.text += ("\n" if equipped else "") + "精通 %d%%" % percent
	elif not _prog.is_item_purchasable(id):
		badge.text = "临时装备" if equipped else "未解锁"
	else:
		var cost := int(EBItemCatalog.get_item(id).cost)
		badge.text = "%d G" % cost
		color = GOLD if _prog.gold >= cost else LOSS
	badge.add_theme_color_override("font_color", color)

func _select_item(id: String, store: bool, reveal := false) -> void:
	if store != (_active_tab == "store"):
		return
	_pending = ""
	if store:
		_store_lists[_store_slot_filter].select_item(id, reveal)
		_selected_store_id = id
	else:
		_owned_lists[_equip_slot_filter].select_item(id, reveal)
		_selected_owned_id = id
	_store_actions.visible = store and not id.is_empty()
	_owned_actions.visible = not store and not id.is_empty()
	_quote.visible = not id.is_empty()
	_update_preview()
	if id.is_empty():
		var slot := _store_slot_filter if store else _equip_slot_filter
		_readout.display(_prog, _prog.equipped[slot])
		return
	_readout.display(_prog, id)
	if store:
		_update_store_actions()
	else:
		_update_owned_actions()

func _show_mode(mode: String) -> void:
	_modes[_active_tab] = mode
	_pending = ""
	_update_preview()
	if _active_tab == "character" and not _selected_owned_id.is_empty():
		_update_owned_actions()

func _update_preview() -> void:
	var id := _selected_store_id if _active_tab == "store" else _selected_owned_id
	var item := EBItemCatalog.get_item(id)
	var mode: String = _modes[_active_tab]
	var ring := int(item.get("slot", -1)) == S.RING
	var wearing := _prog.equipped.values().has(id)
	if id.is_empty() or (mode == "try" and wearing and not ring):
		mode = "current"
	elif ring and mode == "try":
		mode = "item" # Rings affect spells, not the character mesh.
	for key in MODES:
		var b: Button = _mode_buttons[key]
		b.disabled = (id.is_empty() and key != "current") or ((ring or wearing) and key == "try")
		b.set_pressed_no_signal(key == mode)
	var hue := Color("#7097aa")
	if item.get("element", 0) != 0 and mode != "current":
		hue = hue.lerp(Glyph.COLORS[item.element], 0.55)
	(_stage.material as ShaderMaterial).set_shader_parameter("light_color", hue)
	_store_preview.visible = mode == "item"
	_char_preview.visible = mode != "item"
	if mode == "item":
		_store_preview.show_item(id)
		_stage_hint.text = "单品检视    ·    拖动旋转"
	else:
		var loadout := _prog.equipped.duplicate()
		if mode == "try":
			loadout[item.slot] = id
		_char_preview.refresh_loadout(loadout)
		_stage_hint.text = "试装预览    ·    拖动旋转" if loadout != _prog.equipped else "当前装备    ·    拖动旋转"
	_sync_preview_activity()

func _equip_state(button: Button, equipped: bool) -> void:
	button.disabled = equipped or _prog.is_negative_bloodline()
	button.text = "已装备" if equipped else ("负轮回锁定" if _prog.is_negative_bloodline() else "装备")

func _update_owned_actions() -> void:
	var id := _selected_owned_id
	var equipped := id == str(_prog.equipped.get(_equip_slot_filter, ""))
	_equip_state(_owned_equip, equipped)
	var mastered := _prog.is_mastered(id)
	var cost := _prog.instant_master_cost(id)
	var value := _prog.sell_value(id)
	_owned_master.text = "已精通" if mastered else "精通  %d G" % cost
	_owned_master.disabled = mastered or _prog.gold < cost
	_owned_sell.text = "出售  %d G" % value if value > 0 else "不可出售"
	_owned_sell.disabled = equipped or value <= 0
	_quote.add_theme_color_override("font_color", MUTED)
	if _pending == "sell:" + id:
		_owned_sell.text = "确认出售"
		_quote.text = "出售%s，收回 %d G？" % [EBItemCatalog.get_item(id).name_zh, value]
		_quote.add_theme_color_override("font_color", LOSS)
	elif _pending == "master:" + id:
		_owned_master.text = "确认精通"
		_quote.text = "花费 %d 金币精通？属性 +%d 点，升级另计" % [cost, EBProgression.POINTS_PER_MASTERY]
		_quote.add_theme_color_override("font_color", GOLD)
	elif mastered:
		_quote.text = "精通后售价翻倍" if value > 0 else "换用未精通的装备可继续获取经验"
	else:
		_quote.text = "还差 %d 经验精通   ·   属性 +%d 点" % [
			_prog.required_mastery_xp(id) - int(_prog.item_xp.get(id, 0)), EBProgression.POINTS_PER_MASTERY]

func _update_store_actions() -> void:
	var id := _selected_store_id
	var item := EBItemCatalog.get_item(id)
	var owned := _prog.owned_items.has(id)
	var equipped := id == str(_prog.equipped.get(_store_slot_filter, ""))
	_store_buy.visible = not owned
	_store_buy.disabled = owned or not _prog.is_item_purchasable(id) or _prog.gold < item.cost
	_quote.add_theme_color_override("font_color", GOLD)
	if owned:
		_equip_state(_store_equip, equipped)
		_quote.text = "已收入背包" if not equipped else "当前正在使用"
		return
	_store_equip.text = "负轮回禁止换装" if _prog.is_negative_bloodline() else "购买并装备"
	_store_equip.disabled = _store_buy.disabled or _prog.is_negative_bloodline() or equipped
	var state := "购买后剩余 %d G" % (_prog.gold - item.cost)
	if not _prog.is_item_purchasable(id):
		_quote.add_theme_color_override("font_color", MUTED)
		match str(item.unlock):
			"god_king": state = "击败不死之王解锁"
			"boss_drop": state = "首领掉落后解锁"
			"ng_plus": state = "进入 NG+ 解锁"
			"dark_neg10": state = "到达负轮回 -10 解锁"
			_: state = "暂未开放"
	elif _prog.gold < item.cost:
		_quote.add_theme_color_override("font_color", LOSS)
		state = "还差 %d G" % (item.cost - _prog.gold)
	_quote.text = "%d G    ·    %s" % [item.cost, state]

func _build_stats_page() -> void:
	_stats = StatAllocation.new()
	_other_page.add_child(_stats)
	_stats.allocation_requested.connect(stat_allocation_requested.emit)
	_stats.restat_requested.connect(restat_requested.emit)
	_stats.selection_pressed.connect(selection_pressed.emit)
	_stats.setup(self, _prog)

func _build_codex_page() -> void:
	_other_page.add_child(_label("装备收集  %d / %d     ·     精通  %d    ·    敌人资料（含尚未开放的遭遇）" % [
		_prog.owned_items.size(), EBItemCatalog.all_items().size(), _prog.mastered_items.size()], 25, GOLD))
	var list := TouchScroll.new()
	list.size_flags_vertical = SIZE_EXPAND_FILL
	_other_page.add_child(list)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	list.add_child(grid)
	var ids := EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids()
	for id in ids:
		var enemy := EBEnemyCatalog.build_enemy(id, _prog.bloodline, _prog.god_king_kills, _prog.level)
		var pane := PanelContainer.new()
		pane.size_flags_horizontal = SIZE_EXPAND_FILL
		pane.add_theme_stylebox_override("panel", _box(INK, Color("#876536") if enemy.is_boss else STEEL, 18))
		grid.add_child(pane)
		var resists: Array[String] = []
		for el in enemy.resistances:
			resists.append(EBTypes.element_name_zh(el))
		var text := "%s    Lv.%d     %s\n攻击属性   %s       抗性   %s" % [
			enemy.name_zh, enemy.level, enemy.name_en, EBTypes.element_name_zh(enemy.element),
			"无" if resists.is_empty() else "、".join(resists)]
		pane.add_child(_label(text, 23, GOLD if enemy.is_boss else Readout.TEXT))

func _build_options_page() -> void:
	_setting_buttons.clear()
	var toggles := _row(_other_page, 12)
	for key in ["muted", "invert_y", "large_dodge"]:
		var label: String = {"muted": "静音", "invert_y": "反转视角 Y 轴", "large_dodge": "加大闪避按钮"}[key]
		var button := _action(toggles, label + ("   开" if _settings[key] else "   关"), STEEL)
		button.pressed.connect(_set_option.bind(key, not _settings[key]))
		_setting_buttons[key] = button
	for key in ["music", "effects"]:
		var levels := _row(_other_page, 10)
		var label := _label("音乐音量" if key == "music" else "音效音量", 24, GOLD)
		label.custom_minimum_size.x = 200
		levels.add_child(label)
		for percent in [0, 25, 50, 75, 100]:
			var volume := _action(levels, "%d%%" % percent, INK, true)
			volume.set_pressed_no_signal(percent == _settings[key])
			volume.pressed.connect(_set_option.bind(key, percent))
	_other_page.add_child(_label("角色存档    ·    声音和操作偏好随角色保存", 23, MUTED))
	var slots := _row(_other_page, 12)
	var current := int(_settings.get("slot_idx", 0))
	for i in EBSaveManager.MAX_SLOTS:
		var button := _action(slots, "存档 %d" % (i + 1) + ("    当前" if i == current else ""), STEEL)
		button.disabled = i == current
		button.pressed.connect(save_slot_changed.emit.bind(i))
	var spacer := Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	_other_page.add_child(spacer)
	var first := _btn("再次点击确认重回第 1 轮回" if _pending == "restart" else "重回第 1 轮回   ·   保留等级、装备与金币", Vector2(0, 72), BRASS)
	first.pressed.connect(_confirm_profile.bind("restart"))
	_other_page.add_child(first)
	var reset_text := "再次点击确认清空存档 %d（不可撤销）" if _pending == "reset" else "重置角色   ·   清空存档 %d"
	var reset := _btn(reset_text % (current + 1), Vector2(0, 72), DANGER)
	reset.pressed.connect(_confirm_profile.bind("reset"))
	_other_page.add_child(reset)

func _confirm_profile(action: String) -> void:
	if _pending != action:
		_pending = action
		_rebuild_page()
		return
	_pending = ""
	match action:
		"restart": restart_bl1_requested.emit()
		"reset": reset_character_requested.emit()

func _set_option(key: String, value: Variant) -> void:
	_pending = ""
	_settings[key] = value
	setting_changed.emit(key, value)
	_rebuild_page()

func _column(parent: HBoxContainer, weight: float, separation: int) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = weight
	col.add_theme_constant_override("separation", separation)
	parent.add_child(col)
	return col

func _row(parent: Control, separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", separation)
	parent.add_child(row)
	return row

func _button_content(button: Button) -> HBoxContainer:
	var row := _row(button, 14)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -16
	return row

func _label(text: String, px: int, color := Readout.TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	return label

func _box(bg: Color, line: Color, pad: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = line
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(pad)
	return style

func _action(parent: HBoxContainer, text: String, bg: Color, selectable := false) -> Button:
	var button := _btn(text, Vector2(0, 64), bg, selectable)
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(button)
	return button

func _btn(text: String, minimum: Vector2, bg := STEEL, selectable := false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = minimum
	button.toggle_mode = selectable
	button.add_theme_font_size_override("font_size", 23)
	button.add_theme_color_override("font_color", Readout.TEXT)
	button.add_theme_color_override("font_pressed_color", GOLD if selectable else Color.WHITE)
	button.add_theme_color_override("font_hover_pressed_color", GOLD)
	button.add_theme_color_override("font_disabled_color", Color("#95a5b1"))
	button.add_theme_stylebox_override("normal", _box(bg, bg.lightened(0.08 if selectable else 0.23), 8))
	button.add_theme_stylebox_override("hover", _box(bg.lightened(0.08), Color("#ac9770"), 8))
	button.add_theme_stylebox_override("disabled", _box(Color("#15202a"), Color("#293744"), 8))
	var focus := _box(Color.TRANSPARENT, Readout.ICE, 0)
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	var active := _box(Color("#403220") if selectable else bg.darkened(0.20), Color("#c49855"), 8)
	if selectable:
		button.pressed.connect(selection_pressed.emit)
		if text.is_empty():
			active.border_width_left = 5
		else:
			active.border_width_bottom = 4
	button.add_theme_stylebox_override("pressed", active)
	button.add_theme_stylebox_override("hover_pressed", active)
	return button
