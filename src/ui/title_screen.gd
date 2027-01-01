extends CanvasLayer

## Presentation only. The owner either dismisses after committing a choice,
## or calls show_error() to unlock the same form, including the typed name.
signal chosen(slot: int, hero_name: String, replay: bool)

const Stage := preload("res://src/world/ash_stage.gd")
const UI := preload("res://src/ui/citadel_style.gd")
const Slot := EBTypes.EquipSlot
const PORTRAIT := {Slot.HELM: "hlm_warden", Slot.ARMOR: "arm_iron",
	Slot.WEAPON: "wpn_endless_blade", Slot.SHIELD: "shd_prime"}
const ROOMS := {
	"entry_gate": "城门", "courtyard": "雕像庭院", "balcony1": "庭院阳台",
	"dungeon_cells": "井底地牢", "long_bridge": "长桥", "staircase": "石梯",
	"balcony2": "石梯阳台", "elevator_room": "升降厅", "altar_room": "封印祭坛",
	"throne_room": "王座厅", "bell_walk": "东廊下层", "bell_stairs": "东廊钟楼",
	"cistern": "西渠", "choir": "无名者前庭", "vault_kuero": "灰烬封室",
	"vault_gortoel": "惊雷封室", "vault_ealoseum": "长夜封室", "vault_zero_mech": "灰钟机房",
}
enum Page { HOME, SLOTS, JOURNEY, NAME }

## The broken bell, its clapper a graver. Repeated at the ends of the
## selected line, so a keyboard selection doesn't depend on colour alone.
class Seal extends Control:
	func _draw() -> void:
		var gold := UI.BRASS
		var pale := UI.GOLD
		var dim := Color(gold, 0.54)
		for side in [-1.0, 1.0]:
			draw_set_transform(size * 0.5, 0, Vector2(side, 1))
			draw_arc(Vector2.ZERO, 45.0, -1.38, 1.42, 54, dim, 1.5, true)
			draw_arc(Vector2.ZERO, 39.0, -1.19, 0.22, 32, gold, 1.5, true)
			draw_polyline(PackedVector2Array([Vector2(6, -30), Vector2(15, -23),
				Vector2(20, 3), Vector2(32, 17), Vector2(8, 12)]), gold, 2.0, true)
			draw_colored_polygon(PackedVector2Array([Vector2(0, -67), Vector2(4, -51),
				Vector2(2, -19), Vector2(24, -12), Vector2(5, -11), Vector2(6, 29), Vector2(0, 65)]),
				pale if side < 0 else gold)
			draw_line(Vector2(54, 0), Vector2(142, 0), dim, 1.25, true)
			draw_colored_polygon(PackedVector2Array([Vector2(39, 0), Vector2(56, 3),
				Vector2(86, 0), Vector2(56, -3)]), gold)

class Choice extends Button:
	var label := ""
	var detail := ""
	var ordinal := ""
	var selected := false
	var active_touch := false
	var action: Callable

	func _draw() -> void:
		var mid := size * 0.5
		var color := UI.LOSS if disabled else (UI.GOLD if selected else UI.TEXT)
		var small := Stage.face()
		var serif := Stage.face(true)
		var row := not ordinal.is_empty()
		if row:
			draw_line(Vector2(54, size.y), Vector2(size.x - 54, size.y), UI.SEAM, 1.0)
		if selected:
			var wash := Color(UI.BRASS, 0.30 if (button_pressed or active_touch) else 0.155)
			for sign_x in [-1, 1]:
				draw_set_transform(mid, 0.0, Vector2(sign_x, 1))
				var h := mid.y - 3
				var w := mid.x
				draw_polygon(PackedVector2Array([Vector2(0,-h), Vector2(w,-h), Vector2(w,h), Vector2(0,h)]),
					PackedColorArray([wash, Color.TRANSPARENT, Color.TRANSPARENT, wash]))
				for y in [-h, h]:
					draw_colored_polygon(PackedVector2Array([Vector2(0,y-0.65), Vector2(w,y), Vector2(0,y+0.65)]), UI.BRASS)
				var point := Vector2(w - 43, 0)
				draw_colored_polygon(PackedVector2Array([Vector2(w - 78, 0), point + Vector2(0, 5),
					point + Vector2(11, 0), point - Vector2(0, 5)]), UI.GOLD)
			draw_set_transform(Vector2.ZERO)
		var px := 35 if row or not detail.is_empty() else 38
		var x := 206.0 if row else 0.0
		var align := HORIZONTAL_ALIGNMENT_LEFT if row else HORIZONTAL_ALIGNMENT_CENTER
		var base := mid.y + (px * 0.33 if detail.is_empty() else -7.0)
		if row:
			draw_string(serif, Vector2(89, mid.y + 12), ordinal, HORIZONTAL_ALIGNMENT_CENTER, 80, 35, UI.BRASS)
			draw_line(Vector2(182, mid.y - 24), Vector2(182, mid.y + 24), UI.SEAM, 1.4)
		draw_string(serif, Vector2(x, base), label, align, size.x - x - (80 if row else 0), px, color)
		if not detail.is_empty():
			var width := size.x - x - (72 if row else 154)
			var detail_px := clampi(floori(24.0 * width / maxf(1.0, small.get_string_size(detail, align, -1, 24).x)), 19, 24)
			draw_string(small, Vector2(x if row else 77.0, mid.y + 34), detail, align, width, detail_px,
				UI.TEXT if selected else UI.QUIET)

