class_name EBInputRouter
extends Node

## Unified Android-First multi-touch + macOS/Windows mouse & keyboard input router.
## Tracks each finger strictly by InputEventScreenTouch.index so:
##  - Explore mode: left half = floating virtual joystick (auto-sprint at rim),
##    right half = smooth camera orbit drag.
##  - Combat mode: full-screen swipe slash/parry, slide-off-shield seamless slash,
##    rune drawing stroke capture, and Clash/Stab tap routing.

enum Mode { EXPLORE, COMBAT, RUNE_DRAW, MENU }

signal explore_look(delta: Vector2)
signal combat_swipe(start_pos: Vector2, end_pos: Vector2)
signal combat_swipe_preview(points: PackedVector2Array)
signal combat_tap(pos: Vector2)
signal rune_stroke_updated(points: PackedVector2Array)
signal rune_stroke_finished(points: PackedVector2Array)
signal shield_slid_off()

var mode: int = Mode.EXPLORE
var move_vector: Vector2 = Vector2.ZERO
var is_sprinting: bool = false

# Visual telemetry for HUD floating joystick
var joy_active: bool = false
var joy_origin: Vector2 = Vector2.ZERO
var joy_current: Vector2 = Vector2.ZERO
const JOY_MAX_RADIUS: float = 95.0

var _joy_finger: int = -1
var _look_finger: int = -1
var _look_last: Vector2 = Vector2.ZERO
var _mouse_look_down: bool = false

var _swipe_finger: int = -1 # -2 denotes desktop mouse
var _swipe_start: Vector2 = Vector2.ZERO
var _swipe_points: PackedVector2Array = PackedVector2Array()
var _rune_finger: int = -1
var _rune_points: PackedVector2Array = PackedVector2Array()
var _shield_finger: int = -1
var _shield_rect: Rect2 = Rect2()

func set_mode(new_mode: int) -> void:
	mode = new_mode
	_reset_pointers()

func set_shield_rect(r: Rect2) -> void:
	_shield_rect = r

func _reset_pointers() -> void:
	_joy_finger = -1
	_look_finger = -1
	_mouse_look_down = false
	_swipe_finger = -1
	_rune_finger = -1
	_shield_finger = -1
	joy_active = false
	move_vector = Vector2.ZERO
	is_sprinting = false
	_swipe_points.clear()
	_rune_points.clear()

func _process(_dt: float) -> void:
	if mode != Mode.EXPLORE:
		move_vector = Vector2.ZERO
		is_sprinting = false
		return

	# Desktop keyboard WASD + Shift sprint (blends cleanly when joystick inactive)
	if _joy_finger == -1:
		var kb := Vector2(
			Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
			Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
		)
		if kb.length() > 1.0:
			kb = kb.normalized()
		move_vector = kb
		is_sprinting = Input.is_action_pressed("sprint") and kb.length() > 0.1

func _unhandled_input(event: InputEvent) -> void:
	if mode == Mode.MENU:
		return

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if mode == Mode.EXPLORE:
		_handle_explore(event, vp_size)
	elif mode == Mode.COMBAT:
		_handle_combat(event)
	elif mode == Mode.RUNE_DRAW:
		_handle_rune(event)

