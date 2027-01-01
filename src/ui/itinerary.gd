extends HBoxContainer

## The chart is a signpost, not a fast-travel menu. Highlight the road
## the character is actually standing on, including reverse approaches.
const UI := preload("res://src/ui/citadel_style.gd")
const ROOMS := {
	"entry_gate": ["城门", 0.48, 0.87],
	"courtyard": ["雕像庭院", 0.665, 0.687],
	"dungeon_cells": ["井底地牢", 0.339, 0.649],
	"cistern": ["西渠", 0.12, 0.467],
	"long_bridge": ["长桥", 0.57, 0.51],
	"bell_walk": ["东廊钟楼", 0.868, 0.506],
	"staircase": ["石梯", 0.722, 0.344],
	"elevator_room": ["升降厅", 0.45, 0.279],
	"throne_room": ["王座厅", 0.739, 0.102],
	"altar_room": ["封印祭坛", 0.208, 0.117],
}
const PATHS := [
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
var _choices := {}
var _sky: Texture2D

func setup(menu: EBArmoryMenu, p: EBProgression) -> void:
	_owner_menu = menu
	_hero = p
	_sky = load("res://assets/ui/overlook.webp")
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 50)
	var left := menu._column(self, 56, 14)
	left.add_child(menu._label("灰钟城", 42, UI.GOLD))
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
	_text(_hero.slot_name, 40, UI.GOLD)
	_text(objective(_hero), 26)
	_text("东廊钟楼直通石梯。井下西渠有两条捷径：南侧矿道返回城门，北侧升梯通往大厅。", 23, UI.QUIET)
	_details.add_child(HSeparator.new())
	var lines := PackedStringArray()
	for key in _hero.deathless_killed:
		var name_zh: String = EBEnemyCatalog.CUSTODIANS[key].name
		lines.append(name_zh + ("  已破" if _hero.deathless_killed[key] else "  封存"))
	_text("   /   ".join(lines), 22, UI.GOLD)
	_text("三印齐开后，机房内两战连续进行，生命与盾防不会回复。", 22, UI.QUIET)
	_details.add_child(HSeparator.new())
	var row := _owner_menu._row(_details, 12)
	_choice(row, "training", "重练攻防")
	_choice(row, "intro", "重看序章")
	_choice(row, "title", "标题与更名")
	var actions := _owner_menu._row(_details, 12)
	var mode := "return" if _hero.is_negative_bloodline() else "shadow"
	_choice(actions, mode, ACTIONS[mode][0])
	_choice(actions, "plus", ACTIONS.plus[0], UI.PRIMARY).disabled = not _hero.names_restored or _hero.is_negative_bloodline()
	if _hero.is_negative_bloodline():
		_text("借装锁定。到达负十轮可永久购买暗黑装备。", 22, UI.QUIET)
	elif not _hero.names_restored:
		_text("解放灰钟后可开启 NG+，进入前需要确认。", 22, UI.QUIET)

func _choose(id: String) -> void:
	if not is_visible_in_tree() or _owner_menu._active_tab != "journey":
		return
	if id == "cancel" or ACTIONS.has(id):
		_confirm = "" if id == "cancel" else id
		_page()
	elif id != "commit" or ACTIONS.has(_confirm):
		_owner_menu.journey_requested.emit(_confirm if id == "commit" else id)

static func objective(p: EBProgression) -> String:
	if p.is_negative_bloodline():
		return "逆行至第 %d 轮。战败不会再深入，击败不死之王才能前行。" % p.bloodline if p.bloodline > -10 else "已至负十轮。回到正轮回可换下借装，购买暗黑套装。"
	if p.names_restored:
		return "钟声已止，阿禾记起了回家的路。你还可以留在这座城里。"
	if p.castle_state.altar_unlocked:
		return "前庭最右的门已开。迎战零号机甲与刻名人。" if p.all_deathless_defeated() else "穿过祭坛后的拱门，按自己的顺序解除三道封印。"
	if p.has_endless_blade() or p.can_forge_blade():
		return "到升降厅左侧下行，在祭坛唤醒永劫之刃。"
	if p.is_item_purchasable("wpn_endless_blade"):
		var missing := []
		for key in ["enc_bell_high", "enc_cistern"]:
			if key not in p.castle_state.defeated_rooms:
				missing.append("钟楼" if key == "enc_bell_high" else "西渠")
		if p.blade_forged:
			return "永劫之刃可在铁匠铺购回。带它去封印祭坛。"
		return "铁匠铺已开放永劫之刃。也可在本轮攻下%s，带两块铭铁去祭坛铸剑。" % "和".join(missing)
	if p.pledged:
		return "你替王守了一夜钟。阿禾的名字仍被囚禁。重返王座，打破誓约。"
	if "enc_dark_knight" in p.castle_state.defeated_rooms:
		return "守门人留下一把刻刀。它的背面，刻着妹妹阿禾的名字。去问王。"
	return "找回妹妹阿禾的名字。走长桥或下井，抵达升降厅，再向王座进发。"

