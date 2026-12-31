class_name EBArmoryMenu
extends Control

## Exploration armory. The controller owns progression and handles transactions.

signal closed
signal selection_pressed
signal equip_requested(item_id: String)
signal sell_requested(item_id: String)
signal buy_requested(item_id: String, auto_equip: bool)
signal master_now_requested(item_id: String)
signal use_potion_requested
signal stat_upgrade_requested(stat_key: String)
signal restat_requested
signal restart_bl1_requested
signal reset_character_requested
signal save_slot_changed(slot_idx: int)
signal setting_changed(key: String, value: Variant)

const Glyph := preload("res://src/ui/effect_glyph.gd")
const SLOT_NAMES := {
	EBTypes.EquipSlot.WEAPON: "武器",
	EBTypes.EquipSlot.SHIELD: "盾牌",
	EBTypes.EquipSlot.HELM: "头盔",
	EBTypes.EquipSlot.ARMOR: "盔甲",
	EBTypes.EquipSlot.RING: "戒指",
}
const GOLD := Color(1.0, 0.86, 0.45)
const MUTED := Color(0.75, 0.82, 0.92)
const GAIN := Color("#79e5a6")
const LOSS := Color("#ff9687")
const ACTION := Color(0.20, 0.44, 0.30)

# A list per visited slot retains its exact scroll position across tabs and
# transactions. Selecting an item only updates its details and row highlight.
class GearList:
	extends ScrollContainer

	var column := VBoxContainer.new()
	var buttons: Dictionary[String, Button] = {}
	var badges: Dictionary[String, Label] = {}
	var selected_id := ""
	var equipped_id := ""

	func _init() -> void:
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		follow_focus = true
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 8)
		add_child(column)

	func select_item(item_id: String, reveal: bool) -> void:
		if buttons.has(selected_id):
			buttons[selected_id].set_pressed_no_signal(false)
		selected_id = item_id
		if not buttons.has(item_id):
			return
		buttons[item_id].set_pressed_no_signal(true)
		if reveal:
			# Newly populated rows have no positions until the next layout pass.
			await get_tree().process_frame
			if is_visible_in_tree() and selected_id == item_id and buttons.has(item_id):
				ensure_control_visible(buttons[item_id])

var _prog: EBProgression = null
var _active_tab: String = "character" # character | stats | store | codex | options
var _equip_slot_filter: int = EBTypes.EquipSlot.WEAPON
var _store_slot_filter: int = EBTypes.EquipSlot.WEAPON
var _selected_owned_id: String = ""
var _selected_store_id: String = ""
var _confirm_reset_armed: bool = false
var _confirm_bl1_armed: bool = false

var _frame: PanelContainer
var _hdr_info: Label
var _tab_btns: Dictionary[String, Button] = {}
var _page_host: Control

# The 3D pages are built on first use and never detached from the menu.
var _character_page: HBoxContainer
var _char_preview: EBCharacterPreview3D
var _previewed_loadout: Dictionary = {}
var _character_stats: Label
var _potion_btn: Button
var _slot_cards: Dictionary = {}
var _owned_pane: VBoxContainer
var _owned_title: Label
var _owned_lists: Dictionary[int, GearList] = {}
var _owned_details: RichTextLabel
var _owned_equip: Button
var _owned_master: Button
var _owned_sell: Button

var _store_page: VBoxContainer
var _store_body: HBoxContainer
var _store_tabs: Dictionary[int, Button] = {}
var _store_lists: Dictionary[int, GearList] = {}
var _store_preview: EBItemPreview3D
var _previewed_item_id := ""
var _store_details: RichTextLabel
var _store_buy: Button
var _store_equip: Button

var _settings: Dictionary = {
	"muted": false,
	"invert_y": false,
	"large_dodge": false,
	"slot_idx": 0,
}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_shell()
	resized.connect(_fit_frame)
	visibility_changed.connect(_sync_preview_activity)
	_fit_frame()

func _fit_frame() -> void:
	# Godot already scales the 1920 x 1080 canvas. Fit only smaller logical views.
	var fit := minf(1.0, minf(size.x / 1500.0, size.y / 840.0))
	if fit <= 0.0:
		return
	var inset := Vector2(36, 24)
	_frame.position = inset * fit
	_frame.size = size / fit - inset * 2.0
	_frame.scale = Vector2.ONE * fit

func _sync_preview_activity() -> void:
	# Our visibility notification runs before the descendants' cached state updates.
	var showing := is_visible_in_tree()
	for page in [_character_page, _store_page]:
		if page != null:
			page.process_mode = Node.PROCESS_MODE_INHERIT if showing and page.visible else Node.PROCESS_MODE_DISABLED

