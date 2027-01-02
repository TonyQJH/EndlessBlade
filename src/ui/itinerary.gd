extends HBoxContainer

## One map of the citadel, showing which doors are open and which branch
## each portal joins. Mode switches always require a second tap.
const UI := preload("res://src/ui/citadel_style.gd")
const NODES := {
	"entry_gate": ["城门", 0.50, 0.875],
	"courtyard": ["雕像庭院", 0.675, 0.67],
	"long_bridge": ["长桥", 0.59, 0.525],
	"bell_walk": ["东廊钟楼", 0.88, 0.555],
	"staircase": ["石梯", 0.74, 0.37],
	"dungeon_cells": ["井底地牢", 0.36, 0.675],
	"cistern": ["西渠", 0.14, 0.495],
	"elevator_room": ["升降厅", 0.47, 0.305],
	"throne_room": ["王座厅", 0.755, 0.125],
	"altar_room": ["封印祭坛", 0.208, 0.117],
}
const ROADS := [
	["entry_gate", "courtyard", "gate_entry"],
	["entry_gate", "dungeon_cells", ""],
	["courtyard", "long_bridge", "gate_courtyard"],
	["courtyard", "bell_walk", "gate_gallery"],
	["long_bridge", "staircase", "gate_bridge"],
	["bell_walk", "staircase", "gate_belfry"],
	["dungeon_cells", "cistern", ""],
	["cistern", "entry_gate", "enc_sluice"],
	["cistern", "elevator_room", "enc_cistern"],
	["dungeon_cells", "elevator_room", "enc_dungeon_2"],
	["staircase", "elevator_room", ""],
	["elevator_room", "altar_room", "gate_elevator"],
	["elevator_room", "throne_room", "gate_elevator"],
]
const ALIASES := {"balcony1": "courtyard", "balcony2": "staircase", "bell_stairs": "bell_walk", "choir": "altar_room"}
const ACTIONS := {
	"shadow": ["进入负轮回", "重回城门，借用暗黑套装。锁定换装，击败王座守卫后继续挑战不死之王。每次弑王深入一轮，到达 −10 永久开放五件暗黑装备。"],
	"return": ["离开负轮回", "归还借装并恢复出发时的配装，回到第 1 轮城门。保留成长、金币与已拾取记录。"],
	"plus": ["开启新旅程  NG+", "此操作不可撤销。保留名字、等级、属性点、战记和已解锁的购买资格；清空金币、装备和精通，发回初装，精通所需经验翻倍。"],
}

var _owner_menu: EBArmoryMenu
var _hero: EBProgression
var _chart := Control.new()
var _details: VBoxContainer
var _confirm := ""
var _memories := false
var _choices := {}
var _sky: Texture2D

func setup(menu: EBArmoryMenu, p: EBProgression) -> void:
	_owner_menu = menu
	_hero = p
	_sky = load("res://assets/ui/overlook.webp")
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 50)
	var left := menu._column(self, 56, 14)
	left.add_child(menu._label("黄金高塔", 42, UI.GOLD))
	var backdrop := PanelContainer.new()
	backdrop.size_flags_vertical = SIZE_EXPAND_FILL
	backdrop.add_theme_stylebox_override("panel", UI.field(Color("#09131cc7"), UI.SEAM, 12))
	left.add_child(backdrop)
	backdrop.add_child(_chart)
	_chart.draw.connect(_draw_chart)
	_chart.resized.connect(_chart.queue_redraw)
	left.add_child(menu._label("冰蓝标记所在区域    ·    虚线尚未打通    ·    箭头为单程", 22, UI.QUIET))
	_details = menu._column(self, 44, 16)
	_details.alignment = BoxContainer.ALIGNMENT_CENTER
	_page()