var _game: Node
var _stage: Stage
var _surface := Control.new()
var _logo := Control.new()
var _heading: Label
var _kicker: Label
var _hint: Label
var _warning: Label
var _editor := LineEdit.new()
var _choices: Array[Choice] = []
var _slots: Array[Dictionary] = []
var _costume := {}
var _page := Page.HOME
var _slot := 0
var _cursor := 0
var _finger := -1
var _touch: Choice
var _waiting := false
var _closed := false
var _clock := 0.0
var _distance := 0.0
var _keyboard := 0

func setup(game: Node) -> void:
	_game = game
	layer = 40
	_stage = Stage.new()
	add_child(_stage)
	_stage.setup(game, self)
	_stage.veil.set_shader_parameter("title", 1.0)
	_stage.veil.set_shader_parameter("fire", 1.04)
	var hero := _stage.hero
	hero.position = Vector3(1.22, 0, -7.4)
	hero.rotation.y = -0.68
	hero.armory_stance = true
	hero.show()
	_stage.light(_stage.key, hero.position + Vector3(-1.42, 2.1, 1.24), Stage.WARM, 3.3)
	_stage.light(_stage.edge, hero.position + Vector3(0.62, 2.39, -0.84), Stage.COLD, 4.3)
	_stage.light(_stage.fill, hero.position + Vector3(-0.97, 1.02, -1.03), UI.GOLD, 2.25)
	_build()
	_read_slots()
	_slot = clampi(game._active_slot, 0, EBSaveManager.MAX_SLOTS - 1)
	_page_to(Page.HOME)
	get_viewport().size_changed.connect(_fit)
	_process(0.0)

func _read_slots() -> void:
	var saves: EBSaveManager = _game.save_manager
	var before := saves.last_load_error
	var recovered := saves.recovered_backup
	_slots.clear()
	for i in EBSaveManager.MAX_SLOTS:
		var row := {"taken": saves.has_slot(i), "error": "", "name": "", "info": ""}
		if row.taken:
			var profile := saves.load_slot(i)
			row.error = saves.last_load_error
			if row.error.is_empty():
				row.name = normalized_name(profile.slot_name)
				row.gear = profile.equipped.duplicate()
				row.place = ROOMS.get(profile.castle_state.current_room, "城门")
				row.info = "Lv. %d   ·   第 %d 轮回   ·   %s" % [profile.level, profile.bloodline, row.place]
				if saves.recovered_backup:
					row.info += "   ·   来自备份"
		_slots.append(row)
	# Previewing the third slot must not change the live recovery banner.
	saves.last_load_error = before
	saves.recovered_backup = recovered

static func normalized_name(raw: String) -> String:
	# Only trim space separators: a pasted tab or newline must fail the
	# same validation as persistently stored names, even at the edges.
	var value := RegEx.create_from_string("^\\p{Zs}+|\\p{Zs}+$").sub(raw, "", true)
	if not EBProgression.valid_name(value) or RegEx.create_from_string("\\p{Cf}").search(value):
		return ""
	return value