func _build_shell() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.04, 0.07, 0.96)
	add_child(bg)

	_frame = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.11, 0.98)
	sb.border_color = Color(0.76, 0.62, 0.34, 0.94)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(20)
	_frame.add_theme_stylebox_override("panel", sb)
	add_child(_frame)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 12)
	_frame.add_child(root_vb)

	# Top Bar: 5 Tabs + Status + Close
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root_vb.add_child(top)

	for tdef in [
		["character", "角色装备"],
		["stats", "属性加点"],
		["store", "铁匠铺"],
		["codex", "图鉴"],
		["options", "设置与存档"],
	]:
		var key: String = tdef[0]
		var b := _btn(tdef[1], Vector2(140, 62), Color(0.18, 0.22, 0.30), true)
		b.pressed.connect(func():
			_active_tab = key
			_cancel_confirmation()
			_rebuild_page()
		)
		_tab_btns[key] = b
		top.add_child(b)

	_hdr_info = _label("", 22, GOLD)
	_hdr_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hdr_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_hdr_info)

	var b_close := _btn("返回城堡", Vector2(136, 62), Color(0.46, 0.16, 0.18))
	# The controller validates actions while this menu is still active and
	# closes it on success, including the two confirmation actions below.
	b_close.pressed.connect(closed.emit)
	top.add_child(b_close)

	# Divider line
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 2)
	sep.color = Color(0.76, 0.62, 0.34, 0.45)
	root_vb.add_child(sep)

	# Page host container
	_page_host = Control.new()
	_page_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.add_child(_page_host)

func open_menu(prog: EBProgression, settings: Dictionary, start_tab: String = "character") -> void:
	_set_profile(prog, settings)
	_active_tab = start_tab if _tab_btns.has(start_tab) else "character"
	visible = true
	_rebuild_page()

func refresh(prog: EBProgression, settings: Dictionary = {}) -> void:
	_set_profile(prog, _settings if settings.is_empty() else settings)
	if visible:
		_rebuild_page()

func _set_profile(prog: EBProgression, settings: Dictionary) -> void:
	_cancel_confirmation()
	if _prog != prog or _settings.get("slot_idx", 0) != settings.get("slot_idx", 0):
		_equip_slot_filter = EBTypes.EquipSlot.WEAPON
		_store_slot_filter = EBTypes.EquipSlot.WEAPON
		_selected_owned_id = ""
		_selected_store_id = ""
		for lists in [_owned_lists, _store_lists]:
			for list in lists.values():
				list.hide()
				list.queue_free()
			lists.clear()
	_prog = prog
	_settings = settings.duplicate()

func _cancel_confirmation() -> void:
	_confirm_reset_armed = false
	_confirm_bl1_armed = false

func _update_header() -> void:
	var bl_str := "负轮回 %d" % _prog.bloodline if _prog.bloodline < 0 else ("NG+%d · 轮回 %d" % [_prog.ng_plus_level, _prog.bloodline] if _prog.ng_plus_level > 0 else "第 %d 轮回" % _prog.bloodline)
	_hdr_info.text = "Lv.%d  ·  %s  ·  %d G" % [_prog.level, bl_str, _prog.gold]
	for key in _tab_btns:
		_tab_btns[key].set_pressed_no_signal(key == _active_tab)

func _rebuild_page() -> void:
	if _prog == null:
		return
	_update_header()
	for page in _page_host.get_children():
		if page == _character_page:
			page.visible = _active_tab == "character"
		elif page == _store_page:
			page.visible = _active_tab == "store"
		else:
			page.hide()
			page.queue_free()
	match _active_tab:
		"character":
			if _character_page == null:
				_build_character_page()
			_refresh_character()
		"store":
			if _store_page == null:
				_build_store_page()
			_refresh_items(true)
		"stats": _build_stats_page()
		"codex": _build_codex_page()
		"options": _build_options_page()
	_sync_preview_activity()

