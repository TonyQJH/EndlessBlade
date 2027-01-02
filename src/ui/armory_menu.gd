class_name EBArmoryMenu
extends Control

## The two equipment tabs share one workbench, never the player's live rig.
## Only main.gd can settle a transaction or change the active save slot.
signal closed
signal selection_pressed
signal demo_strike(kind: int)
signal practice_requested(options: Dictionary)
signal trial_requested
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
signal journey_requested(action: String)

const Art := preload("res://src/ui/gear_art.gd")
const Readout := preload("res://src/ui/gear_readout.gd")
const GearChoice := preload("res://src/ui/gear_choice.gd")
const Glyph := preload("res://src/ui/effect_glyph.gd")
const StatAllocation := preload("res://src/ui/stat_allocation.gd")
const EnemyCodex := preload("res://src/ui/enemy_codex.gd")
const ChroniclePage := preload("res://src/ui/chronicle_page.gd")
const FieldGuide := preload("res://src/ui/field_guide.gd")
const TrialRun := preload("res://src/core/trial_run.gd")
const TrialPage := preload("res://src/ui/trial_page.gd")
const Stage := preload("res://src/ui/armory_stage.gdshader")
const Orbit := preload("res://src/ui/preview_orbit.gd")
const UI := preload("res://src/ui/citadel_style.gd")
const Itinerary := preload("res://src/ui/itinerary.gd")
const S := EBTypes.EquipSlot
const SLOT_NAMES := {S.WEAPON: "武器", S.SHIELD: "盾牌", S.HELM: "头盔", S.ARMOR: "盔甲", S.RING: "戒指"}
const SLOT_MARKS := {S.WEAPON: UI.Mark.SWORD, S.SHIELD: UI.Mark.SHIELD, S.HELM: UI.Mark.HELM,
	S.ARMOR: UI.Mark.ARMOR, S.RING: UI.Mark.RING}
const TABS := {"character": "装备", "store": "铁匠铺", "stats": "属性", "codex": "图鉴",
	"trial": "试炼", "journal": "战记", "journey": "旅程", "guide": "手册", "options": "设置"}
const MODES := {"item": "单品", "try": "试装", "current": "现装"}
const OPTIONS := {
	"muted": "静音", "subtitles": "对白字幕",
	"invert_y": "反转视角 Y 轴", "large_dodge": "加大闪避按钮",
	"camera_shake": "打击震屏", "blood": "血液飞溅",
	"cinematic_camera": "战斗特写", "parry_assist": "宽松招架",
}
const GOLD := Readout.GOLD
const MUTED := Readout.QUIET
const GAIN := Readout.GAIN
const LOSS := Readout.LOSS

class GearList:
	extends "res://src/ui/catalog_list.gd"
	var equipped_id := ""
	var listed := false

	func _init() -> void:
		super(true)
		resized.connect(reflow)

	func reflow() -> void:
		var grid := column as GridContainer
		grid.columns = 1 if listed else 3
		var gap := grid.get_theme_constant("v_separation")
		# Complete rows at every aspect. A detail row and a gallery tile
		# always use the same ID and the same scroll/tap arbitration.
		var count := maxi(1, roundi((size.y + gap) / (110.0 if listed else 164.0)))
		var height := maxf(94 if listed else 122, floorf((size.y + gap) / count) - gap)
		for button: GearChoice in buttons.values():
			button.set_view(listed, height)

var encounter_source: Callable
var _prog: EBProgression
var _settings: Dictionary = {}
var _active_tab := "character"
var _horizon := ShaderMaterial.new()
var _frame := UI.FocusPanel.new()
var _page_host := Control.new()
var _nav: HBoxContainer
var _nav_travel := 1.0
var _nav_tween: Tween
var _hdr_info: Label
var _hdr_xp: Label
var _balance: Label
var _tab_btns: Dictionary[String, Button] = {}
var _other_page: VBoxContainer
var _stats: StatAllocation
var _codex: EnemyCodex
var _trial_page: TrialPage
var trial_run := TrialRun.new()
var _scouted_id := ""
var _matchup := {}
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
var _listed := {"character": true, "store": false}
var _format: Button
var _filter_row: HBoxContainer
var _filter_buttons: Array[Button] = []
var _slots: BoxContainer
var _list_pane: VBoxContainer
var _trade: VBoxContainer
var _empty_state: VBoxContainer
var _empty: Label
var _empty_choice: Button
var _switch_inventory: Button
var _next_item := ""

