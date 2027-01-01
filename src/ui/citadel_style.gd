extends RefCounted

## One native theme for the full-screen workshop and the in-world overlays.
## Brass marks a decision or selection. Damage, wards and elemental colours
## retain their gameplay meanings.
const NIGHT := Color("#080f16")
const INK := Color("#101922")
const STEEL := Color("#1e2e3a")
const SEAM := Color("#988e7752")
const BRASS := Color("#cda565")
const GOLD := Color("#f2d197")
const TEXT := Color("#f7f1e3")
const QUIET := Color("#aeb9c2")
const DANGER := Color("#542c29")
const LOSS := Color("#f49a80")
const GAIN := Color("#8edcc1")
const ICE := Color("#afddf2")

const ACTION := &"CitadelAction"
const PRIMARY := &"CitadelPrimary"
const RISK := &"CitadelRisk"
const TAB := &"CitadelTab"
const FILTER := &"CitadelFilter"
const ENTRY := &"CitadelEntry"
const SLOT := &"CitadelSlot"
const RELIC := &"CitadelRelic"
const LINK := &"CitadelLink"
const HEADING := &"CitadelHeading"

enum Mark { SWORD, SHIELD, HELM, ARMOR, RING, HEART, MAGIC, COIN, FLASK, BAG, ANVIL, LIST, GRID, EXPAND, RESTORE, TURN, SWAP, CROSS }
const ATTRIBUTES := {"attack": Mark.SWORD, "shield": Mark.SHIELD, "max_hp": Mark.HEART, "magic": Mark.MAGIC}
const BRIGHT := Rect2(0, 0, 384, 96)
const DARK := Rect2(0, 96, 384, 96)
const SWEEP := Rect2(0, 192, 384, 96)
const EDGE := Rect2(0, 288, 384, 96)
const WELL := Rect2(384, 0, 192, 192)
const SELECTED := Rect2(576, 0, 192, 192)
const SHEET := Rect2(384, 192, 384, 192)

static var _theme: Theme
static var _marks: Dictionary[int, AtlasTexture] = {}

static func mark(index: int) -> AtlasTexture:
	if not _marks.has(index):
		var icon := AtlasTexture.new()
		icon.atlas = load("res://assets/ui/smith-marks.svg")
		@warning_ignore("integer_division")
		icon.region = Rect2((index % 6) * 128, (index / 6) * 128, 128, 128)
		icon.filter_clip = true
		_marks[index] = icon
	return _marks[index]

static func stamp(index: int, extent: int, ink := GOLD) -> TextureRect:
	var image := TextureRect.new()
	image.texture = mark(index)
	image.custom_minimum_size = Vector2.ONE * extent
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.self_modulate = ink
	return image

static func set_icon(target: Button, index: int, extent: int) -> void:
	target.icon = mark(index)
	target.expand_icon = true
	target.add_theme_constant_override("icon_max_width", extent)
	target.add_theme_constant_override("h_separation", 10)

static func number(value: int) -> String:
	var text := str(absi(value))
	for i in range(text.length() - 3, 0, -3):
		text = text.insert(i, ",")
	return ("-" if value < 0 else "") + text

## Godot only traverses neighbours once a control owns focus. Don't paint
## a keyboard cursor for touch players; start on the first actual Tab.
class FocusPanel:
	extends PanelContainer
	var entry: Button

	func _input(event: InputEvent) -> void:
		if not (event is InputEventKey and event.pressed and event.keycode == KEY_TAB and is_visible_in_tree()):
			return
		var current := get_viewport().gui_get_focus_owner()
		if current and is_ancestor_of(current):
			return
		var target := entry
		if not target:
			for button: Button in find_children("*", "Button", true, false):
				if button.disabled or not button.is_visible_in_tree():
					continue
				if not target or button.theme_type_variation == PRIMARY:
					target = button
				if target.theme_type_variation == PRIMARY:
					break
		if target:
			target.grab_focus()
			get_viewport().set_input_as_handled()

static func box(fill: Color, pad := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_content_margin_all(pad)
	return style

static func rule(fill: Color, line: Color, pad := 0, side := SIDE_BOTTOM, width := 1) -> StyleBoxFlat:
	var style := box(fill, pad)
	style.border_color = line
	style.set_border_width(side, width)
	return style

static func field(fill := STEEL, line := SEAM, pad := 10) -> StyleBoxFlat:
	var style := box(fill, pad)
	style.border_color = line
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	return style

## Fixed corners, stretchable centre. Keep content margins independent of the
## decoration: a pressed button must never move its text or hit rectangle.
static func inlay(region: Rect2, pad := 10, tint := Color.WHITE, corner := 24) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load("res://assets/ui/inlay.svg")
	style.region_rect = region
	style.modulate_color = tint
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, corner)
	style.set_content_margin_all(pad)
	return style

static func sheet(padding := 38) -> StyleBoxTexture:
	return inlay(SHEET, padding, Color.WHITE, 48)

static func button(text: String, minimum: Vector2, role := ACTION) -> Button:
	var control := Button.new()
	control.text = text
	control.custom_minimum_size = minimum
	control.theme_type_variation = role
	control.toggle_mode = role in [TAB, FILTER, ENTRY, SLOT, RELIC]
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return control