# Character and equipment
func _build_character_page() -> void:
	_character_page = HBoxContainer.new()
	_character_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_character_page.add_theme_constant_override("separation", 16)
	_page_host.add_child(_character_page)

	# 36% of the usable width leaves ~640 px for the knight at 1920 x 1080.
	var left := _column(_character_page, 36)
	var drag_hint := _label("拖动旋转角色", 21, MUTED)
	drag_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(drag_hint)

	_char_preview = EBCharacterPreview3D.new()
	_char_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_char_preview)
	var stat_box := _card_panel(Color(0.10, 0.12, 0.17, 0.95), Color(0.45, 0.50, 0.62))
	left.add_child(stat_box)
	_character_stats = _label("", 22)
	_character_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stat_box.add_child(_character_stats)
	_potion_btn = _btn("", Vector2(0, 62), Color(0.55, 0.16, 0.22))
	_potion_btn.pressed.connect(func(): use_potion_requested.emit())
	left.add_child(_potion_btn)

	var middle := _column(_character_page, 25)
	middle.add_child(_label("当前装备", 24, GOLD))
	for slot in SLOT_NAMES:
		_build_slot_card(middle, slot)

	_owned_pane = _column(_character_page, 39)
	_owned_title = _label("", 24, Color(0.75, 0.90, 1.0))
	_owned_pane.add_child(_owned_title)
	var actions := _build_comparison(_owned_pane, false)
	_owned_equip = _action_button(actions, ACTION)
	_owned_equip.pressed.connect(func(): equip_requested.emit(_selected_owned_id))
	_owned_master = _action_button(actions, Color(0.48, 0.36, 0.14))
	_owned_master.pressed.connect(func(): master_now_requested.emit(_selected_owned_id))
	_owned_sell = _action_button(actions, Color(0.48, 0.20, 0.18))
	_owned_sell.pressed.connect(func(): sell_requested.emit(_selected_owned_id))

func _build_slot_card(parent: VBoxContainer, slot: int) -> void:
	# The whole card selects a slot. Gold is spent only from the detail panel.
	var button := _btn("", Vector2(0, 108), Color(0.12, 0.15, 0.22), true)
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.pressed.connect(_select_slot.bind(slot, false))
	parent.add_child(button)
	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 3)
	_fill_button(button, content)
	var title := _label("", 23, GOLD)
	var stats := _label("", 20)
	var mastery := _label("", 19, MUTED)
	content.add_child(title)
	content.add_child(stats)
	content.add_child(mastery)
	var track := ColorRect.new()
	track.custom_minimum_size.y = 7
	track.color = Color(0.05, 0.06, 0.09)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(track)
	var bar := ColorRect.new()
	bar.anchor_bottom = 1.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(bar)
	_slot_cards[slot] = {"button": button, "title": title, "stats": stats, "mastery": mastery, "bar": bar}

func _refresh_character() -> void:
	if _previewed_loadout != _prog.equipped:
		_char_preview.refresh_loadout(_prog.equipped)
		_previewed_loadout = _prog.equipped.duplicate()
	var eff := _prog.get_effective_stats()
	var element := EBTypes.element_name_zh(int(eff["element"]))
	if int(eff["element_power"]) > 0:
		element += " +%d" % int(eff["element_power"])
	_character_stats.text = "生命 %d / %d    攻击 %d\n盾防 %d    魔法 %d    %s" % [
		_prog.current_hp, int(eff["max_hp"]), int(eff["attack"]), int(eff["shield"]), int(eff["magic"]), element
	]
	_potion_btn.text = "使用生命药水 · 剩余 %d 瓶" % _prog.potions
	_potion_btn.disabled = _prog.potions <= 0 or _prog.current_hp >= int(eff["max_hp"])
	for slot in SLOT_NAMES:
		var card: Dictionary = _slot_cards[slot]
		var item_id := str(_prog.equipped.get(slot, ""))
		var item := EBItemCatalog.get_item(item_id)
		card.title.text = "%s    %s" % [SLOT_NAMES[slot], item.get("name_zh", "未装备")]
		card.button.accessibility_name = card.title.text
		card.stats.text = _stat_summary(item)
		card.mastery.text = _mastery_text(item_id) if not item.is_empty() else ""
		var mastered := _prog.is_mastered(item_id)
		var fraction := float(_prog.item_xp.get(item_id, 0)) / maxi(1, _prog.required_mastery_xp(item_id))
		card.bar.anchor_right = 1.0 if mastered else clampf(fraction, 0.0, 1.0)
		card.bar.color = GOLD if mastered else Color(0.32, 0.78, 1.0)
	_refresh_items(false)

func _update_owned_actions() -> void:
	var item_id := _selected_owned_id
	var empty := item_id.is_empty()
	_owned_details.text = "背包中暂无%s" % SLOT_NAMES[_equip_slot_filter] if empty else _format_compare_bbcode(item_id)
	for button in [_owned_equip, _owned_master, _owned_sell]:
		button.visible = not empty
		if empty:
			button.disabled = true
	if empty:
		return
	var equipped := item_id == str(_prog.equipped.get(_equip_slot_filter, ""))
	_set_equip_action(_owned_equip, equipped)
	var mastered := _prog.is_mastered(item_id)
	var cost := _prog.instant_master_cost(item_id)
	_owned_master.text = "已精通" if mastered else "精通 %d G" % cost
	_owned_master.disabled = mastered or _prog.gold < cost
	var value := _prog.sell_value(item_id)
	_owned_sell.text = "出售 %d G" % value if value > 0 else "不可出售"
	_owned_sell.disabled = equipped or value <= 0