var _char_preview: EBCharacterPreview3D
var _store_preview: EBItemPreview3D
var _modes := {"character": "try", "store": "item"}
var _mode_buttons := {}
var _stage: ColorRect
var _full_view: Button
var _expanded := false
var _readout: Readout
var _quote: Label
var _price: Label
var _coin: TextureRect
var _owned_actions: VBoxContainer
var _owned_equip: Button
var _owned_master: Button
var _owned_sell: Button
var _store_actions: HBoxContainer
var _store_buy: Button
var _store_equip: Button
var _potion_btn: Button
var _vitals: Label
var _setting_buttons: Dictionary[String, Button] = {}
var _levels: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	hide()
	_build_shell()
	hidden.connect(_leave_full_view)
	resized.connect(_fit_frame)
	visibility_changed.connect(_sync_preview_activity)
	_fit_frame()

func _fit_frame() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	_horizon.set_shader_parameter("aspect", size.x / size.y)
	var fit := minf(1.0, minf(size.x / 1780.0, size.y / 1040.0))
	_frame.scale = Vector2.ONE * fit
	_frame.size = size / fit

func _build_shell() -> void:
	var vista := ColorRect.new()
	vista.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	vista.mouse_filter = MOUSE_FILTER_IGNORE
	_horizon.shader = Stage
	_horizon.set_shader_parameter("landscape", load("res://assets/ui/overlook.webp"))
	vista.material = _horizon
	add_child(vista)
	_frame.theme = UI.theme()
	var surface := UI.box(Color.TRANSPARENT, 52)
	surface.content_margin_top = 8
	surface.content_margin_bottom = 30
	_frame.add_theme_stylebox_override("panel", surface)
	add_child(_frame)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 20)
	_frame.add_child(stack)
	_nav = _row(stack, 10)
	_nav.draw.connect(_draw_nav)
	var close := _btn("返回城堡", Vector2(174, 88), UI.LINK)
	close.icon = load("res://assets/ui/return.svg")
	close.add_theme_constant_override("h_separation", 10)
	close.pressed.connect(closed.emit)
	_nav.add_child(close)
	var before := Control.new()
	before.size_flags_horizontal = SIZE_EXPAND_FILL
	_nav.add_child(before)
	for key in TABS:
		var tab := _btn(TABS[key], Vector2(134 if key == "stats" else 99, 88), UI.TAB)
		tab.pressed.connect(_change_tab.bind(key))
		_tab_btns[key] = tab
		_nav.add_child(tab)
	var after := Control.new()
	after.size_flags_horizontal = SIZE_EXPAND_FILL
	_nav.add_child(after)
	var profile := VBoxContainer.new()
	profile.add_theme_constant_override("separation", 0)
	_nav.add_child(profile)
	profile.alignment = BoxContainer.ALIGNMENT_CENTER
	_hdr_info = _label("", 22)
	_hdr_xp = _label("", 19, MUTED)
	for label in [_hdr_info, _hdr_xp]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		profile.add_child(label)
	_seam(_nav)
	_nav.add_child(UI.stamp(UI.Mark.COIN, 36, Color.WHITE))
	_balance = _label("", 30, GOLD)
	_balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_balance.custom_minimum_size.x = 86
	_nav.add_child(_balance)
	_page_host.size_flags_vertical = SIZE_EXPAND_FILL
	stack.add_child(_page_host)

func _seam(parent: HBoxContainer) -> void:
	var seam := ColorRect.new()
	seam.size_flags_vertical = SIZE_SHRINK_CENTER
	seam.custom_minimum_size = Vector2(1, 38)
	seam.color = UI.SEAM
	seam.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(seam)

func _draw_nav() -> void:
	var y := _nav.size.y - 4.0
	_nav.draw_line(Vector2(0, y), Vector2(_nav.size.x, y), UI.SEAM, 1.0)
	var current := _tab_btns[_active_tab].get_rect()
	var x := current.get_center().x
	var half := current.size.x * lerpf(0.18, 0.58, _nav_travel)
	for sign_x: float in [-1.0, 1.0]:
		var near := x + sign_x * 13.0
		_nav.draw_colored_polygon(PackedVector2Array([Vector2(near, y - 2), Vector2(x + sign_x * half, y),
			Vector2(near, y + 2), Vector2(x + sign_x * 7, y)]), GOLD)
	_nav.draw_colored_polygon(PackedVector2Array([Vector2(x, y - 8), Vector2(x + 5, y),
		Vector2(x, y + 8), Vector2(x - 5, y)]), GOLD)

func _move_nav(t: float) -> void:
	_nav_travel = t
	_nav.queue_redraw()