func _handle_explore(event: InputEvent, vp_size: Vector2) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			if e.position.x < vp_size.x * 0.45 and _joy_finger == -1:
				_joy_finger = e.index
				joy_active = true
				joy_origin = e.position
				joy_current = e.position
				move_vector = Vector2.ZERO
			elif e.position.x >= vp_size.x * 0.45 and _look_finger == -1:
				_look_finger = e.index
				_look_last = e.position
		else:
			if e.index == _joy_finger:
				_joy_finger = -1
				joy_active = false
				move_vector = Vector2.ZERO
				is_sprinting = false
			elif e.index == _look_finger:
				_look_finger = -1
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _joy_finger:
			var delta: Vector2 = d.position - joy_origin
			var clamped: Vector2 = delta.limit_length(JOY_MAX_RADIUS)
			joy_current = joy_origin + clamped
			var norm: Vector2 = clamped / JOY_MAX_RADIUS
			move_vector = Vector2(norm.x, norm.y)
			is_sprinting = norm.length() > 0.85
		elif d.index == _look_finger:
			var delta_l: Vector2 = d.position - _look_last
			_look_last = d.position
			explore_look.emit(delta_l)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_look_down = mb.pressed
			_look_last = mb.position
	elif event is InputEventMouseMotion and _mouse_look_down:
		var mm := event as InputEventMouseMotion
		explore_look.emit(mm.relative)

## Called by HUD Shield button when touch begins on shield (enables IB1 slide-off-shield slash!)
func begin_shield_hold(finger_index: int, pos: Vector2) -> void:
	_shield_finger = finger_index
	_swipe_start = pos
	_swipe_points = PackedVector2Array([pos])

func end_shield_hold(finger_index: int) -> void:
	if _shield_finger == finger_index:
		_shield_finger = -1

func _handle_combat(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			if _swipe_finger == -1:
				_swipe_finger = e.index
				_swipe_start = e.position
				_swipe_points = PackedVector2Array([e.position])
		else:
			if e.index == _shield_finger:
				_shield_finger = -1
			if e.index == _swipe_finger:
				_finish_combat_stroke(e.position)
				_swipe_finger = -1
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		# Slide-off-shield directly into a sword slash without lifting!
		if d.index == _shield_finger and _shield_rect.size.x > 0 and not _shield_rect.has_point(d.position):
			_shield_finger = -1
			shield_slid_off.emit()
			_swipe_finger = d.index
			_swipe_start = d.position
			_swipe_points = PackedVector2Array([d.position])
			return
		if d.index == _swipe_finger:
			_swipe_points.append(d.position)
			combat_swipe_preview.emit(_swipe_points)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_swipe_finger = -2
				_swipe_start = mb.position
				_swipe_points = PackedVector2Array([mb.position])
			elif _swipe_finger == -2:
				_finish_combat_stroke(mb.position)
				_swipe_finger = -1
	elif event is InputEventMouseMotion and _swipe_finger == -2:
		var mm := event as InputEventMouseMotion
		_swipe_points.append(mm.position)
		combat_swipe_preview.emit(_swipe_points)

func _finish_combat_stroke(end_pos: Vector2) -> void:
	if _swipe_start.distance_to(end_pos) >= EBGestureDetector.DEFAULT_MIN_SWIPE_PX:
		combat_swipe.emit(_swipe_start, end_pos)
	else:
		combat_tap.emit(end_pos)
	_swipe_points.clear()
	combat_swipe_preview.emit(_swipe_points)

func _handle_rune(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed and _rune_finger == -1:
			_rune_finger = e.index
			_rune_points = PackedVector2Array([e.position])
			rune_stroke_updated.emit(_rune_points)
		elif not e.pressed and e.index == _rune_finger:
			_rune_finger = -1
			var finished := _rune_points.duplicate()
			_rune_points.clear()
			rune_stroke_finished.emit(finished)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _rune_finger:
			_rune_points.append(d.position)
			rune_stroke_updated.emit(_rune_points)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and _rune_finger == -1:
				_rune_finger = -2
				_rune_points = PackedVector2Array([mb.position])
				rune_stroke_updated.emit(_rune_points)
			elif not mb.pressed and _rune_finger == -2:
				_rune_finger = -1
				var finished := _rune_points.duplicate()
				_rune_points.clear()
				rune_stroke_finished.emit(finished)
	elif event is InputEventMouseMotion and _rune_finger == -2:
		var mm := event as InputEventMouseMotion
		_rune_points.append(mm.position)
		rune_stroke_updated.emit(_rune_points)