# Character stats
func _build_stats_page() -> void:
	var eff := _prog.get_effective_stats()
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 16)
	_page_host.add_child(vb)

	var top_card := _card_panel(Color(0.10, 0.12, 0.18, 0.96), Color(0.84, 0.68, 0.36))
	vb.add_child(top_card)
	var tl := Label.new()
	tl.add_theme_font_size_override("font_size", 22)
	tl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.48))
	tl.text = "等级 %d    ·    经验 %d / %d    ·    可用属性点 %d    ·    击败不死之王 %d 次" % [
		_prog.level, _prog.char_xp, _prog.xp_for_next_level(), _prog.skill_points, _prog.god_king_kills
	]
	top_card.add_child(tl)

	var rows := [
		["health", "体力", _prog.stat_health, "每点增加 %d 生命上限，当前上限 %d" % [EBProgression.HP_PER_HEALTH_STAT, int(eff["max_hp"])]],
		["attack", "攻击", _prog.stat_attack, "每点增加 1 攻击，当前攻击 %d" % int(eff["attack"])],
		["shield", "盾防", _prog.stat_shield, "每点增加 1 盾防，当前盾防 %d" % int(eff["shield"])],
		["magic", "魔法", _prog.stat_magic, "提升法术伤害和充能速度，当前魔法 %d" % int(eff["magic"])],
	]
	for r in rows:
		var card := _card_panel(Color(0.09, 0.11, 0.16, 0.95), Color(0.32, 0.38, 0.48))
		vb.add_child(card)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 16)
		card.add_child(hb)
		var l := Label.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("font_size", 22)
		l.text = "%s  %d 点\n%s" % [String(r[1]), int(r[2]), String(r[3])]
		hb.add_child(l)
		var b := _btn("+1 属性点", Vector2(160, 62), Color(0.22, 0.48, 0.28))
		b.disabled = _prog.skill_points <= 0
		var sk: String = String(r[0])
		b.pressed.connect(func(): stat_upgrade_requested.emit(sk))
		hb.add_child(b)

	var restat_cost := _prog.restat_cost()
	var br := _btn("重新分配属性点 · %d G" % restat_cost, Vector2(0, 62), Color(0.46, 0.26, 0.16))
	br.disabled = _prog.gold < restat_cost
	br.pressed.connect(func(): restat_requested.emit())
	vb.add_child(br)

# Store
func _build_store_page() -> void:
	_store_page = VBoxContainer.new()
	_store_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_store_page.add_theme_constant_override("separation", 12)
	_page_host.add_child(_store_page)
	var slot_bar := HBoxContainer.new()
	slot_bar.add_theme_constant_override("separation", 10)
	_store_page.add_child(slot_bar)
	for slot in SLOT_NAMES:
		var button := _btn(SLOT_NAMES[slot], Vector2(0, 60), Color(0.16, 0.20, 0.28), true)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select_slot.bind(slot, true))
		slot_bar.add_child(button)
		_store_tabs[slot] = button

	_store_body = HBoxContainer.new()
	_store_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_store_body.add_theme_constant_override("separation", 16)
	_store_page.add_child(_store_body)
	var left := _column(_store_body, 46)
	_store_preview = EBItemPreview3D.new()
	_store_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_store_preview)
	var actions := _build_comparison(left, true)
	_store_buy = _action_button(actions, Color(0.32, 0.38, 0.52))
	_store_buy.text = "仅购买"
	_store_buy.pressed.connect(func(): buy_requested.emit(_selected_store_id, false))
	_store_equip = _action_button(actions, ACTION)
	_store_equip.pressed.connect(func():
		if _prog.owned_items.has(_selected_store_id):
			equip_requested.emit(_selected_store_id)
		else:
			buy_requested.emit(_selected_store_id, true)
	)

func _update_store_actions() -> void:
	var item_id := _selected_store_id
	var owned := _prog.owned_items.has(item_id)
	_store_buy.visible = not owned and not item_id.is_empty()
	_store_equip.visible = not item_id.is_empty()
	_store_preview.visible = not item_id.is_empty()
	if item_id.is_empty():
		_store_buy.disabled = true
		_store_equip.disabled = true
		_store_details.text = "暂无商品"
		return
	if _previewed_item_id != item_id:
		_store_preview.show_item(item_id)
		_previewed_item_id = item_id
	_store_details.text = _format_compare_bbcode(item_id, true)
	var equipped := str(_prog.equipped.get(_store_slot_filter, "")) == item_id
	if owned:
		_store_buy.disabled = true
		_set_equip_action(_store_equip, equipped)
		return
	var cost := int(EBItemCatalog.get_item(item_id)["cost"])
	_store_buy.disabled = not _prog.is_item_purchasable(item_id) or _prog.gold < cost
	_store_equip.text = "负轮回禁止换装" if _prog.is_negative_bloodline() else "购买并装备"
	_store_equip.disabled = _store_buy.disabled or _prog.is_negative_bloodline() or equipped