func open_menu(prog: EBProgression, settings: Dictionary, start_tab := "character", scouted_id := "") -> void:
	_set_profile(prog, settings)
	_matchup = {}
	_scouted_id = scouted_id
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
	if _codex:
		_codex.hide()
	if _prog != prog or _settings.get("slot_idx", 0) != settings.get("slot_idx", 0):
		_matchup = {}
		trial_run = TrialRun.new()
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
	_leave_full_view()
	if key not in ["character", "store"]:
		_matchup = {}
	if (key == "stats" and _stats and _stats.is_visible_in_tree()) or (key == "codex" and _codex and _codex.is_visible_in_tree()):
		_tab_btns[key].set_pressed_no_signal(true)
		return
	_pending = ""
	if _nav_tween:
		_nav_tween.kill()
	var slide := key != _active_tab
	_active_tab = key
	_move_nav(0.0 if slide else 1.0)
	if slide:
		_nav_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_nav_tween.tween_method(_move_nav, 0.0, 1.0, 0.17)
	_rebuild_page()

func _rebuild_page() -> void:
	if _prog == null:
		return
	_leave_full_view()
	_horizon.set_shader_parameter("lit", 0.0)
	_horizon.set_shader_parameter("orbit", 0.0)
	_horizon.set_shader_parameter("opening", Vector2(0.5, 0.5))
	_horizon.set_shader_parameter("light_color", Color("#c2d9e8"))
	_hdr_info.text = "Lv.%d    第 %d 轮回" % [_prog.level, _prog.bloodline]
	_hdr_xp.text = "%d / %d XP" % [_prog.char_xp, _prog.xp_for_next_level()]
	if _prog.ng_plus_level > 0:
		_hdr_info.text += "   NG+%d" % _prog.ng_plus_level
	_balance.text = UI.number(_prog.gold)
	_balance.accessibility_name = "%d 金币" % _prog.gold
	for key in _tab_btns:
		_tab_btns[key].set_pressed_no_signal(key == _active_tab)
	_frame.entry = _tab_btns[_active_tab]
	_tab_btns.stats.text = "属性  %d" % _prog.skill_points if _prog.skill_points > 0 else TABS.stats
	_nav.queue_redraw()
	if _other_page:
		_other_page.hide()
		_other_page.queue_free()
		_other_page = null
		_stats = null
		_codex = null
		_trial_page = null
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
			"trial":
				_trial_page = TrialPage.new()
				_other_page.add_child(_trial_page)
				_trial_page.setup(self, trial_run)
				_trial_page.fight_requested.connect(trial_requested.emit)
			"journal":
				var journal := ChroniclePage.new()
				_other_page.add_child(journal)
				journal.setup(self, _prog, _prog.journal)
			"journey":
				var road := Itinerary.new()
				_other_page.add_child(road)
				road.setup(self, _prog)
			"guide":
				var guide := FieldGuide.new()
				_other_page.add_child(guide)
				guide.setup(self)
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
	_page_host.add_child(_gear_page)
	var body := _row(_gear_page, 32)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	_list_pane = _column(body, 29, 12)
	_slots = BoxContainer.new()
	_slots.add_theme_constant_override("separation", 4)
	_list_pane.add_child(_slots)
	for slot in SLOT_NAMES:
		var card := _btn("", Vector2(0, 94), UI.SLOT)
		card.size_flags_horizontal = SIZE_EXPAND_FILL
		card.size_flags_vertical = SIZE_EXPAND_FILL
		card.pressed.connect(_choose_slot.bind(slot))
		_slots.add_child(card)
		var contents := _button_content(card)
		contents.offset_left = 22
		var image := Art.thumbnail("", 83)
		contents.add_child(image)
		var col := _column(contents, 1, 2)
		col.mouse_filter = MOUSE_FILTER_IGNORE
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var title := _label("", 20, MUTED)
		var name_label := _label("", 27)
		name_label.theme_type_variation = UI.HEADING
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(title)
		col.add_child(name_label)
		var rail := ColorRect.new()
		rail.color = UI.SEAM
		rail.custom_minimum_size.y = 3
		rail.mouse_filter = MOUSE_FILTER_IGNORE
		col.add_child(rail)
		var bar := ColorRect.new()
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		bar.anchor_bottom = 1.0
		rail.add_child(bar)
		_slot_cards[slot] = {"button": card, "content": contents, "icon": image, "title": title, "item": name_label, "bar": bar}
		_store_tabs[slot] = card

	_filter_row = _row(_list_pane, 6)
	for i in 3:
		var button := _action(_filter_row, "", UI.FILTER)
		button.pressed.connect(_filter.bind(i))
		_filter_buttons.append(button)
	_format = _btn("", Vector2(64, 64), UI.LINK)
	_format.pressed.connect(_toggle_format)
	_filter_row.add_child(_format)
	_empty_state = VBoxContainer.new()
	_empty_state.size_flags_vertical = SIZE_EXPAND_FILL
	_empty_state.alignment = BoxContainer.ALIGNMENT_CENTER
	_empty_state.add_theme_constant_override("separation", 20)
	_list_pane.add_child(_empty_state)
	_empty = _label("", 25, MUTED)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_state.add_child(_empty)
	_empty_choice = _btn("", Vector2(288, 72))
	_empty_choice.size_flags_horizontal = SIZE_SHRINK_CENTER
	_empty_choice.pressed.connect(_leave_empty_state)
	_empty_state.add_child(_empty_choice)
	var footer := _row(_list_pane, 12)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	_switch_inventory = _btn("", Vector2(0, 72), UI.LINK)
	_switch_inventory.size_flags_horizontal = SIZE_EXPAND_FILL
	_switch_inventory.size_flags_vertical = SIZE_SHRINK_CENTER
	_switch_inventory.pressed.connect(_switch_source)
	footer.add_child(_switch_inventory)
	_seam(footer)
	var health := VBoxContainer.new()
	health.custom_minimum_size.x = 190
	health.add_theme_constant_override("separation", 0)
	footer.add_child(health)
	_vitals = _label("", 20, MUTED)
	_vitals.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	health.add_child(_vitals)
	_potion_btn = _btn("", Vector2(0, 58), UI.LINK)
	UI.set_icon(_potion_btn, UI.Mark.FLASK, 32)
	_potion_btn.pressed.connect(use_potion_requested.emit)
	health.add_child(_potion_btn)

	_build_stage(_column(body, 41, 2))
	_trade = _column(body, 30, 15)
	_readout = Readout.new()
	_trade.add_child(_readout)
	var offer := _row(_trade, 12)
	_coin = UI.stamp(UI.Mark.COIN, 40, Color.WHITE)
	offer.add_child(_coin)
	_price = _label("", 39, GOLD)
	offer.add_child(_price)
	_quote = _label("", 22, MUTED)
	_quote.size_flags_horizontal = SIZE_EXPAND_FILL
	_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_quote.custom_minimum_size.y = 48
	offer.add_child(_quote)
	_build_actions(_trade)
	_set_expanded(false)

