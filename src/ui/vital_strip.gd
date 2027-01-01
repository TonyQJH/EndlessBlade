extends Control

## Mirrored, inward-facing health strips. The glint is only the lost
## portion; the number and the live edge both move on the contact frame.
const UI := preload("res://src/ui/citadel_style.gd")
const SPAN := 552.0
const TRACK_Y := 49.0
const HEALTH := Color("#4fbcbe")
const WOUND := Color("#df5641")

var value := Label.new()
var caption := Label.new()
var fill := ColorRect.new()
var loss := ColorRect.new()
var _enemy: bool
var _hold := 0.0

func _init(enemy: bool) -> void:
	_enemy = enemy
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(SPAN + 16, 68)
	caption.theme_type_variation = UI.HEADING
	for label in [caption, value]:
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if (label == caption) == enemy else HORIZONTAL_ALIGNMENT_LEFT
		label.add_theme_font_size_override("font_size", 26 if label == caption else 23)
		label.add_theme_color_override("font_color", UI.TEXT if label == caption else Color("#e4dbc7"))
		label.add_theme_color_override("font_outline_color", Color(0.01, 0.01, 0.02, 0.9))
		label.add_theme_constant_override("outline_size", 3)
		add_child(label)
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for bar in [loss, fill]:
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		bar.size = Vector2(0, 11)
		bar.position = Vector2(8, TRACK_Y)
		add_child(bar)
	loss.color = Color("#ffe2aa")
	fill.draw.connect(_draw_glint)
	if enemy:
		for third in [1, 2]:
			var notch := ColorRect.new()
			notch.mouse_filter = MOUSE_FILTER_IGNORE
			notch.position = Vector2(6.5 + SPAN * third / 3.0, TRACK_Y - 2)
			notch.size = Vector2(3, 15)
			notch.color = Color("#f8d89b")
			add_child(notch)
	set_process(false)

func _draw() -> void:
	# Both blades point into the arena. The diamond guards sit outside the
	# measured HP interval, so the two boss thresholds remain exact thirds.
	var dir := -1.0 if _enemy else 1.0
	draw_set_transform(Vector2(8.0 + (SPAN if _enemy else 0.0), TRACK_Y + 5.5), 0.0, Vector2(dir, 1.0))
	var contour := PackedVector2Array([
		Vector2(-12, 0), Vector2(-2, -9), Vector2(SPAN + 4, -9),
		Vector2(SPAN + 36, 0), Vector2(SPAN + 4, 9), Vector2(-2, 9),
	])
	draw_colored_polygon(contour, Color("#050b10f0"))
	contour.append(contour[0])
	draw_polyline(contour, Color("#000000ae"), 5, true)
	draw_polyline(contour, Color("#b69963"), 1.4, true)
	draw_line(Vector2.ZERO, Vector2(SPAN, 0), Color("#1b2731"), 11)
	_diamond(-8, 9, 14, UI.GOLD)
	_diamond(-8, 5, 9, Color("#152333"))
	_diamond(-8, 3, 6, WOUND if _enemy else HEALTH)
	_diamond(SPAN + 14, 9, 4, UI.GOLD)
	draw_line(Vector2(SPAN + 24, 0), Vector2(SPAN + 62, 0), Color("#d6ba86bd"), 1.35, true)
	if _enemy:
		for i in [1, 2]:
			_diamond(SPAN * i / 3.0, 5, 13, UI.GOLD)

func _diamond(x: float, rx: float, ry: float, tint: Color) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(x - rx, 0), Vector2(x, -ry),
		Vector2(x + rx, 0), Vector2(x, ry)]), tint)

func _draw_glint() -> void:
	if fill.size.x <= 0:
		return
	fill.draw_rect(Rect2(0, 0, fill.size.x, 2), Color(1, 1, 1, 0.44))
	fill.draw_rect(Rect2(0, 6, fill.size.x, 5), Color(0, 0, 0, 0.22))
	fill.draw_rect(Rect2(0, 9, fill.size.x, 2), Color(0, 0, 0, 0.24))
	var w := minf(26.0, fill.size.x)
	var x := 0.0 if _enemy else fill.size.x
	var back := x + (w if _enemy else -w)
	var shine := Color(1, 0.98, 0.89, 0.73)
	fill.draw_polygon(PackedVector2Array([Vector2(x, 0), Vector2(back, 0),
		Vector2(back, 11), Vector2(x, 11)]), PackedColorArray([shine, Color.TRANSPARENT, Color.TRANSPARENT, shine]))

func clear_loss() -> void:
	_hold = 0.0
	loss.size.x = 0.0
	set_process(false)

func set_health(hp: int, maximum: int, combat: bool) -> void:
	var ratio := clampf(float(hp) / maxi(1, maximum), 0.0, 1.0)
	var width := SPAN * ratio
	var text := "%d / %d" % [hp, maximum]
	if text != value.text:
		value.text = text
		var extent := ceilf(value.get_minimum_size().x)
		value.position.x = 8.0 if _enemy else 8.0 + SPAN - extent
		value.size = Vector2(extent, 40)
		caption.position.x = 8.0 + extent + 14.0 if _enemy else 8.0
		caption.size = Vector2(SPAN - extent - 14.0, 40)
	if combat and fill.size.x > width + 0.01:
		loss.size.x = maxf(fill.size.x, loss.size.x)
		loss.position.x = 8.0 + SPAN - loss.size.x if _enemy else 8.0
		_hold = 0.095
		set_process(true)
	elif not combat or width >= loss.size.x:
		clear_loss()
	fill.color = WOUND if _enemy or ratio <= 0.35 else HEALTH
	fill.size.x = width
	fill.position.x = 8.0 + SPAN - width if _enemy else 8.0

func _process(delta: float) -> void:
	if _hold > 0:
		_hold -= delta
		return
	var gap := loss.size.x - fill.size.x
	if gap <= 0.01:
		clear_loss()
		return
	loss.size.x -= minf(gap, maxf(76.0, gap * 13.0) * delta)
	if _enemy:
		loss.position.x = 8.0 + SPAN - loss.size.x