func _set_equip_action(button: Button, equipped: bool) -> void:
	button.disabled = equipped or _prog.is_negative_bloodline()
	button.text = "已装备" if equipped else ("负轮回锁定" if _prog.is_negative_bloodline() else "装备")

# Shared item browsing
func _select_slot(slot: int, store: bool) -> void:
	if store:
		_store_slot_filter = slot
		_selected_store_id = ""
	else:
		_equip_slot_filter = slot
		_selected_owned_id = ""
	_refresh_items(store)

func _refresh_items(store: bool) -> void:
	var slot := _store_slot_filter if store else _equip_slot_filter
	var lists: Dictionary = _store_lists if store else _owned_lists
	if not lists.has(slot):
		var new_list := GearList.new()
		if store:
			new_list.size_flags_stretch_ratio = 54
			_store_body.add_child(new_list)
		else:
			_owned_pane.add_child(new_list)
		lists[slot] = new_list
	for key in SLOT_NAMES:
		var button: Button = _store_tabs[key] if store else _slot_cards[key].button
		button.set_pressed_no_signal(key == slot)
		if lists.has(key):
			lists[key].visible = key == slot

	var list: GearList = lists[slot]
	var equipped_id := str(_prog.equipped.get(slot, ""))
	var ids: Array[String] = []
	var preferred := ""
	if store:
		# Cost order makes the first unlocked, unowned entry the next purchase.
		for item in EBItemCatalog.items_by_slot(slot):
			var item_id := str(item["id"])
			ids.append(item_id)
			if preferred.is_empty() and not _prog.owned_items.has(item_id) and _prog.is_item_purchasable(item_id):
				preferred = item_id
	else:
		for item_id in _prog.owned_items:
			if int(EBItemCatalog.get_item(item_id).get("slot", -1)) == slot:
				ids.append(item_id)
		_owned_title.text = "背包 · %s  (%d)" % [SLOT_NAMES[slot], ids.size()]

	var selected := _selected_store_id if store else _selected_owned_id
	if not ids.has(selected):
		selected = list.selected_id
	if not store and list.equipped_id != equipped_id and not list.equipped_id.is_empty():
		selected = equipped_id
	if not ids.has(selected):
		selected = preferred if not preferred.is_empty() else equipped_id
	if not ids.has(selected):
		selected = ids[0] if not ids.is_empty() else ""
	list.equipped_id = equipped_id
	for old_id in list.buttons.keys():
		if not ids.has(old_id):
			list.buttons[old_id].hide()
			list.buttons[old_id].queue_free()
			list.buttons.erase(old_id)
			list.badges.erase(old_id)
	for item_id in ids:
		if not list.buttons.has(item_id):
			_add_item_row(list, item_id, store)
		_update_badge(list.badges[item_id], item_id, item_id == equipped_id)
	_select_item(selected, store, selected != list.selected_id)

func _add_item_row(list: GearList, item_id: String, store: bool) -> void:
	var item := EBItemCatalog.get_item(item_id)
	var button := _btn("", Vector2(0, 76), Color(0.14, 0.17, 0.24), true)
	button.accessibility_name = str(item["name_zh"])
	button.pressed.connect(_select_item.bind(item_id, store))
	list.column.add_child(button)
	var row := HBoxContainer.new()
	_fill_button(button, row)
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 1)
	var title := HBoxContainer.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_constant_override("separation", 8)
	title.add_child(_label(str(item["name_zh"]), 23))
	if item.element != EBTypes.Element.NONE:
		title.add_child(Glyph.new(Glyph.Kind.ELEMENT, item.element))
	for el in item.resistances:
		title.add_child(Glyph.new(Glyph.Kind.ELEMENT, el))
	for spell in item.spells:
		title.add_child(Glyph.new(Glyph.Kind.RUNE, spell.id))
	for bonus in item.bonuses:
		var icon := Glyph.new(Glyph.Kind.BONUS, bonus)
		icon.accessibility_name = _bonus_name(bonus)
		title.add_child(icon)
	info.add_child(title)
	info.add_child(_label(_stat_summary(item), 20, MUTED))
	row.add_child(info)
	var badge := _label("", 21)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(badge)
	list.buttons[item_id] = button
	list.badges[item_id] = badge

