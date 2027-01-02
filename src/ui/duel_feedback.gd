extends Control

## Immediate acknowledgement of a finger stroke is separate from the
## delayed damage confirmation. Neither one captures a touch or draws a
## target. Reuse one number so a flurry never covers the next tell.
const UI := preload("res://src/ui/citadel_style.gd")
const TRACE_LIFE := 0.085
const NUMBER_LIFE := 0.38
var _from: Vector2
var _to: Vector2
var _ink: Color
var _trace := 0.0
var _number := 0.0
var _anchor: Vector2
var _drift: Vector2
var _amount := ""
var _weight := 0.0
var _edge := ColorRect.new()
var _film := ShaderMaterial.new()
var _hurt := 0.0
var _focus := 0.0
var _target_focus := 0.0
var _parry := Vector2.ZERO

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_film.shader = preload("res://src/ui/duel_edges.gdshader")
	_edge.material = _film
	_edge.mouse_filter = MOUSE_FILTER_IGNORE
	# The health strips are siblings earlier in the combat canvas.
	# Keep type, timers and controls above both edge treatments.
	_edge.z_index = -1
	add_child(_edge)
	_edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clear()

func incoming(direction: Vector2, power: float) -> void:
	_hurt = clampf(power, 0.0, 1.0)
	_film.set_shader_parameter("incoming", -direction)
	_film.set_shader_parameter("hurt", _hurt)
	_edge.show()
	set_process(true)

func focus(amount: float) -> void:
	if _target_focus != amount:
		_target_focus = amount
		set_process(true)

func parry_hint(eng: EBCombatEngine) -> void:
	var path := Vector2.ZERO
	if eng.parry_assist and eng.parry_open():
		# Read the same clock as the input router. No fading tail after
		# contact and no independently ticking timer during slow motion.
		var move := eng.current_move
		var remaining := eng.phase_timer + float(move.active) * EBCombatEngine.IMPACT_FRACTION
		if eng.phase == EBTypes.CombatPhase.ENEMY_ACTIVE:
			remaining -= move.active
		path = Vector2.from_angle(move.angle) * (68.0 + 30.0 * smoothstep(0, 0.48, remaining))
	if _parry != path:
		_parry = path
		queue_redraw()

static func draw_axis(canvas: CanvasItem, center: Vector2, span: Vector2) -> void:
	# The player may start anywhere and slash in either direction.
	var tangent := span.normalized()
	var wing := tangent.orthogonal() * minf(15.0, span.length() * 0.14)
	for ink in [Color("#08121cd0"), UI.ICE]:
		var width := 9.0 if ink != UI.ICE else 4.0
		canvas.draw_line(center - span, center + span, ink, width, true)
		for side: int in [-1, 1]:
			var tip := center + span * side
			var base := tip - tangent * wing.length() * 1.55 * side
			canvas.draw_polyline(PackedVector2Array([base - wing, tip, base + wing]), ink, width, true)

func stroke(start: Vector2, end: Vector2, tint: Color) -> void:
	if not start.is_finite() or not end.is_finite() or start.distance_squared_to(end) < 1.0:
		return
	_to = end - global_position
	_from = _to + (start - end).limit_length(size.y * 0.34)
	_ink = tint
	_trace = TRACE_LIFE
	set_process(true)
	queue_redraw()

func hit(chest: Vector2, player: Vector2, damage: int, power: float) -> void:
	# Use the outside shoulder, even after the camera swaps shooting side.
	# The blade itself crosses the centre on alternate cuts.
	var side := 1.0 if chest.x > player.x else -1.0
	_anchor = chest - global_position + Vector2(0.27 * side, -0.05) * size.y
	_drift = Vector2(0.06 * side, -0.083) * size.y
	_amount = "−%d" % damage
	_weight = power
	_number = NUMBER_LIFE
	set_process(true)
	queue_redraw()

func clear() -> void:
	_parry = Vector2.ZERO
	_trace = 0.0
	_number = 0.0
	_hurt = 0.0
	_focus = 0.0
	_target_focus = 0.0
	_film.set_shader_parameter("hurt", 0.0)
	_film.set_shader_parameter("focus", 0.0)
	_edge.hide()
	set_process(false)
	queue_redraw()

func _process(dt: float) -> void:
	_trace = maxf(0.0, _trace - dt)
	_number = maxf(0.0, _number - dt)
	if _focus != _target_focus or _hurt > 0.0:
		_focus = move_toward(_focus, _target_focus, dt * (12.0 if _target_focus > _focus else 4.2))
		_hurt = move_toward(_hurt, 0.0, dt * 2.8)
		_film.set_shader_parameter("focus", _focus)
		_film.set_shader_parameter("hurt", _hurt)
		_edge.visible = _focus > 0.0 or _hurt > 0.0
	queue_redraw()
	if _trace == 0.0 and _number == 0.0 and _hurt == 0.0 and _focus == _target_focus:
		set_process(false)

func _draw() -> void:
	if not _parry.is_zero_approx():
		var center := size * Vector2(0.50, 0.65)
		draw_axis(self, center, _parry)
		var label := center + Vector2(-80.0, absf(_parry.y) + 47.0)
		var font := get_theme_font(&"font", UI.HEADING)
		draw_string_outline(font, label, "招架", HORIZONTAL_ALIGNMENT_CENTER, 160, 32, 8, Color("#08121cf0"))
		draw_string(font, label, "招架", HORIZONTAL_ALIGNMENT_CENTER, 160, 32, UI.ICE)
	if _trace > 0.0:
		var life := _trace / TRACE_LIFE
		var start := _to.lerp(_from, life)
		var middle := start.lerp(_to, 0.68)
		var edge := start.direction_to(_to).orthogonal() * life * 5.0
		# At the end of a high-refresh fade the four vertices can round
		# onto one line in screen coordinates. Skip a subpixel trace.
		if edge.length_squared() >= 0.0625 and start.distance_squared_to(_to) >= 1.0:
			draw_colored_polygon(PackedVector2Array([start, middle + edge, _to, middle - edge]), Color(_ink, 0.45 * life))
			draw_line(start, _to, Color(Color.WHITE, 0.75 * life), 2.0, true)
	if _number > 0.0:
		var t := 1.0 - _number / NUMBER_LIFE
		var opacity := 1.0 - smoothstep(0.54, 1.0, t)
		var font := get_theme_font(&"font", UI.HEADING)
		var height := roundi(39.0 + 19.0 * _weight + 9.0 * (1.0 - smoothstep(0.0, 0.23, t)))
		var width := font.get_string_size(_amount, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
		var pos := _anchor + _drift * (1.0 - pow(1.0 - t, 2.0))
		pos.x = clampf(pos.x - width * 0.5, 20.0, size.x - width - 20.0)
		pos.y = clampf(pos.y, 0.28 * size.y, 0.75 * size.y)
		var tint := UI.GOLD if _weight >= 0.76 else UI.TEXT
		draw_string_outline(font, pos, _amount, HORIZONTAL_ALIGNMENT_LEFT, -1, height, 7, Color(0.05, 0.025, 0.01, 0.95 * opacity))
		draw_string(font, pos, _amount, HORIZONTAL_ALIGNMENT_LEFT, -1, height, Color(tint, opacity))