static func theme() -> Theme:
	if _theme:
		return _theme
	# File loads, not preloads: a clean project scans scripts before fonts.
	_theme = Theme.new()
	_theme.default_font = load("res://assets/ui/citadel-sc.ttf")
	_theme.default_font_size = 23
	var serif: Font = load("res://assets/ui/citadel-serif-sc.ttf")
	_theme.set_type_variation(HEADING, &"Label")
	_theme.set_font(&"font", HEADING, serif)
	_theme.set_color(&"font_color", &"Label", TEXT)
	for role in [ACTION, PRIMARY, RISK, TAB, FILTER, ENTRY, SLOT, RELIC, LINK]:
		_button_theme(role)
	for role in [TAB, PRIMARY, SLOT]:
		_theme.set_font(&"font", role, serif)
	for part in [&"grabber", &"grabber_highlight", &"grabber_pressed"]:
		var handle := box(Color("#b79e70") if part == &"grabber" else GOLD, 3)
		_theme.set_stylebox(part, &"VScrollBar", handle)
	_theme.set_stylebox(&"scroll", &"VScrollBar", box(Color("#b6a07817"), 3))
	_theme.set_stylebox(&"scroll_focus", &"VScrollBar", box(SEAM, 3))
	_theme.set_stylebox(&"panel", &"PopupMenu", field(INK, Color("#665a46"), 10))
	_theme.set_stylebox(&"hover", &"PopupMenu", rule(Color("#3b3326"), BRASS, 6, SIDE_LEFT, 4))
	_theme.set_color(&"font_color", &"PopupMenu", TEXT)
	_theme.set_color(&"font_hover_color", &"PopupMenu", GOLD)
	_theme.set_stylebox(&"normal", &"LineEdit", field(NIGHT))
	_theme.set_stylebox(&"focus", &"LineEdit", field(Color.TRANSPARENT, BRASS))
	_theme.set_color(&"font_color", &"LineEdit", TEXT)
	_theme.set_stylebox(&"separator", &"HSeparator", rule(Color.TRANSPARENT, SEAM))
	return _theme

static func _button_theme(role: StringName) -> void:
	_theme.set_type_variation(role, &"Button")
	var normal: StyleBox = inlay(DARK)
	var hover: StyleBox = inlay(DARK, 10, Color(1.85, 1.65, 1.34))
	var pressed: StyleBox = inlay(DARK, 10, Color(1.35, 1.45, 1.63))
	var disabled: StyleBox = inlay(DARK, 10, Color(0.86, 0.9, 0.94, 0.52))
	var text := TEXT
	var active := GOLD
	var hot := Color.WHITE
	var px := 24
	match role:
		PRIMARY:
			normal = inlay(BRIGHT)
			hover = inlay(BRIGHT, 10, Color(1.12, 1.14, 1.21))
			pressed = inlay(BRIGHT, 10, Color(0.88, 0.83, 0.78))
			text = Color("#21190e")
			active = text
			hot = text
			px = 28
		RISK:
			normal = inlay(DARK, 10, Color(1.33, 0.68, 0.55))
			hover = inlay(DARK, 10, Color(2.2, 1.1, 0.9))
			pressed = inlay(DARK, 10, Color(2.0, 0.75, 0.55))
			text = LOSS
			active = TEXT
		TAB, FILTER, SLOT:
			normal = box(Color.TRANSPARENT, 5)
			hover = inlay(EDGE, 5, Color(0.9, 0.91, 1.0, 0.45))
			pressed = normal if role == TAB else inlay(EDGE, 5)
			disabled = normal
			text = Color("#c3c7c7") if role == TAB else QUIET
			px = 28 if role == TAB else 23
		ENTRY:
			normal = rule(Color.TRANSPARENT, Color("#bbccd11b"))
			hover = inlay(SWEEP, 0, Color(0.74, 0.95, 1.0, 0.52))
			pressed = inlay(SWEEP, 0)
			for style in [normal, hover, pressed]:
				style.content_margin_left = 20
				style.content_margin_right = 12
			disabled = normal
		RELIC:
			normal = inlay(WELL, 0)
			hover = inlay(WELL, 0, Color(1.52, 1.49, 1.38))
			pressed = inlay(SELECTED, 0)
			disabled = normal
		LINK:
			normal = box(Color.TRANSPARENT, 6)
			hover = rule(Color("#ffffff0b"), BRASS, 6)
			pressed = rule(Color("#e9be761a"), GOLD, 6)
			disabled = normal
			text = GOLD
	var focus := field(Color.TRANSPARENT, Color("#ffdf9e"), 0)
	focus.set_border_width_all(2)
	if role == PRIMARY:
		# Leave a dark keyline visible even on the light brass fill.
		focus.set_expand_margin_all(-5)
		focus.border_color = Color("#39301d")
	var styles := {&"normal": normal, &"hover": hover, &"pressed": pressed,
		&"hover_pressed": pressed, &"disabled": disabled, &"focus": focus}
	for state in styles:
		_theme.set_stylebox(state, role, styles[state])
	_theme.set_font_size(&"font_size", role, px)
	_theme.set_color(&"font_color", role, text)
	_theme.set_color(&"font_focus_color", role, text)
	_theme.set_color(&"font_hover_color", role, hot)
	_theme.set_color(&"font_pressed_color", role, active)
	_theme.set_color(&"font_hover_pressed_color", role, active)
	_theme.set_color(&"font_disabled_color", role, Color("#879399"))
	_theme.set_color(&"icon_normal_color", role, text)
	_theme.set_color(&"icon_hover_color", role, hot)
	_theme.set_color(&"icon_pressed_color", role, active)
	_theme.set_color(&"icon_hover_pressed_color", role, active)
	_theme.set_color(&"icon_disabled_color", role, Color("#879399"))
