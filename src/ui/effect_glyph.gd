extends Control

## Passive, resolution-independent marks for gear rows, scouting and casting.
## An element and its spell need not share an ID (e.g. light and healing).
enum Kind { ELEMENT, RUNE, BONUS }
const E := EBTypes.Element
const B := EBTypes.BonusType
const COLORS := {
	E.NONE: Color("#d8e1ee"), E.FIRE: Color("#ff9066"), E.ICE: Color("#84e6ff"),
	E.SHOCK: Color("#ffdb70"), E.POISON: Color("#9be08b"), E.LIGHT: Color("#fff0b9"),
	E.DARK: Color("#cbadff"), E.DRAIN: Color("#ff8193"), E.SPECTRUM: Color.WHITE,
}
const GOLD := Color("#ffda79")
const BLUE := Color("#9bcaff")
const CENTER := Vector2(16, 16)
static var _runes := EBRuneRecognizer.new()

var _kind: Kind
var _id: int

func _init(kind: Kind, id: int, extent := 30.0) -> void:
	_kind = kind
	_id = id
	custom_minimum_size = Vector2.ONE * extent
	size_flags_horizontal = SIZE_SHRINK_CENTER
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE
	if kind == Kind.ELEMENT:
		accessibility_name = EBTypes.element_name_zh(id)
	elif kind == Kind.RUNE:
		accessibility_name = EBTypes.spell_name_zh(id) + "，" + rune_effect(id)

func _draw() -> void:
	var factor := minf(size.x, size.y) / 32.0
	draw_set_transform(size * 0.5 - CENTER * factor, 0.0, Vector2.ONE * factor)
	match _kind:
		Kind.ELEMENT: _element(COLORS[_id])
		Kind.RUNE: _rune()
		Kind.BONUS: _bonus()

func _fill(points: Array, ink: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), ink)

func _line(points: Array, ink: Color) -> void:
	draw_polyline(PackedVector2Array(points), ink, 3.0, true)

func _element(ink: Color) -> void:
	match _id:
		E.NONE:
			_line([Vector2(5, 27), Vector2(27, 5)], ink)
			draw_line(Vector2(5, 16), Vector2(16, 27), ink, 3.5, true)
			_fill([Vector2(13, 15), Vector2(22, 5), Vector2(28, 4), Vector2(27, 10), Vector2(17, 19)], ink)
		E.FIRE:
			_fill([Vector2(14, 2), Vector2(22, 10), Vector2(22, 15), Vector2(26, 11),
				Vector2(27, 21), Vector2(21, 28), Vector2(11, 28), Vector2(5, 21),
				Vector2(6, 14), Vector2(11, 17), Vector2(16, 10)], ink)
			_fill([Vector2(16, 15), Vector2(21, 24), Vector2(16, 29), Vector2(11, 24)], Color("#fff1b5"))
		E.ICE:
			for i in 6:
				var u := Vector2.UP.rotated(i * TAU / 6.0)
				var v := u.orthogonal() * 4
				draw_line(CENTER, CENTER + u * 14, ink, 2.6, true)
				_line([CENTER + u * 11 - v, CENTER + u * 7, CENTER + u * 11 + v], ink)
		E.SHOCK:
			_fill([Vector2(18, 2), Vector2(26, 2), Vector2(18, 13), Vector2(26, 13),
				Vector2(8, 31), Vector2(13, 18), Vector2(5, 18)], ink)
		E.POISON:
			_line([Vector2(10, 4), Vector2(22, 4)], ink)
			_line([Vector2(13, 4), Vector2(13, 12), Vector2(5, 23), Vector2(8, 27),
				Vector2(24, 27), Vector2(27, 23), Vector2(19, 12), Vector2(19, 4)], ink)
			_fill([Vector2(11, 17), Vector2(21, 17), Vector2(26, 25), Vector2(6, 25)], ink)
		E.LIGHT:
			draw_circle(CENTER, 6.5, ink, true, -1, true)
			for i in 8:
				var u := Vector2.UP.rotated(i * TAU / 8.0)
				draw_line(CENTER + u * 9, CENTER + u * 14, ink, 2.6, true)
		E.DARK:
			_fill([Vector2(18, 3), Vector2(13, 10), Vector2(14, 16), Vector2(20, 21),
				Vector2(28, 21), Vector2(22, 28), Vector2(13, 29), Vector2(6, 24),
				Vector2(3, 15), Vector2(8, 6)], ink)
			draw_circle(Vector2(23, 10), 2.5, ink)
		E.DRAIN:
			_fill([Vector2(16, 2), Vector2(26, 18), Vector2(25, 24), Vector2(20, 29),
				Vector2(12, 29), Vector2(7, 24), Vector2(6, 18)], ink)
			_line([Vector2(11, 18), Vector2(12, 23), Vector2(16, 25)], Color("#ffe5ec"))
		E.SPECTRUM:
			for i in 6:
				var u := Vector2.UP.rotated(i * TAU / 6.0)
				draw_line(CENTER + 4 * u, CENTER + 14 * u, COLORS[i + 1], 5, true)