func _make_stage(parent: VBoxContainer) -> ColorRect:
	var stage := ColorRect.new()
	stage.mouse_filter = MOUSE_FILTER_IGNORE
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	stage.color = Color.TRANSPARENT
	stage.item_rect_changed.connect(_frame_sky.bind(stage))
	stage.visibility_changed.connect(_frame_sky.bind(stage))
	parent.add_child(stage)
	return stage

func _frame_sky(stage: Control) -> void:
	if not stage.is_visible_in_tree() or stage.size.x < 1.0 or size.x < 1.0:
		return
	var rect := stage.get_global_rect()
	var frame := get_global_rect()
	var aperture := Vector2(rect.get_center().x - frame.position.x, rect.size.x) / frame.size.x
	_horizon.set_shader_parameter("opening", aperture)
	_horizon.set_shader_parameter("lit", 1.0)

func _mount_preview(stage: ColorRect, preview: Orbit) -> void:
	preview.turned.connect(func(amount: float):
		if preview.is_visible_in_tree():
			_horizon.set_shader_parameter("orbit", amount))
	preview.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	stage.add_child(preview)

func _build_stage(parent: VBoxContainer) -> void:
	_stage = _make_stage(parent)
	_char_preview = EBCharacterPreview3D.new()
	_store_preview = EBItemPreview3D.new()
	for preview in [_char_preview, _store_preview]:
		_mount_preview(_stage, preview)
	var mode_row := _row(parent, 10)
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var reset := _btn("", Vector2(76, 76), UI.LINK)
	UI.set_icon(reset, UI.Mark.TURN, 41)
	reset.tooltip_text = "拖动旋转，点击复位"
	reset.accessibility_name = reset.tooltip_text
	reset.pressed.connect(_reset_angle)
	mode_row.add_child(reset)
	for mode in MODES:
		var b := _btn(MODES[mode], Vector2(126, 76), UI.FILTER)
		mode_row.add_child(b)
		b.pressed.connect(_show_mode.bind(mode))
		_mode_buttons[mode] = b
	_full_view = _btn("", Vector2(76, 76), UI.LINK)
	mode_row.add_child(_full_view)
	_full_view.pressed.connect(_toggle_full_view)