func _update_badge(badge: Label, item_id: String, equipped: bool) -> void:
	var color := MUTED
	if _prog.owned_items.has(item_id):
		badge.text = "已装备" if equipped else "已拥有"
		color = GOLD if equipped else GAIN
		if _prog.is_mastered(item_id):
			badge.text += " · 已精通"
	else:
		var cost := int(EBItemCatalog.get_item(item_id)["cost"])
		if not _prog.is_item_purchasable(item_id):
			badge.text = "未解锁"
		elif _prog.gold < cost:
			badge.text = "金币不足 · %d G" % cost
			color = LOSS
		else:
			badge.text = "可购买 · %d G" % cost
			color = GOLD
		if equipped:
			badge.text = "临时装备\n" + badge.text
	badge.add_theme_color_override("font_color", color)

func _select_item(item_id: String, store: bool, reveal: bool = false) -> void:
	if store:
		_store_lists[_store_slot_filter].select_item(item_id, reveal)
		_selected_store_id = item_id
		_update_store_actions()
	else:
		_owned_lists[_equip_slot_filter].select_item(item_id, reveal)
		_selected_owned_id = item_id
		_update_owned_actions()

func _build_comparison(parent: VBoxContainer, store: bool) -> HBoxContainer:
	var border := Color(0.76, 0.62, 0.34) if store else Color(0.45, 0.78, 1.0)
	var card := _card_panel(Color(0.09, 0.12, 0.18, 0.96), border)
	parent.add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	card.add_child(content)
	var details := RichTextLabel.new()
	details.bbcode_enabled = true
	# Reserve six lines so longer comparisons don't resize the viewport or list.
	details.custom_minimum_size.y = 212
	details.add_theme_font_size_override("normal_font_size", 21)
	details.add_theme_font_size_override("bold_font_size", 23)
	details.add_theme_constant_override("line_separation", 3)
	content.add_child(details)
	if store:
		_store_details = details
	else:
		_owned_details = details
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	content.add_child(actions)
	return actions

# Codex
func _build_codex_page() -> void:
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 12)
	_page_host.add_child(vb)

	var mast_total := _prog.mastered_items.size()
	var owned_total := _prog.owned_items.size()
	var hdr := Label.new()
	hdr.add_theme_font_size_override("font_size", 21)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
	hdr.text = "装备收集 %d / %d    ·    已精通 %d 件" % [owned_total, EBItemCatalog.all_items().size(), mast_total]
	vb.add_child(hdr)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	sc.add_child(grid)

	var all_e: Array[String] = []
	all_e.append_array(EBEnemyCatalog.all_boss_ids())
	all_e.append_array(EBEnemyCatalog.all_standard_enemy_ids())
	for eid in all_e:
		var def := EBEnemyCatalog.build_enemy(eid, _prog.bloodline, _prog.god_king_kills, _prog.level)
		var card := _card_panel(Color(0.14, 0.10, 0.12, 0.94) if bool(def["is_boss"]) else Color(0.09, 0.11, 0.16, 0.92),
			Color(0.95, 0.72, 0.30) if bool(def["is_boss"]) else Color(0.32, 0.38, 0.48))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 20)
		var res_names: Array[String] = []
		for r in def.get("resistances", []): res_names.append(EBTypes.element_name_zh(int(r)))
		l.text = "%s%s (%s)  ·  Lv.%d\n攻击属性：%s  |  抗性：%s" % [
			"首领 · " if bool(def["is_boss"]) else "",
			str(def["name_zh"]), str(def["name_en"]), int(def["level"]),
			EBTypes.element_name_zh(int(def["element"])),
			"无" if res_names.is_empty() else "、".join(res_names)
		]
		card.add_child(l)
		grid.add_child(card)

