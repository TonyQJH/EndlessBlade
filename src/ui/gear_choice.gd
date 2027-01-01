extends Button

## A gallery tile and a text row are the same button. Switching views must
## not disconnect the active touch, change its item ID or lose focus.
const UI := preload("res://src/ui/citadel_style.gd")
const Art := preload("res://src/ui/gear_art.gd")
const Readout := preload("res://src/ui/gear_readout.gd")
const Glyph := preload("res://src/ui/effect_glyph.gd")

var _icon: TextureRect
var _title := Label.new()
var _detail := Label.new()
var _rarity: Label
var _marks := HBoxContainer.new()
var _ticket := HBoxContainer.new()
var _coin := UI.stamp(UI.Mark.COIN, 23, Color.WHITE)
var _badge := Label.new()
var _listed := false
var _highlight: Tween

func _init(item: Dictionary) -> void:
	toggle_mode = true
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_icon = Art.thumbnail(item.id, 0)
	_icon.self_modulate = Color(1.24, 1.24, 1.22)
	_title.text = item.name_zh
	_detail.text = Readout.summary(item)
	_title.add_theme_font_size_override("font_size", 25)
	_detail.add_theme_font_size_override("font_size", 21)
	_detail.add_theme_color_override("font_color", UI.QUIET)
	tooltip_text = (_title.text + "\n" + _detail.text).strip_edges()
	_marks.add_theme_constant_override("separation", 2)
	if item.element != EBTypes.Element.NONE:
		_marks.add_child(Glyph.new(Glyph.Kind.ELEMENT, item.element, 24))
	for el in item.resistances:
		_marks.add_child(Glyph.new(Glyph.Kind.ELEMENT, el, 24))
	for spell in item.spells:
		_marks.add_child(Glyph.new(Glyph.Kind.RUNE, spell.id, 24))
	for key in item.bonuses:
		var mark := Glyph.new(Glyph.Kind.BONUS, key, 24)
		mark.accessibility_name = Readout.BONUS_NAMES[key]
		_marks.add_child(mark)
	_ticket.add_theme_constant_override("separation", 7)
	_ticket.add_child(_coin)
	_ticket.add_child(_badge)
	_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge.mouse_filter = MOUSE_FILTER_IGNORE
	_badge.add_theme_font_size_override("font_size", 22)
	for node: Control in [_icon, _title, _detail, _marks, _ticket]:
		node.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(node)
	if item.has("rarity"):
		_rarity = Label.new()
		_rarity.text = item.rarity_label
		_rarity.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_rarity.mouse_filter = MOUSE_FILTER_IGNORE
		_rarity.add_theme_font_size_override("font_size", 19)
		_rarity.add_theme_color_override("font_color", Readout.RARITY_INK[item.rarity])
		add_child(_rarity)
		tooltip_text += "\n" + Readout.rarity_hint(item)
	resized.connect(_arrange)
	mouse_entered.connect(_lift.bind(true))
	mouse_exited.connect(_lift.bind(false))

func _lift(hovered: bool) -> void:
	if _highlight:
		_highlight.kill()
	_highlight = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_highlight.tween_property(_icon, "scale", Vector2.ONE * (1.055 if hovered else 1.0), 0.13)

func set_view(listed: bool, height: float) -> void:
	_listed = listed
	custom_minimum_size.y = height
	theme_type_variation = UI.ENTRY if listed else UI.RELIC
	_title.visible = listed
	_detail.visible = listed
	_arrange()

func _arrange() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	var w := size.x
	var h := size.y
	if _listed:
		_place(_icon, 18, 4, 82, h - 8)
		_place(_title, 114, h * 0.5 - 38, w - 262, 36)
		_place(_detail, 114, h * 0.5, w - 250, 32)
		_ticket.alignment = BoxContainer.ALIGNMENT_END
		var reserve := _ticket.get_combined_minimum_size().x
		if _rarity:
			reserve = _rarity.get_minimum_size().x
			_place(_rarity, w - 18 - reserve, h * 0.5 - 38, reserve, 36)
			_place(_ticket, w - 140, h * 0.5, 122, 32)
		else:
			_place(_ticket, w - 140, 0, 122, h)
		_marks.alignment = BoxContainer.ALIGNMENT_BEGIN
		_place(_marks, _title.position.x + _title.get_minimum_size().x + 8, h * 0.5 - 31, 0, 26)
		_marks.visible = _marks.position.x + _marks.get_combined_minimum_size().x + 8 < w - reserve - 18
	else:
		# A quiet maker's line above the weapon leaves the effect glyph in
		# its own corner and the entire lower strip for price or ownership.
		var top := 34 if _rarity else 9
		if _rarity:
			_place(_rarity, 12, 8, w - 54, 26)
		_place(_icon, 9, top, w - 18, h - top - 42)
		_ticket.alignment = BoxContainer.ALIGNMENT_CENTER
		_place(_ticket, 0, h - 42, w, 35)
		# The ring itself already shows one coloured stone for each spell.
		_marks.visible = _marks.get_child_count() == 1
		_marks.alignment = BoxContainer.ALIGNMENT_END
		if _rarity:
			_place(_marks, w - 35, 10, 24, 24)
		else:
			_place(_marks, 10, 11, w - 21, 24)
	_icon.pivot_offset = _icon.size * 0.5

func _place(control: Control, x: float, y: float, w: float, h: float) -> void:
	control.position = Vector2(x, y).round()
	control.size = Vector2(maxf(0, w), maxf(0, h)).floor()

func update_state(profile: EBProgression, id: String, equipped: bool, store: bool) -> void:
	var ink := UI.QUIET
	var item := EBItemCatalog.get_item(id)
	_coin.hide()
	if profile.owned_items.has(id):
		_badge.text = "已装备" if equipped else ("已拥有" if store else "")
		ink = UI.GOLD if equipped else UI.GAIN
		if profile.is_mastered(id):
			_badge.text = "已精通" if not equipped else "已装备"
		elif not store and not equipped:
			_badge.text = "精通 %d%%" % floori(100.0 * int(profile.item_xp.get(id, 0)) / profile.required_mastery_xp(id))
			ink = UI.QUIET
	elif not profile.is_item_purchasable(id):
		_badge.text = "临时装备" if equipped else ("未解锁" if item.unlock == "god_king" else "仅预览")
	else:
		_coin.show()
		_badge.text = UI.number(item.cost)
		ink = UI.GOLD if profile.gold >= item.cost else Color("#cca396")
	_badge.add_theme_color_override("font_color", ink)
	accessibility_name = tooltip_text + " " + _badge.text + (" G" if _coin.visible else "")