func _reset_angle() -> void:
	var preview: Orbit = _char_preview if _char_preview.visible else _store_preview
	preview.reset_view(preview._home)

func _toggle_full_view() -> void:
	selection_pressed.emit()
	_set_expanded(not _expanded)

func _leave_full_view() -> void:
	if _expanded:
		_set_expanded(false)

func _set_expanded(enabled: bool) -> void:
	_expanded = enabled
	_pending = ""
	_list_pane.visible = not enabled
	_trade.visible = not enabled
	_nav.visible = not enabled
	UI.set_icon(_full_view, UI.Mark.RESTORE if enabled else UI.Mark.EXPAND, 35)
	_full_view.tooltip_text = "返回整备" if enabled else "全屏检视"
	_full_view.accessibility_name = _full_view.tooltip_text
	_frame.entry = _full_view if enabled else _tab_btns[_active_tab]
	if not enabled and _active_tab == "character" and not _selected_owned_id.is_empty():
		_update_owned_actions()

func _input(event: InputEvent) -> void:
	if _expanded and event.is_action_pressed("pause_menu"):
		get_viewport().set_input_as_handled()
		_leave_full_view()

func _build_actions(parent: VBoxContainer) -> void:
	_owned_actions = VBoxContainer.new()
	_owned_actions.add_theme_constant_override("separation", 10)
	parent.add_child(_owned_actions)
	var secondary := _row(_owned_actions, 10)
	_owned_master = _action(secondary, "")
	_owned_master.pressed.connect(_confirm_trade.bind("master"))
	_owned_sell = _action(secondary, "", UI.RISK)
	_owned_sell.pressed.connect(_confirm_trade.bind("sell"))
	_owned_equip = _btn("", Vector2(0, 74), UI.PRIMARY)
	_owned_equip.pressed.connect(func():
		if _owned_equip.is_visible_in_tree() and not _owned_equip.disabled:
			equip_requested.emit(_selected_owned_id))
	_owned_actions.add_child(_owned_equip)
	_store_actions = _row(parent, 18)
	_store_buy = _action(_store_actions, "仅购买")
	_store_buy.custom_minimum_size.y = 88
	_store_buy.pressed.connect(_buy.bind(false))
	_store_equip = _action(_store_actions, "购买并装备", UI.PRIMARY)
	_store_equip.custom_minimum_size.y = 88
	_store_equip.size_flags_stretch_ratio = 1.62
	_store_equip.pressed.connect(_buy.bind(true))

func _buy(wear: bool) -> void:
	if not _store_actions.is_visible_in_tree() or _active_tab != "store" or _selected_store_id.is_empty():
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
	if not _owned_actions.is_visible_in_tree() or _active_tab != "character" or _selected_owned_id.is_empty():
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

func preview_alternative(item_id: String, opponent := {}) -> void:
	_matchup = opponent
	if _prog.owned_items.has(item_id):
		_modes.character = "try"
		inspect_owned(item_id)
	else:
		_filters.store = 0
		_store_slot_filter = EBItemCatalog.get_item(item_id).slot
		_selected_store_id = item_id
		_modes.store = "try"
		_change_tab("store")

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

func _toggle_format() -> void:
	selection_pressed.emit()
	_listed[_active_tab] = not _listed[_active_tab]
	_refresh_items(_active_tab == "store", true)

func _leave_empty_state() -> void:
	if not _empty_state.is_visible_in_tree():
		return
	var restore_focus := _empty_choice.has_focus()
	if _active_tab == "store" and not _next_item.is_empty():
		preview_alternative(_next_item, _matchup)
	else:
		_filter(0)
	if restore_focus:
		_filter_buttons[0].grab_focus()

func _matches(id: String, store: bool) -> bool:
	var index: int = _filters[_active_tab]
	if index == 0:
		return true
	if store:
		return not _prog.owned_items.has(id) and (index == 2 or (
			_prog.is_item_purchasable(id) and _prog.gold >= int(EBItemCatalog.get_item(id).cost)))
	return not _prog.is_mastered(id) if index == 1 else (_prog.sell_value(id) > 0 and not _prog.equipped.values().has(id))