# Options and save slots
func _build_options_page() -> void:
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 14)
	_page_host.add_child(vb)

	var mute_btn := _btn("声音：%s" % ("关闭" if bool(_settings.get("muted", false)) else "开启"), Vector2(0, 62), Color(0.22, 0.28, 0.38))
	mute_btn.pressed.connect(func():
		_cancel_confirmation()
		_settings["muted"] = not bool(_settings.get("muted", false))
		setting_changed.emit("muted", _settings["muted"])
		_rebuild_page()
	)
	vb.add_child(mute_btn)

	var inv_btn := _btn("探索视角 Y 轴反转：%s" % ("开启" if bool(_settings.get("invert_y", false)) else "关闭"), Vector2(0, 62), Color(0.22, 0.28, 0.38))
	inv_btn.pressed.connect(func():
		_cancel_confirmation()
		_settings["invert_y"] = not bool(_settings.get("invert_y", false))
		setting_changed.emit("invert_y", _settings["invert_y"])
		_rebuild_page()
	)
	vb.add_child(inv_btn)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 12)
	vb.add_child(slot_row)
	slot_row.add_child(_label("切换存档", 22))
	var cur_s := int(_settings.get("slot_idx", 0))
	for si in range(3):
		var sb := _btn("存档 %d%s" % [si + 1, "（当前）" if si == cur_s else ""], Vector2(200, 62), Color(0.46, 0.34, 0.16) if si == cur_s else Color(0.18, 0.22, 0.30))
		sb.disabled = si == cur_s
		var cap_si := si
		sb.pressed.connect(func():
			_cancel_confirmation()
			save_slot_changed.emit(cap_si)
		)
		slot_row.add_child(sb)

	var bl1 := _btn(
		"再次点击确认重回第 1 轮回" if _confirm_bl1_armed else "重回第 1 轮回（保留等级、已拥有装备和金币）",
		Vector2(0, 62), Color(0.56, 0.34, 0.14) if _confirm_bl1_armed else Color(0.36, 0.26, 0.16)
	)
	bl1.pressed.connect(func():
		if not _confirm_bl1_armed:
			_cancel_confirmation()
			_confirm_bl1_armed = true
			_rebuild_page()
		else:
			_confirm_bl1_armed = false
			restart_bl1_requested.emit()
	)
	vb.add_child(bl1)

	var rst := _btn(
		"再次点击确认清空存档 %d（不可撤销）" % (cur_s + 1) if _confirm_reset_armed else "重置角色 · 清空存档 %d" % (cur_s + 1),
		Vector2(0, 62), Color(0.72, 0.14, 0.16) if _confirm_reset_armed else Color(0.42, 0.16, 0.18)
	)
	rst.pressed.connect(func():
		if not _confirm_reset_armed:
			_cancel_confirmation()
			_confirm_reset_armed = true
			_rebuild_page()
		else:
			_confirm_reset_armed = false
			reset_character_requested.emit()
	)
	vb.add_child(rst)

# Compare against what is actually equipped, not the last row inspected.
func _format_compare_bbcode(item_id: String, show_price: bool = false) -> String:
	var it := EBItemCatalog.get_item(item_id)
	if it.is_empty():
		return ""
	var current_id := str(_prog.equipped.get(int(it["slot"]), ""))
	var current := EBItemCatalog.get_item(current_id)
	var owned := _prog.owned_items.has(item_id)
	var baseline := "对比 %s" % current.get("name_zh", "空槽位")
	if item_id == current_id:
		baseline = "已装备" if owned else "临时装备"
	elif show_price and owned:
		baseline = "已拥有 · " + baseline
	var lines: Array[String] = []
	lines.append("[b][color=#ffe088]%s[/color][/b]    [color=#c0cfe9]%s[/color]" % [it["name_zh"], baseline])
	if show_price and not owned:
		var cost := int(it["cost"])
		var state := "[color=#79e5a6]可购买[/color]"
		if not _prog.is_item_purchasable(item_id):
			state = "未解锁 · " + _unlock_reason(it)
		elif _prog.gold < cost:
			state = "[color=#ff9687]还差 %d G[/color]" % (cost - _prog.gold)
		lines.append("价格 [color=#ffd966]%d G[/color]    %s" % [cost, state])

	var cmp := _prog.compare_item(item_id)
	var diffs: Array[String] = []
	for pair in [["attack", "攻击"], ["shield", "盾防"], ["health", "生命上限"], ["magic", "魔法"]]:
		var k: String = pair[0]
		var unit := EBProgression.HP_PER_HEALTH_STAT if k == "health" else 1
		var value := int(it.get(k, 0)) * unit
		var delta := int(cmp.get(k + "_delta", 0)) * unit
		if value == 0 and delta == 0:
			continue
		var text := "%s %d" % [pair[1], value]
		if delta != 0:
			text += " " + _change("(%+d)" % delta, delta)
		diffs.append(text)
	if not diffs.is_empty():
		lines.append("    ".join(diffs))

	var before := _item_effects(current)
	var after := _item_effects(it)
	for group in after:
		var effects: Dictionary = after[group].duplicate()
		effects.merge(before[group])
		var parts: Array[String] = []
		for key in effects:
			var old := int(before[group].get(key, 0))
			var next := int(after[group].get(key, 0))
			var text := str(key)
			if group != "抗性":
				text += " %d→%d" % [old, next] if old > 0 and next > 0 and old != next else " %d" % maxi(old, next)
				if group != "元素伤害":
					text += "级"
			if old == 0:
				text = "+" + text
			elif next == 0:
				text = "-" + text
			parts.append(_change(text, next - old))
		if not parts.is_empty():
			lines.append("%s    %s" % [group, "   ".join(parts)])
	lines.append("[color=#c0cfe9]%s[/color]" % _mastery_text(item_id))
	return "\n".join(lines)

func _change(text: String, delta: int) -> String:
	if delta == 0:
		return text
	var color := GAIN if delta > 0 else LOSS
	return "[color=#%s]%s[/color]" % [color.to_html(false), text]