func _build() -> void:
	_surface.theme = UI.theme()
	_surface.size = Vector2(800, 900)
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_surface)
	_logo.size = _surface.size
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.add_child(_logo)
	var crest := Seal.new()
	crest.size = Vector2(800, 140)
	crest.position.y = 49
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.add_child(crest)
	var title := _label(_logo, 175, 222, 151, Color.WHITE, true, 13)
	title.text = "永劫之刃"
	var leaf := ShaderMaterial.new()
	leaf.shader = preload("res://src/ui/inscription.gdshader")
	leaf.set_shader_parameter("iron", EBMaterialsLib._load_tex("metal_plate_02_diff.jpg"))
	title.material = leaf
	title.add_theme_color_override("font_shadow_color", Color("#3b210e"))
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.add_theme_constant_override("shadow_offset_x", 1)
	_label(_logo, 392, 51, 28, UI.BRASS, true, 15).text = "ENDLESS BLADE"
	_kicker = _label(_surface, 66, 52, 26, UI.BRASS, false, 4)
	_heading = _label(_surface, 112, 116, 65, UI.TEXT, true)
	_hint = _label(_surface, 225, 56, 26, UI.QUIET)
	_warning = _label(_surface, 837, 63, 24, UI.LOSS)
	_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_editor.position = Vector2(65, 314)
	_editor.size = Vector2(670, 106)
	_editor.placeholder_text = "输入名字"
	_editor.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_editor.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	_editor.virtual_keyboard_show_on_focus = true
	_editor.clear_button_enabled = true
	# Keep IME editing native, including candidate position and composition.
	_editor.add_theme_font_override("font", Stage.face())
	_editor.add_theme_font_size_override("font_size", 41)
	_editor.add_theme_stylebox_override("normal", UI.rule(Color("#131a2182"), UI.SEAM, 15))
	_editor.add_theme_stylebox_override("focus", UI.rule(Color.TRANSPARENT, UI.GOLD, 15, SIDE_BOTTOM, 2))
	_editor.add_theme_color_override("caret_color", UI.GOLD)
	_editor.add_theme_color_override("font_placeholder_color", UI.QUIET)
	_editor.text_submitted.connect(func(_text: String): _commit(false))
	_editor.text_changed.connect(func(_text: String): _warning.text = "")
	_surface.add_child(_editor)

func _label(parent: Control, y: float, height: float, px: int, color: Color, serif := false, tracking := 0) -> Label:
	var label := Label.new()
	label.position.y = y
	label.size = Vector2(800, height)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	var face := FontVariation.new()
	face.base_font = Stage.face(serif)
	face.spacing_glyph = tracking
	label.add_theme_font_override("font", face)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _row(y: int, label: String, action: Callable, detail := "", ordinal := "") -> void:
	var button := Choice.new()
	button.label = label
	button.detail = detail
	button.ordinal = ordinal
	button.accessibility_name = label + " " + detail
	button.action = action
	button.disabled = not action.is_valid()
	button.size = Vector2(800 if ordinal else 600, 133 if ordinal else 99)
	button.position = Vector2((800 - button.size.x) * 0.5, y)
	button.flat = true
	var blank := StyleBoxEmpty.new()
	for state in ["normal", "pressed", "focus", "hover", "disabled"]:
		button.add_theme_stylebox_override(state, blank)
	var index := _choices.size()
	if not button.disabled:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.mouse_entered.connect(_select.bind(index))
		button.focus_entered.connect(_select.bind(index))
		button.pressed.connect(_activate.bind(index))
	_surface.add_child(button)
	_choices.append(button)