func _text(value: String, px := 25, color := UI.TEXT) -> void:
	var label := _owner_menu._label(value, px, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing", 6)
	_details.add_child(label)

func _choice(row: HBoxContainer, id: String, title: String, role := UI.ACTION) -> Button:
	var b := _owner_menu._action(row, title, role)
	b.custom_minimum_size.y = 76
	b.pressed.connect(_choose.bind(id))
	_choices[id] = b
	return b

func _page() -> void:
	for child in _details.get_children():
		_details.remove_child(child)
		child.queue_free()
	_choices.clear()
	if _memories:
		_text("血脉编年   ·   往事", 38, UI.GOLD)
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_details.add_child(scroll)
		var box := VBoxContainer.new()
		box.size_flags_horizontal = SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 10)
		scroll.add_child(box)
		var row: HBoxContainer
		var unlocked := chapters(_hero)
		for key in unlocked:
			if not row or row.get_child_count() == 2:
				row = _owner_menu._row(box, 10)
			var b := _choice(row, "watch:" + key, unlocked[key])
			b.custom_minimum_size.y = 64
		_choice(_owner_menu._row(_details, 12), "back", "返回旅程")
		return
	if not _confirm.is_empty():
		var action: Array = ACTIONS[_confirm]
		_text(action[0], 40, UI.GOLD)
		_text(action[1])
		if _confirm == "shadow":
			_text("会重置本轮城堡进度。可在这里退出，已捡过的宝物不会刷新。", 23, UI.QUIET)
		var choices := _owner_menu._row(_details, 16)
		_choice(choices, "cancel", "取消")
		_choice(choices, "commit", "确认" + str(action[0]), UI.RISK)
		return
	_text("%s氏   ·   第 %d 代血脉" % [_hero.slot_name, absi(_hero.bloodline)], 36, UI.GOLD)
	_text(objective(_hero), 25)
	_text("东廊钟楼直通石梯。井下西渠有两条捷径：南侧矿道返回城门，北侧升梯通往大厅。", 23, UI.QUIET)
	_details.add_child(HSeparator.new())
	var lines := PackedStringArray()
	for key in _hero.deathless_killed:
		var name_zh: String = EBEnemyCatalog.CUSTODIANS[key].name
		lines.append(name_zh + ("  已破" if _hero.deathless_killed[key] else "  封存"))
	_text("   /   ".join(lines), 22, UI.GOLD)
	_text("三印齐开后，重生密室内两战连续进行，生命与盾防不会回复。", 22, UI.QUIET)
	_details.add_child(HSeparator.new())
	var row := _owner_menu._row(_details, 12)
	_choice(row, "training", "重练攻防")
	if chapters(_hero).size() > 1:
		_choice(row, "story", "回看往事")
	else:
		_choice(row, "intro", "重看序章")
	_choice(row, "title", "标题与更名")
	var actions := _owner_menu._row(_details, 12)
	var mode := "return" if _hero.is_negative_bloodline() else "shadow"
	_choice(actions, mode, ACTIONS[mode][0])
	_choice(actions, "plus", ACTIONS.plus[0], UI.PRIMARY).disabled = not _hero.names_restored or _hero.is_negative_bloodline()
	if _hero.is_negative_bloodline():
		_text("借装锁定。到达负十轮可永久购买暗黑装备。", 22, UI.QUIET)
	elif not _hero.names_restored:
		_text("通关地底重生密室后可开启 NG+，进入前需要确认。", 22, UI.QUIET)

func _choose(id: String) -> void:
	if not is_visible_in_tree() or _owner_menu._active_tab != "journey":
		return
	if id in ["story", "back"]:
		_memories = id == "story"
		_page()
	elif id == "cancel" or ACTIONS.has(id):
		_confirm = "" if id == "cancel" else id
		_page()
	elif id != "commit" or ACTIONS.has(_confirm):
		_owner_menu.journey_requested.emit(_confirm if id == "commit" else id)

static func chapters(p: EBProgression) -> Dictionary:
	var unlocked := {"intro": "王座初闯"}
	if p.prologue_completed:
		unlocked["sacrifice"] = "血脉之始 · 二十年后"
	if p.gatekeeper_known:
		unlocked["gatekeeper"] = "暗黑亲卫落败"
	if p.king_met:
		unlocked["king_rise"] = "王座降临"
	if p.return_seen:
		unlocked["return"] = "战败 · 二十年后"
	if p.pledged:
		unlocked["pledge"] = "暗黑结局 · 跪降"
	if p.god_king_kills > 0:
		unlocked["crown"] = "弑王 · 全息星图"
	if p.altar_seen or p.castle_state.get("altar_unlocked", false):
		unlocked["altar"] = "祭坛插剑解封"
	if p.vault_opened or p.all_deathless_defeated():
		unlocked["vault_open"] = "三印尽破 · 密室"
	if p.mech_seen or p.names_restored:
		unlocked["mech_drop"] = "零号机甲空降"
		unlocked["mech_eject"] = "叛誓先祖现身"
	if p.names_restored:
		unlocked["release"] = "真结局 · 终章？"
	return unlocked