static func rune_color(id: int) -> Color:
	match id:
		EBTypes.SpellId.HEAL: return Color("#79e5a6")
		EBTypes.SpellId.SHIELD: return BLUE
		EBTypes.SpellId.SHOCK: return Color("#a7b7ff")
		_: return COLORS[EBTypes.spell_to_element(id)]

## The ring comparison and the in-fight prompt share the combat tuning.
static func rune_effect(id: int) -> String:
	match id:
		EBTypes.SpellId.FIRE:
			return "灼烧 %d 次，每次 %d%%" % [EBCombatEngine.BURN_TICKS, roundi(100 * EBCombatEngine.BURN_TICK_RATIO)]
		EBTypes.SpellId.ICE:
			return "后 %d 招减速 %d%%" % [EBCombatEngine.CHILL_MOVES, roundi(100 * (1.0 - EBCombatEngine.CHILL_SPEED))]
		EBTypes.SpellId.SHOCK:
			return "麻痹 %.1f 秒并感电" % EBCombatEngine.BREAK_DURATIONS[EBTypes.BreakKind.SHOCK]
		EBTypes.SpellId.POISON: return "持续毒伤"
		EBTypes.SpellId.HEAL: return "恢复生命"
		EBTypes.SpellId.SHIELD: return "修复盾牌"
		EBTypes.SpellId.LIGHT: return "持续光伤"
		EBTypes.SpellId.DARK: return "吸血 %d%%" % roundi(100 * EBCombatEngine.DARK_DRAIN_RATIO)
	return ""

func _rune() -> void:
	var pts := _runes.guide_stroke(_id)
	if pts.is_empty():
		return
	var bounds := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		bounds = bounds.expand(p)
	for i in pts.size():
		pts[i] = CENTER + (pts[i] - bounds.get_center()) * (22.0 / EBRuneRecognizer.SQUARE_SIZE)
	draw_polyline(pts, rune_color(_id), 3.0, true)
	draw_circle(pts[0], 2.7, Color.WHITE, true, -1, true)

func _bonus() -> void:
	match _id:
		B.GOLD, B.GOLD_DROP:
			var c := CENTER if _id == B.GOLD else Vector2(16, 21)
			var r := 11.5 if _id == B.GOLD else 7.0
			draw_arc(c, r, 0, TAU, 24, GOLD, 3, true)
			draw_circle(c, 0.55 * r, GOLD, true, -1, true)
			if _id == B.GOLD_DROP:
				_line([Vector2(9, 4), Vector2(16, 10), Vector2(23, 4)], GOLD)
		B.XP:
			_fill([Vector2(16, 2), Vector2(21, 12), Vector2(30, 16), Vector2(21, 20),
				Vector2(16, 30), Vector2(11, 20), Vector2(2, 16), Vector2(11, 12)], BLUE)
		B.XP_GAIN:
			for y in [6, 16]:
				_line([Vector2(5, y+9), Vector2(16, y), Vector2(27, y+9)], BLUE)
		B.ITEM_DROP:
			var ink := Color("#c6acff")
			_line([Vector2(4, 13), Vector2(10, 6), Vector2(22, 6), Vector2(28, 13),
				Vector2(16, 28), Vector2(4, 13), Vector2(28, 13)], ink)
			draw_line(Vector2(16, 14), Vector2(16, 27), ink, 3, true)
		B.LIFE_DROP:
			_fill([Vector2(16, 10), Vector2(21, 5), Vector2(27, 7), Vector2(29, 14),
				Vector2(16, 28), Vector2(3, 14), Vector2(5, 7), Vector2(11, 5)], Color("#ff8193"))