func _refresh_items(store: bool, reveal := false) -> void:
	var slot := _store_slot_filter if store else _equip_slot_filter
	var lists: Dictionary = _store_lists if store else _owned_lists
	if not lists.has(slot):
		var new_list := GearList.new()
		_list_pane.add_child(new_list)
		_list_pane.move_child(new_list, _filter_row.get_index() + 2)
		lists[slot] = new_list
	var list: GearList = lists[slot]
	list.cancel_scroll()
	for group in [_owned_lists, _store_lists]:
		for other in group.values():
			other.visible = other == list
	_refresh_slots(slot, store)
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
			(list.buttons[id] as GearChoice).update_state(_prog, id, equipped == id, store)
			if store and preferred.is_empty() and not owned and _prog.is_item_purchasable(id):
				preferred = id
	for old_id in list.buttons.keys():
		if not all_ids.has(old_id):
			list.buttons[old_id].hide()
			list.buttons[old_id].queue_free()
			list.buttons.erase(old_id)

	var filters := ["全部  %d" % all_ids.size(), "买得起", "未拥有"] if store else ["全部  %d" % all_ids.size(), "未精通", "可出售"]
	for i in filters.size():
		_filter_buttons[i].text = filters[i]
		_filter_buttons[i].set_pressed_no_signal(i == _filters[_active_tab])
	list.listed = _listed[_active_tab]
	list.reflow()
	UI.set_icon(_format, UI.Mark.GRID if list.listed else UI.Mark.LIST, 32)
	_format.tooltip_text = "切换为图标" if list.listed else "切换为列表"
	_format.accessibility_name = _format.tooltip_text
	_switch_inventory.text = ("背包" if store else "铁匠铺") + "  ·  " + SLOT_NAMES[slot]
	UI.set_icon(_switch_inventory, UI.Mark.BAG if store else UI.Mark.ANVIL, 34)
	_switch_inventory.tooltip_text = ""
	_empty_state.visible = shown.is_empty()
	_empty.visible = shown.is_empty()
	_empty.text = "没有符合条件的%s" % SLOT_NAMES[slot]
	_empty_choice.text = "查看全部" + SLOT_NAMES[slot]
	# With only the equipped piece there is no second inventory to browse.
	# Use that space for the five worn items, not a copy of the selected one.
	var wardrobe: bool = not store and all_ids.size() == 1 and _filters.character == 0
	_filter_row.visible = not wardrobe
	_slots.size_flags_vertical = SIZE_EXPAND_FILL if wardrobe else SIZE_FILL
	list.visible = not shown.is_empty() and not wardrobe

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
			_empty.text = "还差 %d G 可购入%s" % [missing, next.name_zh]
			_empty_choice.text = ("检视" if slot == S.RING else "试装") + str(next.name_zh)
		elif not store and all_ids.size() <= 2:
			_switch_inventory.tooltip_text = "%s   %d G" % [next.name_zh, next.cost]
		else:
			_next_item = ""
	_select_item(selected, store, reveal or selected != list.selected_id)

func _refresh_slots(active: int, store: bool) -> void:
	_slots.vertical = not store
	var hp := _prog.get_max_hp()
	_vitals.text = "生命  %d / %d" % [_prog.current_hp, hp]
	_potion_btn.text = "药水  × %d" % _prog.potions
	_potion_btn.accessibility_name = "饮用药水  × %d" % _prog.potions
	_potion_btn.disabled = _prog.potions <= 0 or _prog.current_hp >= hp
	for slot in SLOT_NAMES:
		var card: Dictionary = _slot_cards[slot]
		var id: String = _prog.equipped.get(slot, "")
		var mastery := _prog.is_mastered(id)
		var button: Button = card.button
		card.content.visible = not store
		button.theme_type_variation = UI.SLOT if store else UI.ENTRY
		button.custom_minimum_size.y = 102 if store else 94
		button.text = SLOT_NAMES[slot] if store else ""
		if store:
			UI.set_icon(button, SLOT_MARKS[slot], 50)
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		else:
			button.icon = null
		card.icon.texture = Art.icon(id)
		card.title.add_theme_color_override("font_color", GOLD if slot == active or mastery else MUTED)
		var worn := EBItemCatalog.get_item(id)
		var grade := "   ·   " + str(worn.rarity_label) if not store and worn.has("rarity") else ""
		card.title.text = SLOT_NAMES[slot] + grade + ("   ·   已精通" if mastery else "")
		card.item.text = worn.get("name_zh", "未装备")
		button.accessibility_name = card.title.text + " " + card.item.text
		button.tooltip_text = button.accessibility_name if store else ""
		button.set_pressed_no_signal(slot == active)
		card.bar.anchor_right = 1.0 if mastery else clampf(float(_prog.item_xp.get(id, 0)) / _prog.required_mastery_xp(id), 0.0, 1.0)
		card.bar.color = GOLD if mastery else Color("#8aadb7")