func _page_to(page: Page) -> void:
	_clear_touch()
	for b in _choices:
		b.hide()
		b.queue_free()
	_choices.clear()
	var backwards := page < _page
	_page = page
	_cursor = -1
	_logo.visible = page == Page.HOME
	_editor.visible = page == Page.NAME
	_warning.text = ""
	_hint.text = ""
	_warning.position.y = 837 if page != Page.NAME else 435
	var row := _slots[_slot]
	# The home image is key art. Once opened, a character should actually
	# be wearing this slot's equipment, not the active character's gear.
	var gear := PORTRAIT
	if page in [Page.JOURNEY, Page.NAME]:
		gear = row.gear if row.taken else EBItemCatalog.starter_loadout()
	if gear != _costume:
		_costume = gear
		_stage.hero.apply_player_loadout(gear)
		_stage.hero.advance_pose(0.28)
	match page:
		Page.HOME:
			if not row.name.is_empty():
				_row(510, "继续旅程", _commit.bind(false), row.name + "   ·   " + row.place)
				_row(617, "选择存档", _page_to.bind(Page.SLOTS))
				_row(724, "重看序章", _commit.bind(true))
			else:
				_row(588, "选择存档" if row.taken else "开始旅程", _page_to.bind(Page.SLOTS))
		Page.SLOTS:
			_kicker.text = "永劫之刃"
			_heading.text = "选择存档"
			for i in _slots.size():
				var slot := _slots[i]
				var name_text: String = "新建角色" if not slot.taken else (slot.name if slot.name else "尚未命名")
				var tag := ["I", "II", "III"][i] as String
				if slot.error:
					_row(255 + i * 133, "存档已锁定", Callable(), "无法读取，已保护原存档", tag)
				else:
					_row(255 + i * 133, name_text, _open_slot.bind(i), slot.info, tag)
			_row(707, "返回", _back)
		Page.JOURNEY:
			_kicker.text = "存档 %d" % (_slot + 1)
			_heading.text = row.name
			_hint.text = row.info
			_row(334, "继续旅程", _commit.bind(false))
			_row(440, "重看序章", _commit.bind(true))
			_row(546, "更改名字", _page_to.bind(Page.NAME))
			_row(707, "返回", _back)
		Page.NAME:
			_kicker.text = "存档 %d" % (_slot + 1)
			_heading.text = "更改名字" if row.taken else "刻下名字"
			_hint.text = "1 至 12 个字符"
			_editor.text = row.name
			_row(522, "更名并继续" if row.taken else "确认启程", _commit.bind(false))
			_row(635, "返回", _back)
			_edit()
	_select(_slot if page == Page.SLOTS and not _choices[_slot].disabled else 0)
	if _cursor == -1:
		_step(1)
	_fit()
	if _clock > 0.0:
		_sound("back" if backwards else "open")

func _open_slot(index: int) -> void:
	if _waiting or _closed or index < 0 or index >= _slots.size() or _slots[index].error:
		return
	_slot = index
	_page_to(Page.NAME if _slots[index].name.is_empty() else Page.JOURNEY)

func _back() -> void:
	match _page:
		Page.NAME:
			_page_to(Page.SLOTS if _slots[_slot].name.is_empty() else Page.JOURNEY)
		Page.JOURNEY:
			_page_to(Page.SLOTS)
		Page.SLOTS:
			_slot = clampi(_game._active_slot, 0, EBSaveManager.MAX_SLOTS - 1)
			_page_to(Page.HOME)

func _edit() -> void:
	_editor.grab_focus()
	_editor.edit()
	_editor.select_all()

func _commit(replay: bool) -> void:
	if _closed or _waiting or _slots[_slot].error:
		return
	if _page == Page.NAME and _editor.has_ime_text():
		_editor.apply_ime()
		return
	var value := normalized_name(_editor.text if _page == Page.NAME else _slots[_slot].name)
	if value.is_empty():
		_warning.text = "请用 1 至 12 个字符，不含控制符和标记"
		_sound("deny")
		_editor.grab_focus()
		_editor.edit()
		return
	_waiting = true
	_sound("confirm")
	chosen.emit(_slot, value, replay)

func show_error(message: String) -> void:
	if _closed:
		return
	_waiting = false
	var previous := _slots[_slot]
	_read_slots()
	if _slots[_slot].error or _slots[_slot].taken != previous.taken or _slots[_slot].name != previous.name:
		_page_to(Page.SLOTS)
	_warning.text = message
	_sound("deny")

func dismiss() -> void:
	if _closed:
		return
	_closed = true
	set_process(false)
	set_process_input(false)
	_clear_touch()
	if _editor.has_focus():
		_editor.release_focus()
	hide()
	_stage.release()

func _fit() -> void:
	var safe := Stage.safe_rect(get_viewport())
	var k := minf(safe.size.y / 996.0, safe.size.x / 1580.0)
	var center := safe.position + safe.size * Vector2(0.267, 0.5)
	var compact := _page == Page.NAME and _keyboard > 0
	_heading.visible = _page != Page.HOME and not compact
	_kicker.visible = _heading.visible
	_hint.position.y = 247 if compact else 225
	if compact:
		var keyboard_y := get_viewport().get_visible_rect().size.y * (1.0 - float(_keyboard) / maxf(1, DisplayServer.window_get_size().y))
		# Keep the field and submit/back buttons above a software keyboard.
		k = minf(k, (keyboard_y - safe.position.y) / 530.0)
		center.y = safe.position.y + (keyboard_y - safe.position.y) * 0.5 - 58 * k
	_surface.scale = Vector2.ONE * maxf(0.1, k)
	_surface.position = (center - _surface.size * _surface.scale * 0.5).round()