static func objective(p: EBProgression) -> String:
	if p.is_negative_bloodline():
		return "逆行至第 %d 轮。战败不会再深入，击败不死之王才能前行。" % p.bloodline if p.bloodline > -10 else "已至负十轮。回到正轮回可换下借装，购买暗黑套装。"
	if p.names_restored:
		return "重生培养舱已毁，叛誓先祖伏诛。你可以在此继续探索，或在下方开启新周目 NG+。"
	if p.castle_state.altar_unlocked:
		return "三名不朽守卫已除，东侧重生密室巨门洞开。闯入密室，揭开不死之王的真相！" if p.all_deathless_defeated() else "方尖碑已解封三道魂匣封室。穿过祭坛北侧拱门，逐一斩杀沉睡其中的不朽者。"
	if p.has_endless_blade() or p.can_forge_blade():
		return "从升降厅左侧下行，带两块铭铁到白色方尖碑铸剑解封。" if p.can_forge_blade() else "携带永劫之刃从升降厅左侧下行，将剑插入白色方尖碑，开启地底封室。"
	if p.is_item_purchasable("wpn_endless_blade"):
		var missing := []
		for key in ["enc_bell_high", "enc_cistern"]:
			if key not in p.castle_state.defeated_rooms:
				missing.append("钟楼" if key == "enc_bell_high" else "西渠")
		if p.blade_forged:
			return "永劫之刃可在铁匠铺购回。带它去地底白色方尖碑解封禁室。"
		return "全息星图指向地底祭坛。可购入永劫之刃，或在本轮攻下%s，集齐两块铭铁到祭坛铸剑。" % "和".join(missing)
	if p.pledged:
		return "你曾向不死之王跪下。重返黄金王座，拔剑改写血脉的宿命。"
	if "enc_dark_knight" in p.castle_state.defeated_rooms:
		return "暗黑骑士已退，黄金内殿开启。踏上阶梯，直面端坐王座的不死之王。"
	if p.gatekeeper_known:
		return "二十年后，新一任血脉再度立于高塔前。穿过长桥或井道，重返黄金王座。"
	return "先祖倒在黄金王座前。沿长桥正路或枯井暗道抵达升降厅，向王座进发。"

func _draw_chart() -> void:
	var area := Rect2(Vector2.ZERO, _chart.size)
	var crop := _sky.get_size()
	crop.x = minf(crop.x, _chart.size.aspect() * crop.y)
	_chart.draw_texture_rect_region(_sky, area, Rect2((_sky.get_size() - crop) * 0.5, crop), Color("#8c9bae59"))
	var pivot := area.get_center()
	var radius := area.size.y * 0.436
	for r: float in [0.96, 1.0]:
		_chart.draw_arc(pivot, r * radius, 0, TAU, 144, Color("#ad926534"), 1.2, true)
	for i in 96:
		var dir := Vector2.UP.rotated(i * TAU / 96)
		var inner := 0.89 if i % 12 == 0 else 0.96 if i % 4 == 0 else 0.986
		_chart.draw_line(pivot + dir * radius * inner, pivot + dir * radius, Color("#dab5775c"), 1.6, true)

	var current: String = ALIASES.get(_hero.castle_state.current_room, _hero.castle_state.current_room)
	var beaten: Array = _hero.castle_state.defeated_rooms
	for road in ROADS:
		var from := _spot(road[0], area)
		var to := _spot(road[1], area)
		var open: bool = road[2].is_empty() or beaten.has(road[2])
		var color := UI.GOLD if open else Color("#b8c8d45c")
		if open:
			_chart.draw_line(from, to, color, 2.2, true)
		else:
			_chart.draw_dashed_line(from, to, color, 1.6, 8.0, true, true)
		if road[0] in ["entry_gate", "dungeon_cells"] and road[1] in ["dungeon_cells", "elevator_room"]:
			var tip := from.lerp(to, 0.56)
			var back := to.direction_to(from) * 10
			var side := back.orthogonal() * 0.55
			_chart.draw_polyline(PackedVector2Array([tip + back + side, tip, tip + back - side]), color, 2.0, true)

	var font := _owner_menu.get_theme_font(&"font", UI.HEADING)
	for id: String in NODES:
		var info: Array = NODES[id]
		var at := _spot(id, area)
		var here: bool = id == current
		var tone := UI.ICE if here else UI.GOLD
		_chart.draw_circle(at, 16.0 if here else 10.0, Color("#0a141ee0"), true, -1, true)
		_chart.draw_arc(at, 16.0 if here else 10.0, 0, TAU, 36, tone, 2.0, true)
		if here:
			_chart.draw_arc(at, 23.0, 0, TAU, 48, Color(UI.ICE, 0.65), 1.6, true)
		_chart.draw_colored_polygon(PackedVector2Array([at + Vector2.UP * 6, at + Vector2.RIGHT * 4.5,
			at + Vector2.DOWN * 6, at + Vector2.LEFT * 4.5]), tone)
		var label := Vector2(at.x - 90, at.y + (45 if here else 36))
		_chart.draw_string_outline(font, label, info[0], HORIZONTAL_ALIGNMENT_CENTER, 180, 22, 6, Color("#060b10e0"))
		_chart.draw_string(font, label, info[0], HORIZONTAL_ALIGNMENT_CENTER, 180, 22, UI.TEXT if here else UI.GOLD)

func _spot(id: String, area: Rect2) -> Vector2:
	var info: Array = NODES[id]
	return area.position + area.size * Vector2(info[1], info[2])