func _draw_chart() -> void:
	var area := Rect2(Vector2.ZERO, _chart.size)
	var crop := _sky.get_size()
	crop.x = minf(crop.x, _chart.size.aspect() * crop.y)
	_chart.draw_texture_rect_region(_sky, area, Rect2((_sky.get_size() - crop) * 0.5, crop), Color("#8c9bae59"))
	# A brass compass scribed into the stone behind the branching roads.
	var pivot := area.get_center()
	var radius := area.size.y * 0.436
	for r: float in [0.96, 1.0]:
		_chart.draw_arc(pivot, r * radius, 0, TAU, 144, Color("#ad926534"), 1.2, true)
	for i in 96:
		var dir := Vector2.UP.rotated(i * TAU / 96)
		var inner := 0.89 if i % 12 == 0 else 0.96 if i % 4 == 0 else 0.986
		_chart.draw_line(pivot + dir * radius * inner, pivot + dir * radius, Color("#dab5775c"), 1.6, true)
	var room: String = _hero.castle_state.current_room
	var current: String = "altar_room" if room.begins_with("vault_") else ALIASES.get(room, room)
	var points := {}
	for id in ROOMS:
		points[id] = _chart.size * Vector2(ROOMS[id][1], ROOMS[id][2])
	var cleared: Array = _hero.castle_state.defeated_rooms
	for path in PATHS:
		var a: Vector2 = points[path[0]]
		var b: Vector2 = points[path[1]]
		var open: bool = path[2] == "" or path[2] in cleared
		if path[2] == "enc_dungeon_2":
			open = open and "enc_dungeon_1" in cleared
		var offset := Vector2.ZERO
		if path[2] == "enc_sluice":
			offset = Vector2(-0.15, 0.09) * area.size
		elif path[2] == "enc_cistern":
			offset = Vector2(-0.046, -0.082) * area.size
		elif path[2] == "gate_gallery":
			offset = Vector2(0.056, 0.005) * area.size
		var midpoint := (a + b) * 0.5 + offset
		var color := UI.BRASS if open else Color("#acb7c0")
		for leg in [[a, midpoint], [midpoint, b]]:
			if open:
				_chart.draw_line(leg[0], leg[1], color, 3.0, true)
			else:
				_chart.draw_dashed_line(leg[0], leg[1], color, 2.0, 12)
		if path[2] in ["enc_sluice", "enc_dungeon_2"] or path[1] == "dungeon_cells":
			var arrow := midpoint.lerp(b, 0.21)
			var forward := midpoint.direction_to(b)
			for side: float in [-1.0, 1.0]:
				_chart.draw_line(arrow, arrow - forward.rotated(side * 0.55) * 14, color, 3.0, true)
	var font := _chart.get_theme_font(&"font", UI.HEADING)
	for id in points:
		var pt: Vector2 = points[id]
		var color := UI.ICE if current == id else UI.GOLD
		_chart.draw_circle(pt, 17, UI.NIGHT, true, -1, true)
		_chart.draw_circle(pt, 15, color, false, 1.3, true)
		if current == id:
			_chart.draw_circle(pt, 28, Color(UI.ICE, 0.19), true, -1, true)
			_chart.draw_circle(pt, 24, UI.ICE, false, 2.5, true)
		var dx := Vector2.RIGHT * 6.7
		var dy := Vector2.DOWN * 11
		_chart.draw_colored_polygon(PackedVector2Array([pt - dy, pt + dx, pt + dy, pt - dx]), color)
		var label: String = ROOMS[id][0]
		var px := 29 if current == id else 26
		var size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
		var at := pt + Vector2(-size.x * 0.5, 53 if current == id else 48)
		_chart.draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 9, UI.NIGHT)
		_chart.draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color if current == id else UI.TEXT)