func _add_item_row(list: GearList, id: String, store: bool) -> void:
	var button := GearChoice.new(EBItemCatalog.get_item(id))
	button.pressed.connect(selection_pressed.emit)
	button.pressed.connect(_select_item.bind(id, store))
	list.column.add_child(button)
	list.buttons[id] = button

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
	_price.visible = store and not id.is_empty() and not _prog.owned_items.has(id)
	_coin.visible = _price.visible
	_update_preview()
	if id.is_empty():
		var slot := _store_slot_filter if store else _equip_slot_filter
		_readout.display(_prog, _prog.equipped[slot])
		return
	_readout.display(_prog, id, _matchup)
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
	_frame_sky(_stage)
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
	var hue := Color("#c2d9e8")
	if item.get("element", 0) != 0 and mode != "current":
		hue = hue.lerp(Glyph.COLORS[item.element], 0.30)
	_horizon.set_shader_parameter("light_color", hue)
	_store_preview.visible = mode == "item"
	_char_preview.visible = mode != "item"
	if mode == "item":
		_store_preview.show_item(id)
	else:
		var loadout := _prog.equipped.duplicate()
		if mode == "try":
			loadout[item.slot] = id
		_char_preview.refresh_loadout(loadout)
	_sync_preview_activity()

func _equip_state(button: Button, equipped: bool) -> void:
	button.disabled = equipped or _prog.is_negative_bloodline()
	button.text = "已装备" if equipped else ("负轮回锁定" if _prog.is_negative_bloodline() else "装备")

func _update_owned_actions() -> void:
	var id := _selected_owned_id
	var equipped := id == str(_prog.equipped.get(_equip_slot_filter, ""))
	_equip_state(_owned_equip, equipped)
	_owned_equip.visible = not equipped
	var mastered := _prog.is_mastered(id)
	var cost := _prog.instant_master_cost(id)
	var value := _prog.sell_value(id)
	_owned_master.text = "已精通" if mastered else "精通  %d G" % cost
	_owned_master.disabled = mastered or _prog.gold < cost
	_owned_sell.text = "出售  %d G" % value if value > 0 else "不可出售"
	_owned_sell.disabled = equipped or value <= 0 or _prog._stored_kit.values().has(id)
	if _prog._stored_kit.values().has(id):
		_owned_sell.text = "出发时配装"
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
	_price.text = UI.number(item.cost)
	_quote.add_theme_color_override("font_color", MUTED)
	if owned:
		_equip_state(_store_equip, equipped)
		_quote.text = "已收入背包" if not equipped else "当前正在使用"
		return
	_store_equip.text = "负轮回禁止换装" if _prog.is_negative_bloodline() else "购买并装备"
	_store_equip.disabled = _store_buy.disabled or _prog.is_negative_bloodline() or equipped
	var state := "购买后剩余 %s G" % UI.number(_prog.gold - item.cost)
	if not _prog.is_item_purchasable(id):
		_quote.add_theme_color_override("font_color", MUTED)
		match str(item.unlock):
			"god_king": state = "击败不死之王解锁"
			"boss_drop":
				for boss in EBEnemyCatalog.CUSTODIANS.values():
					if boss.item == id:
						state = "仅预览 · 封印祭坛击败%s后获得" % boss.name
						break
			"ng_plus": state = "仅预览 · 通关重生密室后在「旅程」开启 NG+"
			"dark_neg10": state = "仅预览 · 在「旅程」逆行至负十轮"
			_: state = "暂未开放"
	elif _prog.gold < item.cost:
		_quote.add_theme_color_override("font_color", LOSS)
		state = "还差 %d G" % (item.cost - _prog.gold)
	_quote.text = state

func _build_stats_page() -> void:
	_stats = StatAllocation.new()
	_other_page.add_child(_stats)
	_stats.allocation_requested.connect(stat_allocation_requested.emit)
	_stats.restat_requested.connect(restat_requested.emit)
	_stats.selection_pressed.connect(selection_pressed.emit)
	_stats.setup(self, _prog)

func _build_codex_page() -> void:
	_codex = EnemyCodex.new()
	_other_page.add_child(_codex)
	var placed: Dictionary = encounter_source.call() if encounter_source.is_valid() else {}
	_codex.setup(self, _prog, placed, _scouted_id)
	_codex.preview.strike_started.connect(demo_strike.emit)
	_scouted_id = ""

