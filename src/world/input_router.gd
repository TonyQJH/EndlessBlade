class_name EBInputRouter
extends Node

## Unified Android-First multi-touch + macOS/Windows mouse & keyboard input router.
## Tracks each finger strictly by InputEventScreenTouch.index so:
##  - Explore mode: left half = floating virtual joystick (auto-sprint at rim),
##    right half = smooth camera orbit drag.
##  - Combat mode: full-screen swipe slash/parry, slide-off-shield seamless slash,
##    rune drawing stroke capture, and Clash/Stab tap routing.

enum Mode { EXPLORE, COMBAT, RUNE_DRAW, MENU }

signal pause_requested
signal explore_look(delta: Vector2)
signal combat_swipe(start_pos: Vector2, end_pos: Vector2)
signal combat_press(pos: Vector2)
signal combat_tap(pos: Vector2)
signal rune_stroke_updated(points: PackedVector2Array)
signal rune_stroke_finished(points: PackedVector2Array)
signal shield_hold_changed(active: bool)

var mode: int = Mode.EXPLORE
var duel: EBCombatEngine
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
var _committed := false
var _swipe_start: Vector2 = Vector2.ZERO
var _tip := Vector2.ZERO
var _can_turn := false
# Only a deliberate reversal or a new axis counts. The distance is
# measured from the last extremum, not from the original finger-down.
const RETURN_LENGTH := EBGestureDetector.DEFAULT_MIN_SWIPE_PX * 1.5
const TURN_COS := 0.38 # About 68 degrees; tolerate a slightly curved right angle.
var _rune_finger: int = -1
var _rune_points: PackedVector2Array = PackedVector2Array()
var _shield_finger: int = -1
var _shield_start: Vector2 = Vector2.ZERO
var _shield_rect: Rect2 = Rect2()

func set_mode(new_mode: int) -> void:
	# Raising a shield cancels a rune synchronously inside the press signal.
	# Retain that new contact so its release can still lower the shield.
	var guard := _shield_finger if mode == Mode.RUNE_DRAW and new_mode == Mode.COMBAT else -1
	mode = new_mode
	cancel_contacts()
	_shield_finger = guard

func set_shield_rect(r: Rect2) -> void:
	_shield_rect = r

func cancel_contacts() -> void:
	_joy_finger = -1
	_look_finger = -1
	_mouse_look_down = false
	_swipe_finger = -1
	_committed = false
	_can_turn = false
	_rune_finger = -1
	_shield_finger = -1
	joy_active = false
	move_vector = Vector2.ZERO
	is_sprinting = false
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

func _input(event: InputEvent) -> void:
	# The menu key must also work while the game tree is paused.
	if event.is_action_pressed("pause_menu"):
		get_viewport().set_input_as_handled()
		pause_requested.emit()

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

## A Control captures drags and releases after a press, so these events may
## never reach _unhandled_input. Route them through the same gesture tracker.
func handle_shield_input(event: InputEvent, rect: Rect2) -> void:
	if mode == Mode.COMBAT or mode == Mode.RUNE_DRAW:
		set_shield_rect(rect)
		_handle_combat(event, true)

func begin_shield_hold(finger_index: int, pos: Vector2) -> void:
	if finger_index == -1 or _shield_finger != -1:
		return
	_shield_finger = finger_index
	_shield_start = pos
	shield_hold_changed.emit(true)

func end_shield_hold(finger_index: int) -> void:
	if finger_index != -1 and _shield_finger == finger_index:
		_shield_finger = -1
		shield_hold_changed.emit(false)

func cancel_shield_gesture() -> void:
	# Another action already lowered the shield. A captured drag from that
	# older contact must not turn into a new attack or release the next guard.
	_shield_finger = -1

func _start_swipe(finger: int, pos: Vector2) -> void:
	_swipe_finger = finger
	_committed = false
	_can_turn = false
	_swipe_start = pos
	combat_press.emit(pos)

func allow_counter_turns(enabled: bool) -> void:
	# Only the owner of a committed drag in an earned opening can chain.
	# A lift, new defense, new battle or slide from a stale shield cannot.
	_can_turn = enabled and _committed and _swipe_finger != -1

func _commit_drag(pos: Vector2) -> void:
	_tip = pos
	_committed = true
	_can_turn = false
	combat_swipe.emit(_swipe_start, pos)

func _track_return(pos: Vector2) -> void:
	var change := pos - _tip
	var forward := _swipe_start.direction_to(_tip)
	if change.dot(forward) > TURN_COS * change.length():
		_tip = pos
	elif change.length_squared() >= RETURN_LENGTH * RETURN_LENGTH:
		_swipe_start = _tip
		_commit_drag(pos)

func _is_swipe(pos: Vector2) -> bool:
	if duel:
		return duel.classify_swipe(_swipe_start, pos).valid
	return EBGestureDetector.classify_swipe(_swipe_start, pos).valid

func _handle_combat(event: InputEvent, from_shield: bool = false) -> void:
	var is_touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	if not is_touch and not (event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		return
	var finger: int = event.index if is_touch else -2
	var pos: Vector2 = event.position
	var motion := event is InputEventScreenDrag or event is InputEventMouseMotion
	if not motion and event.is_pressed():
		if from_shield:
			begin_shield_hold(finger, pos)
		elif _swipe_finger == -1:
			_start_swipe(finger, pos)
		return

	if finger == _shield_finger:
		var slid_off := _shield_rect.has_area() and not _shield_rect.has_point(pos)
		if slid_off or not motion:
			end_shield_hold(finger)
			if slid_off and mode == Mode.COMBAT and not event.is_canceled() and _swipe_finger == -1:
				_start_swipe(finger, _shield_start)
	if finger != _swipe_finger:
		return
	if _committed:
		if not motion:
			_swipe_finger = -1
			_can_turn = false
		elif _can_turn and _shield_finger == -1:
			_track_return(pos)
		return
	if motion:
		# Fire at the same displacement as a released slash, including a
		# slide out of the shield. A second finger must remain cancellable.
		if _shield_finger == -1 and _is_swipe(pos):
			_commit_drag(pos)
	else:
		_swipe_finger = -1
		if event.is_canceled():
			return
		if _is_swipe(pos):
			combat_swipe.emit(_swipe_start, pos)
		else:
			combat_tap.emit(pos)

func _handle_rune(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed and _rune_finger == -1:
			_rune_finger = e.index
			_rune_points = PackedVector2Array([e.position])
			rune_stroke_updated.emit(_rune_points)
		elif not e.pressed and e.index == _rune_finger:
			_finish_rune(e)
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
				_finish_rune(mb)
	elif event is InputEventMouseMotion and _rune_finger == -2:
		var mm := event as InputEventMouseMotion
		_rune_points.append(mm.position)
		rune_stroke_updated.emit(_rune_points)

func _finish_rune(event: InputEvent) -> void:
	_rune_finger = -1
	var finished := _rune_points
	_rune_points = PackedVector2Array()
	if not event.is_canceled():
		if not finished.is_empty() and finished[-1] != event.position:
			finished.append(event.position)
		rune_stroke_finished.emit(finished)