func _item_effects(item: Dictionary) -> Dictionary:
	var groups := {"元素伤害": {}, "抗性": {}, "法术": {}, "加成": {}}
	var element := int(item.get("element", EBTypes.Element.NONE))
	if element != EBTypes.Element.NONE:
		groups["元素伤害"][EBTypes.element_name_zh(element)] = int(item["element_power"])
	# Spectrum covers the six normal elements but does not cover drain.
	for el in range(EBTypes.Element.FIRE, EBTypes.Element.DRAIN + 1):
		if EBTypes.element_is_resisted(el, item.get("resistances", [])):
			groups["抗性"][EBTypes.element_name_zh(el)] = 1
	for spell in item.get("spells", []):
		groups["法术"][EBTypes.spell_name_zh(int(spell["id"]))] = int(spell["level"])
	for key in item.get("bonuses", {}):
		groups["加成"][_bonus_name(int(key))] = int(item["bonuses"][key])
	return groups

func _mastery_text(item_id: String) -> String:
	if _prog.is_mastered(item_id):
		return "已精通 · 售价翻倍" if _prog.owned_items.has(item_id) and _prog.sell_value(item_id) > 0 else "已精通"
	var need := _prog.required_mastery_xp(item_id)
	return "精通 %d / %d" % [mini(need, int(_prog.item_xp.get(item_id, 0))), need]

func _bonus_name(bt: int) -> String:
	match bt:
		EBTypes.BonusType.GOLD: return "金币"
		EBTypes.BonusType.GOLD_DROP: return "掉金"
		EBTypes.BonusType.XP: return "经验"
		EBTypes.BonusType.XP_GAIN: return "战绩经验"
		EBTypes.BonusType.ITEM_DROP: return "掉宝"
		EBTypes.BonusType.LIFE_DROP: return "生命球"
	return "词条"

func _unlock_reason(it: Dictionary) -> String:
	match str(it.get("unlock", "store")):
		"god_king": return "击败不死之王"
		"boss_drop": return "获得首领掉落"
		"ng_plus": return "进入 NG+"
		"dark_neg10": return "到达负轮回 -10"
	return "暂不可购买"

func _stat_summary(item: Dictionary) -> String:
	var parts: Array[String] = []
	if int(item.get("attack", 0)) > 0: parts.append("攻击 +%d" % int(item["attack"]))
	if int(item.get("shield", 0)) > 0: parts.append("盾防 +%d" % int(item["shield"]))
	if int(item.get("health", 0)) > 0: parts.append("生命上限 +%d" % (int(item["health"]) * EBProgression.HP_PER_HEALTH_STAT))
	if int(item.get("magic", 0)) > 0: parts.append("魔法 +%d" % int(item["magic"]))
	if int(item.get("element", 0)) > 0: parts.append("%s +%d" % [EBTypes.element_name_zh(int(item["element"])), int(item["element_power"])])
	return "   ".join(parts)

func _column(parent: HBoxContainer, ratio: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = ratio
	column.add_theme_constant_override("separation", 10)
	parent.add_child(column)
	return column

func _label(text: String, font_size: int, color: Color = Color(0.95, 0.96, 1.0)) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _fill_button(button: Button, content: BoxContainer) -> void:
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 16
	content.offset_right = -16

func _action_button(parent: HBoxContainer, bg: Color) -> Button:
	var button := _btn("", Vector2(0, 62), bg)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button

func _card_panel(bg: Color, border: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	pc.add_theme_stylebox_override("panel", sb)
	return pc

func _btn(txt: String, sz: Vector2, bg: Color, selectable: bool = false) -> Button:
	var b := Button.new()
	b.text = txt
	b.toggle_mode = selectable
	b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", 22)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = bg.lightened(0.32)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(7)
	sb.set_content_margin_all(6)
	b.add_theme_stylebox_override("normal", sb)
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = bg.lightened(0.16)
	b.add_theme_stylebox_override("hover", sbh)
	if selectable:
		b.pressed.connect(selection_pressed.emit)
		var selected := sb.duplicate() as StyleBoxFlat
		selected.bg_color = Color(0.31, 0.24, 0.14)
		selected.border_color = GOLD
		b.add_theme_stylebox_override("pressed", selected)
		b.add_theme_stylebox_override("hover_pressed", selected)
	else:
		b.add_theme_stylebox_override("pressed", sbh)
	var sbd := sb.duplicate() as StyleBoxFlat
	sbd.bg_color = bg.darkened(0.45)
	sbd.border_color = Color(0.28, 0.30, 0.35)
	b.add_theme_stylebox_override("disabled", sbd)
	b.add_theme_color_override("font_color", Color(0.97, 0.95, 0.90))
	b.add_theme_color_override("font_disabled_color", Color(0.67, 0.70, 0.77))
	return b