func _build_options_page() -> void:
	_setting_buttons.clear()
	_levels.clear()
	var columns := _row(_other_page, 60)
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	var preferences := _column(columns, 55, 16)
	preferences.add_child(_label("声音与操作", 40))
	var channels := {"music": "音乐音量", "effects": "音效音量", "voice": "角色语音"}
	for key in channels:
		var levels := _row(preferences, 4)
		var caption := _label(channels[key], 24)
		caption.custom_minimum_size.x = 164
		levels.add_child(caption)
		_levels[key] = {}
		for percent in [0, 25, 50, 75, 100]:
			var volume := _action(levels, "%d%%" % percent, UI.FILTER)
			volume.accessibility_name = channels[key] + " " + volume.text
			_levels[key][percent] = volume
			volume.pressed.connect(_set_option.bind(key, percent))
	preferences.add_child(HSeparator.new())
	var switches := GridContainer.new()
	switches.columns = 2
	switches.add_theme_constant_override("h_separation", 36)
	switches.add_theme_constant_override("v_separation", 16)
	preferences.add_child(switches)
	for key in OPTIONS:
		var line := _row(switches, 8)
		line.size_flags_horizontal = SIZE_EXPAND_FILL
		var caption := _label(OPTIONS[key], 25)
		caption.size_flags_horizontal = SIZE_EXPAND_FILL
		line.add_child(caption)
		var button := _btn("", Vector2(108, 66), UI.FILTER)
		button.pressed.connect(_toggle_option.bind(key))
		_setting_buttons[key] = button
		line.add_child(button)
	_sync_settings()
	var profiles := _column(columns, 45, 20)
	profiles.add_child(_label("角色存档   ·   %s" % _prog.slot_name, 34))
	profiles.add_child(_label("保留战记和偏好，切换角色会结束本局试炼", 23, MUTED))
	var current := int(_settings.get("slot_idx", 0))
	for i in EBSaveManager.MAX_SLOTS:
		var button := _btn("存档 %d" % (i + 1) + ("    当前" if i == current else ""), Vector2(0, 72))
		profiles.add_child(button)
		button.disabled = i == current
		button.pressed.connect(save_slot_changed.emit.bind(i))
	profiles.add_child(HSeparator.new())
	profiles.add_child(_label("重回第 1 轮回会保留角色、金币及已拾取记录。", 23, MUTED))
	var first := _btn("再次点击确认重回第 1 轮回" if _pending == "restart" else "重回第 1 轮回", Vector2(0, 72))
	first.pressed.connect(_confirm_profile.bind("restart"))
	profiles.add_child(first)
	var reset_text := "再次点击确认清空存档 %d（不可撤销）" if _pending == "reset" else "重置角色   ·   清空存档 %d"
	var reset := _btn(reset_text % (current + 1), Vector2(0, 72), UI.RISK)
	reset.pressed.connect(_confirm_profile.bind("reset"))
	profiles.add_child(reset)

func _confirm_profile(action: String) -> void:
	if _pending != action:
		_pending = action
		_rebuild_page()
		return
	_pending = ""
	match action:
		"restart": restart_bl1_requested.emit()
		"reset": reset_character_requested.emit()

func _sync_settings() -> void:
	for key in _setting_buttons:
		var toggle := _setting_buttons[key]
		toggle.text = "开" if _settings[key] else "关"
		toggle.accessibility_name = OPTIONS[key] + " " + toggle.text
		toggle.set_pressed_no_signal(_settings[key])
	for key in _levels:
		for percent in _levels[key]:
			_levels[key][percent].set_pressed_no_signal(_settings[key] == percent)

func _toggle_option(key: String) -> void:
	_set_option(key, not _settings[key])

func _set_option(key: String, value: Variant) -> void:
	# Update the same widgets so keyboard focus survives repeated changes.
	# The save owner can synchronously restore the old profile on an error.
	var disarm := not _pending.is_empty()
	_pending = ""
	if _settings[key] != value:
		_settings[key] = value
		setting_changed.emit(key, value)
	if disarm:
		_rebuild_page()
	else:
		_sync_settings()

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
	if px >= 30:
		label.theme_type_variation = UI.HEADING
	label.text = text
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	return label

func _action(parent: HBoxContainer, text: String, role := UI.ACTION) -> Button:
	var button := _btn(text, Vector2(0, 64), role)
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(button)
	return button

func _btn(text: String, minimum: Vector2, role := UI.ACTION) -> Button:
	var button := UI.button(text, minimum, role)
	if button.toggle_mode:
		button.pressed.connect(selection_pressed.emit)
	return button