func _process(delta: float) -> void:
	if not _stage or _closed:
		return
	if OS.has_feature("mobile"):
		var height := DisplayServer.virtual_keyboard_get_height()
		if _keyboard != height:
			_keyboard = height
			_fit()
	_clock += delta
	_distance = move_toward(_distance, 0.0 if _page == Page.HOME else 1.0, delta * 1.25)
	var drift := sin(_clock * 0.27)
	var pull := smoothstep(0.0, 1.0, _distance)
	var actor := _stage.hero.position
	var tablet := 1.0 - smoothstep(1.20, 1.77, get_viewport().get_visible_rect().size.aspect())
	var edge := lerpf(0.785 + 0.023 * tablet, 0.745, pull)
	var flame := 3.3 + 0.18 * sin(_clock * 3.03) + 0.13 * sin(_clock * 5.8)
	_stage.key.light_energy = flame * (0.65 if _costume[Slot.ARMOR] == "arm_leather" else 1.0)
	_stage.frame(actor + Vector3(-0.14 + 0.06 * drift - 0.52 * pull, 1.37 - 0.24 * pull, 2.14 + 1.34 * pull + 0.88 * tablet),
		actor + Vector3(-0.06, 1.45 - pull * 0.46, 0.0), 33.0 + pull * 9.0, edge, 0.16)

func _sound(cue: String) -> void:
	if _game.sfx and _game.sfx.has_method("play_ui"):
		_game.sfx.call("play_ui", cue)

func _select(index: int) -> void:
	if _waiting or _closed or _cursor == index or _choices[index].disabled:
		return
	if _cursor >= 0:
		_sound("select")
	_cursor = index
	for i in _choices.size():
		_choices[i].selected = i == index
		_choices[i].queue_redraw()

func _step(direction: int) -> void:
	for step in _choices.size():
		var index := posmod(_cursor + (step + 1) * direction, _choices.size())
		if not _choices[index].disabled:
			_select(index)
			_choices[index].grab_focus()
			return

func _activate(index: int) -> void:
	if not _closed and not _waiting and not _choices[index].disabled:
		_choices[index].action.call()

func _clear_touch() -> void:
	if _touch:
		_touch.active_touch = false
		_touch.queue_redraw()
	_touch = null
	_finger = -1

func _input(event: InputEvent) -> void:
	if _closed or not _game:
		return
	if _waiting:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag and event.index == _finger:
		if _touch and not _touch.get_global_rect().has_point(event.position):
			_clear_touch()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		# The project disables mouse emulation. A second finger or a drag
		# outside the original row must never confirm another slot.
		if event.pressed and _finger < 0:
			if _editor.visible and _editor.get_global_rect().has_point(event.position):
				if not _editor.has_focus():
					_edit()
				return
			for i in _choices.size():
				var button := _choices[i]
				if not button.disabled and button.get_global_rect().has_point(event.position):
					_finger = event.index
					_touch = button
					_touch.active_touch = true
					_touch.queue_redraw()
					_select(i)
					break
		elif not event.pressed and event.index == _finger and _touch:
			var index := _choices.find(_touch)
			var accept: bool = not event.canceled and _touch.get_global_rect().has_point(event.position)
			_clear_touch()
			if accept:
				_activate(index)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if _editor.has_focus() and _editor.has_ime_text():
			if event.keycode == KEY_ESCAPE:
				_editor.cancel_ime()
				get_viewport().set_input_as_handled()
			return
		match event.keycode:
			KEY_ESCAPE:
				_back()
			KEY_TAB, KEY_UP, KEY_DOWN:
				var dir := -1 if event.keycode == KEY_UP or event.shift_pressed else 1
				if _editor.has_focus():
					_choices[0 if dir > 0 else -1].grab_focus()
				elif _editor.visible and (_cursor + dir < 0 or _cursor + dir == _choices.size()):
					_edit()
				else:
					_step(dir)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if _editor.has_focus():
					return
				_activate(_cursor)
			_:
				return
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_touch()
